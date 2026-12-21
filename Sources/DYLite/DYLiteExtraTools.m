// DYLiteExtraTools.m — see header. Original implementation, DYLiteCore API
// only (DYLBool/DYLDouble/DYLString/DYLSet*/DYLDefaults/DYLTopVC/DYLToast).
#import "DYLiteExtraTools.h"
#import "DYLiteCore.h"
#import <objc/runtime.h>

static NSString *const kCache       = @"extra.tool.cache";
static NSString *const kCacheMaxMB  = @"extra.tool.cache.maxMB";
static NSString *const kCacheAge    = @"extra.tool.cache.maxAgeDays";
static NSString *const kCacheTmp    = @"extra.tool.cache.includeTmp";
static NSString *const kBackupPlus  = @"extra.tool.backupPlus";
static NSString *const kSearch      = @"extra.tool.search";
static NSString *const kQuickEntry  = @"extra.tool.quickEntry";
static NSString *const kQuickButton = @"extra.tool.quickButton";
static NSString *const kAI          = @"extra.tool.aiComment";
static NSString *const kAIEndpoint  = @"extra.tool.ai.endpoint";
static NSString *const kAIModel     = @"extra.tool.ai.model";
static NSString *const kAIKey       = @"extra.tool.ai.apiKey";
static NSString *const kAIPersona   = @"extra.tool.ai.persona";
static NSString *const kAITemp      = @"extra.tool.ai.temperature";
static NSString *const kAILocal     = @"extra.tool.ai.localTemplate";
static NSString *const kAIHistory   = @"extra.tool.ai.history";
static NSString *const kAccount     = @"extra.tool.account";
static NSString *const kAcctNotes   = @"extra.tool.account.notes";
static NSString *const kAcctHome    = @"extra.tool.account.homepage";
static NSString *const kListPlan    = @"extra.tool.listPlan";
static NSString *const kListPlanJSON= @"extra.tool.listPlan.json";
static NSString *const kConfirm     = @"extra.tool.confirm";
static NSString *const kQuiet       = @"extra.tool.quiet";
static NSString *const kStorage     = @"extra.tool.storage";

static BOOL DYLXOn(NSString *key) { return DYLBool(key, NO); }

static void DYLXToast(NSString *msg) {
    if (DYLXOn(kQuiet)) return;
    DYLToast(msg);
}

static NSString *DYLXBytes(unsigned long long b) {
    return [NSByteCountFormatter stringFromByteCount:(long long)b
                                          countStyle:NSByteCountFormatterCountStyleFile];
}

#pragma mark - Presentation helpers

@interface UIViewController (DYLXClose)
- (void)dylxClose;
@end
@implementation UIViewController (DYLXClose)
- (void)dylxClose { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

static void DYLXPresent(UIViewController *page) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top || top == page) return;
        if (top.navigationController &&
            ![top isKindOfClass:[UINavigationController class]]) {
            [top.navigationController pushViewController:page animated:YES];
            return;
        }
        UINavigationController *nav =
            [[UINavigationController alloc] initWithRootViewController:page];
        page.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
            initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                 target:page action:@selector(dylxClose)];
        [top presentViewController:nav animated:YES completion:nil];
    });
}

static void DYLXAlert(UIViewController *from, NSString *title, NSString *msg) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title
        message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好"
        style:UIAlertActionStyleDefault handler:nil]];
    [from presentViewController:a animated:YES completion:nil];
}

/// Destructive actions always confirm; with extra.tool.confirm on, the
/// caller also routes non-destructive actions through here.
static void DYLXConfirm(UIViewController *from, NSString *title, NSString *msg,
                        BOOL destructive, void (^ok)(void)) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title
        message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"确定"
        style:destructive ? UIAlertActionStyleDestructive
                          : UIAlertActionStyleDefault
        handler:^(UIAlertAction *action) { if (ok) ok(); }]];
    [from presentViewController:a animated:YES completion:nil];
}

static void DYLXShare(UIViewController *from, id item, NSString *subject) {
    UIActivityViewController *share = [[UIActivityViewController alloc]
        initWithActivityItems:@[item ?: @""] applicationActivities:nil];
    [share setValue:subject forKey:@"subject"];
    share.popoverPresentationController.sourceView = from.view;
    share.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetMidX(from.view.bounds),
                   CGRectGetMidY(from.view.bounds), 1, 1);
    [from presentViewController:share animated:YES completion:nil];
}

/// Edit one string config value in an alert. Secure entry for the API key.
static void DYLXEditString(UIViewController *from, NSString *title,
                           NSString *key, NSString *placeholder,
                           BOOL secure, void (^done)(void)) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title
        message:nil preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f) {
        f.placeholder = placeholder;
        f.secureTextEntry = secure;
        f.autocapitalizationType = UITextAutocapitalizationTypeNone;
        f.autocorrectionType = UITextAutocorrectionTypeNo;
        if (!secure) f.text = DYLString(key) ?: @"";
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"保存"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *v = [a.textFields.firstObject.text
            stringByTrimmingCharactersInSet:
                NSCharacterSet.whitespaceAndNewlineCharacterSet];
        DYLSetString(key, v.length ? v : nil);
        DYLPostSettingsChanged(key);
        if (done) done();
    }]];
    [from presentViewController:a animated:YES completion:nil];
}

#pragma mark - Cache / storage

static NSString *DYLXCachesDir(void) {
    return NSSearchPathForDirectoriesInDomains(NSCachesDirectory,
                                               NSUserDomainMask, YES).firstObject;
}

/// Only paths strictly inside Library/Caches or tmp may ever be deleted.
static BOOL DYLXDeletablePath(NSString *path) {
    if (!path.length) return NO;
    NSString *std = path.stringByStandardizingPath;
    for (NSString *root in @[DYLXCachesDir() ?: @"", NSTemporaryDirectory()]) {
        NSString *r = root.stringByStandardizingPath;
        if (r.length && [std hasPrefix:[r stringByAppendingString:@"/"]])
            return YES;
    }
    return NO;
}

static unsigned long long DYLXSizeOfPath(NSString *path) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSDictionary *attrs = [fm attributesOfItemAtPath:path error:nil];
    if (!attrs) return 0;
    if (![attrs.fileType isEqualToString:NSFileTypeDirectory])
        return attrs.fileSize;
    unsigned long long total = 0;
    NSDirectoryEnumerator *e = [fm enumeratorAtPath:path];
    NSString *rel;
    while ((rel = [e nextObject])) {
        NSDictionary *a = [fm attributesOfItemAtPath:
            [path stringByAppendingPathComponent:rel] error:nil];
        if ([a.fileType isEqualToString:NSFileTypeRegular])
            total += a.fileSize;
    }
    return total;
}

/// Top-level entries of Caches (and tmp) as {name,path,size} dicts.
static NSArray<NSDictionary *> *DYLXCacheCategories(void) {
    NSMutableArray *out = [NSMutableArray array];
    NSFileManager *fm = NSFileManager.defaultManager;
    NSMutableArray *roots = [NSMutableArray array];
    if (DYLXCachesDir()) [roots addObject:DYLXCachesDir()];
    if (DYLXOn(kCacheTmp)) [roots addObject:NSTemporaryDirectory()];
    for (NSString *root in roots) {
        BOOL isTmp = [root isEqualToString:NSTemporaryDirectory()];
        for (NSString *name in [fm contentsOfDirectoryAtPath:root error:nil]) {
            NSString *path = [root stringByAppendingPathComponent:name];
            [out addObject:@{@"name": isTmp ? [@"tmp/" stringByAppendingString:name]
                                            : name,
                             @"path": path,
                             @"size": @(DYLXSizeOfPath(path))}];
        }
    }
    [out sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"size"] compare:a[@"size"]];
    }];
    return out;
}

unsigned long long DYLiteExtraToolsCacheBytes(void) {
    unsigned long long total = 0;
    for (NSDictionary *c in DYLXCacheCategories())
        total += [c[@"size"] unsignedLongLongValue];
    return total;
}

static unsigned long long DYLXDeletePath(NSString *path) {
    if (!DYLXDeletablePath(path)) return 0;
    unsigned long long size = DYLXSizeOfPath(path);
    BOOL ok = [NSFileManager.defaultManager removeItemAtPath:path error:nil];
    return ok ? size : 0;
}

unsigned long long DYLiteExtraToolsRunAutoCacheClean(void) {
    if (!DYLXOn(kCache)) return 0;
    double maxMB = DYLDouble(kCacheMaxMB, 500);
    double ageDays = DYLDouble(kCacheAge, 30);
    unsigned long long cap = (unsigned long long)(MAX(maxMB, 0) * 1024 * 1024);
    NSDate *cutoff = ageDays > 0
        ? [NSDate dateWithTimeIntervalSinceNow:-ageDays * 86400] : nil;
    // Collect regular files with mtimes, oldest first.
    NSMutableArray<NSDictionary *> *files = [NSMutableArray array];
    NSFileManager *fm = NSFileManager.defaultManager;
    NSMutableArray *roots = [NSMutableArray array];
    if (DYLXCachesDir()) [roots addObject:DYLXCachesDir()];
    if (DYLXOn(kCacheTmp)) [roots addObject:NSTemporaryDirectory()];
    for (NSString *root in roots) {
        NSDirectoryEnumerator *e = [fm enumeratorAtPath:root];
        NSString *rel;
        while ((rel = [e nextObject])) {
            NSString *path = [root stringByAppendingPathComponent:rel];
            NSDictionary *a = [fm attributesOfItemAtPath:path error:nil];
            if ([a.fileType isEqualToString:NSFileTypeRegular]) {
                [files addObject:@{@"path": path, @"size": @(a.fileSize),
                                   @"mtime": a.fileModificationDate ?: NSDate.distantPast}];
            }
        }
    }
    [files sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"mtime"] compare:b[@"mtime"]];
    }];
    unsigned long long total = 0;
    for (NSDictionary *f in files) total += [f[@"size"] unsignedLongLongValue];
    unsigned long long freed = 0;
    for (NSDictionary *f in files) {
        BOOL tooOld = cutoff && [f[@"mtime"] compare:cutoff] == NSOrderedAscending;
        BOOL overCap = cap > 0 && (total - freed) > cap;
        if (!tooOld && !overCap) break; // sorted oldest-first; rest are newer
        unsigned long long got = DYLXDeletePath(f[@"path"]);
        freed += got;
    }
    if (freed) DYLXToast([NSString stringWithFormat:@"缓存自动清理释放 %@",
                          DYLXBytes(freed)]);
    return freed;
}

@interface DYLXCacheVC : UITableViewController
@end
@implementation DYLXCacheVC {
    NSArray<NSDictionary *> *_cats;
    BOOL _loading;
}
- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped]))
        self.title = @"缓存管理";
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
                             target:self action:@selector(reload)];
    [self reload];
}
- (void)reload {
    if (_loading) return;
    _loading = YES;
    self.title = @"缓存管理（扫描中…）";
    __weak typeof(self) weak = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSArray *cats = DYLXCacheCategories();
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weak) self = weak;
            if (!self) return;
            self->_cats = cats;
            self->_loading = NO;
            unsigned long long total = 0;
            for (NSDictionary *c in cats)
                total += [c[@"size"] unsignedLongLongValue];
            self.title = [NSString stringWithFormat:@"缓存 %@",
                          DYLXBytes(total)];
            [self.tableView reloadData];
        });
    });
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 2; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return s == 0 ? 3 : (NSInteger)_cats.count;
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return s == 0 ? @"清理" : @"分类占用（点按删除该类）";
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    return s == 1 ? @"只清理 Library/Caches"
                    @"（开启后含 tmp），不碰文档、偏好与账号数据。" : nil;
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"c"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                               reuseIdentifier:@"c"];
    cell.accessoryType = UITableViewCellAccessoryNone;
    if (ip.section == 0) {
        cell.textLabel.text = @[@"清理全部缓存", @"按策略清理（容量/天数）",
                                @"清理 URLCache"][ip.row];
        cell.detailTextLabel.text = nil;
        cell.textLabel.textColor = ip.row == 0 ? UIColor.systemRedColor
                                               : UIColor.labelColor;
    } else {
        NSDictionary *c = _cats[ip.row];
        cell.textLabel.text = c[@"name"];
        cell.textLabel.textColor = UIColor.labelColor;
        cell.detailTextLabel.text =
            DYLXBytes([c[@"size"] unsignedLongLongValue]);
    }
    return cell;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (!DYLXOn(kCache)) {
        DYLXAlert(self, @"未开启", @"先在工具面板打开「缓存清理」开关。");
        return;
    }
    __weak typeof(self) weak = self;
    if (ip.section == 1) {
        NSDictionary *c = _cats[ip.row];
        DYLXConfirm(self, @"删除该类缓存？",
            [NSString stringWithFormat:@"%@（%@）", c[@"name"],
             DYLXBytes([c[@"size"] unsignedLongLongValue])], YES, ^{
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                DYLXDeletePath(c[@"path"]);
                dispatch_async(dispatch_get_main_queue(), ^{ [weak reload]; });
            });
        });
        return;
    }
    if (ip.row == 2) {
        [NSURLCache.sharedURLCache removeAllCachedResponses];
        DYLXToast(@"URLCache 已清理");
        return;
    }
    BOOL all = ip.row == 0;
    DYLXConfirm(self, all ? @"清理全部缓存？" : @"按策略清理？",
        all ? @"将删除 Caches 下全部内容，宿主可能需要重新下载图片等资源。"
            : [NSString stringWithFormat:@"删除超过 %.0f 天、或超出 %.0f MB "
               @"上限的最旧文件。", DYLDouble(kCacheAge, 30),
               DYLDouble(kCacheMaxMB, 500)], YES, ^{
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            unsigned long long freed = 0;
            if (all) {
                for (NSDictionary *c in DYLXCacheCategories())
                    freed += DYLXDeletePath(c[@"path"]);
            } else {
                freed = DYLiteExtraToolsRunAutoCacheClean();
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                DYLXToast([NSString stringWithFormat:@"已释放 %@",
                           DYLXBytes(freed)]);
                [weak reload];
            });
        });
    });
}
@end

@interface DYLXStorageVC : UITableViewController
@end
@implementation DYLXStorageVC {
    NSArray<NSDictionary *> *_rows;
}
- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped]))
        self.title = @"存储占用";
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    __weak typeof(self) weak = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSArray *dirs = @[
            @[@"Documents", NSSearchPathForDirectoriesInDomains(
                  NSDocumentDirectory, NSUserDomainMask, YES).firstObject ?: @""],
            @[@"Library", NSSearchPathForDirectoriesInDomains(
                  NSLibraryDirectory, NSUserDomainMask, YES).firstObject ?: @""],
            @[@"Library/Caches", DYLXCachesDir() ?: @""],
            @[@"tmp", NSTemporaryDirectory()],
        ];
        NSMutableArray *rows = [NSMutableArray array];
        for (NSArray *d in dirs)
            [rows addObject:@{@"name": d[0],
                              @"size": @(DYLXSizeOfPath(d[1]))}];
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weak) self = weak;
            if (!self) return;
            self->_rows = rows;
            [self.tableView reloadData];
        });
    });
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return (NSInteger)_rows.count;
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    return @"只读统计。只有 Caches / tmp 可在「缓存管理」里清理。";
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"c"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                               reuseIdentifier:@"c"];
    cell.textLabel.text = _rows[ip.row][@"name"];
    cell.detailTextLabel.text =
        DYLXBytes([_rows[ip.row][@"size"] unsignedLongLongValue]);
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}
@end

#pragma mark - Full backup / snapshots / wipe

static NSArray<NSString *> *DYLXBackupPrefixes(void) {
    return @[@"visual.", @"tool.", @"filter.", @"chat.", @"comment.",
             @"live.", @"service.", @"fans.", @"batch.", @"extra.tool."];
}
static BOOL DYLXSecretKey(NSString *key) {
    NSString *k = key.lowercaseString;
    for (NSString *bad in @[@"apikey", @"api_key", @"token", @"secret",
                            @"password", @"passwd", @"cookie"])
        if ([k containsString:bad]) return YES;
    return NO;
}
static BOOL DYLXBackupKey(NSString *key) {
    if (!key.length || DYLXSecretKey(key)) return NO;
    if ([key hasPrefix:@"auth."]) return NO;
    for (NSString *p in DYLXBackupPrefixes())
        if ([key hasPrefix:p]) return YES;
    return NO;
}
static BOOL DYLXJSONSafe(id v) {
    if ([v isKindOfClass:[NSString class]] ||
        [v isKindOfClass:[NSNumber class]]) return YES;
    if ([v isKindOfClass:[NSArray class]]) {
        for (id x in v) if (!DYLXJSONSafe(x)) return NO;
        return YES;
    }
    if ([v isKindOfClass:[NSDictionary class]]) {
        for (id k in v)
            if (![k isKindOfClass:[NSString class]] || !DYLXJSONSafe(v[k]))
                return NO;
        return YES;
    }
    return NO;
}

NSString *DYLiteExtraToolsExportFullBackupJSON(void) {
    NSMutableDictionary *config = [NSMutableDictionary dictionary];
    NSDictionary *all = DYLDefaults().dictionaryRepresentation;
    for (NSString *key in all)
        if (DYLXBackupKey(key) && DYLXJSONSafe(all[key]))
            config[key] = all[key];
    NSDictionary *payload = @{
        @"app": @"DYLite", @"kind": @"extra-full-backup", @"version": @1,
        @"exportedAt": @((long long)NSDate.date.timeIntervalSince1970),
        @"config": config,
    };
    NSData *data = [NSJSONSerialization dataWithJSONObject:payload
        options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys error:nil];
    return data ? [[NSString alloc] initWithData:data
                                        encoding:NSUTF8StringEncoding] : @"{}";
}

NSInteger DYLiteExtraToolsImportFullBackupJSON(NSString *json) {
    if (!json.length) return -1;
    id obj = [NSJSONSerialization JSONObjectWithData:
        [json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    if (![obj isKindOfClass:[NSDictionary class]]) return -1;
    NSDictionary *config = [obj[@"config"] isKindOfClass:[NSDictionary class]]
        ? obj[@"config"] : obj;
    NSInteger applied = 0;
    for (NSString *key in config) {
        if (!DYLXBackupKey(key) || !DYLXJSONSafe(config[key])) continue;
        [DYLDefaults() setObject:config[key] forKey:key];
        applied++;
    }
    [DYLDefaults() synchronize];
    if (applied) DYLPostSettingsChanged(nil);
    return applied;
}

static NSString *DYLXSnapshotDir(void) {
    NSString *docs = NSSearchPathForDirectoriesInDomains(
        NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [docs stringByAppendingPathComponent:@"DYLiteExtraBackups"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir
        withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}
static NSArray<NSString *> *DYLXSnapshots(void) {
    NSArray *names = [NSFileManager.defaultManager
        contentsOfDirectoryAtPath:DYLXSnapshotDir() error:nil] ?: @[];
    NSMutableArray *json = [NSMutableArray array];
    for (NSString *n in names)
        if ([n hasSuffix:@".json"]) [json addObject:n];
    [json sortUsingSelector:@selector(compare:)];
    return [json reverseObjectEnumerator].allObjects;
}

@interface DYLXBackupVC : UITableViewController
@end
@implementation DYLXBackupVC {
    NSArray<NSString *> *_snaps;
}
- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped]))
        self.title = @"备份与还原（完整）";
    return self;
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _snaps = DYLXSnapshots();
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 3; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    if (s == 0) return 4;
    if (s == 1) return MAX((NSInteger)_snaps.count, 1);
    return 1;
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return @[@"导出 / 导入", @"本地快照（点按恢复，左滑删除）", @"危险区"][s];
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    return s == 0 ? @"完整备份含全部已知前缀的开关与记录；"
                    @"API Key / Token 等密钥与授权状态永不导出。" : nil;
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"c"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                               reuseIdentifier:@"c"];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.textLabel.textColor = UIColor.labelColor;
    if (ip.section == 0) {
        cell.textLabel.text = @[@"分享完整备份 JSON", @"复制备份到剪贴板",
                                @"从剪贴板导入", @"保存为本地快照"][ip.row];
    } else if (ip.section == 1) {
        cell.textLabel.text = _snaps.count ? _snaps[ip.row] : @"（暂无快照）";
        if (!_snaps.count) cell.accessoryType = UITableViewCellAccessoryNone;
    } else {
        cell.textLabel.text = @"清空全部插件配置";
        cell.textLabel.textColor = UIColor.systemRedColor;
    }
    return cell;
}
- (BOOL)tableView:(UITableView *)tv canEditRowAtIndexPath:(NSIndexPath *)ip {
    return ip.section == 1 && _snaps.count > 0;
}
- (void)tableView:(UITableView *)tv commitEditingStyle:(UITableViewCellEditingStyle)st
    forRowAtIndexPath:(NSIndexPath *)ip {
    if (st != UITableViewCellEditingStyleDelete) return;
    NSString *path = [DYLXSnapshotDir()
        stringByAppendingPathComponent:_snaps[ip.row]];
    [NSFileManager.defaultManager removeItemAtPath:path error:nil];
    _snaps = DYLXSnapshots();
    [tv reloadData];
}
- (void)confirmImport:(NSString *)json {
    if (!json.length) {
        DYLXAlert(self, @"没有可导入的内容", @"剪贴板为空。");
        return;
    }
    __weak typeof(self) weak = self;
    DYLXConfirm(self, @"导入完整备份？", @"将覆盖当前同名开关与记录。", YES, ^{
        NSInteger n = DYLiteExtraToolsImportFullBackupJSON(json);
        if (n < 0) DYLXAlert(weak, @"导入失败", @"内容不是有效的备份 JSON。");
        else DYLXAlert(weak, @"导入成功",
            [NSString stringWithFormat:@"已应用 %ld 项，重启宿主后全部生效。",
             (long)n]);
    });
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (!DYLXOn(kBackupPlus)) {
        DYLXAlert(self, @"未开启", @"先在工具面板打开「完整备份」开关。");
        return;
    }
    if (ip.section == 0) {
        if (ip.row == 0) {
            DYLXShare(self, DYLiteExtraToolsExportFullBackupJSON(),
                      @"DYLite 完整备份");
        } else if (ip.row == 1) {
            UIPasteboard.generalPasteboard.string =
                DYLiteExtraToolsExportFullBackupJSON();
            DYLXToast(@"完整备份已复制");
        } else if (ip.row == 2) {
            [self confirmImport:UIPasteboard.generalPasteboard.string ?: @""];
        } else {
            NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
            fmt.dateFormat = @"yyyyMMdd-HHmmss";
            NSString *name = [NSString stringWithFormat:@"backup-%@.json",
                              [fmt stringFromDate:NSDate.date]];
            NSString *path = [DYLXSnapshotDir()
                stringByAppendingPathComponent:name];
            BOOL ok = [DYLiteExtraToolsExportFullBackupJSON()
                writeToFile:path atomically:YES
                   encoding:NSUTF8StringEncoding error:nil];
            DYLXToast(ok ? @"快照已保存" : @"快照保存失败");
            _snaps = DYLXSnapshots();
            [tv reloadData];
        }
    } else if (ip.section == 1 && _snaps.count) {
        NSString *path = [DYLXSnapshotDir()
            stringByAppendingPathComponent:_snaps[ip.row]];
        NSString *json = [NSString stringWithContentsOfFile:path
            encoding:NSUTF8StringEncoding error:nil];
        [self confirmImport:json ?: @""];
    } else if (ip.section == 2) {
        __weak typeof(self) weak = self;
        DYLXConfirm(self, @"清空全部插件配置？",
            @"删除全部已知前缀的开关与本地记录（含 AI Key），不可恢复。"
            @"建议先保存快照。", YES, ^{
            DYLXConfirm(weak, @"再次确认", @"真的要清空吗？", YES, ^{
                NSInteger removed = 0;
                for (NSString *key in
                     DYLDefaults().dictionaryRepresentation.allKeys) {
                    BOOL known = NO;
                    for (NSString *p in DYLXBackupPrefixes())
                        if ([key hasPrefix:p]) known = YES;
                    if (known) {
                        [DYLDefaults() removeObjectForKey:key];
                        removed++;
                    }
                }
                [DYLDefaults() synchronize];
                DYLPostSettingsChanged(nil);
                DYLXAlert(weak, @"已清空",
                    [NSString stringWithFormat:@"删除 %ld 项，重启宿主后生效。",
                     (long)removed]);
            });
        });
    }
}
@end

#pragma mark - Settings search / catalog

/// title / key / group / kind(bool|action). Actions open module pages.
static NSArray<NSDictionary *> *DYLXCatalog(void) {
    static NSArray *catalog;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray *rows = [NSMutableArray array];
        void (^add)(NSString *, NSString *, NSString *) =
            ^(NSString *t, NSString *k, NSString *g) {
                [rows addObject:@{@"title": t, @"key": k, @"group": g,
                                  @"kind": @"bool"}];
            };
        // Existing DYLite switches (from DYLiteSettings.m groups).
        add(@"DySkin装扮", @"visual.skin", @"外观");
        add(@"液态玻璃", @"visual.glass", @"外观");
        add(@"Ins样式", @"visual.ins", @"外观");
        add(@"X样式", @"visual.x", @"外观");
        add(@"环绕收纳", @"visual.orbit", @"外观");
        add(@"隐藏点赞", @"visual.hideLike", @"外观");
        add(@"隐藏评论按钮", @"visual.hideComment", @"外观");
        add(@"隐藏分享", @"visual.hideShare", @"外观");
        add(@"隐藏收藏", @"visual.hideCollect", @"外观");
        add(@"隐藏音乐转盘", @"visual.hideMusic", @"外观");
        add(@"隐藏头像", @"visual.hideAvatar", @"外观");
        add(@"隐藏关注加号", @"visual.hideFollow", @"外观");
        add(@"下载视频", @"tool.download", @"工具");
        add(@"进度条常显", @"tool.progress", @"工具");
        add(@"两指双击清屏", @"tool.clearscreen", @"工具");
        add(@"在线音乐", @"tool.music", @"工具");
        add(@"直播录制", @"tool.liveRecord", @"工具");
        add(@"自动连播", @"tool.autoplay", @"工具");
        add(@"后台播放", @"tool.background", @"工具");
        add(@"自定义解析", @"tool.parser", @"工具");
        add(@"过滤广告", @"filter.ad", @"过滤");
        add(@"过滤直播", @"filter.live", @"过滤");
        add(@"过滤图文", @"filter.image", @"过滤");
        add(@"关键词过滤", @"filter.keywordOn", @"过滤");
        add(@"防撤回", @"chat.antirecall", @"社交");
        add(@"自动续火花", @"chat.autospark", @"社交");
        add(@"评论复制", @"comment.copy", @"社交");
        add(@"评论精确时间", @"comment.time", @"社交");
        add(@"福袋提醒", @"live.bag", @"直播");
        add(@"配置备份（基础）", @"service.backup", @"服务");
        add(@"反馈建议", @"service.feedback", @"服务");
        // This module.
        add(@"缓存清理", kCache, @"工具·扩展");
        add(@"清理时含 tmp", kCacheTmp, @"工具·扩展");
        add(@"完整备份与快照", kBackupPlus, @"工具·扩展");
        add(@"设置搜索", kSearch, @"工具·扩展");
        add(@"三指双击快捷入口", kQuickEntry, @"工具·扩展");
        add(@"悬浮快捷按钮", kQuickButton, @"工具·扩展");
        add(@"AI 评论草稿", kAI, @"工具·扩展");
        add(@"AI 本地模板", kAILocal, @"工具·扩展");
        add(@"账号工具", kAccount, @"工具·扩展");
        add(@"列表清理计划", kListPlan, @"工具·扩展");
        add(@"操作前再次确认", kConfirm, @"工具·扩展");
        add(@"静默提示", kQuiet, @"工具·扩展");
        add(@"存储占用", kStorage, @"工具·扩展");
        for (NSArray *a in @[@[@"打开缓存管理", @"action:cache"],
                             @[@"打开完整备份", @"action:backup"],
                             @[@"打开 AI 评论草稿", @"action:ai"],
                             @[@"打开账号工具", @"action:account"],
                             @[@"打开存储占用", @"action:storage"],
                             @[@"打开帮助", @"action:help"]])
            [rows addObject:@{@"title": a[0], @"key": a[1],
                              @"group": @"快捷动作", @"kind": @"action"}];
        catalog = rows;
    });
    return catalog;
}

@interface DYLXSearchVC : UITableViewController <UISearchResultsUpdating>
@end
@implementation DYLXSearchVC {
    NSArray<NSDictionary *> *_shown;
    UISearchController *_search;
}
- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        self.title = @"搜索设置";
        _shown = DYLXCatalog();
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    _search = [[UISearchController alloc] initWithSearchResultsController:nil];
    _search.searchResultsUpdater = self;
    _search.obscuresBackgroundDuringPresentation = NO;
    _search.searchBar.placeholder = @"搜功能名或开关 key";
    self.navigationItem.searchController = _search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;
}
- (void)updateSearchResultsForSearchController:(UISearchController *)sc {
    NSString *q = [sc.searchBar.text.lowercaseString
        stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceCharacterSet];
    if (!q.length) {
        _shown = DYLXCatalog();
    } else {
        NSMutableArray *out = [NSMutableArray array];
        for (NSDictionary *r in DYLXCatalog())
            if ([[(NSString *)r[@"title"] lowercaseString] containsString:q] ||
                [[(NSString *)r[@"key"] lowercaseString] containsString:q] ||
                [[(NSString *)r[@"group"] lowercaseString] containsString:q])
                [out addObject:r];
        _shown = out;
    }
    [self.tableView reloadData];
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return (NSInteger)_shown.count;
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"c"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                               reuseIdentifier:@"c"];
    NSDictionary *r = _shown[ip.row];
    cell.textLabel.text = r[@"title"];
    cell.detailTextLabel.text =
        [NSString stringWithFormat:@"%@ · %@", r[@"group"], r[@"key"]];
    if ([r[@"kind"] isEqualToString:@"bool"]) {
        UISwitch *sw = [[UISwitch alloc] init];
        sw.on = DYLBool(r[@"key"], NO);
        sw.tag = ip.row;
        [sw addTarget:self action:@selector(toggled:)
            forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        cell.accessoryType = UITableViewCellAccessoryNone;
    } else {
        cell.accessoryView = nil;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}
- (void)toggled:(UISwitch *)sw {
    NSDictionary *r = _shown[(NSUInteger)sw.tag];
    DYLSetBool(r[@"key"], sw.on);
    DYLPostSettingsChanged(r[@"key"]);
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *r = _shown[ip.row];
    if ([r[@"kind"] isEqualToString:@"bool"]) {
        UIPasteboard.generalPasteboard.string = r[@"key"];
        DYLXToast(@"已复制开关 key");
        return;
    }
    NSString *action = [r[@"key"] substringFromIndex:@"action:".length];
    if ([action isEqualToString:@"cache"]) DYLiteExtraToolsPresentCache();
    else if ([action isEqualToString:@"backup"]) DYLiteExtraToolsPresentBackup();
    else if ([action isEqualToString:@"ai"]) DYLiteExtraToolsPresentAIComment();
    else if ([action isEqualToString:@"account"]) DYLiteExtraToolsPresentAccount();
    else if ([action isEqualToString:@"storage"])
        DYLiteExtraToolsPresentStorage();
    else DYLiteExtraToolsPresentHelp();
}
@end

#pragma mark - AI comment drafts

static NSError *DYLXError(NSString *msg) {
    return [NSError errorWithDomain:@"DYLiteExtraTools" code:1
        userInfo:@{NSLocalizedDescriptionKey: msg}];
}

static NSString *DYLXLocalDraft(NSString *context) {
    NSString *snippet = [context stringByTrimmingCharactersInSet:
        NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (snippet.length > 24) snippet = [snippet substringToIndex:24];
    NSString *persona = DYLString(kAIPersona);
    NSArray *templates = @[
        @"这个角度挺有意思的，%@" ,
        @"看完了，%@" ,
        @"说得在理，%@" ,
    ];
    NSString *tail = snippet.length
        ? [NSString stringWithFormat:@"尤其是「%@」这块，深有同感。", snippet]
        : @"细节处理得很用心，值得慢慢看。";
    NSUInteger idx = (NSUInteger)(NSDate.date.timeIntervalSince1970) %
                     templates.count;
    NSString *draft = [NSString stringWithFormat:templates[idx], tail];
    if (persona.length)
        draft = [draft stringByAppendingFormat:@"（人设：%@）", persona];
    return [draft stringByAppendingString:@"\n—— 本地模板草稿，发送前请改成自己的话"];
}

void DYLiteExtraToolsGenerateAIDraft(
        NSString *context,
        void (^completion)(NSString * _Nullable, NSError * _Nullable)) {
    void (^done)(NSString *, NSError *) = ^(NSString *d, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(d, e);
        });
    };
    if (!DYLXOn(kAI)) {
        done(nil, DYLXError(@"AI 评论草稿未开启，先在工具面板打开开关。"));
        return;
    }
    NSString *ctx = [context stringByTrimmingCharactersInSet:
        NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!ctx.length) {
        done(nil, DYLXError(@"先粘贴或输入作品文案 / 评论上下文。"));
        return;
    }
    NSString *endpoint = [DYLString(kAIEndpoint)
        stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *model = [DYLString(kAIModel)
        stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *key = [DYLString(kAIKey)
        stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (DYLXOn(kAILocal) || !endpoint.length || !model.length || !key.length) {
        done(DYLXLocalDraft(ctx), nil);
        return;
    }
    NSString *urlString = endpoint;
    while ([urlString hasSuffix:@"/"])
        urlString = [urlString substringToIndex:urlString.length - 1];
    if (![urlString hasSuffix:@"/chat/completions"])
        urlString = [urlString stringByAppendingString:@"/chat/completions"];
    NSURL *url = [NSURL URLWithString:urlString];
    BOOL localHost = [url.host isEqualToString:@"localhost"] ||
                     [url.host isEqualToString:@"127.0.0.1"];
    if (!url || (![url.scheme isEqualToString:@"https"] && !localHost)) {
        done(nil, DYLXError(@"接口地址无效或不是 https，未发送。"));
        return;
    }
    NSString *persona = DYLString(kAIPersona);
    NSString *system = [NSString stringWithFormat:
        @"你帮用户拟一条抖音评论草稿。只输出草稿本身，一到两句，口语化，"
        @"不带话题标签，不冒充真人经历。%@",
        persona.length ? [NSString stringWithFormat:@"风格/人设：%@", persona]
                       : @""];
    NSDictionary *body = @{
        @"model": model,
        @"temperature": @(MIN(MAX(DYLDouble(kAITemp, 0.8), 0), 2)),
        @"messages": @[@{@"role": @"system", @"content": system},
                       @{@"role": @"user", @"content": ctx}],
    };
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 30;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setValue:[@"Bearer " stringByAppendingString:key]
        forHTTPHeaderField:@"Authorization"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body
                                                   options:0 error:nil];
    // Only the user-typed context + persona go to the user's own endpoint.
    // No host cookies/tokens, no request signing.
    [[[NSURLSession sharedSession] dataTaskWithRequest:req
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        if (err) { done(nil, err); return; }
        NSInteger code = [(NSHTTPURLResponse *)resp statusCode];
        id obj = data ? [NSJSONSerialization JSONObjectWithData:data
            options:0 error:nil] : nil;
        NSString *text = nil;
        if ([obj isKindOfClass:[NSDictionary class]]) {
            NSArray *choices = obj[@"choices"];
            if ([choices isKindOfClass:[NSArray class]] && choices.count) {
                NSDictionary *msg = choices.firstObject[@"message"];
                if ([msg isKindOfClass:[NSDictionary class]])
                    text = msg[@"content"];
            }
        }
        if (code >= 200 && code < 300 && [text isKindOfClass:[NSString class]]
                && text.length) {
            done([text stringByTrimmingCharactersInSet:
                  NSCharacterSet.whitespaceAndNewlineCharacterSet], nil);
        } else {
            done(nil, DYLXError([NSString stringWithFormat:
                @"接口返回异常（HTTP %ld），可改用本地模板。", (long)code]));
        }
    }] resume];
}

static NSArray<NSString *> *DYLXAIHistory(void) {
    NSString *json = DYLString(kAIHistory);
    if (!json.length) return @[];
    id obj = [NSJSONSerialization JSONObjectWithData:
        [json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    return [obj isKindOfClass:[NSArray class]] ? obj : @[];
}
static void DYLXAIHistoryAdd(NSString *draft) {
    NSMutableArray *h = [DYLXAIHistory() mutableCopy];
    [h insertObject:draft atIndex:0];
    while (h.count > 50) [h removeLastObject];
    NSData *d = [NSJSONSerialization dataWithJSONObject:h options:0 error:nil];
    if (d) DYLSetString(kAIHistory,
        [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding]);
}

@interface DYLXAIVC : UIViewController
@end
@implementation DYLXAIVC {
    UITextView *_context;
    UITextView *_result;
    UILabel *_status;
}
- (instancetype)init {
    if ((self = [super initWithNibName:nil bundle:nil]))
        self.title = @"AI 评论草稿";
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithImage:[UIImage systemImageNamed:@"gearshape"]
                style:UIBarButtonItemStylePlain
               target:self action:@selector(config)];
    UILabel *hint = [[UILabel alloc] init];
    hint.text = @"粘贴作品文案或评论上下文，生成草稿后复制、手动发送。"
                @"本工具不会自动发评论。";
    hint.font = [UIFont systemFontOfSize:13];
    hint.textColor = UIColor.secondaryLabelColor;
    hint.numberOfLines = 0;
    _context = [self textViewWithPlaceholder:@"作品文案 / 上下文"];
    _result = [self textViewWithPlaceholder:@"草稿会出现在这里，可直接改"];
    _status = [[UILabel alloc] init];
    _status.font = [UIFont systemFontOfSize:13];
    _status.textColor = UIColor.secondaryLabelColor;
    _status.numberOfLines = 0;
    [self refreshStatus];
    UIButton *gen = [self button:@"生成草稿" action:@selector(generate)];
    UIButton *copy = [self button:@"复制草稿" action:@selector(copyDraft)];
    UIButton *hist = [self button:@"历史草稿" action:@selector(showHistory)];
    UIStackView *row = [[UIStackView alloc]
        initWithArrangedSubviews:@[gen, copy, hist]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.distribution = UIStackViewDistributionFillEqually;
    row.spacing = 12;
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:
        @[hint, _context, row, _result, _status]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:safe.topAnchor constant:16],
        [stack.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [_context.heightAnchor constraintEqualToConstant:120],
        [_result.heightAnchor constraintEqualToConstant:120],
        [row.heightAnchor constraintEqualToConstant:44],
    ]];
}
- (UITextView *)textViewWithPlaceholder:(NSString *)ph {
    UITextView *tv = [[UITextView alloc] init];
    tv.font = [UIFont systemFontOfSize:15];
    tv.layer.borderWidth = 0.5;
    tv.layer.borderColor = UIColor.separatorColor.CGColor;
    tv.layer.cornerRadius = 10;
    tv.accessibilityLabel = ph;
    return tv;
}
- (UIButton *)button:(NSString *)title action:(SEL)sel {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:16
                                          weight:UIFontWeightSemibold];
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (void)refreshStatus {
    BOOL api = DYLString(kAIEndpoint).length && DYLString(kAIModel).length &&
               DYLString(kAIKey).length;
    _status.text = DYLXOn(kAILocal)
        ? @"当前：本地模板模式（离线，不联网）。"
        : (api ? [NSString stringWithFormat:@"当前：自填接口 %@ · 模型 %@",
                  DYLString(kAIEndpoint), DYLString(kAIModel)]
               : @"未配置接口/模型/Key，将用本地模板。点右上角齿轮配置。");
}
- (void)config {
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:@"AI 配置" message:@"Key 只保存在本机，"
        @"备份导出时自动剔除。接口需 OpenAI 兼容格式。"
        preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weak = self;
    NSArray *items = @[@[@"接口地址", kAIEndpoint, @"https://…/v1", @NO],
                       @[@"模型", kAIModel, @"模型名", @NO],
                       @[@"API Key", kAIKey, @"sk-…", @YES],
                       @[@"人设 / 风格", kAIPersona, @"如：幽默、简短", @NO]];
    for (NSArray *it in items) {
        [a addAction:[UIAlertAction actionWithTitle:it[0]
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
            DYLXEditString(weak, it[0], it[1], it[2], [it[3] boolValue],
                           ^{ [weak refreshStatus]; });
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:
        DYLXOn(kAILocal) ? @"关闭本地模板" : @"开启本地模板"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
        DYLSetBool(kAILocal, !DYLXOn(kAILocal));
        DYLPostSettingsChanged(kAILocal);
        [weak refreshStatus];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetMidX(self.view.bounds), 60, 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}
- (void)generate {
    [self.view endEditing:YES];
    _status.text = @"生成中…";
    __weak typeof(self) weak = self;
    DYLiteExtraToolsGenerateAIDraft(_context.text ?: @"",
        ^(NSString *draft, NSError *error) {
        __strong typeof(weak) self = weak;
        if (!self) return;
        if (draft) {
            self->_result.text = draft;
            DYLXAIHistoryAdd(draft);
            [self refreshStatus];
        } else {
            self->_status.text = error.localizedDescription;
        }
    });
}
- (void)copyDraft {
    NSString *text = [_result.text stringByTrimmingCharactersInSet:
        NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!text.length) { DYLXToast(@"还没有草稿"); return; }
    UIPasteboard.generalPasteboard.string = text;
    DYLXToast(@"草稿已复制，去评论区粘贴手动发送");
}
- (void)showHistory {
    NSArray *h = DYLXAIHistory();
    if (!h.count) { DYLXAlert(self, @"历史草稿", @"暂无记录。"); return; }
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:@"历史草稿（点按复制）" message:nil
        preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *draft in [h subarrayWithRange:
             NSMakeRange(0, MIN(h.count, (NSUInteger)8))]) {
        NSString *title = draft.length > 40
            ? [[draft substringToIndex:40] stringByAppendingString:@"…"]
            : draft;
        [a addAction:[UIAlertAction actionWithTitle:title
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
            UIPasteboard.generalPasteboard.string = draft;
            DYLXToast(@"已复制");
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetMidX(self.view.bounds),
                   CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}
@end

#pragma mark - Account tools / list plan / help

@interface DYLXAccountVC : UITableViewController
@end
@implementation DYLXAccountVC
- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped]))
        self.title = @"账号工具";
    return self;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 3; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return [@[@3, @3, @2][s] integerValue];
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return @[@"我的账号", @"隐私自查（宿主内手动设置）", @"说明"][s];
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    return s == 2 ? @"本工具不保存密码/验证码/Token，不读取 Cookie，"
                    @"不代登录、不代切换。账号切换请用抖音原生入口"
                    @"（长按底栏「我」或设置里的切换账号）。" : nil;
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"c"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                               reuseIdentifier:@"c"];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    NSArray *titles = @[@[@"账号备注", @"主页链接", @"复制主页链接"],
                        @[@"访客记录", @"浏览记录", @"私密账号"],
                        @[@"宿主与版本", @"清空备注与主页链接"]];
    cell.textLabel.text = titles[ip.section][ip.row];
    cell.detailTextLabel.text = nil;
    if (ip.section == 0 && ip.row == 0)
        cell.detailTextLabel.text = DYLString(kAcctNotes).length
            ? DYLString(kAcctNotes) : @"未填写（昵称/用途，勿填密码）";
    if (ip.section == 0 && ip.row == 1)
        cell.detailTextLabel.text = DYLString(kAcctHome) ?: @"未填写";
    if (ip.section == 2 && ip.row == 0)
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ %@",
            NSBundle.mainBundle.bundleIdentifier ?: @"?",
            NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"]
                ?: @"?"];
    return cell;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (!DYLXOn(kAccount)) {
        DYLXAlert(self, @"未开启", @"先在工具面板打开「账号工具」开关。");
        return;
    }
    __weak typeof(self) weak = self;
    if (ip.section == 0 && ip.row == 0) {
        DYLXEditString(self, @"账号备注", kAcctNotes,
                       @"昵称 / 用途（勿填密码）", NO,
                       ^{ [weak.tableView reloadData]; });
    } else if (ip.section == 0 && ip.row == 1) {
        DYLXEditString(self, @"主页链接", kAcctHome,
                       @"https://www.douyin.com/user/…", NO,
                       ^{ [weak.tableView reloadData]; });
    } else if (ip.section == 0 && ip.row == 2) {
        NSString *home = DYLString(kAcctHome);
        if (home.length) {
            UIPasteboard.generalPasteboard.string = home;
            DYLXToast(@"主页链接已复制");
        } else DYLXToast(@"先填写主页链接");
    } else if (ip.section == 1) {
        NSArray *guides = @[
            @"抖音设置 → 隐私设置 → 访客记录：按需关闭。"
            @"本工具不代改宿主隐私开关。",
            @"抖音设置 → 隐私设置 / 浏览记录：按需关闭或清除。"
            @"本工具不代改宿主隐私开关。",
            @"抖音设置 → 隐私设置 → 私密账号：开启后仅粉丝可见。"
            @"本工具不代改宿主隐私开关。"];
        DYLXAlert(self, @"在抖音里手动设置", guides[ip.row]);
    } else if (ip.section == 2 && ip.row == 1) {
        DYLXConfirm(self, @"清空备注与主页链接？", nil, YES, ^{
            DYLSetString(kAcctNotes, nil);
            DYLSetString(kAcctHome, nil);
            [weak.tableView reloadData];
        });
    }
}
@end

@interface DYLXListPlanVC : UITableViewController
@end
@implementation DYLXListPlanVC {
    NSMutableDictionary *_plan;
}
- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        self.title = @"列表清理计划";
        NSString *json = DYLString(kListPlanJSON);
        id obj = json.length ? [NSJSONSerialization JSONObjectWithData:
            [json dataUsingEncoding:NSUTF8StringEncoding] options:0
            error:nil] : nil;
        _plan = [obj isKindOfClass:[NSDictionary class]]
            ? [obj mutableCopy] : [NSMutableDictionary dictionary];
    }
    return self;
}
- (NSArray<NSString *> *)categories {
    return @[@"作品", @"关注", @"喜欢", @"收藏", @"浏览历史", @"搜索历史"];
}
- (void)save {
    NSData *d = [NSJSONSerialization dataWithJSONObject:_plan
                                                options:0 error:nil];
    if (d) DYLSetString(kListPlanJSON,
        [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding]);
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 2; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return s == 0 ? (NSInteger)self.categories.count : 2;
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return s == 0 ? @"想清理的列表（只做计划）" : @"计划";
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    return s == 1 ? @"这里只记录计划，不执行删除。实际清理请在抖音对应"
                    @"列表里手动操作，或用已有的 batch.clear 计划清理。" : nil;
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"c"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                               reuseIdentifier:@"c"];
    if (ip.section == 0) {
        NSString *cat = self.categories[ip.row];
        cell.textLabel.text = cat;
        cell.accessoryType = [_plan[cat] boolValue]
            ? UITableViewCellAccessoryCheckmark
            : UITableViewCellAccessoryNone;
    } else {
        cell.textLabel.text = @[@"复制计划", @"清空计划"][ip.row];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (!DYLXOn(kListPlan)) {
        DYLXAlert(self, @"未开启", @"先在工具面板打开「列表清理计划」开关。");
        return;
    }
    if (ip.section == 0) {
        NSString *cat = self.categories[ip.row];
        _plan[cat] = @(![_plan[cat] boolValue]);
        [self save];
        [tv reloadData];
    } else if (ip.row == 0) {
        NSMutableArray *picked = [NSMutableArray array];
        for (NSString *cat in self.categories)
            if ([_plan[cat] boolValue]) [picked addObject:cat];
        UIPasteboard.generalPasteboard.string = picked.count
            ? [NSString stringWithFormat:@"清理计划：%@",
               [picked componentsJoinedByString:@"、"]]
            : @"清理计划：（未选择）";
        DYLXToast(@"计划已复制");
    } else {
        [_plan removeAllObjects];
        [self save];
        [tv reloadData];
    }
}
@end

@interface DYLXHelpVC : UIViewController
@end
@implementation DYLXHelpVC
- (instancetype)init {
    if ((self = [super initWithNibName:nil bundle:nil]))
        self.title = @"工具帮助 / 关于";
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    UITextView *tv = [[UITextView alloc] initWithFrame:self.view.bounds];
    tv.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tv.editable = NO;
    tv.font = [UIFont systemFontOfSize:15];
    tv.textContainerInset = UIEdgeInsetsMake(16, 16, 16, 16);
    tv.text =
        @"DYLite 工具 / 服务 / 账号（扩展模块）\n\n"
        @"· 缓存清理：看分类占用，手动或按容量/天数自动清理，"
        @"只动 Caches（可选 tmp）。\n"
        @"· 完整备份：导出全部开关与记录、本地快照、恢复、清空配置；"
        @"密钥与授权状态永不导出。\n"
        @"· 设置搜索：按功能名或 key 搜全部开关，就地开关。\n"
        @"· 快捷入口：三指双击或悬浮按钮打开工具面板"
        @"（原有三指长按打开设置不受影响）。\n"
        @"· AI 评论草稿：自填接口/模型/Key 或本地模板，"
        @"只生成草稿，复制后手动发送，不自动发评论。\n"
        @"· 账号工具：备注、主页链接、隐私自查指引；"
        @"不存密码/Token，不代登录、不代切换。\n"
        @"· 列表清理计划：只记录想清理的列表，不执行删除。\n"
        @"· 存储占用：只读统计沙盒各目录大小。\n\n"
        @"全部开关默认关闭，在工具面板逐项开启，改开关即时生效"
        @"（个别宿主功能仍需重启）。\n"
        @"使用前请先做一份完整备份快照。";
    [self.view addSubview:tv];
}
@end

#pragma mark - Tools panel

@interface DYLXPanelVC : UITableViewController
@end
@implementation DYLXPanelVC
- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped]))
        self.title = @"工具 / 服务 / 账号";
    return self;
}
- (NSArray<NSArray *> *)switchRows {
    return @[@[@"缓存清理", kCache], @[@"完整备份与快照", kBackupPlus],
             @[@"设置搜索", kSearch], @[@"三指双击快捷入口", kQuickEntry],
             @[@"悬浮快捷按钮", kQuickButton], @[@"AI 评论草稿", kAI],
             @[@"账号工具", kAccount], @[@"列表清理计划", kListPlan],
             @[@"存储占用", kStorage], @[@"操作前再次确认", kConfirm],
             @[@"静默提示", kQuiet]];
}
- (NSArray<NSString *> *)actionRows {
    return @[@"缓存管理", @"完整备份与还原", @"搜索设置", @"AI 评论草稿",
             @"账号工具", @"列表清理计划", @"存储占用", @"帮助 / 关于"];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 2; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return s == 0 ? (NSInteger)self.switchRows.count
                  : (NSInteger)self.actionRows.count;
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return s == 0 ? @"开关（默认关）" : @"打开";
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"c"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                               reuseIdentifier:@"c"];
    if (ip.section == 0) {
        NSArray *row = self.switchRows[ip.row];
        cell.textLabel.text = row[0];
        UISwitch *sw = [[UISwitch alloc] init];
        sw.on = DYLBool(row[1], NO);
        sw.tag = ip.row;
        [sw addTarget:self action:@selector(toggled:)
            forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        cell.accessoryType = UITableViewCellAccessoryNone;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else {
        cell.textLabel.text = self.actionRows[ip.row];
        cell.accessoryView = nil;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    }
    return cell;
}
- (void)toggled:(UISwitch *)sw {
    NSString *key = self.switchRows[(NSUInteger)sw.tag][1];
    DYLSetBool(key, sw.on);
    DYLPostSettingsChanged(key);
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section != 1) return;
    void (^open)(void) = ^{
        switch (ip.row) {
            case 0: DYLiteExtraToolsPresentCache(); break;
            case 1: DYLiteExtraToolsPresentBackup(); break;
            case 2: DYLiteExtraToolsPresentSearch(); break;
            case 3: DYLiteExtraToolsPresentAIComment(); break;
            case 4: DYLiteExtraToolsPresentAccount(); break;
            case 5: DYLXPresent([[DYLXListPlanVC alloc] init]); break;
            case 6: DYLiteExtraToolsPresentStorage(); break;
            default: DYLiteExtraToolsPresentHelp(); break;
        }
    };
    if (DYLXOn(kConfirm))
        DYLXConfirm(self, self.actionRows[ip.row], @"打开该工具？", NO, open);
    else open();
}
@end

void DYLiteExtraToolsPresentPanel(void) {
    DYLXPresent([[DYLXPanelVC alloc] init]);
}
void DYLiteExtraToolsPresentCache(void) {
    DYLXPresent([[DYLXCacheVC alloc] init]);
}
void DYLiteExtraToolsPresentBackup(void) {
    DYLXPresent([[DYLXBackupVC alloc] init]);
}
void DYLiteExtraToolsPresentSearch(void) {
    if (!DYLXOn(kSearch)) {
        DYLXToast(@"设置搜索未开启，先在工具面板打开开关");
        DYLiteExtraToolsPresentPanel();
        return;
    }
    DYLXPresent([[DYLXSearchVC alloc] init]);
}
void DYLiteExtraToolsPresentStorage(void) {
    if (!DYLBool(kStorage, NO)) {
        DYLXToast(@"存储占用未开启，先在工具面板打开开关");
        // Already on the panel (its own action row): stay put, the
        // switch is right there -- don't stack a second panel.
        if (![DYLTopVC() isKindOfClass:[DYLXPanelVC class]])
            DYLiteExtraToolsPresentPanel();
        return;
    }
    DYLXPresent([[DYLXStorageVC alloc] init]);
}
void DYLiteExtraToolsPresentAIComment(void) {
    DYLXPresent([[DYLXAIVC alloc] init]);
}
void DYLiteExtraToolsPresentAccount(void) {
    DYLXPresent([[DYLXAccountVC alloc] init]);
}
void DYLiteExtraToolsPresentHelp(void) {
    DYLXPresent([[DYLXHelpVC alloc] init]);
}

#pragma mark - Quick entry (gesture + floating button)

@interface DYLXQuickTarget : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)refresh;
@end

@implementation DYLXQuickTarget {
    UIButton *_button;
    BOOL _buttonHiddenThisSession;
}
+ (instancetype)shared {
    static DYLXQuickTarget *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[self alloc] init]; });
    return shared;
}
- (NSArray<UIWindow *> *)windows {
    NSMutableArray *out = [NSMutableArray array];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in [(UIWindowScene *)scene windows])
            if (!w.hidden) [out addObject:w];
    }
    return out;
}
- (void)refresh {
    dispatch_async(dispatch_get_main_queue(), ^{
        static const void *kGestureKey = &kGestureKey;
        for (UIWindow *window in [self windows]) {
            UITapGestureRecognizer *g =
                objc_getAssociatedObject(window, kGestureKey);
            if (DYLXOn(kQuickEntry) && !g) {
                g = [[UITapGestureRecognizer alloc] initWithTarget:self
                    action:@selector(threeFingerDoubleTap:)];
                g.numberOfTouchesRequired = 3;
                g.numberOfTapsRequired = 2;
                g.cancelsTouchesInView = NO;
                g.delaysTouchesEnded = NO;
                g.delegate = self;
                [window addGestureRecognizer:g];
                objc_setAssociatedObject(window, kGestureKey, g,
                    OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            } else if (!DYLXOn(kQuickEntry) && g) {
                [window removeGestureRecognizer:g];
                objc_setAssociatedObject(window, kGestureKey, nil,
                    OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        [self refreshButton];
    });
}
- (void)threeFingerDoubleTap:(UITapGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateRecognized && DYLXOn(kQuickEntry))
        DYLiteExtraToolsPresentPanel();
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g
    shouldRecognizeSimultaneouslyWithGestureRecognizer:
        (UIGestureRecognizer *)other {
    return YES;
}
- (void)refreshButton {
    if (!DYLXOn(kQuickButton) || _buttonHiddenThisSession) {
        [_button removeFromSuperview];
        _button = nil;
        return;
    }
    UIWindow *window = [self windows].firstObject;
    if (!window) return;
    if (!_button) {
        _button = [UIButton buttonWithType:UIButtonTypeSystem];
        [_button setImage:[UIImage systemImageNamed:@"wrench.and.screwdriver"]
                 forState:UIControlStateNormal];
        _button.backgroundColor =
            [UIColor.secondarySystemBackgroundColor colorWithAlphaComponent:0.9];
        _button.layer.cornerRadius = 24;
        _button.layer.shadowOpacity = 0.25;
        _button.layer.shadowRadius = 6;
        _button.frame = CGRectMake(window.bounds.size.width - 64,
                                   window.bounds.size.height * 0.55, 48, 48);
        [_button addTarget:self action:@selector(buttonTapped)
          forControlEvents:UIControlEventTouchUpInside];
        [_button addGestureRecognizer:[[UIPanGestureRecognizer alloc]
            initWithTarget:self action:@selector(buttonPanned:)]];
        UILongPressGestureRecognizer *hide =
            [[UILongPressGestureRecognizer alloc] initWithTarget:self
                action:@selector(buttonLongPressed:)];
        [_button addGestureRecognizer:hide];
    }
    if (_button.superview != window) {
        [_button removeFromSuperview];
        [window addSubview:_button];
    }
    [window bringSubviewToFront:_button];
}
- (void)buttonTapped { DYLiteExtraToolsPresentPanel(); }
- (void)buttonPanned:(UIPanGestureRecognizer *)pan {
    CGPoint t = [pan translationInView:_button.superview];
    _button.center = CGPointMake(_button.center.x + t.x,
                                 _button.center.y + t.y);
    [pan setTranslation:CGPointZero inView:_button.superview];
}
- (void)buttonLongPressed:(UIGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    _buttonHiddenThisSession = YES; // session only; switch stays on
    [self refreshButton];
    DYLXToast(@"悬浮按钮已隐藏（本次运行）");
}
@end

#pragma mark - Install

void DYLiteExtraToolsInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [[NSNotificationCenter defaultCenter] addObserverForName:
            DYLiteSettingsChangedNotification object:nil
            queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *note) {
                [[DYLXQuickTarget shared] refresh];
            }];
        [[NSNotificationCenter defaultCenter] addObserverForName:
            UIApplicationDidBecomeActiveNotification object:nil
            queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *note) {
                [[DYLXQuickTarget shared] refresh];
                if (DYLXOn(kCache)) {
                    dispatch_async(dispatch_get_global_queue(
                                       QOS_CLASS_UTILITY, 0), ^{
                        DYLiteExtraToolsRunAutoCacheClean();
                    });
                }
            }];
    });
    [[DYLXQuickTarget shared] refresh];
    if (DYLXOn(kCache)) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            DYLiteExtraToolsRunAutoCacheClean();
        });
    }
}
