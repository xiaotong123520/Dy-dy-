// DYLiteGapMedia.m — gap-fill 4/10 download/media/tools. See header.
// Self-written; depends only on DYLiteCore helpers. ARC.

#import "DYLiteGapMedia.h"
#import "DYLiteCore.h"
#import <Photos/Photos.h>
#import <objc/runtime.h>
#import <stdint.h> // uint8_t/uint16_t/uint32_t/uint64_t
#import <string.h> // memcpy

static NSString *const kPaste   = @"gap.media.pasteParse";
static NSString *const kSelect  = @"gap.media.selectiveSave";
static NSString *const kQueue   = @"gap.media.queue";
static NSString *const kHistory = @"gap.media.history";
static NSString *const kExport  = @"gap.media.exportFiles";
static NSString *const kRename  = @"gap.media.shareRename";
static NSString *const kShareTx = @"gap.media.shareText";
static NSString *const kCaption = @"gap.media.captionSearch";
static NSString *const kZip     = @"gap.media.backupZip";
static NSString *const kDedupe  = @"gap.media.dedupe";
static NSString *const kLimits  = @"gap.media.limits";
static NSString *const kDest    = @"gap.media.destination";

static BOOL GMOn(NSString *k) { return DYLBool(k, NO); }
static void GMNeedOn(NSString *what) {
    DYLToast([NSString stringWithFormat:@"先在 Gap 媒体面板打开「%@」", what]);
}
static UIViewController *GMTop(void) { return DYLTopVC(); }

static NSString *GMHash(NSString *s) { // FNV-1a, dedupe identity only
    uint64_t h = 1469598103934665603ULL;
    for (NSUInteger i = 0; i < s.length; i++) {
        h ^= [s characterAtIndex:i]; h *= 1099511628211ULL;
    }
    return [NSString stringWithFormat:@"%016llx", (unsigned long long)h];
}
static NSArray *GMJSONList(NSString *key) {
    NSString *j = DYLString(key);
    if (!j.length) return @[];
    id v = [NSJSONSerialization JSONObjectWithData:
        [j dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    return [v isKindOfClass:NSArray.class] ? v : @[];
}
static void GMStoreList(NSString *key, NSArray *list, NSUInteger cap) {
    NSArray *trim = list.count > cap
        ? [list subarrayWithRange:NSMakeRange(0, cap)] : list;
    NSData *d = [NSJSONSerialization dataWithJSONObject:trim options:0 error:nil];
    if (d) DYLSetString(key, [[NSString alloc] initWithData:d
                                                   encoding:NSUTF8StringEncoding]);
}
static NSString *GMKind(NSURL *url, NSString *mime) {
    NSString *e = url.pathExtension.lowercaseString;
    if ([@[@"mp4",@"mov",@"m4v",@"webm"] containsObject:e] ||
        [mime hasPrefix:@"video/"]) return @"video";
    if ([@[@"jpg",@"jpeg",@"png",@"webp",@"gif",@"heic"] containsObject:e] ||
        [mime hasPrefix:@"image/"]) return @"image";
    if ([@[@"mp3",@"m4a",@"aac",@"wav",@"flac",@"ogg"] containsObject:e] ||
        [mime hasPrefix:@"audio/"]) return @"audio";
    return @"file";
}
static NSString *GMExt(NSURL *url, NSString *kind, NSString *mime) {
    NSString *e = url.pathExtension.lowercaseString;
    if (e.length && e.length <= 5) return e;
    if ([mime containsString:@"mp4"]) return @"mp4";
    if ([mime containsString:@"jpeg"]) return @"jpg";
    if ([mime containsString:@"png"]) return @"png";
    if ([mime containsString:@"mpeg"]) return @"mp3";
    return [kind isEqualToString:@"video"] ? @"mp4"
         : [kind isEqualToString:@"image"] ? @"jpg"
         : [kind isEqualToString:@"audio"] ? @"m4a" : @"bin";
}
static NSString *GMSafeName(NSString *s) {
    NSCharacterSet *bad = [NSCharacterSet
        characterSetWithCharactersInString:@"/\\:*?\"<>|\n\r\t"];
    NSString *r = [[s componentsSeparatedByCharactersInSet:bad]
                   componentsJoinedByString:@"_"];
    return r.length > 60 ? [r substringToIndex:60] : r;
}
static NSString *GMFileName(NSString *title, NSUInteger idx, NSString *ext) {
    NSString *tpl = GMOn(kDest) ? DYLString(@"gap.media.fileNameTemplate") : nil;
    if (!tpl.length) tpl = @"{title}-{index}";
    NSDateFormatter *f = [NSDateFormatter new];
    f.dateFormat = @"yyyyMMdd-HHmmss";
    NSString *n = [[[[tpl stringByReplacingOccurrencesOfString:@"{date}"
        withString:[f stringFromDate:NSDate.date]]
        stringByReplacingOccurrencesOfString:@"{title}"
        withString:GMSafeName(title.length ? title : @"media")]
        stringByReplacingOccurrencesOfString:@"{index}"
        withString:[NSString stringWithFormat:@"%lu", (unsigned long)idx]]
        stringByReplacingOccurrencesOfString:@"{ext}" withString:ext];
    n = GMSafeName(n);
    if (![n.pathExtension isEqualToString:ext])
        n = [n stringByAppendingPathExtension:ext];
    return n.length ? n : [@"media" stringByAppendingPathExtension:ext];
}
static NSString *GMDir(void) {
    NSString *d = [NSSearchPathForDirectoriesInDomains(
        NSDocumentDirectory, NSUserDomainMask, YES).firstObject
        stringByAppendingPathComponent:@"GapMedia"];
    [NSFileManager.defaultManager createDirectoryAtPath:d
        withIntermediateDirectories:YES attributes:nil error:nil];
    return d;
}

#pragma mark - history / dedupe records

static void GMRecordHistory(NSDictionary *entry) {
    if (!GMOn(kHistory)) return;
    NSMutableArray *l = [GMJSONList(@"gap.media.historyLog") mutableCopy];
    [l insertObject:entry atIndex:0];
    GMStoreList(@"gap.media.historyLog", l, 100);
}
static BOOL GMSeen(NSString *url) {
    return [GMJSONList(@"gap.media.seenLog") containsObject:GMHash(url)];
}
static void GMMarkSeen(NSString *url) {
    NSMutableArray *l = [GMJSONList(@"gap.media.seenLog") mutableCopy];
    NSString *h = GMHash(url);
    if (![l containsObject:h]) { [l insertObject:h atIndex:0];
        GMStoreList(@"gap.media.seenLog", l, 500); }
}

#pragma mark - download queue

@interface GMJob : NSObject
@property (nonatomic, copy) NSString *url, *title, *state, *path, *error;
@property (nonatomic, assign) double progress;
@property (nonatomic, strong) NSURLSessionDownloadTask *task;
@property (nonatomic, strong) NSData *resumeData;
@property (nonatomic, assign) BOOL force; // history re-download bypasses dedupe
@end
@implementation GMJob @end

@interface GMEngine : NSObject <NSURLSessionDownloadDelegate>
@property (nonatomic, strong) NSMutableArray<GMJob *> *jobs;
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, copy) void (^changed)(void);
+ (instancetype)shared;
- (void)enqueueURLs:(NSArray<NSString *> *)urls title:(NSString *)title
              force:(BOOL)force;
- (void)pump;
@end

@implementation GMEngine
+ (instancetype)shared {
    static GMEngine *s; static dispatch_once_t t;
    dispatch_once(&t, ^{ s = [GMEngine new]; s.jobs = [NSMutableArray array]; });
    return s;
}
- (NSURLSession *)session {
    if (!_session) {
        NSURLSessionConfiguration *c =
            NSURLSessionConfiguration.ephemeralSessionConfiguration;
        c.allowsCellularAccess = !(GMOn(kLimits)); // limits = Wi-Fi only
        c.timeoutIntervalForRequest = 60;
        _session = [NSURLSession sessionWithConfiguration:c delegate:self
                                            delegateQueue:NSOperationQueue.mainQueue];
    }
    return _session;
}
- (void)notify { if (self.changed) self.changed(); }
- (void)enqueueURLs:(NSArray<NSString *> *)urls title:(NSString *)title
              force:(BOOL)force {
    NSUInteger added = 0, skipped = 0;
    for (NSString *u in urls) {
        if (![NSURL URLWithString:u]) continue;
        BOOL dup = NO;
        for (GMJob *j in self.jobs)
            if ([j.url isEqualToString:u] &&
                [@[@"waiting",@"active",@"paused"] containsObject:j.state])
                dup = YES;
        if (dup || (!force && GMOn(kDedupe) && GMSeen(u))) { skipped++; continue; }
        GMJob *j = [GMJob new];
        j.url = u; j.title = title ?: @""; j.state = @"waiting"; j.force = force;
        [self.jobs addObject:j]; added++;
    }
    DYLToast(skipped
        ? [NSString stringWithFormat:@"已加入 %lu 项，跳过重复 %lu 项",
           (unsigned long)added, (unsigned long)skipped]
        : [NSString stringWithFormat:@"已加入下载队列 %lu 项",
           (unsigned long)added]);
    [self notify]; [self pump];
}
- (void)pump {
    for (GMJob *j in self.jobs) if ([j.state isEqualToString:@"active"]) return;
    for (GMJob *j in self.jobs) if ([j.state isEqualToString:@"waiting"]) {
        j.state = @"active"; j.error = nil;
        NSURLRequest *req = [NSURLRequest requestWithURL:
            [NSURL URLWithString:j.url]];
        j.task = j.resumeData
            ? [self.session downloadTaskWithResumeData:j.resumeData]
            : [self.session downloadTaskWithRequest:req];
        j.resumeData = nil;
        j.task.taskDescription = [NSString stringWithFormat:@"%lu",
            (unsigned long)[self.jobs indexOfObject:j]];
        [j.task resume];
        [self notify];
        return; // serial queue: one at a time
    }
}
- (GMJob *)jobForTask:(NSURLSessionTask *)task {
    NSInteger i = task.taskDescription.integerValue;
    return (i >= 0 && i < (NSInteger)self.jobs.count) ? self.jobs[i] : nil;
}
- (void)URLSession:(NSURLSession *)s downloadTask:(NSURLSessionDownloadTask *)t
      didWriteData:(int64_t)w totalBytesWritten:(int64_t)done
 totalBytesExpectedToWrite:(int64_t)total {
    GMJob *j = [self jobForTask:t]; if (!j) return;
    double capMB = GMOn(kLimits) ? DYLDouble(@"gap.media.maxMB", 0) : 0;
    if (capMB > 0 && total > 0 && total > capMB * 1024 * 1024) {
        j.error = [NSString stringWithFormat:@"超过大小上限 %.0f MB", capMB];
        [t cancel]; return;
    }
    j.progress = total > 0 ? (double)done / total : 0;
    [self notify];
}
- (void)URLSession:(NSURLSession *)s downloadTask:(NSURLSessionDownloadTask *)t
didFinishDownloadingToURL:(NSURL *)loc {
    GMJob *j = [self jobForTask:t]; if (!j) return;
    NSString *mime = t.response.MIMEType ?: @"";
    NSURL *src = [NSURL URLWithString:j.url];
    NSString *kind = GMKind(src, mime);
    NSString *name = GMFileName(j.title,
        [self.jobs indexOfObject:j] + 1, GMExt(src, kind, mime));
    NSString *dest = [GMDir() stringByAppendingPathComponent:name];
    [NSFileManager.defaultManager removeItemAtPath:dest error:nil];
    NSError *err = nil;
    if (![NSFileManager.defaultManager copyItemAtPath:loc.path
                                               toPath:dest error:&err]) {
        j.state = @"failed"; j.error = err.localizedDescription;
        [self notify]; [self pump]; return;
    }
    j.path = dest;
    BOOL toAlbum = !GMOn(kExport) &&
        ([kind isEqualToString:@"video"] || [kind isEqualToString:@"image"]);
    void (^finish)(BOOL, NSString *) = ^(BOOL ok, NSString *note) {
        j.state = ok ? @"done" : @"failed"; j.error = note; j.progress = 1;
        if (ok) GMMarkSeen(j.url);
        GMRecordHistory(@{@"url": j.url, @"title": j.title ?: @"",
            @"kind": kind, @"state": j.state, @"path": dest,
            @"time": @((long long)NSDate.date.timeIntervalSince1970)});
        DYLToast(ok ? [NSString stringWithFormat:@"已保存 %@（%@）", name,
                       toAlbum ? @"相册" : @"文件"]
                    : [NSString stringWithFormat:@"保存失败：%@", note ?: @""]);
        [self notify]; [self pump];
    };
    if (!toAlbum) { finish(YES, nil); return; }
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly
        handler:^(PHAuthorizationStatus st) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (st != PHAuthorizationStatusAuthorized &&
                st != PHAuthorizationStatusLimited) {
                finish(NO, @"相册权限未授予，文件已留在 GapMedia"); return;
            }
            NSString *album = GMOn(kDest)
                ? DYLString(@"gap.media.albumName") : nil;
            [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
                PHAssetCreationRequest *r = [kind isEqualToString:@"video"]
                    ? [PHAssetCreationRequest
                       creationRequestForAssetFromVideoAtFileURL:
                       [NSURL fileURLWithPath:dest]]
                    : [PHAssetCreationRequest
                       creationRequestForAssetFromImageAtFileURL:
                       [NSURL fileURLWithPath:dest]];
                if (album.length && r.placeholderForCreatedAsset) {
                    PHFetchResult *found = [PHAssetCollection
                        fetchAssetCollectionsWithType:PHAssetCollectionTypeAlbum
                        subtype:PHAssetCollectionSubtypeAny options:nil];
                    PHAssetCollection *target = nil;
                    for (PHAssetCollection *c in found)
                        if ([c.localizedTitle isEqualToString:album]) target = c;
                    PHAssetCollectionChangeRequest *cr = target
                        ? [PHAssetCollectionChangeRequest
                           changeRequestForAssetCollection:target]
                        : [PHAssetCollectionChangeRequest
                           creationRequestForAssetCollectionWithTitle:album];
                    [cr addAssets:@[r.placeholderForCreatedAsset]];
                }
            } completionHandler:^(BOOL ok, NSError *e) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    finish(ok, e.localizedDescription);
                });
            }];
        });
    }];
}
- (void)URLSession:(NSURLSession *)s task:(NSURLSessionTask *)t
didCompleteWithError:(NSError *)err {
    if (!err) return;
    GMJob *j = [self jobForTask:t]; if (!j) return;
    if ([j.state isEqualToString:@"paused"] ||
        [j.state isEqualToString:@"cancelled"]) { [self notify]; [self pump]; return; }
    j.state = @"failed";
    j.error = j.error ?: err.localizedDescription;
    GMRecordHistory(@{@"url": j.url, @"title": j.title ?: @"",
        @"kind": GMKind([NSURL URLWithString:j.url], @""),
        @"state": @"failed", @"path": @"",
        @"time": @((long long)NSDate.date.timeIntervalSince1970)});
    DYLToast([NSString stringWithFormat:@"下载失败：%@", j.error]);
    [self notify]; [self pump];
}
@end

#pragma mark - paste parse

static NSString *sLastTitle, *sLastAuthor, *sLastURL;

static NSString *GMExtractURL(NSString *text) {
    if (!text.length) return nil;
    NSRegularExpression *re = [NSRegularExpression
        regularExpressionWithPattern:@"https?://[^\\s，。；、\"'<>）)]+"
        options:0 error:nil];
    NSTextCheckingResult *m = [re firstMatchInString:text options:0
        range:NSMakeRange(0, text.length)];
    return m ? [text substringWithRange:m.range] : nil;
}
static BOOL GMIsMediaURL(NSString *u) {
    NSString *e = [NSURL URLWithString:u].pathExtension.lowercaseString;
    return [@[@"mp4",@"mov",@"m4v",@"jpg",@"jpeg",@"png",@"webp",@"gif",
              @"heic",@"mp3",@"m4a",@"aac",@"wav",@"flac"]
            containsObject:e];
}
static void GMCollectMedia(id node, NSMutableArray<NSString *> *out,
                           NSMutableDictionary *meta, int depth) {
    if (depth > 8 || out.count >= 100) return;
    if ([node isKindOfClass:NSString.class]) {
        NSString *u = GMExtractURL(node);
        if (u && GMIsMediaURL(u) && ![out containsObject:u]) [out addObject:u];
    } else if ([node isKindOfClass:NSArray.class]) {
        for (id v in node) GMCollectMedia(v, out, meta, depth + 1);
    } else if ([node isKindOfClass:NSDictionary.class]) {
        for (NSString *k in node) {
            id v = node[k];
            NSString *lk = k.lowercaseString;
            if ([v isKindOfClass:NSString.class] && [(NSString *)v length]) {
                if (!meta[@"title"] &&
                    [@[@"title",@"desc",@"caption"] containsObject:lk])
                    meta[@"title"] = v;
                if (!meta[@"author"] &&
                    [@[@"author",@"nickname",@"author_name"] containsObject:lk])
                    meta[@"author"] = v;
            }
            GMCollectMedia(v, out, meta, depth + 1);
        }
    }
}

@interface GMSelectVC : UITableViewController
@property (nonatomic, strong) NSArray<NSString *> *urls;
@property (nonatomic, copy) NSString *workTitle;
@property (nonatomic, strong) NSMutableSet<NSNumber *> *picked;
@end
@implementation GMSelectVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"勾选要保存的媒体";
    self.picked = [NSMutableSet set];
    for (NSUInteger i = 0; i < self.urls.count; i++)
        [self.picked addObject:@(i)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"保存所选" style:UIBarButtonItemStyleDone
        target:self action:@selector(save)];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
        target:self action:@selector(close)];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)save {
    NSMutableArray *sel = [NSMutableArray array];
    for (NSUInteger i = 0; i < self.urls.count; i++)
        if ([self.picked containsObject:@(i)]) [sel addObject:self.urls[i]];
    [self close];
    if (sel.count) [GMEngine.shared enqueueURLs:sel
                                          title:self.workTitle force:NO];
    else DYLToast(@"未勾选任何媒体");
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    return self.urls.count;
}
- (UITableViewCell *)tableView:(UITableView *)t
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"c"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                               reuseIdentifier:@"c"];
    NSString *u = self.urls[ip.row];
    c.textLabel.text = [NSString stringWithFormat:@"%lu. %@",
        (unsigned long)ip.row + 1,
        GMKind([NSURL URLWithString:u], @"")];
    c.detailTextLabel.text = u;
    c.detailTextLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    c.accessoryType = [self.picked containsObject:@(ip.row)]
        ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    if ([self.picked containsObject:@(ip.row)])
        [self.picked removeObject:@(ip.row)];
    else [self.picked addObject:@(ip.row)];
    [t reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
}
@end

static void GMPresentURLs(NSArray<NSString *> *urls, NSString *title) {
    if (!urls.count) { DYLToast(@"未解析到可下载的媒体地址"); return; }
    if (GMOn(kSelect)) {
        GMSelectVC *vc = [GMSelectVC new];
        vc.urls = urls; vc.workTitle = title;
        [GMTop() presentViewController:
            [[UINavigationController alloc] initWithRootViewController:vc]
                              animated:YES completion:nil];
    } else {
        [GMEngine.shared enqueueURLs:urls title:title force:NO];
    }
}
static void GMPasteParse(NSString *text) {
    if (!GMOn(kPaste)) { GMNeedOn(@"粘贴解析"); return; }
    if (!GMOn(kQueue)) { GMNeedOn(@"下载队列"); return; }
    NSString *url = GMExtractURL(text);
    if (!url) { DYLToast(@"剪贴板/输入里没有链接"); return; }
    sLastURL = url;
    if (GMIsMediaURL(url)) { GMPresentURLs(@[url], @"media"); return; }
    NSString *tpl = DYLString(@"tool.parserURL");
    if (![tpl containsString:@"{url}"]) {
        DYLToast(@"该链接不是媒体直链，且未配置解析模板（tool.parserURL）");
        return;
    }
    NSString *api = [tpl stringByReplacingOccurrencesOfString:@"{url}"
        withString:[url stringByAddingPercentEncodingWithAllowedCharacters:
                    NSCharacterSet.URLQueryAllowedCharacterSet]];
    NSURL *apiURL = [NSURL URLWithString:api];
    if (!apiURL) { DYLToast(@"解析模板不是有效地址"); return; }
    DYLToast(@"正在解析…");
    NSURLSessionConfiguration *cfg =
        NSURLSessionConfiguration.ephemeralSessionConfiguration;
    cfg.allowsCellularAccess = !GMOn(kLimits);
    NSURLSession *sess = [NSURLSession sessionWithConfiguration:cfg];
    [[sess dataTaskWithURL:apiURL completionHandler:
      ^(NSData *data, NSURLResponse *resp, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (err || !data.length) {
                DYLToast([NSString stringWithFormat:@"解析失败：%@",
                          err.localizedDescription ?: @"空响应"]); return;
            }
            id json = [NSJSONSerialization JSONObjectWithData:data
                                                      options:0 error:nil];
            NSMutableArray *out = [NSMutableArray array];
            NSMutableDictionary *meta = [NSMutableDictionary dictionary];
            if (json) GMCollectMedia(json, out, meta, 0);
            else { // plain-text response: scan for media URLs
                GMCollectMedia([[NSString alloc] initWithData:data
                    encoding:NSUTF8StringEncoding] ?: @"", out, meta, 0);
            }
            sLastTitle = meta[@"title"]; sLastAuthor = meta[@"author"];
            GMPresentURLs(out, sLastTitle ?: @"media");
        });
    }] resume];
}

#pragma mark - queue / history panels

@interface GMQueueVC : UITableViewController @end
@implementation GMQueueVC
- (void)viewDidLoad {
    [super viewDidLoad]; self.title = @"下载队列";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(close)];
    __weak typeof(self) w = self;
    GMEngine.shared.changed = ^{ [w.tableView reloadData]; };
}
- (void)viewWillDisappear:(BOOL)a {
    [super viewWillDisappear:a]; GMEngine.shared.changed = nil;
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    return GMEngine.shared.jobs.count;
}
- (UITableViewCell *)tableView:(UITableView *)t
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"q"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                               reuseIdentifier:@"q"];
    GMJob *j = GMEngine.shared.jobs[ip.row];
    NSDictionary *label = @{@"waiting":@"等待", @"active":@"下载中",
        @"paused":@"已暂停", @"done":@"已完成", @"failed":@"失败",
        @"cancelled":@"已取消"};
    c.textLabel.text = [NSString stringWithFormat:@"%@ · %@ %.0f%%",
        label[j.state] ?: j.state, j.title.length ? j.title : @"media",
        j.progress * 100];
    c.detailTextLabel.text = j.error ?: j.url;
    c.detailTextLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    GMJob *j = GMEngine.shared.jobs[ip.row];
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:@"队列项" message:j.url
        preferredStyle:UIAlertControllerStyleActionSheet];
    void (^add)(NSString *, void (^)(void)) =
        ^(NSString *title, void (^act)(void)) {
        [a addAction:[UIAlertAction actionWithTitle:title
            style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *x) { act(); }]];
    };
    if ([j.state isEqualToString:@"active"])
        add(@"暂停", ^{
            j.state = @"paused";
            [j.task cancelByProducingResumeData:^(NSData *d) {
                j.resumeData = d; [GMEngine.shared pump];
                [self.tableView reloadData];
            }];
        });
    if ([j.state isEqualToString:@"paused"] ||
        [j.state isEqualToString:@"failed"] ||
        [j.state isEqualToString:@"cancelled"])
        add(@"继续/重试", ^{ j.state = @"waiting"; j.progress = 0;
                             [GMEngine.shared pump];
                             [self.tableView reloadData]; });
    if ([@[@"waiting",@"active",@"paused"] containsObject:j.state])
        add(@"取消", ^{ j.state = @"cancelled"; [j.task cancel];
                        [GMEngine.shared pump];
                        [self.tableView reloadData]; });
    add(@"复制链接", ^{ UIPasteboard.generalPasteboard.string = j.url;
                        DYLToast(@"链接已复制"); });
    if (j.path.length &&
        [NSFileManager.defaultManager fileExistsAtPath:j.path])
        add(@"分享文件", ^{
            UIActivityViewController *vc = [[UIActivityViewController alloc]
                initWithActivityItems:@[[NSURL fileURLWithPath:j.path]]
                applicationActivities:nil];
            [self presentViewController:vc animated:YES completion:nil];
        });
    [a addAction:[UIAlertAction actionWithTitle:@"关闭"
        style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = t;
    [self presentViewController:a animated:YES completion:nil];
}
@end

@interface GMHistoryVC : UITableViewController
@property (nonatomic, strong) NSMutableArray *rows;
@end
@implementation GMHistoryVC
- (void)viewDidLoad {
    [super viewDidLoad]; self.title = @"下载历史";
    self.rows = [GMJSONList(@"gap.media.historyLog") mutableCopy];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(close)];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"清空" style:UIBarButtonItemStylePlain
        target:self action:@selector(clearAll)];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)clearAll {
    [self.rows removeAllObjects];
    GMStoreList(@"gap.media.historyLog", @[], 100);
    [self.tableView reloadData];
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    return self.rows.count;
}
- (UITableViewCell *)tableView:(UITableView *)t
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"h"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                               reuseIdentifier:@"h"];
    NSDictionary *r = self.rows[ip.row];
    NSDateFormatter *f = [NSDateFormatter new];
    f.dateFormat = @"MM-dd HH:mm";
    c.textLabel.text = [NSString stringWithFormat:@"%@ · %@ · %@",
        r[@"state"], r[@"kind"],
        [r[@"title"] length] ? r[@"title"] : @"media"];
    c.detailTextLabel.text = [NSString stringWithFormat:@"%@  %@",
        [f stringFromDate:[NSDate dateWithTimeIntervalSince1970:
                           [r[@"time"] doubleValue]]], r[@"url"]];
    c.detailTextLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    return c;
}
- (void)tableView:(UITableView *)t commitEditingStyle:(UITableViewCellEditingStyle)s
forRowAtIndexPath:(NSIndexPath *)ip {
    if (s != UITableViewCellEditingStyleDelete) return;
    [self.rows removeObjectAtIndex:ip.row];
    GMStoreList(@"gap.media.historyLog", self.rows, 100);
    [t deleteRowsAtIndexPaths:@[ip]
             withRowAnimation:UITableViewRowAnimationAutomatic];
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *r = self.rows[ip.row];
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:@"历史项" message:r[@"url"]
        preferredStyle:UIAlertControllerStyleActionSheet];
    void (^add)(NSString *, void (^)(void)) =
        ^(NSString *title, void (^act)(void)) {
        [a addAction:[UIAlertAction actionWithTitle:title
            style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *x) { act(); }]];
    };
    add(@"重新下载", ^{
        if (!GMOn(kQueue)) { GMNeedOn(@"下载队列"); return; }
        [GMEngine.shared enqueueURLs:@[r[@"url"]] title:r[@"title"] force:YES];
    });
    add(@"复制链接", ^{ UIPasteboard.generalPasteboard.string = r[@"url"];
                        DYLToast(@"链接已复制"); });
    NSString *path = r[@"path"];
    if (path.length && [NSFileManager.defaultManager fileExistsAtPath:path])
        add(@"分享文件", ^{
            UIActivityViewController *vc = [[UIActivityViewController alloc]
                initWithActivityItems:@[[NSURL fileURLWithPath:path]]
                applicationActivities:nil];
            [self presentViewController:vc animated:YES completion:nil];
        });
    [a addAction:[UIAlertAction actionWithTitle:@"关闭"
        style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = t;
    [self presentViewController:a animated:YES completion:nil];
}
@end

#pragma mark - share rename (bounded visible-text scan)

static char kGMOrigText;
static NSTimer *sRenameTimer;
static NSDictionary<NSString *, NSString *> *GMRenameMap(void) {
    NSMutableDictionary *m = [NSMutableDictionary dictionary];
    for (NSString *pair in [DYLString(@"gap.media.shareRenameMap") ?: @""
                            componentsSeparatedByString:@","]) {
        NSArray *kv = [pair componentsSeparatedByString:@"="];
        if (kv.count == 2) {
            NSString *o = [kv[0] stringByTrimmingCharactersInSet:
                           NSCharacterSet.whitespaceCharacterSet];
            NSString *n = [kv[1] stringByTrimmingCharactersInSet:
                           NSCharacterSet.whitespaceCharacterSet];
            if (o.length && n.length) m[o] = n;
        }
    }
    return m;
}
static void GMScanRename(UIView *v, NSDictionary *map, BOOL restore, int depth) {
    if (!v || depth > 14) return;
    if ([v isKindOfClass:UILabel.class]) {
        UILabel *l = (UILabel *)v;
        NSString *orig = objc_getAssociatedObject(l, &kGMOrigText);
        if (restore) { if (orig) l.text = orig; }
        else if (l.text && map[l.text]) {
            if (!orig) objc_setAssociatedObject(l, &kGMOrigText, l.text,
                                                OBJC_ASSOCIATION_COPY_NONATOMIC);
            l.text = map[l.text];
        } else if (orig && ![l.text isEqualToString:map[orig]]) {
            objc_setAssociatedObject(l, &kGMOrigText, nil,
                                     OBJC_ASSOCIATION_COPY_NONATOMIC);
        }
    }
    for (UIView *sub in v.subviews) GMScanRename(sub, map, restore, depth + 1);
}
static void GMRenamePass(BOOL restore) {
    NSDictionary *map = GMRenameMap();
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes)
        if ([scene isKindOfClass:UIWindowScene.class])
            for (UIWindow *w in ((UIWindowScene *)scene).windows)
                GMScanRename(w, map, restore, 0);
}

#pragma mark - share text / caption search

static void GMCopyShareText(void) {
    if (!GMOn(kShareTx)) { GMNeedOn(@"分享文案模板"); return; }
    NSString *tpl = DYLString(@"gap.media.shareTextTemplate");
    if (!tpl.length) tpl = @"{title} @{author}\n{url}";
    NSString *url = sLastURL ?: GMExtractURL(
        UIPasteboard.generalPasteboard.string ?: @"") ?: @"";
    NSString *out = [[[[tpl
        stringByReplacingOccurrencesOfString:@"{title}"
            withString:sLastTitle ?: @""]
        stringByReplacingOccurrencesOfString:@"{author}"
            withString:sLastAuthor ?: @""]
        stringByReplacingOccurrencesOfString:@"{url}" withString:url]
        stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
    UIPasteboard.generalPasteboard.string = out;
    DYLToast(@"分享文案已复制");
}
static void GMCaptionSearch(UIViewController *from) {
    if (!GMOn(kCaption)) { GMNeedOn(@"文案查找"); return; }
    NSString *text = UIPasteboard.generalPasteboard.string;
    if (!text.length) { DYLToast(@"先复制一段文案/字幕到剪贴板"); return; }
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:@"文案查找"
        message:@"在剪贴板文本中查找关键词，命中行复制回剪贴板"
        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"关键词";
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"查找"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *kw = a.textFields.firstObject.text;
        if (!kw.length) return;
        NSMutableArray *hits = [NSMutableArray array];
        for (NSString *line in [text componentsSeparatedByCharactersInSet:
                                NSCharacterSet.newlineCharacterSet])
            if ([line containsString:kw]) [hits addObject:line];
        if (hits.count) {
            UIPasteboard.generalPasteboard.string =
                [hits componentsJoinedByString:@"\n"];
            DYLToast([NSString stringWithFormat:@"命中 %lu 行，已复制",
                      (unsigned long)hits.count]);
        } else DYLToast(@"未找到该关键词");
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [from presentViewController:a animated:YES completion:nil];
}

#pragma mark - backup ZIP (stored entries only, self-written)

static uint32_t GMCRC32(NSData *d) {
    static uint32_t table[256]; static dispatch_once_t t;
    dispatch_once(&t, ^{
        for (uint32_t i = 0; i < 256; i++) {
            uint32_t c = i;
            for (int k = 0; k < 8; k++)
                c = (c & 1) ? 0xEDB88320U ^ (c >> 1) : c >> 1;
            table[i] = c;
        }
    });
    uint32_t crc = 0xFFFFFFFFU;
    const uint8_t *p = d.bytes;
    for (NSUInteger i = 0; i < d.length; i++)
        crc = table[(crc ^ p[i]) & 0xFF] ^ (crc >> 8);
    return crc ^ 0xFFFFFFFFU;
}
static void GMPut16(NSMutableData *d, uint16_t v) {
    uint8_t b[2] = {(uint8_t)(v & 0xFF), (uint8_t)((v >> 8) & 0xFF)};
    [d appendBytes:b length:2];
}
static void GMPut32(NSMutableData *d, uint32_t v) {
    uint8_t b[4] = {(uint8_t)(v & 0xFF), (uint8_t)((v >> 8) & 0xFF),
                    (uint8_t)((v >> 16) & 0xFF), (uint8_t)((v >> 24) & 0xFF)};
    [d appendBytes:b length:4];
}
static BOOL GMIsSecretKey(NSString *k) {
    NSString *l = k.lowercaseString;
    for (NSString *w in @[@"key", @"token", @"secret", @"password",
                          @"passwd", @"auth", @"cookie"])
        if ([l containsString:w]) return YES;
    return NO;
}
static NSData *GMZipData(NSDictionary<NSString *, NSData *> *files) {
    NSMutableData *zip = [NSMutableData data];
    NSMutableData *central = [NSMutableData data];
    for (NSString *name in files) {
        NSData *body = files[name];
        NSData *nameData = [name dataUsingEncoding:NSUTF8StringEncoding];
        uint32_t crc = GMCRC32(body);
        uint32_t offset = (uint32_t)zip.length;
        GMPut32(zip, 0x04034b50); GMPut16(zip, 20); GMPut16(zip, 0x0800);
        GMPut16(zip, 0); GMPut16(zip, 0); GMPut16(zip, 0x21);
        GMPut32(zip, crc); GMPut32(zip, (uint32_t)body.length);
        GMPut32(zip, (uint32_t)body.length);
        GMPut16(zip, (uint16_t)nameData.length); GMPut16(zip, 0);
        [zip appendData:nameData]; [zip appendData:body];
        GMPut32(central, 0x02014b50); GMPut16(central, 20); GMPut16(central, 20);
        GMPut16(central, 0x0800); GMPut16(central, 0);
        GMPut16(central, 0); GMPut16(central, 0x21);
        GMPut32(central, crc); GMPut32(central, (uint32_t)body.length);
        GMPut32(central, (uint32_t)body.length);
        GMPut16(central, (uint16_t)nameData.length);
        GMPut16(central, 0); GMPut16(central, 0); GMPut16(central, 0);
        GMPut16(central, 0); GMPut32(central, 0); GMPut32(central, offset);
        [central appendData:nameData];
    }
    uint32_t centralOffset = (uint32_t)zip.length;
    [zip appendData:central];
    GMPut32(zip, 0x06054b50); GMPut16(zip, 0); GMPut16(zip, 0);
    GMPut16(zip, (uint16_t)files.count); GMPut16(zip, (uint16_t)files.count);
    GMPut32(zip, (uint32_t)central.length); GMPut32(zip, centralOffset);
    GMPut16(zip, 0);
    return zip;
}
static NSDictionary<NSString *, NSData *> *GMUnzipStored(NSData *zip) {
    if (zip.length > 128 * 1024 * 1024) return nil;
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    const uint8_t *p = zip.bytes; NSUInteger i = 0;
    while (i + 30 <= zip.length) {
        uint32_t sig; memcpy(&sig, p + i, 4);
        if (sig != 0x04034b50) break; // central dir / end: done
        uint16_t method, nameLen, extraLen;
        uint32_t crc, size;
        memcpy(&method, p + i + 8, 2); memcpy(&crc, p + i + 14, 4);
        memcpy(&size, p + i + 18, 4); memcpy(&nameLen, p + i + 26, 2);
        memcpy(&extraLen, p + i + 28, 2);
        NSUInteger nameAt = i + 30, bodyAt = nameAt + nameLen + extraLen;
        if (method != 0 || bodyAt + size > zip.length || out.count >= 64)
            return nil;
        NSString *name = [[NSString alloc]
            initWithBytes:p + nameAt length:nameLen
                 encoding:NSUTF8StringEncoding];
        if (!name.length || [name containsString:@".."] ||
            [name hasPrefix:@"/"]) return nil;
        NSData *body = [zip subdataWithRange:NSMakeRange(bodyAt, size)];
        if (GMCRC32(body) != crc) return nil;
        out[name] = body;
        i = bodyAt + size;
    }
    return out.count ? out : nil;
}
static void GMExportZip(UIViewController *from) {
    if (!GMOn(kZip)) { GMNeedOn(@"备份 ZIP"); return; }
    NSDictionary *all = [DYLDefaults() dictionaryRepresentation];
    NSMutableDictionary *cfg = [NSMutableDictionary dictionary];
    for (NSString *k in all) {
        if (GMIsSecretKey(k)) continue;
        id v = all[k];
        if ([v isKindOfClass:NSString.class] ||
            [v isKindOfClass:NSNumber.class]) cfg[k] = v;
    }
    NSData *json = [NSJSONSerialization dataWithJSONObject:
        @{@"app": @"DYLiteGapMedia", @"version": @1, @"config": cfg}
        options:NSJSONWritingPrettyPrinted error:nil];
    if (!json) { DYLToast(@"备份生成失败"); return; }
    NSData *zip = GMZipData(@{@"config.json": json});
    NSString *path = [GMDir() stringByAppendingPathComponent:
                      @"dylite-backup.zip"];
    if (![zip writeToFile:path atomically:YES]) {
        DYLToast(@"备份写入失败"); return;
    }
    UIActivityViewController *vc = [[UIActivityViewController alloc]
        initWithActivityItems:@[[NSURL fileURLWithPath:path]]
        applicationActivities:nil];
    vc.popoverPresentationController.sourceView = from.view;
    [from presentViewController:vc animated:YES completion:nil];
}
@interface GMZipImporter : NSObject <UIDocumentPickerDelegate>
@property (nonatomic, weak) UIViewController *from;
+ (instancetype)shared;
@end
@implementation GMZipImporter
+ (instancetype)shared {
    static GMZipImporter *s; static dispatch_once_t t;
    dispatch_once(&t, ^{ s = [GMZipImporter new]; });
    return s;
}
- (void)documentPicker:(UIDocumentPickerViewController *)c
    didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject; if (!url) return;
    BOOL scoped = [url startAccessingSecurityScopedResource];
    NSData *zip = [NSData dataWithContentsOfURL:url];
    if (scoped) [url stopAccessingSecurityScopedResource];
    NSDictionary *files = zip ? GMUnzipStored(zip) : nil;
    NSData *json = files[@"config.json"];
    id parsed = json ? [NSJSONSerialization JSONObjectWithData:json
                                                      options:0 error:nil]
                     : nil;
    NSDictionary *cfg = [parsed isKindOfClass:NSDictionary.class]
        ? parsed[@"config"] : nil;
    if (![cfg isKindOfClass:NSDictionary.class]) {
        DYLToast(@"不是本模块导出的备份 ZIP（或已损坏）"); return;
    }
    NSUInteger applied = 0;
    for (NSString *k in cfg) {
        if (GMIsSecretKey(k)) continue;
        id v = cfg[k];
        if ([v isKindOfClass:NSString.class]) { DYLSetString(k, v); applied++; }
        else if ([v isKindOfClass:NSNumber.class]) {
            // BOOLs and doubles share NSNumber; store as double when the
            // value is not 0/1, else as bool (DYLBool reads either).
            double d = [v doubleValue];
            if (d == 0 || d == 1) DYLSetBool(k, d != 0);
            else DYLSetDouble(k, d);
            applied++;
        }
    }
    DYLPostSettingsChanged(nil);
    DYLToast([NSString stringWithFormat:@"备份已导入 %lu 项",
              (unsigned long)applied]);
}
@end
static void GMImportZip(UIViewController *from) {
    if (!GMOn(kZip)) { GMNeedOn(@"备份 ZIP"); return; }
    // Legacy UTI initializer: UniformTypeIdentifiers is not in the
    // Makefile framework list, public.zip-archive needs no extra link.
    UIDocumentPickerViewController *picker =
        [[UIDocumentPickerViewController alloc]
         initWithDocumentTypes:@[@"public.zip-archive"]
         inMode:UIDocumentPickerModeImport];
    GMZipImporter.shared.from = from;
    picker.delegate = GMZipImporter.shared;
    [from presentViewController:picker animated:YES completion:nil];
}

#pragma mark - panel

@interface GMPanelVC : UITableViewController
@property (nonatomic, strong) NSArray<NSArray *> *switches; // title,key
@property (nonatomic, strong) NSArray<NSString *> *actions;
@end
@implementation GMPanelVC
- (void)viewDidLoad {
    [super viewDidLoad]; self.title = @"Gap 媒体工具";
    self.switches = @[
        @[@"粘贴分享文案/链接解析", kPaste],
        @[@"图集勾选子集保存", kSelect],
        @[@"下载队列（暂停/继续/取消/重试）", kQueue],
        @[@"下载历史记录", kHistory],
        @[@"保存到文件（GapMedia）而非相册", kExport],
        @[@"分享栏按钮改名", kRename],
        @[@"分享文案模板", kShareTx],
        @[@"文案/字幕关键词查找", kCaption],
        @[@"配置备份 ZIP 导出/导入", kZip],
        @[@"下载去重（跳过已下载）", kDedupe],
        @[@"仅 Wi-Fi 下载 + 大小上限", kLimits],
        @[@"自定义相册名/文件名模板", kDest],
    ];
    self.actions = @[@"从剪贴板解析并下载", @"手动输入链接解析",
        @"打开下载队列", @"打开下载历史", @"复制分享文案",
        @"文案关键词查找", @"导出备份 ZIP", @"导入备份 ZIP",
        @"编辑改名表（旧=新,逗号分隔）", @"编辑分享文案模板",
        @"编辑相册名", @"编辑文件名模板", @"编辑大小上限 MB（0=不限）",
        @"清空去重记录"];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(close)];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 2; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    return s == 0 ? self.switches.count : self.actions.count;
}
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    return s == 0 ? @"开关（默认关）" : @"工具";
}
- (UITableViewCell *)tableView:(UITableView *)t
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"p"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                               reuseIdentifier:@"p"];
    if (ip.section == 0) {
        c.textLabel.text = self.switches[ip.row][0];
        UISwitch *sw = [UISwitch new];
        sw.on = GMOn(self.switches[ip.row][1]);
        sw.tag = ip.row;
        [sw addTarget:self action:@selector(toggled:)
            forControlEvents:UIControlEventValueChanged];
        c.accessoryView = sw;
        c.selectionStyle = UITableViewCellSelectionStyleNone;
    } else {
        c.textLabel.text = self.actions[ip.row];
        c.accessoryView = nil;
        c.selectionStyle = UITableViewCellSelectionStyleDefault;
    }
    return c;
}
- (void)toggled:(UISwitch *)sw {
    DYLSetBool(self.switches[sw.tag][1], sw.on);
    DYLPostSettingsChanged(self.switches[sw.tag][1]);
    DYLiteGapMediaRefresh();
    if (!sw.on && [self.switches[sw.tag][1] isEqualToString:kRename])
        GMRenamePass(YES);
}
- (void)editText:(NSString *)title key:(NSString *)key hint:(NSString *)hint {
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:title message:hint
        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = DYLString(key) ?: @"";
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"保存"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        DYLSetString(key, a.textFields.firstObject.text);
        DYLPostSettingsChanged(key);
        DYLiteGapMediaRefresh();
        DYLToast(@"已保存");
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == 0) return;
    switch (ip.row) {
        case 0: GMPasteParse(UIPasteboard.generalPasteboard.string); break;
        case 1: {
            UIAlertController *a = [UIAlertController
                alertControllerWithTitle:@"输入分享文案或链接" message:nil
                preferredStyle:UIAlertControllerStyleAlert];
            [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
                tf.placeholder = @"粘贴分享文案 / 链接";
            }];
            [a addAction:[UIAlertAction actionWithTitle:@"解析"
                style:UIAlertActionStyleDefault
                handler:^(UIAlertAction *x) {
                    GMPasteParse(a.textFields.firstObject.text);
                }]];
            [a addAction:[UIAlertAction actionWithTitle:@"取消"
                style:UIAlertActionStyleCancel handler:nil]];
            [self presentViewController:a animated:YES completion:nil];
            break;
        }
        case 2:
            if (!GMOn(kQueue)) { GMNeedOn(@"下载队列"); break; }
            [self presentViewController:[[UINavigationController alloc]
                initWithRootViewController:[GMQueueVC new]]
                animated:YES completion:nil];
            break;
        case 3:
            if (!GMOn(kHistory)) { GMNeedOn(@"下载历史"); break; }
            [self presentViewController:[[UINavigationController alloc]
                initWithRootViewController:[GMHistoryVC new]]
                animated:YES completion:nil];
            break;
        case 4: GMCopyShareText(); break;
        case 5: GMCaptionSearch(self); break;
        case 6: GMExportZip(self); break;
        case 7: GMImportZip(self); break;
        case 8: [self editText:@"分享栏改名表"
                           key:@"gap.media.shareRenameMap"
                          hint:@"格式：旧名=新名,旧名2=新名2"]; break;
        case 9: [self editText:@"分享文案模板"
                           key:@"gap.media.shareTextTemplate"
                          hint:@"可用 {title} {author} {url}"]; break;
        case 10: [self editText:@"相册名" key:@"gap.media.albumName"
                           hint:@"保存图片/视频时放入该相册（不存在则创建）"];
            break;
        case 11: [self editText:@"文件名模板"
                            key:@"gap.media.fileNameTemplate"
                           hint:@"可用 {date} {title} {index} {ext}"]; break;
        case 12: {
            UIAlertController *a = [UIAlertController
                alertControllerWithTitle:@"大小上限 MB" message:@"0 = 不限"
                preferredStyle:UIAlertControllerStyleAlert];
            [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
                tf.keyboardType = UIKeyboardTypeDecimalPad;
                tf.text = [NSString stringWithFormat:@"%.0f",
                           DYLDouble(@"gap.media.maxMB", 0)];
            }];
            [a addAction:[UIAlertAction actionWithTitle:@"保存"
                style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
                DYLSetDouble(@"gap.media.maxMB",
                             a.textFields.firstObject.text.doubleValue);
                DYLPostSettingsChanged(@"gap.media.maxMB");
                DYLToast(@"已保存");
            }]];
            [a addAction:[UIAlertAction actionWithTitle:@"取消"
                style:UIAlertActionStyleCancel handler:nil]];
            [self presentViewController:a animated:YES completion:nil];
            break;
        }
        case 13:
            DYLSetString(@"gap.media.seenLog", nil);
            DYLToast(@"去重记录已清空");
            break;
    }
}
@end

#pragma mark - install

static BOOL sInstalled;
void DYLiteGapMediaRefresh(void) {
    if (!sInstalled) return;
    if (GMOn(kRename)) {
        if (!sRenameTimer) {
            sRenameTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                repeats:YES block:^(NSTimer *t) { GMRenamePass(NO); }];
        }
        GMRenamePass(NO);
    } else if (sRenameTimer) {
        [sRenameTimer invalidate]; sRenameTimer = nil;
        GMRenamePass(YES);
    }
    // Wi-Fi-only is baked into the session config; rebuild it so a
    // limits toggle takes effect for the next job.
    GMEngine.shared.session = nil;
}
void DYLiteGapMediaInstall(void) {
    if (sInstalled) { DYLiteGapMediaRefresh(); return; }
    sInstalled = YES;
    [NSNotificationCenter.defaultCenter
        addObserverForName:DYLiteSettingsChangedNotification object:nil
        queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *n) { DYLiteGapMediaRefresh(); }];
    DYLiteGapMediaRefresh();
}
void DYLiteGapMediaPresentPanel(void) {
    UIViewController *top = GMTop();
    if (!top) return;
    [top presentViewController:[[UINavigationController alloc]
        initWithRootViewController:[GMPanelVC new]]
        animated:YES completion:nil];
}
