// DYLiteGapDylix.m — 见 DYLiteGapDylix.h。自写实现，ARC，DYLiteCore API
// only，无 method hook。本地工作台：项目/编辑器/AI 会话/命令台/快照。
// 不 exec 外部程序、不联网（AI 接口除外，用户自备）、不伪造编译/Git。
#import "DYLiteGapDylix.h"
#import "DYLiteCore.h"
#import <CommonCrypto/CommonDigest.h>
#import <objc/runtime.h>

static NSString *const kWorkbench = @"gap.dylix.workbench";
static NSString *const kAIChat    = @"gap.dylix.aiChat";
static NSString *const kAICode    = @"gap.dylix.aiCode";
static NSString *const kProjects  = @"gap.dylix.projects";
static NSString *const kEditor    = @"gap.dylix.editor";
static NSString *const kFileTree  = @"gap.dylix.fileTree";
static NSString *const kSearch    = @"gap.dylix.search";
static NSString *const kTerminal  = @"gap.dylix.terminal";
static NSString *const kBuild     = @"gap.dylix.buildCheck";
static NSString *const kPackage   = @"gap.dylix.package";
static NSString *const kGitInfo   = @"gap.dylix.gitInfo";
static NSString *const kSnapshots = @"gap.dylix.snapshots";

static BOOL DYDXOn(NSString *k) { return DYLBool(k, NO); }
static NSFileManager *DYDXFM(void) { return NSFileManager.defaultManager; }

// ---------- 路径（钳制在 Documents/DYLiteDylix 内） ----------
static NSString *DYDXRoot(void) {
    NSString *docs = NSSearchPathForDirectoriesInDomains(
        NSDocumentDirectory, NSUserDomainMask, YES).firstObject
        ?: NSTemporaryDirectory();
    return [docs stringByAppendingPathComponent:@"DYLiteDylix"];
}
static NSString *DYDXSub(NSString *name) {
    NSString *p = [DYDXRoot() stringByAppendingPathComponent:name];
    [DYDXFM() createDirectoryAtPath:p withIntermediateDirectories:YES
                         attributes:nil error:nil];
    return p;
}
static NSString *DYDXProjectsDir(void) { return DYDXSub(@"Projects"); }
static BOOL DYDXInside(NSString *path, NSString *base) {
    NSString *p = path.stringByStandardizingPath;
    NSString *b = base.stringByStandardizingPath;
    return [p isEqualToString:b] || [p hasPrefix:[b stringByAppendingString:@"/"]];
}
static NSString *DYDXSafeName(NSString *name) {
    NSString *s = [name stringByTrimmingCharactersInSet:
                   NSCharacterSet.whitespaceAndNewlineCharacterSet];
    s = [[s componentsSeparatedByCharactersInSet:
          [NSCharacterSet characterSetWithCharactersInString:@"/\\:*?\"<>|"]]
         componentsJoinedByString:@"_"];
    if ([s isEqualToString:@"."] || [s isEqualToString:@".."]) return @"";
    return s.length > 80 ? [s substringToIndex:80] : s;
}
static NSString *DYDXCurrentProject(void) {
    NSString *name = DYLString(@"gap.dylix.currentProject");
    if (!name.length) return nil;
    NSString *p = [DYDXProjectsDir() stringByAppendingPathComponent:name];
    BOOL isDir = NO;
    return ([DYDXFM() fileExistsAtPath:p isDirectory:&isDir] && isDir) ? p : nil;
}
static NSArray<NSString *> *DYDXProjectNames(void) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *n in [DYDXFM() contentsOfDirectoryAtPath:DYDXProjectsDir()
                                                       error:nil] ?: @[]) {
        BOOL isDir = NO;
        NSString *p = [DYDXProjectsDir() stringByAppendingPathComponent:n];
        if ([DYDXFM() fileExistsAtPath:p isDirectory:&isDir] && isDir &&
            ![n hasPrefix:@"."]) [out addObject:n];
    }
    return [out sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
}
// 递归列文件（相对路径），跳过 .git，cap 封顶防大目录卡死。
static NSArray<NSString *> *DYDXFiles(NSString *root, NSUInteger cap) {
    NSMutableArray *out = [NSMutableArray array];
    NSDirectoryEnumerator *e = [DYDXFM() enumeratorAtPath:root];
    for (NSString *rel in e) {
        if (out.count >= cap) break;
        if ([rel isEqualToString:@".dylite-manifest.json"]) continue;
        if ([rel isEqualToString:@".git"] ||
            [rel hasPrefix:@".git/"]) { [e skipDescendants]; continue; }
        BOOL isDir = NO;
        NSString *full = [root stringByAppendingPathComponent:rel];
        if ([DYDXFM() fileExistsAtPath:full isDirectory:&isDir] && !isDir)
            [out addObject:rel];
    }
    return [out sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
}
static BOOL DYDXIsTextPath(NSString *path) {
    static NSSet *exts; static dispatch_once_t once;
    dispatch_once(&once, ^{ exts = [NSSet setWithArray:@[
        @"m",@"mm",@"h",@"xm",@"swift",@"c",@"cc",@"cpp",@"hpp",@"js",@"ts",
        @"json",@"plist",@"xml",@"md",@"txt",@"sh",@"py",@"rb",@"go",@"rs",
        @"java",@"kt",@"html",@"css",@"yml",@"yaml",@"toml",@"ini",@"cfg",
        @"entitlements",@"gitignore",@"lock",@"xcconfig",@"strings"]]; });
    NSString *ext = path.pathExtension.lowercaseString;
    NSString *base = path.lastPathComponent.lowercaseString;
    if ([exts containsObject:ext] ||
        [@[@"makefile",@"control",@"readme",@"license"] containsObject:base])
        return YES;
    NSDictionary *attrs = [DYDXFM() attributesOfItemAtPath:path error:nil];
    if ([attrs fileSize] > 2 * 1024 * 1024) return NO;
    NSData *d = [NSData dataWithContentsOfFile:path];
    if (!d.length) return YES;
    return memchr(d.bytes, 0, MIN(d.length, (NSUInteger)8192)) == NULL;
}
static NSString *DYDXReadText(NSString *path) {
    NSData *d = [NSData dataWithContentsOfFile:path];
    if (!d) return nil;
    NSString *s = [[NSString alloc] initWithData:d
                                        encoding:NSUTF8StringEncoding];
    if (!s) s = [[NSString alloc] initWithData:d
                                      encoding:NSISOLatin1StringEncoding];
    return s;
}
static NSString *DYDXSHA256(NSString *path) {
    NSData *d = [NSData dataWithContentsOfFile:path];
    if (!d) return @"";
    unsigned char dig[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(d.bytes, (CC_LONG)d.length, dig);
    NSMutableString *s = [NSMutableString string];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++)
        [s appendFormat:@"%02x", dig[i]];
    return s;
}
static NSString *DYDXStamp(NSString *fmt) {
    NSDateFormatter *f = [NSDateFormatter new];
    f.dateFormat = fmt; f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    return [f stringFromDate:[NSDate date]];
}
static NSString *DYDXSize(unsigned long long n) {
    return [NSByteCountFormatter stringFromByteCount:(long long)n
                                           countStyle:NSByteCountFormatterCountStyleFile];
}

// ---------- 通用 UI 小工具 ----------
static void DYDXShare(UIViewController *vc, NSArray *items, UIView *anchor) {
    UIActivityViewController *a =
        [[UIActivityViewController alloc] initWithActivityItems:items
                                          applicationActivities:nil];
    a.popoverPresentationController.sourceView = anchor ?: vc.view;
    a.popoverPresentationController.sourceRect =
        anchor ? anchor.bounds : CGRectMake(CGRectGetMidX(vc.view.bounds),
                                            CGRectGetMidY(vc.view.bounds), 1, 1);
    [vc presentViewController:a animated:YES completion:nil];
}
static void DYDXAlert(UIViewController *vc, NSString *title, NSString *msg) {
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:title message:msg
                  preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好"
        style:UIAlertActionStyleDefault handler:nil]];
    [vc presentViewController:a animated:YES completion:nil];
}
// 多字段输入；secureIndex 为密码字段下标（-1 无）。取消不回调。
static void DYDXPrompt(UIViewController *vc, NSString *title,
                       NSArray<NSString *> *placeholders,
                       NSArray<NSString *> *initials, NSInteger secureIndex,
                       void (^done)(NSArray<NSString *> *values)) {
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:title message:nil
                  preferredStyle:UIAlertControllerStyleAlert];
    for (NSUInteger i = 0; i < placeholders.count; i++) {
        [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
            tf.placeholder = placeholders[i];
            tf.text = i < initials.count ? initials[i] : @"";
            tf.secureTextEntry = ((NSInteger)i == secureIndex);
            tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
            tf.autocorrectionType = UITextAutocorrectionTypeNo;
        }];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    __weak UIAlertController *weakA = a;
    [a addAction:[UIAlertAction actionWithTitle:@"确定"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            NSMutableArray *vals = [NSMutableArray array];
            for (UITextField *tf in weakA.textFields)
                [vals addObject:tf.text ?: @""];
            if (done) done(vals);
        }]];
    [vc presentViewController:a animated:YES completion:nil];
}
static void DYDXConfirm(UIViewController *vc, NSString *title, NSString *msg,
                        BOOL destructive, void (^done)(void)) {
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:title message:msg
                  preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"确定"
        style:destructive ? UIAlertActionStyleDestructive
                          : UIAlertActionStyleDefault
        handler:^(UIAlertAction *_) { if (done) done(); }]];
    [vc presentViewController:a animated:YES completion:nil];
}
static UITableViewCell *DYDXCell(UITableView *tv, NSString *reuse) {
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:reuse];
    if (!c) c = [[UITableViewCell alloc]
                 initWithStyle:UITableViewCellStyleSubtitle
               reuseIdentifier:reuse];
    c.accessoryView = nil;
    c.accessoryType = UITableViewCellAccessoryNone;
    c.selectionStyle = UITableViewCellSelectionStyleDefault;
    return c;
}

// ---------- AI 请求（用户自备 OpenAI 兼容接口；Key 不写日志/不导出） ----------
static void DYDXAIRequest(NSArray<NSDictionary *> *messages,
                          void (^done)(NSString *reply, NSString *error)) {
    NSString *endpoint = [DYLString(@"gap.dylix.aiEndpoint")
        stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    NSString *model = [DYLString(@"gap.dylix.aiModel")
        stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (!endpoint.length || !model.length) {
        done(nil, @"未配置 AI 接口/模型（在 Dylix 面板填写）"); return;
    }
    if (![endpoint containsString:@"/chat/completions"]) {
        if ([endpoint hasSuffix:@"/"])
            endpoint = [endpoint substringToIndex:endpoint.length - 1];
        endpoint = [endpoint stringByAppendingString:@"/chat/completions"];
    }
    NSURL *url = [NSURL URLWithString:endpoint];
    if (!url || ![url.scheme hasPrefix:@"http"]) {
        done(nil, @"AI 接口地址无效"); return;
    }
    double temp = DYLDouble(@"gap.dylix.aiTemp", 0.7);
    NSDictionary *body = @{@"model": model, @"messages": messages,
                           @"temperature": @(MIN(MAX(temp, 0), 2))};
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 90;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    NSString *key = DYLString(@"gap.dylix.aiKey");
    if (key.length)
        [req setValue:[@"Bearer " stringByAppendingString:key]
            forHTTPHeaderField:@"Authorization"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body
                                                   options:0 error:nil];
    NSURLSessionDataTask *task = [NSURLSession.sharedSession
        dataTaskWithRequest:req
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
            NSString *reply = nil, *error = nil;
            if (err) error = err.localizedDescription;
            else {
                id json = data ? [NSJSONSerialization JSONObjectWithData:data
                    options:0 error:nil] : nil;
                id content = nil;
                if ([json isKindOfClass:NSDictionary.class]) {
                    NSArray *choices = json[@"choices"];
                    if ([choices isKindOfClass:NSArray.class] && choices.count &&
                        [choices.firstObject isKindOfClass:NSDictionary.class]) {
                        id msg = choices.firstObject[@"message"];
                        if ([msg isKindOfClass:NSDictionary.class])
                            content = msg[@"content"];
                    }
                    if (!content && json[@"error"]) {
                        id e = json[@"error"];
                        error = [e isKindOfClass:NSDictionary.class]
                            ? [NSString stringWithFormat:@"%@",
                               e[@"message"] ?: e]
                            : [NSString stringWithFormat:@"%@", e];
                    }
                }
                if ([content isKindOfClass:NSString.class]) reply = content;
                else if ([content isKindOfClass:NSArray.class]) {
                    NSMutableString *s = [NSMutableString string];
                    for (id part in (NSArray *)content)
                        if ([part isKindOfClass:NSDictionary.class] &&
                            [part[@"text"] isKindOfClass:NSString.class])
                            [s appendString:part[@"text"]];
                    if (s.length) reply = s;
                }
                if (!reply.length && !error) {
                    NSInteger code = [(NSHTTPURLResponse *)resp statusCode];
                    error = [NSString stringWithFormat:
                             @"接口无有效回复（HTTP %ld）", (long)code];
                }
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                done(reply, error);
            });
        }];
    [task resume];
}
static NSString *DYDXAISystem(void) {
    NSString *s = DYLString(@"gap.dylix.aiSystem");
    return s.length ? s
        : @"你是 iOS 开发助手，回答简洁准确；给代码时用代码块。";
}

// ---------- ZIP 打包（stored，自写；跳过 .git，上限 100MB） ----------
static uint32_t DYDXCRC32(NSData *d) {
    static uint32_t table[256]; static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (uint32_t i = 0; i < 256; i++) {
            uint32_t c = i;
            for (int k = 0; k < 8; k++)
                c = (c & 1) ? (0xEDB88320u ^ (c >> 1)) : (c >> 1);
            table[i] = c;
        }
    });
    uint32_t crc = 0xFFFFFFFFu;
    const unsigned char *p = d.bytes;
    for (NSUInteger i = 0; i < d.length; i++)
        crc = table[(crc ^ p[i]) & 0xFF] ^ (crc >> 8);
    return crc ^ 0xFFFFFFFFu;
}
static void DYDXAppend16(NSMutableData *d, uint16_t v) {
    uint16_t le = CFSwapInt16HostToLittle(v); [d appendBytes:&le length:2];
}
static void DYDXAppend32(NSMutableData *d, uint32_t v) {
    uint32_t le = CFSwapInt32HostToLittle(v); [d appendBytes:&le length:4];
}
// 成功返回 zip 路径，失败返回 nil 并填 error。
static NSString *DYDXZipProject(NSString *projectPath, NSString **error) {
    NSArray *files = DYDXFiles(projectPath, 5000);
    NSMutableData *zip = [NSMutableData data];
    NSMutableArray *central = [NSMutableArray array];
    unsigned long long total = 0;
    for (NSString *rel in files) {
        NSString *full = [projectPath stringByAppendingPathComponent:rel];
        NSData *data = [NSData dataWithContentsOfFile:full];
        if (!data) continue;
        total += data.length;
        if (total > 100ull * 1024 * 1024) {
            if (error) *error = @"项目超过 100MB，未打包"; return nil;
        }
        NSData *name = [rel dataUsingEncoding:NSUTF8StringEncoding];
        uint32_t crc = DYDXCRC32(data);
        NSUInteger offset = zip.length;
        DYDXAppend32(zip, 0x04034b50); DYDXAppend16(zip, 20);
        DYDXAppend16(zip, 0x0800);     DYDXAppend16(zip, 0); // UTF-8, stored
        DYDXAppend16(zip, 0);          DYDXAppend16(zip, 0x21); // 1980-01-01
        DYDXAppend32(zip, crc);
        DYDXAppend32(zip, (uint32_t)data.length);
        DYDXAppend32(zip, (uint32_t)data.length);
        DYDXAppend16(zip, (uint16_t)name.length); DYDXAppend16(zip, 0);
        [zip appendData:name]; [zip appendData:data];
        NSMutableData *c = [NSMutableData data];
        DYDXAppend32(c, 0x02014b50); DYDXAppend16(c, 20); DYDXAppend16(c, 20);
        DYDXAppend16(c, 0x0800);     DYDXAppend16(c, 0);
        DYDXAppend16(c, 0);          DYDXAppend16(c, 0x21);
        DYDXAppend32(c, crc);
        DYDXAppend32(c, (uint32_t)data.length);
        DYDXAppend32(c, (uint32_t)data.length);
        DYDXAppend16(c, (uint16_t)name.length);
        DYDXAppend16(c, 0); DYDXAppend16(c, 0); DYDXAppend16(c, 0);
        DYDXAppend16(c, 0); DYDXAppend32(c, 0);
        DYDXAppend32(c, (uint32_t)offset);
        [c appendData:name];
        [central addObject:c];
    }
    if (!central.count) { if (error) *error = @"项目为空"; return nil; }
    NSUInteger cdStart = zip.length;
    for (NSData *c in central) [zip appendData:c];
    DYDXAppend32(zip, 0x06054b50);
    DYDXAppend16(zip, 0); DYDXAppend16(zip, 0);
    DYDXAppend16(zip, (uint16_t)central.count);
    DYDXAppend16(zip, (uint16_t)central.count);
    DYDXAppend32(zip, (uint32_t)(zip.length - cdStart));
    DYDXAppend32(zip, (uint32_t)cdStart);
    DYDXAppend16(zip, 0);
    NSString *out = [DYDXSub(@"Exports") stringByAppendingPathComponent:
        [NSString stringWithFormat:@"%@-%@.zip",
         projectPath.lastPathComponent, DYDXStamp(@"yyyyMMdd-HHmmss")]];
    if (![zip writeToFile:out atomically:YES]) {
        if (error) *error = @"写入 ZIP 失败"; return nil;
    }
    return out;
}

// ---------- 构建前检查（不执行编译） ----------
static NSString *DYDXBuildCheck(NSString *projectPath) {
    NSArray *files = DYDXFiles(projectPath, 5000);
    NSMutableString *log = [NSMutableString stringWithFormat:
        @"构建前检查 %@\n项目：%@\n说明：只做结构/格式检查，未执行编译"
        @"（tweak 内无 Theos/Xcode 工具链）。\n\n",
        DYDXStamp(@"yyyy-MM-dd HH:mm:ss"), projectPath.lastPathComponent];
    BOOL hasMakefile = NO, hasControl = NO, hasSource = NO;
    NSUInteger loc = 0, todos = 0, errors = 0, warnings = 0;
    unsigned long long bytes = 0;
    for (NSString *rel in files) {
        NSString *full = [projectPath stringByAppendingPathComponent:rel];
        NSString *base = rel.lastPathComponent.lowercaseString;
        NSString *ext = rel.pathExtension.lowercaseString;
        bytes += [[DYDXFM() attributesOfItemAtPath:full error:nil] fileSize];
        if ([base isEqualToString:@"makefile"]) hasMakefile = YES;
        if ([base isEqualToString:@"control"]) hasControl = YES;
        if ([@[@"m",@"mm",@"xm",@"swift",@"c",@"cpp"] containsObject:ext])
            hasSource = YES;
        if ([ext isEqualToString:@"plist"] ||
            [ext isEqualToString:@"entitlements"]) {
            NSData *d = [NSData dataWithContentsOfFile:full];
            NSError *e = nil;
            id obj = d ? [NSPropertyListSerialization
                propertyListWithData:d options:0 format:nil error:&e] : nil;
            if (!obj) { errors++;
                [log appendFormat:@"✗ plist 无效：%@（%@）\n", rel,
                 e.localizedDescription ?: @"空文件"]; }
        }
        if ([ext isEqualToString:@"json"]) {
            NSData *d = [NSData dataWithContentsOfFile:full];
            NSError *e = nil;
            id obj = d ? [NSJSONSerialization JSONObjectWithData:d
                options:0 error:&e] : nil;
            if (!obj) { errors++;
                [log appendFormat:@"✗ JSON 无效：%@（%@）\n", rel,
                 e.localizedDescription ?: @"空文件"]; }
        }
        if (DYDXIsTextPath(full)) {
            NSString *t = DYDXReadText(full) ?: @"";
            loc += [t componentsSeparatedByString:@"\n"].count;
            todos += [t componentsSeparatedByString:@"TODO"].count - 1;
            if (t.length > 512 * 1024) { warnings++;
                [log appendFormat:@"⚠ 大文本文件：%@（%@）\n", rel,
                 DYDXSize(t.length)]; }
        }
    }
    if (!hasSource) { warnings++; [log appendString:@"⚠ 未发现源码文件\n"]; }
    if (!hasMakefile) { warnings++;
        [log appendString:@"⚠ 无 Makefile（Theos tweak 通常需要）\n"]; }
    if (!hasControl) { warnings++;
        [log appendString:@"⚠ 无 control（打包 .deb 需要）\n"]; }
    if (todos) [log appendFormat:@"ℹ TODO 共 %lu 处\n", (unsigned long)todos];
    [log appendFormat:@"\n文件 %lu 个 · %@ · 约 %lu 行\n结果：%lu 个错误，"
     @"%lu 个警告。\n下一步：导出 ZIP 到电脑/Theos 环境真编译。\n",
     (unsigned long)files.count, DYDXSize(bytes), (unsigned long)loc,
     (unsigned long)errors, (unsigned long)warnings];
    NSString *out = [DYDXSub(@"Exports") stringByAppendingPathComponent:
        [NSString stringWithFormat:@"%@-buildcheck.txt",
         projectPath.lastPathComponent]];
    [log writeToFile:out atomically:YES encoding:NSUTF8StringEncoding
               error:nil];
    return log;
}

// ---------- .git 只读信息 ----------
static NSString *DYDXGitInfo(NSString *projectPath) {
    NSString *git = [projectPath stringByAppendingPathComponent:@".git"];
    BOOL isDir = NO;
    if (!([DYDXFM() fileExistsAtPath:git isDirectory:&isDir] && isDir))
        return @"该项目没有 .git 目录。\n本地版本请用「快照」；"
               @"clone/push 等网络 Git 操作 tweak 内不做。";
    NSMutableString *s = [NSMutableString stringWithString:@"Git（只读）\n\n"];
    NSString *head = DYDXReadText([git stringByAppendingPathComponent:@"HEAD"]);
    head = [head stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if ([head hasPrefix:@"ref: refs/heads/"])
        [s appendFormat:@"分支：%@\n",
         [head substringFromIndex:@"ref: refs/heads/".length]];
    else if (head.length) [s appendFormat:@"HEAD：%@\n", head];
    NSString *config = DYDXReadText(
        [git stringByAppendingPathComponent:@"config"]) ?: @"";
    for (NSString *line in [config componentsSeparatedByString:@"\n"]) {
        NSString *t = [line stringByTrimmingCharactersInSet:
                       NSCharacterSet.whitespaceCharacterSet];
        if ([t hasPrefix:@"url ="])
            [s appendFormat:@"远程：%@\n",
             [[t substringFromIndex:5]
                 stringByTrimmingCharactersInSet:
                     NSCharacterSet.whitespaceCharacterSet]];
    }
    NSString *reflog = DYDXReadText(
        [git stringByAppendingPathComponent:@"logs/HEAD"]) ?: @"";
    NSArray *lines = [reflog componentsSeparatedByString:@"\n"];
    [s appendString:@"\n最近提交（reflog）：\n"];
    NSInteger shown = 0;
    for (NSString *line in lines.reverseObjectEnumerator) {
        if (!line.length || shown >= 10) continue;
        NSRange tab = [line rangeOfString:@"\t"];
        NSString *msg = tab.location != NSNotFound
            ? [line substringFromIndex:tab.location + 1] : line;
        NSString *sha = line.length >= 48 ? [line substringWithRange:
            NSMakeRange(41, 7)] : @"";
        [s appendFormat:@"· %@ %@\n", sha, msg];
        shown++;
    }
    if (!shown) [s appendString:@"（无 reflog 记录）\n"];
    [s appendString:@"\n注：只读解析，不联网、不改 .git。"];
    return s;
}

// ---------- 本地快照 ----------
static NSString *DYDXSnapDir(NSString *projectPath) {
    return DYDXSub([@"Snapshots" stringByAppendingPathComponent:
                    projectPath.lastPathComponent]);
}
static NSArray<NSString *> *DYDXSnapshotNames(NSString *projectPath) {
    NSArray *names = [DYDXFM() contentsOfDirectoryAtPath:
                      DYDXSnapDir(projectPath) error:nil] ?: @[];
    return [names sortedArrayUsingSelector:
            @selector(localizedStandardCompare:)].reverseObjectEnumerator.allObjects;
}
static NSDictionary *DYDXManifest(NSString *projectPath) {
    NSMutableDictionary *files = [NSMutableDictionary dictionary];
    for (NSString *rel in DYDXFiles(projectPath, 5000)) {
        NSString *full = [projectPath stringByAppendingPathComponent:rel];
        files[rel] = @{@"sha": DYDXSHA256(full),
                       @"size": @([[DYDXFM() attributesOfItemAtPath:full
                           error:nil] fileSize])};
    }
    return @{@"date": DYDXStamp(@"yyyy-MM-dd HH:mm:ss"), @"files": files};
}
static NSString *DYDXCreateSnapshot(NSString *projectPath, NSString *label) {
    NSString *name = [NSString stringWithFormat:@"%@%@",
        DYDXStamp(@"yyyyMMdd-HHmmss"),
        label.length ? [@"-" stringByAppendingString:DYDXSafeName(label)] : @""];
    NSString *dest = [DYDXSnapDir(projectPath)
                      stringByAppendingPathComponent:name];
    [DYDXFM() createDirectoryAtPath:dest withIntermediateDirectories:YES
                         attributes:nil error:nil];
    for (NSString *rel in DYDXFiles(projectPath, 5000)) {
        NSString *src = [projectPath stringByAppendingPathComponent:rel];
        NSString *dst = [dest stringByAppendingPathComponent:rel];
        [DYDXFM() createDirectoryAtPath:dst.stringByDeletingLastPathComponent
            withIntermediateDirectories:YES attributes:nil error:nil];
        [DYDXFM() copyItemAtPath:src toPath:dst error:nil];
    }
    NSData *json = [NSJSONSerialization dataWithJSONObject:
                    DYDXManifest(projectPath)
                    options:NSJSONWritingPrettyPrinted error:nil];
    [json writeToFile:[dest stringByAppendingPathComponent:@".dylite-manifest.json"]
           atomically:YES];
    return name;
}
static NSString *DYDXSnapshotDiff(NSString *projectPath, NSString *snapName) {
    NSString *snap = [DYDXSnapDir(projectPath)
                      stringByAppendingPathComponent:snapName];
    NSData *d = [NSData dataWithContentsOfFile:
        [snap stringByAppendingPathComponent:@".dylite-manifest.json"]];
    NSDictionary *old = d ? [NSJSONSerialization JSONObjectWithData:d
        options:0 error:nil] : nil;
    NSDictionary *oldFiles = [old[@"files"] isKindOfClass:NSDictionary.class]
        ? old[@"files"] : @{};
    NSDictionary *nowFiles = DYDXManifest(projectPath)[@"files"];
    NSMutableString *s = [NSMutableString stringWithFormat:
        @"快照 %@ 与当前项目的差异\n\n", snapName];
    NSUInteger added = 0, modified = 0, deleted = 0;
    for (NSString *rel in [nowFiles.allKeys sortedArrayUsingSelector:
                           @selector(localizedStandardCompare:)]) {
        if (!oldFiles[rel]) { added++; [s appendFormat:@"+ 新增 %@\n", rel]; }
        else if (![oldFiles[rel][@"sha"] isEqual:nowFiles[rel][@"sha"]]) {
            modified++; [s appendFormat:@"~ 修改 %@\n", rel];
        }
    }
    for (NSString *rel in [oldFiles.allKeys sortedArrayUsingSelector:
                           @selector(localizedStandardCompare:)])
        if (!nowFiles[rel]) { deleted++; [s appendFormat:@"- 删除 %@\n", rel]; }
    if (!added && !modified && !deleted) [s appendString:@"无差异。\n"];
    [s appendFormat:@"\n新增 %lu · 修改 %lu · 删除 %lu\n",
     (unsigned long)added, (unsigned long)modified, (unsigned long)deleted];
    return s;
}
static BOOL DYDXRestoreSnapshot(NSString *projectPath, NSString *snapName) {
    NSString *snap = [DYDXSnapDir(projectPath)
                      stringByAppendingPathComponent:snapName];
    if (!DYDXInside(snap, DYDXRoot())) return NO;
    NSArray *snapFiles = DYDXFiles(snap, 5000);
    NSSet *keep = [NSSet setWithArray:snapFiles];
    for (NSString *rel in DYDXFiles(projectPath, 5000))
        if (![keep containsObject:rel])
            [DYDXFM() removeItemAtPath:
             [projectPath stringByAppendingPathComponent:rel] error:nil];
    for (NSString *rel in snapFiles) {
        if ([rel isEqualToString:@".dylite-manifest.json"]) continue;
        NSString *src = [snap stringByAppendingPathComponent:rel];
        NSString *dst = [projectPath stringByAppendingPathComponent:rel];
        [DYDXFM() createDirectoryAtPath:dst.stringByDeletingLastPathComponent
            withIntermediateDirectories:YES attributes:nil error:nil];
        [DYDXFM() removeItemAtPath:dst error:nil];
        [DYDXFM() copyItemAtPath:src toPath:dst error:nil];
    }
    return YES;
}

// ---------- 只读文本页（日志/差异/搜索结果/AI 结果） ----------
@interface DYDXTextVC : UIViewController
@property (nonatomic, copy) NSString *bodyText;
@property (nonatomic, copy) void (^insertHandler)(NSString *text, BOOL replaceAll);
- (instancetype)initWithTitle:(NSString *)title body:(NSString *)body;
@end
@implementation DYDXTextVC
- (instancetype)initWithTitle:(NSString *)title body:(NSString *)body {
    if ((self = [super init])) { self.title = title; _bodyText = [body copy]; }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    UITextView *tv = [[UITextView alloc] initWithFrame:self.view.bounds];
    tv.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                          UIViewAutoresizingFlexibleHeight;
    tv.editable = NO;
    tv.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular];
    tv.text = self.bodyText ?: @"";
    [self.view addSubview:tv];
    NSMutableArray *items = [NSMutableArray arrayWithObjects:
        [[UIBarButtonItem alloc] initWithTitle:@"复制"
            style:UIBarButtonItemStylePlain target:self
            action:@selector(copyBody)],
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:
            UIBarButtonSystemItemAction target:self action:@selector(shareBody)],
        nil];
    if (self.insertHandler) {
        [items addObject:[[UIBarButtonItem alloc] initWithTitle:@"插入编辑器"
            style:UIBarButtonItemStyleDone target:self
            action:@selector(insertBody)]];
    }
    self.navigationItem.rightBarButtonItems = items;
}
- (void)copyBody {
    UIPasteboard.generalPasteboard.string = self.bodyText ?: @"";
    DYLToast(@"已复制");
}
- (void)shareBody:(UIBarButtonItem *)sender {
    DYDXShare(self, @[self.bodyText ?: @""], nil);
}
- (void)insertBody {
    __weak __typeof(self) weak = self;
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:@"写入编辑器"
        message:@"插入到光标处，或替换全文？写入前请确认内容。"
        preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"插入到光标处"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            if (weak.insertHandler) weak.insertHandler(weak.bodyText, NO);
            [weak.navigationController popViewControllerAnimated:YES];
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"替换全文"
        style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) {
            if (weak.insertHandler) weak.insertHandler(weak.bodyText, YES);
            [weak.navigationController popViewControllerAnimated:YES];
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.barButtonItem =
        self.navigationItem.rightBarButtonItems.lastObject;
    [self presentViewController:a animated:YES completion:nil];
}
@end

// ---------- 代码编辑器 ----------
@interface DYDXEditorVC : UIViewController <UITextViewDelegate>
@property (nonatomic, copy) NSString *filePath;
- (instancetype)initWithFile:(NSString *)path;
@end
@implementation DYDXEditorVC {
    UITextView *_editor;
    UITextView *_gutter;
    BOOL _dirty;
}
- (UITextView *)editorView { return _editor; }
- (instancetype)initWithFile:(NSString *)path {
    if ((self = [super init])) {
        _filePath = [path copy];
        self.title = path.lastPathComponent;
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    _gutter = [[UITextView alloc] initWithFrame:CGRectZero];
    _gutter.editable = NO; _gutter.selectable = NO;
    _gutter.textAlignment = NSTextAlignmentRight;
    _gutter.backgroundColor = UIColor.secondarySystemBackgroundColor;
    _gutter.textColor = UIColor.secondaryLabelColor;
    _editor = [[UITextView alloc] initWithFrame:CGRectZero];
    _editor.delegate = self;
    _editor.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _editor.autocorrectionType = UITextAutocorrectionTypeNo;
    _editor.smartQuotesType = UITextSmartQuotesTypeNo;
    _editor.smartDashesType = UITextSmartDashesTypeNo;
    [self.view addSubview:_gutter];
    [self.view addSubview:_editor];
    _editor.text = DYDXReadText(self.filePath) ?: @"";
    [self applyFontAndHighlight];
    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithTitle:@"保存"
            style:UIBarButtonItemStyleDone target:self action:@selector(save)],
        [[UIBarButtonItem alloc] initWithTitle:@"⋯"
            style:UIBarButtonItemStylePlain target:self action:@selector(menu:)],
    ];
}
- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    CGRect b = self.view.bounds;
    CGFloat top = self.view.safeAreaInsets.top;
    _gutter.frame = CGRectMake(0, top, 44, b.size.height - top);
    _editor.frame = CGRectMake(44, top, b.size.width - 44,
                               b.size.height - top);
}
- (double)fontSize {
    double v = DYLDouble(@"gap.dylix.editorFont", 13);
    return MIN(MAX(v, 9), 24);
}
- (void)applyFontAndHighlight {
    UIFont *font = [UIFont monospacedSystemFontOfSize:[self fontSize]
                                               weight:UIFontWeightRegular];
    _gutter.font = font;
    NSRange sel = _editor.selectedRange;
    NSString *text = _editor.text ?: @"";
    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc]
        initWithString:text attributes:@{
            NSFontAttributeName: font,
            NSForegroundColorAttributeName: UIColor.labelColor}];
    // 轻量高亮：注释/字符串/关键字/数字（仅打开、保存、字号变化时跑）
    NSArray *rules = @[
        @[@"//[^\\n]*|/\\*[\\s\\S]*?\\*/|#[^\\n]*",
          UIColor.systemGreenColor],
        @[@"\"(?:\\\\.|[^\"\\\\])*\"|@\"(?:\\\\.|[^\"\\\\])*\"",
          UIColor.systemOrangeColor],
        @[@"\\b(void|int|long|double|float|BOOL|YES|NO|nil|NULL|return|if|"
          @"else|for|while|class|interface|implementation|end|import|"
          @"include|func|var|let|struct|enum|static|const|self|super|new|"
          @"public|private|function|def|async|await)\\b",
          UIColor.systemPurpleColor],
        @[@"\\b[0-9]+(?:\\.[0-9]+)?\\b", UIColor.systemBlueColor],
    ];
    for (NSArray *rule in rules) {
        NSRegularExpression *re = [NSRegularExpression
            regularExpressionWithPattern:rule[0] options:0 error:nil];
        [re enumerateMatchesInString:text options:0
            range:NSMakeRange(0, text.length)
            usingBlock:^(NSTextCheckingResult *m, NSMatchingFlags f, BOOL *stop) {
                [attr addAttribute:NSForegroundColorAttributeName
                             value:rule[1] range:m.range];
            }];
    }
    _editor.attributedText = attr;
    if (sel.location <= text.length) _editor.selectedRange = sel;
    [self refreshGutter];
}
- (void)refreshGutter {
    NSUInteger lines = [_editor.text componentsSeparatedByString:@"\n"].count;
    NSMutableString *s = [NSMutableString string];
    for (NSUInteger i = 1; i <= lines; i++) [s appendFormat:@"%lu\n",
                                              (unsigned long)i];
    _gutter.text = s;
    _gutter.contentOffset = CGPointMake(0, _editor.contentOffset.y);
}
- (void)scrollViewDidScroll:(UIScrollView *)sv {
    if (sv == _editor)
        _gutter.contentOffset = CGPointMake(0, sv.contentOffset.y);
}
- (void)textViewDidChange:(UITextView *)tv {
    if (!_dirty) { _dirty = YES;
        self.title = [self.filePath.lastPathComponent
                      stringByAppendingString:@" *"]; }
    [self refreshGutter];
}
- (void)save {
    NSError *e = nil;
    BOOL ok = [_editor.text writeToFile:self.filePath atomically:YES
                               encoding:NSUTF8StringEncoding error:&e];
    if (ok) {
        _dirty = NO;
        self.title = self.filePath.lastPathComponent;
        [self applyFontAndHighlight];
        DYLToast(@"已保存");
    } else DYDXAlert(self, @"保存失败", e.localizedDescription ?: @"未知错误");
}
- (void)menu:(UIBarButtonItem *)sender {
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:self.filePath.lastPathComponent message:nil
        preferredStyle:UIAlertControllerStyleActionSheet];
    __weak __typeof(self) weak = self;
    [a addAction:[UIAlertAction actionWithTitle:@"查找替换"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            [weak findReplace];
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"插入 Tab（4 空格）"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            [[weak editorView] insertText:@"    "];
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"字号 +"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            DYLSetDouble(@"gap.dylix.editorFont", [weak fontSize] + 1);
            [weak applyFontAndHighlight];
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"字号 −"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            DYLSetDouble(@"gap.dylix.editorFont", [weak fontSize] - 1);
            [weak applyFontAndHighlight];
        }]];
    if (DYDXOn(kAICode)) {
        for (NSString *mode in @[@"AI 解释", @"AI 修复", @"AI 续写"]) {
            [a addAction:[UIAlertAction actionWithTitle:mode
                style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
                    [weak aiAssist:mode];
                }]];
        }
    }
    [a addAction:[UIAlertAction actionWithTitle:@"分享文件"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            DYDXShare(weak, @[[NSURL fileURLWithPath:weak.filePath]], nil);
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.barButtonItem = sender;
    [self presentViewController:a animated:YES completion:nil];
}
- (void)findReplace {
    __weak __typeof(self) weak = self;
    DYDXPrompt(self, @"查找替换", @[@"查找", @"替换为"], @[@"", @""], -1,
        ^(NSArray<NSString *> *vals) {
            if (!vals[0].length) return;
            NSUInteger n = [[weak editorView].text
                componentsSeparatedByString:vals[0]].count - 1;
            [weak editorView].text = [[weak editorView].text
                stringByReplacingOccurrencesOfString:vals[0]
                                          withString:vals[1]];
            [weak textViewDidChange:[weak editorView]];
            [weak applyFontAndHighlight];
            DYLToast([NSString stringWithFormat:@"替换 %lu 处（未保存）",
                      (unsigned long)n]);
        });
}
- (void)aiAssist:(NSString *)mode {
    NSString *code = _editor.text ?: @"";
    if (code.length > 30000) code = [code substringToIndex:30000];
    NSString *ask = [mode isEqualToString:@"AI 解释"]
        ? @"解释下面代码的作用与关键逻辑："
        : [mode isEqualToString:@"AI 修复"]
        ? @"找出下面代码的问题并给出修复后的完整代码（只输出代码）："
        : @"续写下面代码，只输出续写部分：";
    __weak __typeof(self) weak = self;
    DYDXAIRequest(@[
        @{@"role": @"system", @"content": DYDXAISystem()},
        @{@"role": @"user", @"content":
          [NSString stringWithFormat:@"%@\n文件名：%@\n```\n%@\n```",
           ask, self.filePath.lastPathComponent, code]},
    ], ^(NSString *reply, NSString *error) {
        if (!weak) return;
        if (error) { DYDXAlert(weak, @"AI 失败", error); return; }
        DYDXTextVC *vc = [[DYDXTextVC alloc] initWithTitle:mode body:reply];
        vc.insertHandler = ^(NSString *text, BOOL replaceAll) {
            if (replaceAll) [weak editorView].text = text;
            else [[weak editorView] insertText:text];
            [weak textViewDidChange:[weak editorView]];
            [weak applyFontAndHighlight];
        };
        [weak.navigationController pushViewController:vc animated:YES];
    });
}
@end

// ---------- AI 多轮会话 ----------
@interface DYDXChatVC : UIViewController <UITextFieldDelegate>
@end
@implementation DYDXChatVC {
    UITextView *_log;
    UITextField *_input;
    NSMutableArray<NSDictionary *> *_history;
    BOOL _sending;
    CGFloat _kbH;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"AI 会话";
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    _history = [NSMutableArray array];
    NSData *d = [DYLString(@"gap.dylix.chatHistory")
                 dataUsingEncoding:NSUTF8StringEncoding];
    id saved = d ? [NSJSONSerialization JSONObjectWithData:d
        options:0 error:nil] : nil;
    if ([saved isKindOfClass:NSArray.class])
        for (id m in (NSArray *)saved)
            if ([m isKindOfClass:NSDictionary.class]) [_history addObject:m];
    _log = [[UITextView alloc] initWithFrame:CGRectZero];
    _log.editable = NO;
    _log.font = [UIFont systemFontOfSize:15];
    [self.view addSubview:_log];
    _input = [[UITextField alloc] initWithFrame:CGRectZero];
    _input.placeholder = @"输入消息，发送后 AI 回复";
    _input.borderStyle = UITextBorderStyleRoundedRect;
    _input.returnKeyType = UIReturnKeySend;
    _input.delegate = self;
    [self.view addSubview:_input];
    UIButton *send = [UIButton buttonWithType:UIButtonTypeSystem];
    [send setTitle:@"发送" forState:UIControlStateNormal];
    [send addTarget:self action:@selector(send)
        forControlEvents:UIControlEventTouchUpInside];
    send.tag = 77;
    [self.view addSubview:send];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"清空" style:UIBarButtonItemStylePlain
        target:self action:@selector(clearHistory)];
    [[NSNotificationCenter defaultCenter] addObserver:self
        selector:@selector(kbChanged:)
        name:UIKeyboardWillChangeFrameNotification object:nil];
    [self render];
}
- (NSMutableArray *)historyList { return _history; }
- (void)setSendingFlag:(BOOL)v { _sending = v; }
- (void)kbChanged:(NSNotification *)n {
    CGRect f = [n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    _kbH = MAX(0, self.view.bounds.size.height - f.origin.y);
    [self.view setNeedsLayout];
}
- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    CGRect b = self.view.bounds;
    CGFloat top = self.view.safeAreaInsets.top;
    CGFloat barH = 52;
    CGFloat bottom = b.size.height - _kbH;
    _log.frame = CGRectMake(0, top, b.size.width, bottom - top - barH);
    _input.frame = CGRectMake(12, bottom - barH + 8, b.size.width - 84, 36);
    [self.view viewWithTag:77].frame =
        CGRectMake(b.size.width - 64, bottom - barH + 8, 56, 36);
}
- (void)render {
    NSMutableString *s = [NSMutableString string];
    if (!_history.count)
        [s appendString:@"（新会话。接口/模型/Key 在 Dylix 面板配置，"
                        @"历史只存本地。）\n"];
    for (NSDictionary *m in _history)
        [s appendFormat:@"%@：%@\n\n",
         [m[@"role"] isEqualToString:@"user"] ? @"我" : @"AI",
         m[@"content"] ?: @""];
    if (_sending) [s appendString:@"AI 思考中…\n"];
    _log.text = s;
    if (s.length) [_log scrollRangeToVisible:
                   NSMakeRange(s.length - 1, 1)];
}
- (void)persist {
    // 只保留最近 40 条，防 defaults 膨胀；不含 Key。
    NSArray *keep = _history.count > 40
        ? [_history subarrayWithRange:
           NSMakeRange(_history.count - 40, 40)] : _history;
    NSData *d = [NSJSONSerialization dataWithJSONObject:keep
                                                options:0 error:nil];
    DYLSetString(@"gap.dylix.chatHistory",
                 d ? [[NSString alloc] initWithData:d
                     encoding:NSUTF8StringEncoding] : nil);
}
- (BOOL)textFieldShouldReturn:(UITextField *)tf {
    [self send]; return YES;
}
- (void)send {
    NSString *text = [_input.text stringByTrimmingCharactersInSet:
                      NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!text.length || _sending) return;
    _input.text = @"";
    [_history addObject:@{@"role": @"user", @"content": text}];
    _sending = YES;
    [self persist]; [self render];
    NSMutableArray *messages = [NSMutableArray arrayWithObject:
        @{@"role": @"system", @"content": DYDXAISystem()}];
    [messages addObjectsFromArray:_history];
    __weak __typeof(self) weak = self;
    DYDXAIRequest(messages, ^(NSString *reply, NSString *error) {
        if (!weak) return;
        [weak setSendingFlag:NO];
        if (error) {
            [[weak historyList] addObject:@{@"role": @"assistant",
                @"content": [@"（失败：" stringByAppendingFormat:@"%@）", error]}];
        } else {
            [[weak historyList] addObject:@{@"role": @"assistant",
                                        @"content": reply ?: @""}];
        }
        [weak persist]; [weak render];
    });
}
- (void)clearHistory {
    __weak __typeof(self) weak = self;
    DYDXConfirm(self, @"清空会话？", @"本地历史将被删除。", YES, ^{
        [[weak historyList] removeAllObjects];
        DYLSetString(@"gap.dylix.chatHistory", nil);
        [weak render];
    });
}
@end

// ---------- 本地命令台（内建命令，非 iSH，不 exec） ----------
@interface DYDXTerminalVC : UIViewController <UITextFieldDelegate>
@end
@implementation DYDXTerminalVC {
    UITextView *_out;
    UITextField *_input;
    NSString *_cwdRel; // 相对当前项目根，@"" = 根
    CGFloat _kbH;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"命令台";
    self.view.backgroundColor = UIColor.blackColor;
    _cwdRel = DYLString(@"gap.dylix.termCwd") ?: @"";
    _out = [[UITextView alloc] initWithFrame:CGRectZero];
    _out.editable = NO;
    _out.backgroundColor = UIColor.blackColor;
    _out.textColor = UIColor.systemGreenColor;
    _out.font = [UIFont monospacedSystemFontOfSize:13
                                            weight:UIFontWeightRegular];
    [self.view addSubview:_out];
    _input = [[UITextField alloc] initWithFrame:CGRectZero];
    _input.placeholder = @"help 查看命令";
    _input.textColor = UIColor.whiteColor;
    _input.backgroundColor = UIColor.darkGrayColor;
    _input.font = _out.font;
    _input.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _input.autocorrectionType = UITextAutocorrectionTypeNo;
    _input.returnKeyType = UIReturnKeyGo;
    _input.delegate = self;
    [self.view addSubview:_input];
    [[NSNotificationCenter defaultCenter] addObserver:self
        selector:@selector(kbChanged:)
        name:UIKeyboardWillChangeFrameNotification object:nil];
    [self print:[NSString stringWithFormat:
        @"DYLite 本地命令台（非 iSH/Alpine，不执行外部程序）\n"
        @"项目：%@\n输入 help 查看命令。\n",
        DYDXCurrentProject().lastPathComponent ?: @"（未选项目）"]];
}
- (void)kbChanged:(NSNotification *)n {
    CGRect f = [n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    _kbH = MAX(0, self.view.bounds.size.height - f.origin.y);
    [self.view setNeedsLayout];
}
- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    CGRect b = self.view.bounds;
    CGFloat top = self.view.safeAreaInsets.top;
    CGFloat bottom = b.size.height - _kbH;
    _out.frame = CGRectMake(0, top, b.size.width, bottom - top - 48);
    _input.frame = CGRectMake(0, bottom - 48, b.size.width, 48);
}
- (void)print:(NSString *)s {
    _out.text = [_out.text stringByAppendingString:s ?: @""];
    if (_out.text.length)
        [_out scrollRangeToVisible:NSMakeRange(_out.text.length - 1, 1)];
}
- (NSString *)cwdAbs {
    NSString *proj = DYDXCurrentProject();
    if (!proj) return nil;
    NSString *p = _cwdRel.length
        ? [proj stringByAppendingPathComponent:_cwdRel] : proj;
    return DYDXInside(p, proj) ? p : proj;
}
// 把用户给的相对路径解析到项目内；逃逸返回 nil。
- (NSString *)resolve:(NSString *)arg {
    NSString *proj = DYDXCurrentProject();
    if (!proj || [arg hasPrefix:@"/"] || [arg hasPrefix:@"~"]) return nil;
    NSString *base = [self cwdAbs];
    NSString *p = arg.length ? [base stringByAppendingPathComponent:arg]
                             : base;
    p = p.stringByStandardizingPath;
    return DYDXInside(p, proj) ? p : nil;
}
- (NSArray<NSString *> *)tokens:(NSString *)line {
    NSMutableArray *out = [NSMutableArray array];
    NSMutableString *cur = [NSMutableString string];
    BOOL inQuote = NO, has = NO;
    for (NSUInteger i = 0; i < line.length; i++) {
        unichar c = [line characterAtIndex:i];
        if (c == '"') { inQuote = !inQuote; has = YES; }
        else if (!inQuote && (c == ' ' || c == '\t')) {
            if (has || cur.length) { [out addObject:[cur copy]];
                [cur setString:@""]; has = NO; }
        } else { [cur appendFormat:@"%C", c]; has = YES; }
    }
    if (has || cur.length) [out addObject:[cur copy]];
    return out;
}
- (BOOL)textFieldShouldReturn:(UITextField *)tf {
    NSString *line = [tf.text stringByTrimmingCharactersInSet:
                      NSCharacterSet.whitespaceCharacterSet];
    tf.text = @"";
    if (line.length) [self run:line];
    return YES;
}
- (void)run:(NSString *)line {
    [self print:[NSString stringWithFormat:@"$ %@\n", line]];
    // 历史（上限 50）
    NSMutableArray *hist = [[DYLString(@"gap.dylix.termHistory")
        componentsSeparatedByString:@"\n"] mutableCopy] ?: [NSMutableArray array];
    [hist removeObject:@""];
    [hist addObject:line];
    while (hist.count > 50) [hist removeObjectAtIndex:0];
    DYLSetString(@"gap.dylix.termHistory",
                 [hist componentsJoinedByString:@"\n"]);
    if ([line rangeOfCharacterFromSet:[NSCharacterSet
            characterSetWithCharactersInString:@";|&<>`$"]].location
            != NSNotFound) {
        [self print:@"不支持管道/重定向/命令替换（本地命令台）。\n"];
        return;
    }
    NSArray *t = [self tokens:line];
    if (!t.count) return;
    NSString *cmd = [(NSString *)t[0] lowercaseString];
    NSArray *args = [t subarrayWithRange:NSMakeRange(1, t.count - 1)];
    NSString *proj = DYDXCurrentProject();
    if ([cmd isEqualToString:@"help"]) {
        [self print:@"pwd ls [路径] cd <路径> cat <文件> echo <文本>\n"
         @"mkdir <名> touch <名> rm <路径> cp <源> <目标> mv <源> <目标>\n"
         @"grep <词> [路径] wc <文件> head <文件> tail <文件>\n"
         @"date history clear\n所有路径限当前项目内。\n"];
        return;
    }
    if ([cmd isEqualToString:@"clear"]) { _out.text = @""; return; }
    if ([cmd isEqualToString:@"date"]) {
        [self print:[DYDXStamp(@"yyyy-MM-dd HH:mm:ss")
                     stringByAppendingString:@"\n"]]; return;
    }
    if ([cmd isEqualToString:@"history"]) {
        [self print:[[hist componentsJoinedByString:@"\n"]
                     stringByAppendingString:@"\n"]]; return;
    }
    if ([cmd isEqualToString:@"echo"]) {
        [self print:[[args componentsJoinedByString:@" "]
                     stringByAppendingString:@"\n"]]; return;
    }
    if (!proj) { [self print:@"未选项目：先在工作台选/建项目。\n"]; return; }
    if ([cmd isEqualToString:@"pwd"]) {
        [self print:[NSString stringWithFormat:@"%@/%@\n",
                     proj.lastPathComponent, _cwdRel]]; return;
    }
    if ([cmd isEqualToString:@"ls"]) {
        NSString *p = [self resolve:args.firstObject ?: @""];
        if (!p) { [self print:@"路径越界。\n"]; return; }
        NSArray *names = [[DYDXFM() contentsOfDirectoryAtPath:p error:nil]
            sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
        NSMutableString *s = [NSMutableString string];
        for (NSString *n in names) {
            BOOL isDir = NO;
            [DYDXFM() fileExistsAtPath:[p stringByAppendingPathComponent:n]
                           isDirectory:&isDir];
            [s appendFormat:@"%@%@  ", n, isDir ? @"/" : @""];
        }
        [self print:[s stringByAppendingString:@"\n"]]; return;
    }
    if ([cmd isEqualToString:@"cd"]) {
        NSString *arg = args.firstObject ?: @"";
        if (!arg.length || [arg isEqualToString:@"/"]) {
            _cwdRel = @""; DYLSetString(@"gap.dylix.termCwd", @"");
            [self print:@"~\n"]; return;
        }
        NSString *p = [self resolve:arg];
        BOOL isDir = NO;
        if (!p || !([DYDXFM() fileExistsAtPath:p isDirectory:&isDir] && isDir)) {
            [self print:@"目录不存在或越界。\n"]; return;
        }
        _cwdRel = [p isEqualToString:proj] ? @""
            : [p substringFromIndex:proj.length + 1];
        DYLSetString(@"gap.dylix.termCwd", _cwdRel);
        [self print:[NSString stringWithFormat:@"%@/%@\n",
                     proj.lastPathComponent, _cwdRel]]; return;
    }
    if ([cmd isEqualToString:@"cat"] || [cmd isEqualToString:@"head"] ||
        [cmd isEqualToString:@"tail"] || [cmd isEqualToString:@"wc"]) {
        NSString *p = args.count ? [self resolve:args[0]] : nil;
        NSString *text = p ? DYDXReadText(p) : nil;
        if (!text) { [self print:@"文件不存在/非文本/越界。\n"]; return; }
        NSArray *lines = [text componentsSeparatedByString:@"\n"];
        if ([cmd isEqualToString:@"wc"]) {
            [self print:[NSString stringWithFormat:@"%lu 行 %lu 字节 %@\n",
                (unsigned long)lines.count,
                (unsigned long)[text dataUsingEncoding:
                    NSUTF8StringEncoding].length, args[0]]];
        } else if ([cmd isEqualToString:@"head"]) {
            NSUInteger n = MIN(lines.count, (NSUInteger)30);
            [self print:[[[lines subarrayWithRange:NSMakeRange(0, n)]
                componentsJoinedByString:@"\n"]
                stringByAppendingString:@"\n"]];
        } else if ([cmd isEqualToString:@"tail"]) {
            NSUInteger n = MIN(lines.count, (NSUInteger)30);
            [self print:[[[lines subarrayWithRange:
                NSMakeRange(lines.count - n, n)]
                componentsJoinedByString:@"\n"]
                stringByAppendingString:@"\n"]];
        } else {
            NSString *show = text.length > 20000
                ? [[text substringToIndex:20000]
                   stringByAppendingString:@"\n…（截断）\n"] : text;
            [self print:[show hasSuffix:@"\n"] ? show
                        : [show stringByAppendingString:@"\n"]];
        }
        return;
    }
    if ([cmd isEqualToString:@"mkdir"] || [cmd isEqualToString:@"touch"]) {
        NSString *p = args.count ? [self resolve:args[0]] : nil;
        if (!p || [p isEqualToString:proj]) {
            [self print:@"路径无效。\n"]; return;
        }
        BOOL ok = [cmd isEqualToString:@"mkdir"]
            ? [DYDXFM() createDirectoryAtPath:p
                  withIntermediateDirectories:YES attributes:nil error:nil]
            : ([DYDXFM() fileExistsAtPath:p] ||
               [DYDXFM() createFileAtPath:p contents:[NSData data]
                               attributes:nil]);
        [self print:ok ? @"ok\n" : @"失败（可能已存在）。\n"]; return;
    }
    if ([cmd isEqualToString:@"rm"]) {
        NSString *p = args.count ? [self resolve:args[0]] : nil;
        if (!p || [p isEqualToString:proj]) {
            [self print:@"拒绝删除项目根/越界路径。\n"]; return;
        }
        BOOL ok = [DYDXFM() removeItemAtPath:p error:nil];
        [self print:ok ? @"已删除。\n" : @"删除失败。\n"]; return;
    }
    if ([cmd isEqualToString:@"cp"] || [cmd isEqualToString:@"mv"]) {
        if (args.count < 2) { [self print:@"用法：cp/mv <源> <目标>\n"]; return; }
        NSString *src = [self resolve:args[0]];
        NSString *dst = [self resolve:args[1]];
        if (!src || !dst || [src isEqualToString:proj]) {
            [self print:@"路径越界。\n"]; return;
        }
        BOOL isDir = NO;
        if ([DYDXFM() fileExistsAtPath:dst isDirectory:&isDir] && isDir)
            dst = [dst stringByAppendingPathComponent:src.lastPathComponent];
        BOOL ok = [cmd isEqualToString:@"cp"]
            ? [DYDXFM() copyItemAtPath:src toPath:dst error:nil]
            : [DYDXFM() moveItemAtPath:src toPath:dst error:nil];
        [self print:ok ? @"ok\n" : @"失败（目标可能已存在）。\n"]; return;
    }
    if ([cmd isEqualToString:@"grep"]) {
        if (!args.count) { [self print:@"用法：grep <词> [路径]\n"]; return; }
        NSString *word = args[0];
        NSString *scope = args.count > 1 ? [self resolve:args[1]]
                                         : [self cwdAbs];
        if (!scope) { [self print:@"路径越界。\n"]; return; }
        BOOL isDir = NO;
        [DYDXFM() fileExistsAtPath:scope isDirectory:&isDir];
        NSArray *rels = isDir ? DYDXFiles(scope, 2000)
                              : @[scope.lastPathComponent];
        NSString *base = isDir ? scope
                               : scope.stringByDeletingLastPathComponent;
        NSMutableString *s = [NSMutableString string];
        NSUInteger hits = 0;
        for (NSString *rel in rels) {
            if (hits >= 100) break;
            NSString *full = [base stringByAppendingPathComponent:rel];
            if (!DYDXIsTextPath(full)) continue;
            NSArray *lines = [(DYDXReadText(full) ?: @"")
                              componentsSeparatedByString:@"\n"];
            for (NSUInteger i = 0; i < lines.count && hits < 100; i++)
                if ([lines[i] containsString:word]) {
                    [s appendFormat:@"%@:%lu: %@\n", rel,
                     (unsigned long)(i + 1),
                     [lines[i] stringByTrimmingCharactersInSet:
                      NSCharacterSet.whitespaceCharacterSet]];
                    hits++;
                }
        }
        [self print:hits ? s : @"无命中。\n"]; return;
    }
    [self print:[NSString stringWithFormat:
                 @"未知命令：%@（help 查看）\n", cmd]];
}
@end

// ---------- 文件树 ----------
@interface DYDXFilesVC : UITableViewController <UIDocumentPickerDelegate>
@property (nonatomic, copy) NSString *dirPath;
@property (nonatomic, copy) NSString *projectPath;
- (instancetype)initWithDir:(NSString *)dir project:(NSString *)project;
@end
@implementation DYDXFilesVC
- (instancetype)initWithDir:(NSString *)dir project:(NSString *)project {
    if ((self = [super initWithStyle:UITableViewStylePlain])) {
        _dirPath = [dir copy]; _projectPath = [project copy];
        self.title = dir.lastPathComponent;
    }
    return self;
}
- (NSArray<NSString *> *)entries {
    NSArray *names = [DYDXFM() contentsOfDirectoryAtPath:self.dirPath
                                                   error:nil] ?: @[];
    return [names sortedArrayUsingComparator:^NSComparisonResult(
                NSString *a, NSString *b) {
        BOOL da = NO, db = NO;
        [DYDXFM() fileExistsAtPath:
            [self.dirPath stringByAppendingPathComponent:a] isDirectory:&da];
        [DYDXFM() fileExistsAtPath:
            [self.dirPath stringByAppendingPathComponent:b] isDirectory:&db];
        if (da != db) return da ? NSOrderedAscending : NSOrderedDescending;
        return [a localizedStandardCompare:b];
    }];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
        target:self action:@selector(addMenu:)];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return MAX((NSInteger)[self entries].count, 1);
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = DYDXCell(tv, @"file");
    NSArray *entries = [self entries];
    if (!entries.count) {
        c.textLabel.text = @"（空目录）";
        c.detailTextLabel.text = @"点右上角 + 新建/导入";
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        return c;
    }
    NSString *name = entries[ip.row];
    NSString *full = [self.dirPath stringByAppendingPathComponent:name];
    BOOL isDir = NO;
    [DYDXFM() fileExistsAtPath:full isDirectory:&isDir];
    c.textLabel.text = isDir ? [name stringByAppendingString:@"/"] : name;
    if (isDir) {
        c.detailTextLabel.text = [NSString stringWithFormat:@"%lu 项",
            (unsigned long)([DYDXFM() contentsOfDirectoryAtPath:full
                error:nil].count)];
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else {
        NSDictionary *attrs = [DYDXFM() attributesOfItemAtPath:full error:nil];
        c.detailTextLabel.text = DYDXSize([attrs fileSize]);
    }
    return c;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSArray *entries = [self entries];
    if (!entries.count) return;
    NSString *full = [self.dirPath stringByAppendingPathComponent:
                      entries[ip.row]];
    BOOL isDir = NO;
    [DYDXFM() fileExistsAtPath:full isDirectory:&isDir];
    if (isDir) {
        [self.navigationController pushViewController:
            [[DYDXFilesVC alloc] initWithDir:full project:self.projectPath]
            animated:YES];
    } else if (!DYDXOn(kEditor)) {
        DYLToast(@"代码编辑器未开启（gap.dylix.editor）");
    } else if (DYDXIsTextPath(full)) {
        [self.navigationController pushViewController:
            [[DYDXEditorVC alloc] initWithFile:full] animated:YES];
    } else {
        DYDXShare(self, @[[NSURL fileURLWithPath:full]], nil);
    }
}
- (BOOL)tableView:(UITableView *)tv canEditRowAtIndexPath:(NSIndexPath *)ip {
    return [self entries].count > 0;
}
- (void)tableView:(UITableView *)tv commitEditingStyle:
        (UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)ip {
    if (style != UITableViewCellEditingStyleDelete) return;
    NSString *full = [self.dirPath stringByAppendingPathComponent:
                      [self entries][ip.row]];
    __weak __typeof(self) weak = self;
    DYDXConfirm(self, @"删除？",
        [NSString stringWithFormat:@"%@ 将被删除，不可恢复。",
         full.lastPathComponent], YES, ^{
            [DYDXFM() removeItemAtPath:full error:nil];
            [weak.tableView reloadData];
        });
    [tv setEditing:NO animated:YES];
}
- (void)addMenu:(UIBarButtonItem *)sender {
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:@"新建 / 导入" message:nil
        preferredStyle:UIAlertControllerStyleActionSheet];
    __weak __typeof(self) weak = self;
    [a addAction:[UIAlertAction actionWithTitle:@"新建文件"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            DYDXPrompt(weak, @"新建文件", @[@"文件名（如 main.m）"],
                @[@""], -1, ^(NSArray<NSString *> *vals) {
                    NSString *name = DYDXSafeName(vals[0]);
                    if (!name.length) return;
                    NSString *p = [weak.dirPath
                                   stringByAppendingPathComponent:name];
                    if ([DYDXFM() fileExistsAtPath:p]) {
                        DYLToast(@"已存在"); return;
                    }
                    [DYDXFM() createFileAtPath:p contents:[NSData data]
                                    attributes:nil];
                    [weak.tableView reloadData];
                });
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"新建文件夹"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            DYDXPrompt(weak, @"新建文件夹", @[@"文件夹名"], @[@""], -1,
                ^(NSArray<NSString *> *vals) {
                    NSString *name = DYDXSafeName(vals[0]);
                    if (!name.length) return;
                    [DYDXFM() createDirectoryAtPath:
                        [weak.dirPath stringByAppendingPathComponent:name]
                        withIntermediateDirectories:YES attributes:nil
                        error:nil];
                    [weak.tableView reloadData];
                });
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"导入文件"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            UIDocumentPickerViewController *picker =
                [[UIDocumentPickerViewController alloc]
                    initWithDocumentTypes:@[@"public.item"]
                    inMode:UIDocumentPickerModeImport];
            picker.delegate = weak;
            picker.allowsMultipleSelection = YES;
            [weak presentViewController:picker animated:YES completion:nil];
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.barButtonItem = sender;
    [self presentViewController:a animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller
        didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSUInteger ok = 0;
    for (NSURL *url in urls) {
        BOOL scoped = [url startAccessingSecurityScopedResource];
        NSString *dst = [self.dirPath stringByAppendingPathComponent:
                         DYDXSafeName(url.lastPathComponent)];
        if ([DYDXFM() fileExistsAtPath:dst])
            dst = [self.dirPath stringByAppendingPathComponent:
                [NSString stringWithFormat:@"%@-%@.%@",
                 url.lastPathComponent.stringByDeletingPathExtension,
                 DYDXStamp(@"HHmmss"), url.pathExtension]];
        if ([DYDXFM() copyItemAtPath:url.path toPath:dst error:nil]) ok++;
        if (scoped) [url stopAccessingSecurityScopedResource];
    }
    DYLToast([NSString stringWithFormat:@"导入 %lu 个文件",
              (unsigned long)ok]);
    [self.tableView reloadData];
}
@end

// ---------- 全项目搜索 / 大纲 / TODO ----------
static NSString *DYDXSearchProject(NSString *projectPath, NSString *word) {
    NSMutableString *s = [NSMutableString stringWithFormat:
        @"搜索「%@」\n\n", word];
    NSUInteger hits = 0;
    for (NSString *rel in DYDXFiles(projectPath, 2000)) {
        if (hits >= 200) break;
        NSString *full = [projectPath stringByAppendingPathComponent:rel];
        if (!DYDXIsTextPath(full)) continue;
        NSArray *lines = [(DYDXReadText(full) ?: @"")
                          componentsSeparatedByString:@"\n"];
        for (NSUInteger i = 0; i < lines.count && hits < 200; i++)
            if ([lines[i] rangeOfString:word
                                options:NSCaseInsensitiveSearch].location
                    != NSNotFound) {
                [s appendFormat:@"%@:%lu: %@\n", rel, (unsigned long)(i + 1),
                 [lines[i] stringByTrimmingCharactersInSet:
                  NSCharacterSet.whitespaceCharacterSet]];
                hits++;
            }
    }
    if (!hits) [s appendString:@"无命中。\n"];
    else [s appendFormat:@"\n共 %lu 处%@\n", (unsigned long)hits,
          hits >= 200 ? @"（已截断）" : @""];
    return s;
}
static NSString *DYDXOutlineProject(NSString *projectPath, BOOL todoOnly) {
    NSMutableString *s = [NSMutableString stringWithString:
        todoOnly ? @"TODO / FIXME 清单\n\n" : @"符号大纲\n\n"];
    NSRegularExpression *re = [NSRegularExpression
        regularExpressionWithPattern:
            @"^\\s*(?:@interface|@implementation|@protocol|class|struct|enum|"
            @"func|function|def)\\s+([A-Za-z_]\\w*)|"
            @"^[-+]\\s*\\([^)]*\\)\\s*([A-Za-z_]\\w*)"
        options:NSRegularExpressionAnchorsMatchLines error:nil];
    NSUInteger hits = 0;
    for (NSString *rel in DYDXFiles(projectPath, 2000)) {
        if (hits >= 300) break;
        NSString *full = [projectPath stringByAppendingPathComponent:rel];
        if (!DYDXIsTextPath(full)) continue;
        NSString *text = DYDXReadText(full) ?: @"";
        if (todoOnly) {
            NSArray *lines = [text componentsSeparatedByString:@"\n"];
            for (NSUInteger i = 0; i < lines.count && hits < 300; i++)
                if ([lines[i] containsString:@"TODO"] ||
                    [lines[i] containsString:@"FIXME"]) {
                    [s appendFormat:@"%@:%lu: %@\n", rel,
                     (unsigned long)(i + 1),
                     [lines[i] stringByTrimmingCharactersInSet:
                      NSCharacterSet.whitespaceCharacterSet]];
                    hits++;
                }
        } else {
            NSArray *matches = [re matchesInString:text options:0
                range:NSMakeRange(0, text.length)];
            if (!matches.count) continue;
            [s appendFormat:@"%@\n", rel];
            for (NSTextCheckingResult *m in matches) {
                if (hits >= 300) break;
                NSString *name = nil;
                for (NSUInteger g = 1; g < m.numberOfRanges; g++)
                    if ([m rangeAtIndex:g].location != NSNotFound)
                        name = [text substringWithRange:[m rangeAtIndex:g]];
                if (name) { [s appendFormat:@"  · %@\n", name]; hits++; }
            }
        }
    }
    if (!hits) [s appendString:@"（无）\n"];
    return s;
}

// ---------- 工作台 ----------
@interface DYDXWorkbenchVC : UITableViewController
    <UIDocumentPickerDelegate>
@end
@implementation DYDXWorkbenchVC {
    UISegmentedControl *_seg;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Dylix 工作台";
    _seg = [[UISegmentedControl alloc]
            initWithItems:@[@"项目", @"AI", @"终端", @"版本"]];
    _seg.selectedSegmentIndex = 0;
    [_seg addTarget:self action:@selector(segChanged)
        forControlEvents:UIControlEventValueChanged];
    self.navigationItem.titleView = _seg;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"设置" style:UIBarButtonItemStylePlain
        target:self action:@selector(openPanel)];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}
- (void)segChanged { [self.tableView reloadData]; }
- (void)openPanel {
    extern void DYLiteGapDylixPresentPanel(void);
    DYLiteGapDylixPresentPanel();
}
// 每段的行定义：[标题, 副标题, actionId]
- (NSArray<NSArray<NSString *> *> *)rows {
    NSString *proj = DYDXCurrentProject();
    NSString *projName = proj.lastPathComponent ?: @"未选";
    switch (_seg.selectedSegmentIndex) {
    case 1: return @[
        @[@"AI 会话", DYDXOn(kAIChat) ? @"多轮对话，历史本地保存"
                                       : @"未开启 gap.dylix.aiChat", @"chat"],
        @[@"AI 配置", [NSString stringWithFormat:@"%@ / %@",
            DYLString(@"gap.dylix.aiEndpoint").length ? @"接口已填" : @"接口未填",
            DYLString(@"gap.dylix.aiModel") ?: @"模型未填"], @"panel"],
        @[@"AI 代码助手", DYDXOn(kAICode)
            ? @"在编辑器 ⋯ 菜单：解释/修复/续写" : @"未开启 gap.dylix.aiCode",
          @"panel"],
    ];
    case 2: return @[
        @[@"打开命令台", DYDXOn(kTerminal)
            ? @"本地内建命令（非 iSH，不执行外部程序）"
            : @"未开启 gap.dylix.terminal", @"terminal"],
        @[@"命令说明", @"help / ls / cd / cat / grep / cp / mv …", @"termHelp"],
    ];
    case 3: {
        NSMutableArray *rows = [NSMutableArray arrayWithObjects:
            @[@"新建快照", DYDXOn(kSnapshots)
                ? [NSString stringWithFormat:@"当前项目：%@", projName]
                : @"未开启 gap.dylix.snapshots", @"snapNew"],
            @[@"Git 信息（只读）", DYDXOn(kGitInfo)
                ? @"分支/远程/最近提交，不联网" : @"未开启 gap.dylix.gitInfo",
              @"git"],
            nil];
        if (proj && DYDXOn(kSnapshots))
            for (NSString *name in DYDXSnapshotNames(proj))
                [rows addObject:@[name, @"点按看差异 · 左滑恢复/删除",
                                  [@"snap:" stringByAppendingString:name]]];
        return rows;
    }
    default: {
        NSMutableArray *rows = [NSMutableArray array];
        for (NSString *name in DYDXProjectNames()) {
            BOOL current = [name isEqualToString:projName];
            [rows addObject:@[name,
                current ? @"当前项目 · 点按打开文件树"
                        : @"点按切换并打开 · 左滑重命名/删除",
                [@"proj:" stringByAppendingString:name]]];
        }
        [rows addObjectsFromArray:@[
            @[@"＋ 新建项目", DYDXOn(kProjects) ? @"在沙盒内创建"
                : @"未开启 gap.dylix.projects", @"projNew"],
            @[@"导入项目文件夹", @"系统文档选择器（替代 FileProvider）",
              @"projImport"],
            @[@"全项目搜索 / 大纲 / TODO", DYDXOn(kSearch)
                ? [NSString stringWithFormat:@"当前项目：%@", projName]
                : @"未开启 gap.dylix.search", @"search"],
            @[@"构建前检查", DYDXOn(kBuild)
                ? @"结构/plist/JSON 检查+日志（不真编译）"
                : @"未开启 gap.dylix.buildCheck", @"build"],
            @[@"打包 ZIP 导出", DYDXOn(kPackage)
                ? @"源码打包后分享到电脑真编译"
                : @"未开启 gap.dylix.package", @"package"],
        ]];
        return rows;
    }
    }
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return [self rows].count;
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = DYDXCell(tv, @"wb");
    NSArray *row = [self rows][ip.row];
    c.textLabel.text = row[0];
    c.detailTextLabel.text = row[1];
    c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return c;
}
- (BOOL)tableView:(UITableView *)tv canEditRowAtIndexPath:(NSIndexPath *)ip {
    NSString *act = [self rows][ip.row][2];
    return [act hasPrefix:@"proj:"] || [act hasPrefix:@"snap:"];
}
- (NSArray<UITableViewRowAction *> *)tableView:(UITableView *)tv
        editActionsForRowAtIndexPath:(NSIndexPath *)ip {
    NSString *act = [self rows][ip.row][2];
    __weak __typeof(self) weak = self;
    if ([act hasPrefix:@"proj:"]) {
        NSString *name = [act substringFromIndex:5];
        return @[
            [UITableViewRowAction rowActionWithStyle:
                UITableViewRowActionStyleDestructive title:@"删除"
                handler:^(UITableViewRowAction *a, NSIndexPath *p) {
                    DYDXConfirm(weak, @"删除项目？",
                        [NSString stringWithFormat:
                         @"%@ 及其文件将被删除。", name], YES, ^{
                            [DYDXFM() removeItemAtPath:
                                [DYDXProjectsDir()
                                 stringByAppendingPathComponent:name]
                                error:nil];
                            if ([DYLString(@"gap.dylix.currentProject")
                                 isEqualToString:name])
                                DYLSetString(@"gap.dylix.currentProject", nil);
                            [weak.tableView reloadData];
                        });
                }],
            [UITableViewRowAction rowActionWithStyle:
                UITableViewRowActionStyleNormal title:@"重命名"
                handler:^(UITableViewRowAction *a, NSIndexPath *p) {
                    DYDXPrompt(weak, @"重命名项目", @[@"新名称"], @[name], -1,
                        ^(NSArray<NSString *> *vals) {
                            NSString *nn = DYDXSafeName(vals[0]);
                            if (!nn.length || [nn isEqualToString:name])
                                return;
                            NSString *src = [DYDXProjectsDir()
                                stringByAppendingPathComponent:name];
                            NSString *dst = [DYDXProjectsDir()
                                stringByAppendingPathComponent:nn];
                            if ([DYDXFM() moveItemAtPath:src toPath:dst
                                                   error:nil]) {
                                if ([DYLString(@"gap.dylix.currentProject")
                                     isEqualToString:name])
                                    DYLSetString(
                                        @"gap.dylix.currentProject", nn);
                                [weak.tableView reloadData];
                            } else DYLToast(@"重命名失败（可能重名）");
                        });
                }],
        ];
    }
    NSString *snapName = [act substringFromIndex:5];
    return @[
        [UITableViewRowAction rowActionWithStyle:
            UITableViewRowActionStyleDestructive title:@"删除快照"
            handler:^(UITableViewRowAction *a, NSIndexPath *p) {
                NSString *proj = DYDXCurrentProject();
                if (proj) [DYDXFM() removeItemAtPath:
                    [DYDXSnapDir(proj)
                     stringByAppendingPathComponent:snapName] error:nil];
                [weak.tableView reloadData];
            }],
        [UITableViewRowAction rowActionWithStyle:
            UITableViewRowActionStyleNormal title:@"恢复"
            handler:^(UITableViewRowAction *a, NSIndexPath *p) {
                NSString *proj = DYDXCurrentProject();
                if (!proj) return;
                DYDXConfirm(weak, @"恢复快照？",
                    @"当前项目文件将被快照覆盖，快照外文件会被删除。"
                    @"建议先新建快照备份。", YES, ^{
                        if (DYDXRestoreSnapshot(proj, snapName))
                            DYLToast(@"已恢复");
                        else DYLToast(@"恢复失败");
                        [weak.tableView reloadData];
                    });
            }],
    ];
}
- (void)pushText:(NSString *)title body:(NSString *)body {
    [self.navigationController pushViewController:
        [[DYDXTextVC alloc] initWithTitle:title body:body] animated:YES];
}
- (NSString *)requireProject:(NSString *)key {
    if (!DYDXOn(key)) {
        DYLToast([NSString stringWithFormat:@"未开启 %@", key]);
        return nil;
    }
    NSString *proj = DYDXCurrentProject();
    if (!proj) DYLToast(@"先选/建一个项目");
    return proj;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSString *act = [self rows][ip.row][2];
    __weak __typeof(self) weak = self;
    if ([act hasPrefix:@"proj:"]) {
        if (!DYDXOn(kProjects)) { DYLToast(@"未开启 gap.dylix.projects"); return; }
        NSString *name = [act substringFromIndex:5];
        DYLSetString(@"gap.dylix.currentProject", name);
        DYLSetString(@"gap.dylix.termCwd", @"");
        NSString *path = [DYDXProjectsDir()
                          stringByAppendingPathComponent:name];
        if (!DYDXOn(kFileTree)) {
            DYLToast(@"已切换项目（文件树未开启 gap.dylix.fileTree）");
            [self.tableView reloadData]; return;
        }
        [self.navigationController pushViewController:
            [[DYDXFilesVC alloc] initWithDir:path project:path] animated:YES];
    } else if ([act isEqualToString:@"projNew"]) {
        if (!DYDXOn(kProjects)) { DYLToast(@"未开启 gap.dylix.projects"); return; }
        DYDXPrompt(self, @"新建项目", @[@"项目名"], @[@""], -1,
            ^(NSArray<NSString *> *vals) {
                NSString *name = DYDXSafeName(vals[0]);
                if (!name.length) return;
                NSString *p = [DYDXProjectsDir()
                               stringByAppendingPathComponent:name];
                if ([DYDXFM() fileExistsAtPath:p]) {
                    DYLToast(@"已存在"); return;
                }
                [DYDXFM() createDirectoryAtPath:p
                    withIntermediateDirectories:YES attributes:nil error:nil];
                [@"# 新项目\n" writeToFile:
                    [p stringByAppendingPathComponent:@"README.md"]
                    atomically:YES encoding:NSUTF8StringEncoding error:nil];
                DYLSetString(@"gap.dylix.currentProject", name);
                [weak.tableView reloadData];
            });
    } else if ([act isEqualToString:@"projImport"]) {
        if (!DYDXOn(kProjects)) { DYLToast(@"未开启 gap.dylix.projects"); return; }
        UIDocumentPickerViewController *picker =
            [[UIDocumentPickerViewController alloc]
                initWithDocumentTypes:@[@"public.folder"]
                inMode:UIDocumentPickerModeImport];
        picker.delegate = self;
        [self presentViewController:picker animated:YES completion:nil];
    } else if ([act isEqualToString:@"search"]) {
        NSString *proj = [self requireProject:kSearch];
        if (!proj) return;
        UIAlertController *a = [UIAlertController
            alertControllerWithTitle:@"搜索 / 大纲" message:nil
            preferredStyle:UIAlertControllerStyleActionSheet];
        [a addAction:[UIAlertAction actionWithTitle:@"全项目搜索"
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
                DYDXPrompt(weak, @"全项目搜索", @[@"关键词"], @[@""], -1,
                    ^(NSArray<NSString *> *vals) {
                        if (!vals[0].length) return;
                        [weak pushText:@"搜索结果"
                                  body:DYDXSearchProject(proj, vals[0])];
                    });
            }]];
        [a addAction:[UIAlertAction actionWithTitle:@"符号大纲"
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
                [weak pushText:@"符号大纲"
                          body:DYDXOutlineProject(proj, NO)];
            }]];
        [a addAction:[UIAlertAction actionWithTitle:@"TODO 清单"
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
                [weak pushText:@"TODO 清单"
                          body:DYDXOutlineProject(proj, YES)];
            }]];
        [a addAction:[UIAlertAction actionWithTitle:@"取消"
            style:UIAlertActionStyleCancel handler:nil]];
        a.popoverPresentationController.sourceView = tv;
        a.popoverPresentationController.sourceRect =
            [tv rectForRowAtIndexPath:ip];
        [self presentViewController:a animated:YES completion:nil];
    } else if ([act isEqualToString:@"build"]) {
        NSString *proj = [self requireProject:kBuild];
        if (proj) [self pushText:@"构建前检查" body:DYDXBuildCheck(proj)];
    } else if ([act isEqualToString:@"package"]) {
        NSString *proj = [self requireProject:kPackage];
        if (!proj) return;
        NSString *error = nil;
        NSString *zip = DYDXZipProject(proj, &error);
        if (zip) DYDXShare(self, @[[NSURL fileURLWithPath:zip]], nil);
        else DYDXAlert(self, @"打包失败", error ?: @"未知错误");
    } else if ([act isEqualToString:@"chat"]) {
        if (!DYDXOn(kAIChat)) { DYLToast(@"未开启 gap.dylix.aiChat"); return; }
        [self.navigationController pushViewController:
            [DYDXChatVC new] animated:YES];
    } else if ([act isEqualToString:@"panel"]) {
        [self openPanel];
    } else if ([act isEqualToString:@"terminal"]) {
        if (!DYDXOn(kTerminal)) {
            DYLToast(@"未开启 gap.dylix.terminal"); return;
        }
        [self.navigationController pushViewController:
            [DYDXTerminalVC new] animated:YES];
    } else if ([act isEqualToString:@"termHelp"]) {
        [self pushText:@"命令说明" body:
            @"本地命令台（非 iSH/Alpine，不执行外部程序，路径限当前项目内）\n\n"
            @"pwd / ls [路径] / cd <路径>\ncat / head / tail / wc <文件>\n"
            @"echo <文本> / mkdir / touch / rm <路径>\n"
            @"cp / mv <源> <目标> / grep <词> [路径]\ndate / history / clear\n"];
    } else if ([act isEqualToString:@"snapNew"]) {
        NSString *proj = [self requireProject:kSnapshots];
        if (!proj) return;
        DYDXPrompt(self, @"新建快照", @[@"备注（可空）"], @[@""], -1,
            ^(NSArray<NSString *> *vals) {
                NSString *name = DYDXCreateSnapshot(proj, vals[0]);
                DYLToast([NSString stringWithFormat:@"快照 %@", name]);
                [weak.tableView reloadData];
            });
    } else if ([act isEqualToString:@"git"]) {
        NSString *proj = [self requireProject:kGitInfo];
        if (proj) [self pushText:@"Git 信息" body:DYDXGitInfo(proj)];
    } else if ([act hasPrefix:@"snap:"]) {
        NSString *proj = DYDXCurrentProject();
        if (proj) [self pushText:@"快照差异"
            body:DYDXSnapshotDiff(proj, [act substringFromIndex:5])];
    }
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller
        didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (!url) return;
    BOOL scoped = [url startAccessingSecurityScopedResource];
    NSString *name = DYDXSafeName(url.lastPathComponent);
    NSString *dst = [DYDXProjectsDir() stringByAppendingPathComponent:name];
    if ([DYDXFM() fileExistsAtPath:dst])
        dst = [DYDXProjectsDir() stringByAppendingPathComponent:
            [NSString stringWithFormat:@"%@-%@", name, DYDXStamp(@"HHmmss")]];
    BOOL ok = [DYDXFM() copyItemAtPath:url.path toPath:dst error:nil];
    if (scoped) [url stopAccessingSecurityScopedResource];
    if (ok) {
        DYLSetString(@"gap.dylix.currentProject", dst.lastPathComponent);
        DYLToast(@"项目已导入");
    } else DYLToast(@"导入失败");
    [self.tableView reloadData];
}
@end

// ---------- 设置面板 ----------
@interface DYDXPanelVC : UITableViewController
@end
@implementation DYDXPanelVC
- (NSArray<NSArray<NSString *> *> *)switches {
    return @[
        @[kWorkbench, @"工作台总开关", @"悬浮钮 DX，拖动/位置记忆"],
        @[kAIChat, @"AI 多轮会话", @"自备接口，历史本地保存"],
        @[kAICode, @"AI 代码助手", @"编辑器内解释/修复/续写"],
        @[kProjects, @"项目管理", @"新建/导入/重命名/删除"],
        @[kEditor, @"代码编辑器", @"行号/高亮/查找替换/字号"],
        @[kFileTree, @"文件树", @"新建/导入/删除/分享"],
        @[kSearch, @"全项目搜索/大纲/TODO", @"只读扫描当前项目"],
        @[kTerminal, @"本地命令台", @"内建命令，非 iSH，不 exec"],
        @[kBuild, @"构建前检查", @"结构/格式检查+日志，不真编译"],
        @[kPackage, @"打包 ZIP 导出", @"源码 ZIP 分享到电脑"],
        @[kGitInfo, @"Git 只读信息", @"分支/远程/最近提交，不联网"],
        @[kSnapshots, @"本地快照版本", @"提交/差异/恢复/删除"],
    ];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Dylix 工作台设置";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(close)];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 3; }
- (NSString *)tableView:(UITableView *)tv
        titleForHeaderInSection:(NSInteger)s {
    return @[@"功能（全部默认关）", @"AI 配置（自备接口）", @"说明"][s];
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    if (s == 0) return [self switches].count;
    if (s == 1) return 5;
    return 2;
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = DYDXCell(tv, @"panel");
    if (ip.section == 0) {
        NSArray *row = [self switches][ip.row];
        c.textLabel.text = row[1];
        c.detailTextLabel.text = row[2];
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *sw = [UISwitch new];
        sw.on = DYDXOn(row[0]);
        sw.tag = ip.row;
        [sw addTarget:self action:@selector(toggle:)
            forControlEvents:UIControlEventValueChanged];
        c.accessoryView = sw;
    } else if (ip.section == 1) {
        NSArray *rows = @[
            @[@"接口地址", DYLString(@"gap.dylix.aiEndpoint") ?: @"未填"],
            @[@"模型", DYLString(@"gap.dylix.aiModel") ?: @"未填"],
            @[@"API Key", DYLString(@"gap.dylix.aiKey").length
                ? @"已填（不显示）" : @"未填"],
            @[@"系统提示词", DYLString(@"gap.dylix.aiSystem").length
                ? @"已自定义" : @"默认开发助手"],
            @[@"温度", [NSString stringWithFormat:@"%.2f",
                DYLDouble(@"gap.dylix.aiTemp", 0.7)]],
        ];
        c.textLabel.text = rows[ip.row][0];
        c.detailTextLabel.text = rows[ip.row][1];
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if (ip.row == 0) {
        c.textLabel.text = @"打开工作台";
        c.detailTextLabel.text = @"项目 / AI / 终端 / 版本";
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else {
        c.textLabel.text = @"与 Dylix-iOS 的差异";
        c.detailTextLabel.text = @"GPL-3.0 独立 App；tweak 内无 iSH/真编译/"
            @"Git 网络，只做本地等价功能，不伪造。";
        c.detailTextLabel.numberOfLines = 0;
        c.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    return c;
}
- (void)toggle:(UISwitch *)sw {
    NSString *key = [self switches][sw.tag][0];
    DYLSetBool(key, sw.on);
    DYLPostSettingsChanged(key);
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    __weak __typeof(self) weak = self;
    if (ip.section == 2 && ip.row == 0) {
        UINavigationController *nav = [[UINavigationController alloc]
            initWithRootViewController:[DYDXWorkbenchVC new]];
        [self presentViewController:nav animated:YES completion:nil];
        return;
    }
    if (ip.section != 1) return;
    NSArray *keys = @[@"gap.dylix.aiEndpoint", @"gap.dylix.aiModel",
                      @"gap.dylix.aiKey", @"gap.dylix.aiSystem"];
    if (ip.row < 4) {
        DYDXPrompt(self, @[@"接口地址", @"模型", @"API Key",
                           @"系统提示词"][ip.row],
            @[ip.row == 0 ? @"https://…/v1 或完整 /chat/completions" : @""],
            @[DYLString(keys[ip.row]) ?: @""], ip.row == 2 ? 0 : -1,
            ^(NSArray<NSString *> *vals) {
                NSString *v = [vals[0] stringByTrimmingCharactersInSet:
                    NSCharacterSet.whitespaceAndNewlineCharacterSet];
                DYLSetString(keys[ip.row], v.length ? v : nil);
                [weak.tableView reloadData];
            });
    } else {
        DYDXPrompt(self, @"温度（0–2）", @[@"0.7"],
            @[[NSString stringWithFormat:@"%.2f",
               DYLDouble(@"gap.dylix.aiTemp", 0.7)]], -1,
            ^(NSArray<NSString *> *vals) {
                DYLSetDouble(@"gap.dylix.aiTemp",
                             MIN(MAX(vals[0].doubleValue, 0), 2));
                [weak.tableView reloadData];
            });
    }
}
@end

// ---------- 悬浮钮 + Install ----------
static const NSInteger kDYDXFabTag = 0x44595831; // "DYX1"
static BOOL gDYDXInstalled = NO;

static UIWindow *DYDXKeyWindow(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in [(UIWindowScene *)scene windows])
            if (w.isKeyWindow) return w;
    }
    return UIApplication.sharedApplication.windows.firstObject;
}
@interface DYDXFabTarget : NSObject
+ (instancetype)shared;
- (void)tap;
- (void)pan:(UIPanGestureRecognizer *)g;
@end
@implementation DYDXFabTarget
+ (instancetype)shared {
    static DYDXFabTarget *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [DYDXFabTarget new]; });
    return s;
}
- (void)tap { DYLiteGapDylixPresentWorkbench(); }
- (void)pan:(UIPanGestureRecognizer *)g {
    UIView *v = g.view;
    CGPoint t = [g translationInView:v.superview];
    v.center = CGPointMake(v.center.x + t.x, v.center.y + t.y);
    [g setTranslation:CGPointZero inView:v.superview];
    if (g.state == UIGestureRecognizerStateEnded) {
        DYLSetDouble(@"gap.dylix.fabX", v.center.x);
        DYLSetDouble(@"gap.dylix.fabY", v.center.y);
    }
}
@end

static void DYDXReconcile(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = DYDXKeyWindow();
        if (!win) return;
        UIView *fab = [win viewWithTag:kDYDXFabTag];
        if (!DYDXOn(kWorkbench)) { [fab removeFromSuperview]; return; }
        if (fab) return;
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.tag = kDYDXFabTag;
        [b setTitle:@"DX" forState:UIControlStateNormal];
        [b setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont boldSystemFontOfSize:15];
        b.backgroundColor = [UIColor colorWithRed:0.35 green:0.34
                                              blue:0.84 alpha:0.9];
        b.layer.cornerRadius = 22;
        b.layer.shadowColor = UIColor.blackColor.CGColor;
        b.layer.shadowOpacity = 0.3;
        b.layer.shadowRadius = 6;
        b.layer.shadowOffset = CGSizeMake(0, 2);
        double x = DYLDouble(@"gap.dylix.fabX", 0);
        double y = DYLDouble(@"gap.dylix.fabY", 0);
        if (x <= 0 || y <= 0) {
            x = win.bounds.size.width - 36;
            y = win.bounds.size.height * 0.62;
        }
        x = MIN(MAX(x, 24), win.bounds.size.width - 24);
        y = MIN(MAX(y, 60), win.bounds.size.height - 40);
        b.frame = CGRectMake(x - 22, y - 22, 44, 44);
        [b addTarget:[DYDXFabTarget shared] action:@selector(tap)
            forControlEvents:UIControlEventTouchUpInside];
        [b addGestureRecognizer:[[UIPanGestureRecognizer alloc]
            initWithTarget:[DYDXFabTarget shared] action:@selector(pan:)]];
        [win addSubview:b];
    });
}

void DYLiteGapDylixInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gDYDXInstalled = YES;
        [[NSNotificationCenter defaultCenter] addObserverForName:
            DYLiteSettingsChangedNotification object:nil
            queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *n) { DYDXReconcile(); }];
        // 宿主窗口可能尚未就绪，延迟重试几次（无常驻 timer）。
        for (NSNumber *delay in @[@0.5, @2.0, @5.0])
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                dispatch_get_main_queue(), ^{ DYDXReconcile(); });
    });
}
void DYLiteGapDylixRefresh(void) {
    if (gDYDXInstalled) DYDXReconcile();
}
void DYLiteGapDylixPresentPanel(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top) return;
        UINavigationController *nav = [[UINavigationController alloc]
            initWithRootViewController:
                [[DYDXPanelVC alloc] initWithStyle:UITableViewStyleGrouped]];
        [top presentViewController:nav animated:YES completion:nil];
    });
}
void DYLiteGapDylixPresentWorkbench(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top) return;
        UINavigationController *nav = [[UINavigationController alloc]
            initWithRootViewController:[DYDXWorkbenchVC new]];
        [top presentViewController:nav animated:YES completion:nil];
    });
}
