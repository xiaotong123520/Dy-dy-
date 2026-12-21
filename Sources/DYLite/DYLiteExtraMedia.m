// DYLiteExtraMedia.m — 见 DYLiteExtraMedia.h。
// 凭功能清单自写：不复制 DY778 代码。私有模型只经 DYLGet 探测，
// 探不到明确弹窗；所有功能默认关，关着不发请求、不改宿主行为。

#import "DYLiteExtraMedia.h"
#import "DYLiteCore.h"
#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <MediaPlayer/MediaPlayer.h>
#import <Photos/Photos.h>
#import <objc/runtime.h>
#import <math.h>
#import <string.h>
#import <limits.h>

#pragma mark - 配置键（extra.media. 前缀，默认关）

static NSString *const kImages       = @"extra.media.images";
static NSString *const kLivePhoto    = @"extra.media.livePhoto";
static NSString *const kAvatar       = @"extra.media.avatar";
static NSString *const kInfoCard     = @"extra.media.infoCard";
static NSString *const kShareMenu    = @"extra.media.shareMenu";
static NSString *const kShareHidden  = @"extra.media.shareHidden";
static NSString *const kShareOrder   = @"extra.media.shareOrder";
static NSString *const kHideGroup    = @"extra.media.hideCreateGroup";
static NSString *const kBoost        = @"extra.media.audioBoost";
static NSString *const kBoostPercent = @"extra.media.audioBoostPercent";
static NSString *const kBgMix        = @"extra.media.backgroundMix";
static NSString *const kHideNowPlay  = @"extra.media.hideNowPlaying";
static NSString *const kCacheAuto    = @"extra.media.cacheAuto";
static NSString *const kCacheLaunch  = @"extra.media.cacheOnLaunch";
static NSString *const kCacheReturn  = @"extra.media.cacheOnReturn";
static NSString *const kCacheMaxMB   = @"extra.media.cacheMaxMB";
static NSString *const kCacheAgeHrs  = @"extra.media.cacheMaxAgeHours";
static NSString *const kCacheLast    = @"extra.media.cacheLastResult";
static NSString *const kRecordLong   = @"extra.media.recordLong";
static NSString *const kSleep        = @"extra.media.musicSleep";
static NSString *const kSleepMinutes = @"extra.media.musicSleepMinutes";
static NSString *const kHistory      = @"extra.media.history"; // JSON 数组，本模块写

static BOOL EMOn(NSString *key) { return DYLBool(key, NO); }

static void EMNeedOn(NSString *key, NSString *name) {
    DYLToast([NSString stringWithFormat:@"%@未开启（%@）", name, key]);
}

static void EMHaptic(void) {
    UINotificationFeedbackGenerator *g = [UINotificationFeedbackGenerator new];
    [g notificationOccurred:UINotificationFeedbackTypeSuccess];
}

static NSString *EMTrim(NSString *s) {
    return [s stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
}

static NSArray<NSString *> *EMSplitList(NSString *s) {
    if (!s.length) return @[];
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    for (NSString *part in [s componentsSeparatedByCharactersInSet:
             [NSCharacterSet characterSetWithCharactersInString:@",，;；\n"]]) {
        NSString *t = EMTrim(part);
        if (t.length) [out addObject:t];
    }
    return out;
}

static NSString *EMFormatBytes(unsigned long long bytes) {
    return [NSByteCountFormatter stringFromByteCount:(long long)bytes
                                          countStyle:NSByteCountFormatterCountStyleFile];
}

static NSString *EMFormatCount(long long v) {
    if (v < 0) return @"—";
    if (v >= 100000000) return [NSString stringWithFormat:@"%.2f亿", v / 1e8];
    if (v >= 10000) return [NSString stringWithFormat:@"%.1f万", v / 1e4];
    return [NSString stringWithFormat:@"%lld", v];
}

#pragma mark - 当前作品模型探测

// 归一化结果字段：authorName/avatarURL/caption/createTime/ipLocation/
// stats{views,likes,comments,favorites,shares,downloads,recommends}/
// videoURL/videoBytes/videoFPS/musicTitle/musicAuthor/musicURL/
// images[ {url, liveURL?} ]/isDaily
@interface EMWork : NSObject
@property (nonatomic, copy) NSString *authorName, *avatarURL, *caption;
@property (nonatomic, copy) NSString *ipLocation, *videoURL, *musicURL;
@property (nonatomic, copy) NSString *musicTitle, *musicAuthor;
@property (nonatomic, assign) NSTimeInterval createTime;
@property (nonatomic, assign) long long videoBytes;
@property (nonatomic, assign) double videoFPS;
@property (nonatomic, assign) BOOL isDaily;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *stats;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *images;
@end
@implementation EMWork
- (instancetype)init {
    if ((self = [super init])) {
        _stats = [NSMutableDictionary dictionary];
        _images = [NSMutableArray array];
    }
    return self;
}
@end

static id EMGet(id obj, NSString *key) {
    if (!obj || !key.length) return nil;
    if ([obj isKindOfClass:NSDictionary.class]) return ((NSDictionary *)obj)[key];
    return DYLGet(obj, key);
}

static NSURL *EMHTTPURL(id value) {
    NSString *s = nil;
    if ([value isKindOfClass:NSString.class]) s = value;
    else if ([value isKindOfClass:NSURL.class]) s = [(NSURL *)value absoluteString];
    s = EMTrim(s ?: @"");
    if (![s hasPrefix:@"http://"] && ![s hasPrefix:@"https://"]) return nil;
    return [NSURL URLWithString:s];
}

// 从 urlList / 数组 / 字符串里取第一个 http(s) URL；数组元素可为字典。
static NSURL *EMFirstURL(id value, int depth) {
    if (depth > 4 || !value) return nil;
    NSURL *u = EMHTTPURL(value);
    if (u) return u;
    if ([value isKindOfClass:NSArray.class]) {
        for (id item in (NSArray *)value) {
            u = EMFirstURL(item, depth + 1);
            if (u) return u;
        }
        return nil;
    }
    for (NSString *k in @[@"urlList", @"url_list", @"urls", @"url", @"uri",
                          @"playUrl", @"play_url", @"downloadUrl"]) {
        u = EMFirstURL(EMGet(value, k), depth + 1);
        if (u) return u;
    }
    return nil;
}

static long long EMNumber(id value) {
    if ([value isKindOfClass:NSNumber.class]) return [(NSNumber *)value longLongValue];
    if ([value isKindOfClass:NSString.class]) {
        NSString *s = EMTrim(value);
        if (!s.length) return -1;
        return [s longLongValue];
    }
    return -1;
}

static NSString *EMString(id value) {
    if ([value isKindOfClass:NSString.class]) {
        NSString *s = EMTrim(value);
        return s.length ? s : nil;
    }
    if ([value isKindOfClass:NSNumber.class]) return [(NSNumber *)value stringValue];
    return nil;
}

// 在模型图里有限深度收集。visited 防环；只认常见字段名，探不到留空。
static void EMCollect(id node, EMWork *w, NSMutableSet *visited, int depth);

static void EMCollectAuthor(id author, EMWork *w, NSMutableSet *visited, int depth) {
    if (!author || depth > 6) return;
    if (!w.authorName)
        w.authorName = EMString(EMGet(author, @"nickname"))
                    ?: EMString(EMGet(author, @"name"))
                    ?: EMString(EMGet(author, @"uniqueId"));
    // 头像：优先大图字段，urlList 取首个；尺寸在保存后以实际像素为准。
    if (!w.avatarURL) {
        for (NSString *k in @[@"avatarLarger", @"avatar_larger", @"avatar300x300",
                              @"avatarMedium", @"avatar_medium", @"avatarThumb",
                              @"avatar_thumb", @"avatar", @"avatarUrl"]) {
            NSURL *u = EMFirstURL(EMGet(author, k), 0);
            if (u) { w.avatarURL = u.absoluteString; break; }
        }
    }
    (void)visited;
}

static void EMCollectImages(id list, EMWork *w, NSMutableSet *visited, int depth) {
    if (![list isKindOfClass:NSArray.class] || depth > 6) return;
    for (id item in (NSArray *)list) {
        if (w.images.count >= 200) break;
        NSURL *img = nil;
        for (NSString *k in @[@"urlList", @"url_list", @"originUrl", @"origin_url",
                              @"downloadUrl", @"url", @"imageUrl", @"uri"]) {
            img = EMFirstURL(EMGet(item, k), 0);
            if (img) break;
        }
        if (!img) img = EMFirstURL(item, 0);
        if (!img) continue;
        NSMutableDictionary *entry = [@{@"url": img.absoluteString} mutableCopy];
        // 实况配对视频：字段名各版本不一，逐个探。
        for (NSString *k in @[@"livePhotoVideo", @"live_photo_video", @"motionVideo",
                              @"video", @"liveVideo", @"pairedVideo"]) {
            id v = EMGet(item, k);
            NSURL *vu = nil;
            for (NSString *vk in @[@"playAddr", @"play_addr", @"downloadAddr",
                                   @"urlList", @"url_list", @"url"]) {
                vu = EMFirstURL(EMGet(v, vk), 0);
                if (vu) break;
            }
            if (!vu) vu = EMFirstURL(v, 0);
            if (vu && ![vu.absoluteString isEqualToString:img.absoluteString]) {
                entry[@"liveURL"] = vu.absoluteString;
                break;
            }
        }
        BOOL dup = NO;
        for (NSDictionary *e in w.images)
            if ([e[@"url"] isEqualToString:entry[@"url"]]) { dup = YES; break; }
        if (!dup) [w.images addObject:entry];
    }
    (void)visited;
}

static void EMCollectMusic(id music, EMWork *w) {
    if (!music) return;
    if (!w.musicTitle)
        w.musicTitle = EMString(EMGet(music, @"title"))
                    ?: EMString(EMGet(music, @"name"));
    if (!w.musicAuthor)
        w.musicAuthor = EMString(EMGet(music, @"author"))
                     ?: EMString(EMGet(music, @"authorName"))
                     ?: EMString(EMGet(music, @"ownerNickname"));
    if (!w.musicURL) {
        for (NSString *k in @[@"playUrl", @"play_url", @"playAddr", @"url",
                              @"audioUrl", @"downloadUrl"]) {
            NSURL *u = EMFirstURL(EMGet(music, k), 0);
            if (u) { w.musicURL = u.absoluteString; break; }
        }
    }
}

static void EMCollectVideo(id video, EMWork *w) {
    if (!video) return;
    // 最高码率档：bitRate 数组里按 bitRate/码率字段评分取最高。
    id rates = EMGet(video, @"bitRate") ?: EMGet(video, @"bit_rate");
    long long bestScore = -1;
    if ([rates isKindOfClass:NSArray.class]) {
        for (id rate in (NSArray *)rates) {
            long long score = EMNumber(EMGet(rate, @"bitRate"));
            if (score < 0) score = EMNumber(EMGet(rate, @"bitrate"));
            NSURL *u = nil;
            for (NSString *k in @[@"playAddr", @"play_addr", @"urlList", @"url"]) {
                u = EMFirstURL(EMGet(rate, k), 0);
                if (u) break;
            }
            if (u && score >= bestScore) {
                bestScore = score;
                w.videoURL = u.absoluteString;
                long long size = EMNumber(EMGet(rate, @"dataSize"));
                if (size < 0) size = EMNumber(EMGet(EMGet(rate, @"playAddr"), @"dataSize"));
                if (size > 0) w.videoBytes = size;
                double fps = [EMGet(rate, @"FPS") doubleValue];
                if (fps <= 0) fps = [EMGet(rate, @"fps") doubleValue];
                if (fps > 0) w.videoFPS = fps;
            }
        }
    }
    if (!w.videoURL) {
        for (NSString *k in @[@"playAddr", @"play_addr", @"downloadAddr",
                              @"download_addr", @"urlList", @"url"]) {
            NSURL *u = EMFirstURL(EMGet(video, k), 0);
            if (u) { w.videoURL = u.absoluteString; break; }
        }
    }
    if (w.videoBytes <= 0) {
        long long size = EMNumber(EMGet(video, @"dataSize"));
        if (size > 0) w.videoBytes = size;
    }
}

static void EMCollect(id node, EMWork *w, NSMutableSet *visited, int depth) {
    if (!node || depth > 6) return;
    if ([node isKindOfClass:NSString.class] || [node isKindOfClass:NSNumber.class]
        || [node isKindOfClass:NSURL.class]) return;
    NSValue *ptr = [NSValue valueWithPointer:(__bridge const void *)node];
    if ([visited containsObject:ptr]) return;
    [visited addObject:ptr];

    if ([node isKindOfClass:NSArray.class]) {
        for (id item in (NSArray *)node) EMCollect(item, w, visited, depth + 1);
        return;
    }

    if (!w.caption)
        w.caption = EMString(EMGet(node, @"desc"))
                 ?: EMString(EMGet(node, @"descriptionString"))
                 ?: EMString(EMGet(node, @"caption"));
    if (w.createTime <= 0) {
        long long t = EMNumber(EMGet(node, @"createTime"));
        if (t < 0) t = EMNumber(EMGet(node, @"create_time"));
        if (t > 100000000000LL) t /= 1000; // 毫秒
        if (t > 0) w.createTime = t;
    }
    if (!w.ipLocation)
        w.ipLocation = EMString(EMGet(node, @"ipLocation"))
                    ?: EMString(EMGet(node, @"ip_location"))
                    ?: EMString(EMGet(node, @"region"));
    if (!w.isDaily) {
        id daily = EMGet(node, @"isDaily") ?: EMGet(node, @"is_daily");
        if ([daily respondsToSelector:@selector(boolValue)] && [daily boolValue])
            w.isDaily = YES;
    }

    // 六项统计：statistics 子对象或平铺字段都探。
    id statsNode = EMGet(node, @"statistics") ?: node;
    NSDictionary<NSString *, NSArray<NSString *> *> *statKeys = @{
        @"views":      @[@"playCount", @"play_count", @"viewCount"],
        @"likes":      @[@"diggCount", @"digg_count", @"likeCount"],
        @"comments":   @[@"commentCount", @"comment_count"],
        @"favorites":  @[@"collectCount", @"collect_count", @"favoriteCount"],
        @"shares":     @[@"shareCount", @"share_count"],
        @"downloads":  @[@"downloadCount", @"download_count"],
        @"recommends": @[@"recommendCount", @"recommend_count", @"forwardCount"],
    };
    for (NSString *name in statKeys) {
        if (w.stats[name]) continue;
        for (NSString *k in statKeys[name]) {
            long long v = EMNumber(EMGet(statsNode, k));
            if (v >= 0) { w.stats[name] = @(v); break; }
        }
    }

    EMCollectAuthor(EMGet(node, @"author") ?: EMGet(node, @"user"), w, visited, depth);
    EMCollectMusic(EMGet(node, @"music") ?: EMGet(node, @"musicInfo"), w);
    EMCollectVideo(EMGet(node, @"video"), w);
    for (NSString *k in @[@"images", @"imageList", @"image_list", @"photoList",
                          @"albumImages", @"imageAlbum"]) {
        id list = EMGet(node, k);
        if ([list isKindOfClass:NSArray.class] && [(NSArray *)list count])
            EMCollectImages(list, w, visited, depth);
    }

    // 继续下钻常见容器键（aweme/item/data/model 等）。
    for (NSString *k in @[@"aweme", @"item", @"data", @"model", @"awemeModel",
                          @"feedItem", @"content"]) {
        id child = EMGet(node, k);
        if (child && child != node) EMCollect(child, w, visited, depth + 1);
    }
}

// 从顶层页面 View 树反查像作品模型的对象：响应链 + 常见 KVC 键。
static BOOL EMLooksLikeWork(id obj) {
    if (!obj) return NO;
    return EMGet(obj, @"video") || EMGet(obj, @"music") || EMGet(obj, @"images")
        || EMGet(obj, @"imageList") || EMGet(obj, @"author") || EMGet(obj, @"desc");
}

static id EMFindModelInView(UIView *view, int depth) {
    if (!view || depth > 14) return nil;
    UIResponder *r = view;
    for (int i = 0; r && i < 12; i++) {
        for (NSString *k in @[@"model", @"aweme", @"item", @"data", @"awemeModel"]) {
            id cand = EMGet(r, k);
            if (EMLooksLikeWork(cand)) return cand;
        }
        if (EMLooksLikeWork(r) && ![r isKindOfClass:UIView.class]) return r;
        r = r.nextResponder;
    }
    for (UIView *sub in view.subviews) {
        id found = EMFindModelInView(sub, depth + 1);
        if (found) return found;
    }
    return nil;
}

static EMWork *EMCurrentWork(void) {
    UIViewController *top = DYLTopVC();
    id model = top ? EMFindModelInView(top.view, 0) : nil;
    if (!model) return nil;
    EMWork *w = [EMWork new];
    EMCollect(model, w, [NSMutableSet set], 0);
    BOOL any = w.videoURL || w.images.count || w.avatarURL || w.caption
            || w.authorName || w.musicURL;
    return any ? w : nil;
}

static void EMProbeFailed(NSString *what) {
    UIViewController *top = DYLTopVC();
    if (!top) { DYLToast(@"未探测到当前作品模型"); return; }
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:what
        message:@"未从当前页面探测到作品模型（试过响应链与 model/aweme/item 等键，"
                 "以及 video/music/images/author 字段）。请停留在作品播放页重试；"
                 "若宿主版本字段已变，本功能无法凭空取数，不会伪造结果。"
        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"知道了"
                                          style:UIAlertActionStyleDefault handler:nil]];
    [top presentViewController:a animated:YES completion:nil];
}

#pragma mark - 下载引擎（ephemeral、无 Cookie、进度 + 取消）

@interface EMDownloader : NSObject <NSURLSessionDownloadDelegate>
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSMutableDictionary *> *tasks;
@property (nonatomic, assign) BOOL cancelled;
+ (instancetype)shared;
- (void)downloadURL:(NSURL *)url
           progress:(void (^)(double fraction))progress
         completion:(void (^)(NSURL *fileURL, NSError *error))completion;
- (void)cancelAll;
@end

@implementation EMDownloader
+ (instancetype)shared {
    static EMDownloader *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [EMDownloader new]; });
    return s;
}
- (instancetype)init {
    if ((self = [super init])) {
        NSURLSessionConfiguration *cfg =
            [NSURLSessionConfiguration ephemeralSessionConfiguration];
        cfg.HTTPCookieStorage = nil;
        cfg.HTTPCookieAcceptPolicy = NSHTTPCookieAcceptPolicyNever;
        cfg.HTTPShouldSetCookies = NO;
        cfg.timeoutIntervalForRequest = 60;
        _session = [NSURLSession sessionWithConfiguration:cfg delegate:self
                                            delegateQueue:nil];
        _tasks = [NSMutableDictionary dictionary];
    }
    return self;
}
- (void)downloadURL:(NSURL *)url
           progress:(void (^)(double))progress
         completion:(void (^)(NSURL *, NSError *))completion {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    [req setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) "
                   "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 "
                   "Mobile/15E148 Safari/604.1" forHTTPHeaderField:@"User-Agent"];
    [req setValue:@"https://www.douyin.com/" forHTTPHeaderField:@"Referer"];
    req.HTTPShouldHandleCookies = NO;
    NSURLSessionDownloadTask *task = [self.session downloadTaskWithRequest:req];
    @synchronized (self.tasks) {
        self.tasks[@(task.taskIdentifier)] = [@{
            @"progress": progress ?: ^(double f) {},
            @"completion": completion ?: ^(NSURL *u, NSError *e) {},
        } mutableCopy];
    }
    [task resume];
}
- (void)cancelAll {
    self.cancelled = YES;
    [self.session getTasksWithCompletionHandler:
        ^(NSArray *data, NSArray *upload, NSArray *download) {
            for (NSURLSessionTask *t in download) [t cancel];
        }];
}
- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task
      didWriteData:(int64_t)written totalBytesWritten:(int64_t)total
totalBytesExpectedToWrite:(int64_t)expected {
    if (expected <= 0) return;
    NSDictionary *info;
    @synchronized (self.tasks) { info = self.tasks[@(task.taskIdentifier)]; }
    void (^progress)(double) = info[@"progress"];
    double f = (double)total / (double)expected;
    if (progress) dispatch_async(dispatch_get_main_queue(), ^{ progress(f); });
}
- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task
didFinishDownloadingToURL:(NSURL *)location {
    NSDictionary *info;
    @synchronized (self.tasks) {
        info = self.tasks[@(task.taskIdentifier)];
        [self.tasks removeObjectForKey:@(task.taskIdentifier)];
    }
    // 临时文件在回调返回后即删，先搬到自己的临时目录。
    NSString *ext = location.pathExtension.length ? location.pathExtension : @"bin";
    NSString *dest = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [NSString stringWithFormat:@"dylite-em-%@.%@",
            NSUUID.UUID.UUIDString, ext]];
    NSError *err = nil;
    [[NSFileManager defaultManager] moveItemAtURL:location
        toURL:[NSURL fileURLWithPath:dest] error:&err];
    void (^completion)(NSURL *, NSError *) = info[@"completion"];
    NSURL *file = err ? nil : [NSURL fileURLWithPath:dest];
    if (completion) dispatch_async(dispatch_get_main_queue(),
                                   ^{ completion(file, err); });
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
didCompleteWithError:(NSError *)error {
    if (!error) return; // 成功已在 didFinishDownloadingToURL 处理
    NSDictionary *info;
    @synchronized (self.tasks) {
        info = self.tasks[@(task.taskIdentifier)];
        [self.tasks removeObjectForKey:@(task.taskIdentifier)];
    }
    void (^completion)(NSURL *, NSError *) = info[@"completion"];
    if (completion) dispatch_async(dispatch_get_main_queue(),
                                   ^{ completion(nil, error); });
}
@end

#pragma mark - 相册保存

static void EMRequestPhotos(void (^completion)(BOOL granted)) {
    PHAuthorizationStatus st =
        [PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelAddOnly];
    if (st == PHAuthorizationStatusAuthorized || st == PHAuthorizationStatusLimited) {
        completion(YES); return;
    }
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly
        handler:^(PHAuthorizationStatus s) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(s == PHAuthorizationStatusAuthorized
                           || s == PHAuthorizationStatusLimited);
            });
        }];
}

static void EMSaveToPhotos(void (^change)(void), void (^done)(BOOL ok, NSError *err)) {
    EMRequestPhotos(^(BOOL granted) {
        if (!granted) {
            done(NO, [NSError errorWithDomain:@"DYLiteExtraMedia" code:1
                userInfo:@{NSLocalizedDescriptionKey: @"相册权限未授予"}]);
            return;
        }
        [[PHPhotoLibrary sharedPhotoLibrary] performChanges:change
            completionHandler:^(BOOL ok, NSError *err) {
                dispatch_async(dispatch_get_main_queue(), ^{ done(ok, err); });
            }];
    });
}

static void EMRecordHistory(NSString *kind, NSUInteger count) {
    NSMutableArray *list = [NSMutableArray array];
    NSString *json = DYLString(kHistory);
    if (json.length) {
        id parsed = [NSJSONSerialization JSONObjectWithData:
            [json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
        if ([parsed isKindOfClass:NSArray.class]) [list addObjectsFromArray:parsed];
    }
    [list insertObject:@{@"kind": kind, @"count": @(count),
                         @"time": @((long long)NSDate.date.timeIntervalSince1970)}
               atIndex:0];
    while (list.count > 100) [list removeLastObject];
    NSData *data = [NSJSONSerialization dataWithJSONObject:list options:0 error:nil];
    if (data) DYLSetString(kHistory,
        [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]);
}

#pragma mark - 图文批量 / 实况 / 头像

// 顺序下载保存；单项失败不中断整批，结果汇总 toast。cancelled 时停。
static void EMSaveImageEntries(NSArray<NSDictionary *> *entries, NSUInteger index,
                               NSUInteger okCount, NSUInteger liveOK,
                               NSUInteger failCount) {
    EMDownloader *dl = [EMDownloader shared];
    if (dl.cancelled || index >= entries.count) {
        if (dl.cancelled) {
            DYLToast([NSString stringWithFormat:@"已取消 · 已保存 %lu/%lu",
                      (unsigned long)okCount, (unsigned long)entries.count]);
        } else {
            EMHaptic();
            EMRecordHistory(@"images", okCount);
            NSMutableString *msg = [NSMutableString stringWithFormat:
                @"已保存 %lu 张到相册", (unsigned long)okCount];
            if (liveOK) [msg appendFormat:@"（实况配对 %lu）", (unsigned long)liveOK];
            if (failCount) [msg appendFormat:@"，失败 %lu", (unsigned long)failCount];
            DYLToast(msg);
        }
        dl.cancelled = NO;
        return;
    }
    NSDictionary *entry = entries[index];
    NSURL *imgURL = [NSURL URLWithString:entry[@"url"]];
    NSString *live = entry[@"liveURL"];
    BOOL wantLive = EMOn(kLivePhoto) && live.length;
    DYLToast([NSString stringWithFormat:@"保存图片 %lu/%lu…",
              (unsigned long)(index + 1), (unsigned long)entries.count]);
    [dl downloadURL:imgURL progress:nil completion:^(NSURL *imgFile, NSError *err) {
        if (!imgFile) {
            EMSaveImageEntries(entries, index + 1, okCount, liveOK, failCount + 1);
            return;
        }
        void (^saveImageOnly)(void) = ^{
            EMSaveToPhotos(^{
                [PHAssetCreationRequest creationRequestForAssetFromImageAtFileURL:imgFile];
            }, ^(BOOL ok, NSError *e) {
                [[NSFileManager defaultManager] removeItemAtURL:imgFile error:nil];
                EMSaveImageEntries(entries, index + 1, okCount + (ok ? 1 : 0),
                                   liveOK, failCount + (ok ? 0 : 1));
            });
        };
        if (!wantLive) { saveImageOnly(); return; }
        // 实况：再下配对视频，尝试以 Photo + PairedVideo 建资产；
        // 无原始 content-identifier 时系统可能只存为普通图+视频，
        // 失败则回退分别保存并在汇总中如实计数（liveOK 只计配对成功）。
        [dl downloadURL:[NSURL URLWithString:live] progress:nil
             completion:^(NSURL *vidFile, NSError *verr) {
            if (!vidFile) { saveImageOnly(); return; }
            EMSaveToPhotos(^{
                PHAssetCreationRequest *req = [PHAssetCreationRequest
                    creationRequestForAsset];
                [req addResourceWithType:PHAssetResourceTypePhoto
                                 fileURL:imgFile options:nil];
                [req addResourceWithType:PHAssetResourceTypePairedVideo
                                 fileURL:vidFile options:nil];
            }, ^(BOOL ok, NSError *e) {
                [[NSFileManager defaultManager] removeItemAtURL:imgFile error:nil];
                [[NSFileManager defaultManager] removeItemAtURL:vidFile error:nil];
                if (ok) {
                    EMSaveImageEntries(entries, index + 1, okCount + 1,
                                       liveOK + 1, failCount);
                } else {
                    // 配对失败：图片已删临时文件无法回退重存，计失败并说明。
                    DYLToast(@"实况配对保存失败，该项未保存");
                    EMSaveImageEntries(entries, index + 1, okCount,
                                       liveOK, failCount + 1);
                }
            });
        }];
    }];
}

void DYLiteExtraMediaSaveImages(void) {
    if (!EMOn(kImages)) { EMNeedOn(kImages, @"图文批量保存"); return; }
    EMWork *w = EMCurrentWork();
    if (!w) { EMProbeFailed(@"图文批量保存"); return; }
    if (!w.images.count) {
        DYLToast(@"当前作品未探测到图片列表（可能是视频作品）");
        return;
    }
    UIViewController *top = DYLTopVC();
    NSUInteger liveCount = 0;
    for (NSDictionary *e in w.images) if (e[@"liveURL"]) liveCount++;
    NSString *msg = [NSString stringWithFormat:@"共 %lu 张%@，开始后可继续浏览，"
        "点「取消下载」停止。", (unsigned long)w.images.count,
        liveCount ? [NSString stringWithFormat:@"（含实况配对 %lu）",
                     (unsigned long)liveCount] : @""];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"批量保存图片"
        message:msg preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"全部保存"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
            [EMDownloader shared].cancelled = NO;
            EMSaveImageEntries(w.images, 0, 0, 0, 0);
        }]];
    if (w.images.count > 1) {
        [a addAction:[UIAlertAction actionWithTitle:@"只存首图"
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
                [EMDownloader shared].cancelled = NO;
                EMSaveImageEntries(@[w.images.firstObject], 0, 0, 0, 0);
            }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"取消下载"
        style:UIAlertActionStyleDestructive handler:^(UIAlertAction *act) {
            [[EMDownloader shared] cancelAll];
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    if (a.popoverPresentationController && top)
        a.popoverPresentationController.sourceView = top.view;
    [top presentViewController:a animated:YES completion:nil];
}

void DYLiteExtraMediaSaveAvatar(void) {
    if (!EMOn(kAvatar)) { EMNeedOn(kAvatar, @"作者头像原图"); return; }
    EMWork *w = EMCurrentWork();
    if (!w) { EMProbeFailed(@"作者头像原图"); return; }
    if (!w.avatarURL) { DYLToast(@"未探测到作者头像地址"); return; }
    DYLToast(@"正在下载作者头像…");
    [[EMDownloader shared] downloadURL:[NSURL URLWithString:w.avatarURL]
        progress:nil completion:^(NSURL *file, NSError *err) {
            if (!file) {
                DYLToast([NSString stringWithFormat:@"头像下载失败：%@",
                          err.localizedDescription ?: @"未知错误"]);
                return;
            }
            UIImage *img = [UIImage imageWithContentsOfFile:file.path];
            CGSize px = img ? CGSizeMake(img.size.width * img.scale,
                                         img.size.height * img.scale)
                            : CGSizeZero;
            EMSaveToPhotos(^{
                [PHAssetCreationRequest creationRequestForAssetFromImageAtFileURL:file];
            }, ^(BOOL ok, NSError *e) {
                [[NSFileManager defaultManager] removeItemAtURL:file error:nil];
                if (ok) {
                    EMHaptic();
                    EMRecordHistory(@"avatar", 1);
                    DYLToast(px.width > 0
                        ? [NSString stringWithFormat:@"头像已保存 · %.0f×%.0f",
                           px.width, px.height]
                        : @"头像已保存");
                } else {
                    DYLToast([NSString stringWithFormat:@"头像保存失败：%@",
                              e.localizedDescription ?: @"未知错误"]);
                }
            });
        }];
}

void DYLiteExtraMediaCopyMediaURL(void) {
    if (!EMOn(kInfoCard)) { EMNeedOn(kInfoCard, @"作品解析信息卡"); return; }
    EMWork *w = EMCurrentWork();
    if (!w) { EMProbeFailed(@"复制媒体 URL"); return; }
    NSString *url = w.videoURL ?: w.images.firstObject[@"url"];
    if (!url) { DYLToast(@"未探测到媒体 URL"); return; }
    UIPasteboard.generalPasteboard.string = url;
    DYLToast(@"媒体 URL 已复制");
}

#pragma mark - 作品解析信息卡

static void EMCopyText(NSString *text, NSString *label) {
    if (!text.length) { DYLToast([NSString stringWithFormat:@"无%@可复制", label]); return; }
    UIPasteboard.generalPasteboard.string = text;
    DYLToast([NSString stringWithFormat:@"%@已复制", label]);
}

void DYLiteExtraMediaPresent(void) {
    if (!EMOn(kInfoCard)) { EMNeedOn(kInfoCard, @"作品解析信息卡"); return; }
    EMWork *w = EMCurrentWork();
    if (!w) { EMProbeFailed(@"作品解析"); return; }
    UIViewController *top = DYLTopVC();
    if (!top) return;

    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    if (w.authorName) [lines addObject:[@"作者：" stringByAppendingString:w.authorName]];
    if (w.caption) [lines addObject:[@"文案：" stringByAppendingString:w.caption]];
    if (w.createTime > 0) {
        NSDateFormatter *fmt = [NSDateFormatter new];
        fmt.dateFormat = @"yyyy-MM-dd HH:mm:ss";
        [lines addObject:[@"发布：" stringByAppendingString:
            [fmt stringFromDate:[NSDate dateWithTimeIntervalSince1970:w.createTime]]]];
    }
    if (w.ipLocation) [lines addObject:[@"IP属地：" stringByAppendingString:w.ipLocation]];
    if (w.isDaily) [lines addObject:@"类型：日常作品（仅用本机已有资料，不走外部解析）"];
    NSArray<NSArray<NSString *> *> *statRows = @[
        @[@"views", @"播放"], @[@"likes", @"点赞"], @[@"comments", @"评论"],
        @[@"favorites", @"收藏"], @[@"shares", @"分享"], @[@"downloads", @"下载"],
        @[@"recommends", @"推荐"],
    ];
    NSMutableArray<NSString *> *statParts = [NSMutableArray array];
    for (NSArray<NSString *> *row in statRows) {
        NSNumber *v = w.stats[row[0]];
        if (v) [statParts addObject:[NSString stringWithFormat:@"%@ %@",
                                     row[1], EMFormatCount(v.longLongValue)]];
    }
    if (statParts.count)
        [lines addObject:[statParts componentsJoinedByString:@" · "]];
    if (w.videoURL) {
        NSMutableString *v = [@"视频：" mutableCopy];
        if (w.videoBytes > 0)
            [v appendFormat:@"%@", EMFormatBytes((unsigned long long)w.videoBytes)];
        if (w.videoFPS > 0) [v appendFormat:@"%@%.0ffps",
                             w.videoBytes > 0 ? @" · " : @"", w.videoFPS];
        if (w.videoBytes <= 0 && w.videoFPS <= 0) [v appendString:@"已探测到地址"];
        [lines addObject:v];
    }
    if (w.images.count)
        [lines addObject:[NSString stringWithFormat:@"图片：%lu 张",
                          (unsigned long)w.images.count]];
    if (w.musicTitle || w.musicURL) {
        [lines addObject:[NSString stringWithFormat:@"背景音乐：%@%@",
            w.musicTitle ?: @"未知标题",
            w.musicAuthor ? [@" - " stringByAppendingString:w.musicAuthor] : @""]];
    }
    if (!lines.count) [lines addObject:@"仅探测到部分字段，无可显示信息"];

    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"作品解析"
        message:[lines componentsJoinedByString:@"\n"]
        preferredStyle:UIAlertControllerStyleActionSheet];
    void (^add)(NSString *, void (^)(void)) = ^(NSString *title, void (^act)(void)) {
        [a addAction:[UIAlertAction actionWithTitle:title
            style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *x) { act(); }]];
    };
    if (w.authorName) add(@"复制作者名", ^{ EMCopyText(w.authorName, @"作者名"); });
    if (w.caption) add(@"复制文案", ^{ EMCopyText(w.caption, @"文案"); });
    if (w.videoURL || w.images.count)
        add(@"复制媒体 URL", ^{ DYLiteExtraMediaCopyMediaURL(); });
    if (w.musicURL) add(@"复制音乐 URL", ^{ EMCopyText(w.musicURL, @"音乐 URL"); });
    if (w.images.count) add(@"批量保存图片", ^{ DYLiteExtraMediaSaveImages(); });
    if (w.avatarURL) add(@"保存作者头像原图", ^{ DYLiteExtraMediaSaveAvatar(); });
    if (statParts.count) {
        add(@"复制统计（精确数值）", ^{
            NSMutableArray<NSString *> *exact = [NSMutableArray array];
            for (NSArray<NSString *> *row in statRows) {
                NSNumber *v = w.stats[row[0]];
                if (v) [exact addObject:[NSString stringWithFormat:@"%@ %lld",
                                         row[1], v.longLongValue]];
            }
            EMCopyText([exact componentsJoinedByString:@"\n"], @"统计");
        });
    }
    [a addAction:[UIAlertAction actionWithTitle:@"关闭"
        style:UIAlertActionStyleCancel handler:nil]];
    if (a.popoverPresentationController)
        a.popoverPresentationController.sourceView = top.view;
    [top presentViewController:a animated:YES completion:nil];
}

#pragma mark - 缓存管理

// 只动标准缓存位置：Library/Caches 与 tmp。插件配置类文件一律保留：
// 路径含 dylite/dy778/plugin/tweak 且像配置（plist/json/db 等）的不删，
// DYLite 自己的 suite 偏好不在这两处，本就不会被碰。
static BOOL EMCacheProtected(NSString *path) {
    NSString *lower = path.lowercaseString;
    BOOL pluginish = [lower containsString:@"dylite"]
                  || [lower containsString:@"dy778"]
                  || [lower containsString:@"plugin"]
                  || [lower containsString:@"tweak"];
    if (!pluginish) return NO;
    NSString *ext = lower.pathExtension;
    NSSet *configExts = [NSSet setWithObjects:@"plist", @"json", @"yaml", @"yml",
        @"toml", @"ini", @"conf", @"cfg", @"prefs", @"mmkv", @"db", @"sqlite",
        @"sqlite3", nil];
    if ([configExts containsObject:ext]) return YES;
    NSString *leaf = lower.lastPathComponent;
    return [leaf containsString:@"config"] || [leaf containsString:@"setting"]
        || [leaf containsString:@"preference"];
}

static NSArray<NSString *> *EMCacheRoots(void) {
    NSMutableArray *roots = [NSMutableArray array];
    NSArray *caches = NSSearchPathForDirectoriesInDomains(
        NSCachesDirectory, NSUserDomainMask, YES);
    if (caches.firstObject) [roots addObject:caches.firstObject];
    [roots addObject:NSTemporaryDirectory()];
    return roots;
}

// 枚举可管理文件：@{path, bytes, mtime}
static NSArray<NSDictionary *> *EMCacheFiles(void) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *root in EMCacheRoots()) {
        NSDirectoryEnumerator *en = [fm enumeratorAtPath:root];
        for (NSString *rel in en) {
            NSString *path = [root stringByAppendingPathComponent:rel];
            NSDictionary *attrs = [fm attributesOfItemAtPath:path error:nil];
            if (![attrs[NSFileType] isEqualToString:NSFileTypeRegular]) continue;
            if (EMCacheProtected(path)) continue;
            [out addObject:@{
                @"path": path,
                @"bytes": attrs[NSFileSize] ?: @0,
                @"mtime": @([(NSDate *)attrs[NSFileModificationDate]
                              timeIntervalSince1970]),
            }];
        }
    }
    return out;
}

static volatile BOOL sEMCacheCancel = NO;
static volatile BOOL sEMCacheBusy = NO;

void DYLiteExtraMediaCacheStatistics(
        void (^completion)(NSDictionary<NSString *, id> *)) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSArray *files = EMCacheFiles();
        unsigned long long bytes = 0;
        for (NSDictionary *f in files) bytes += [f[@"bytes"] unsignedLongLongValue];
        NSDictionary *stats = @{
            @"bytes": @(bytes),
            @"files": @(files.count),
            @"text": [NSString stringWithFormat:@"%@ · %lu 个文件",
                      EMFormatBytes(bytes), (unsigned long)files.count],
        };
        dispatch_async(dispatch_get_main_queue(), ^{ completion(stats); });
    });
}

// manual=YES 清全部可管理缓存；否则按 cacheMaxMB / cacheMaxAgeHours
// 整理（过期先删，仍超限再从最旧删起）。完成回调主线程。
static void EMCacheClean(BOOL manual, void (^done)(NSString *result)) {
    if (sEMCacheBusy) { if (done) done(@"缓存清理正在进行"); return; }
    sEMCacheBusy = YES;
    sEMCacheCancel = NO;
    double maxMB = DYLDouble(kCacheMaxMB, 0);
    double ageHours = DYLDouble(kCacheAgeHrs, 0);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSMutableArray<NSDictionary *> *files = [EMCacheFiles() mutableCopy];
        [files sortUsingComparator:^NSComparisonResult(NSDictionary *a,
                                                        NSDictionary *b) {
            return [a[@"mtime"] compare:b[@"mtime"]]; // 最旧在前
        }];
        unsigned long long total = 0;
        for (NSDictionary *f in files) total += [f[@"bytes"] unsignedLongLongValue];
        unsigned long long limit = maxMB > 0
            ? (unsigned long long)(maxMB * 1048576.0) : ULLONG_MAX;
        NSTimeInterval now = NSDate.date.timeIntervalSince1970;
        unsigned long long freed = 0;
        NSUInteger deleted = 0;
        NSFileManager *fm = NSFileManager.defaultManager;
        for (NSDictionary *f in files) {
            if (sEMCacheCancel) break;
            BOOL expired = ageHours > 0
                && (now - [f[@"mtime"] doubleValue]) / 3600.0 >= ageHours;
            BOOL overLimit = total - freed > limit;
            if (!manual && !expired && !overLimit) continue;
            if ([fm removeItemAtPath:f[@"path"] error:nil]) {
                freed += [f[@"bytes"] unsignedLongLongValue];
                deleted++;
            }
        }
        sEMCacheBusy = NO;
        NSString *result = sEMCacheCancel
            ? [NSString stringWithFormat:@"已停止 · 已释放 %@（%lu 个文件）",
               EMFormatBytes(freed), (unsigned long)deleted]
            : (deleted
               ? [NSString stringWithFormat:@"已释放 %@（%lu 个文件）",
                  EMFormatBytes(freed), (unsigned long)deleted]
               : @"无需清理 · 未发现可清理缓存");
        DYLSetString(kCacheLast, result);
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(result); });
    });
}

void DYLiteExtraMediaPresentCache(void) {
    UIViewController *top = DYLTopVC();
    if (!top) return;
    DYLiteExtraMediaCacheStatistics(^(NSDictionary *stats) {
        NSString *last = DYLString(kCacheLast);
        NSMutableString *msg = [NSMutableString stringWithFormat:
            @"可管理缓存（Library/Caches + 临时目录，插件配置保留）：%@",
            stats[@"text"]];
        if (last.length) [msg appendFormat:@"\n最近清理：%@", last];
        [msg appendString:@"\n清理后使用中可能产生新缓存。"];
        UIAlertController *a = [UIAlertController
            alertControllerWithTitle:@"缓存管理" message:msg
            preferredStyle:UIAlertControllerStyleActionSheet];
        [a addAction:[UIAlertAction actionWithTitle:@"清理全部缓存"
            style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
                UIAlertController *confirm = [UIAlertController
                    alertControllerWithTitle:@"清空全部缓存？"
                    message:@"将清空上述缓存目录，仅保留插件配置。此操作无法恢复。"
                    preferredStyle:UIAlertControllerStyleAlert];
                [confirm addAction:[UIAlertAction actionWithTitle:@"开始清理"
                    style:UIAlertActionStyleDestructive
                    handler:^(UIAlertAction *y) {
                        DYLToast(@"正在清理缓存…");
                        EMCacheClean(YES, ^(NSString *r) {
                            EMHaptic(); DYLToast(r);
                        });
                    }]];
                [confirm addAction:[UIAlertAction actionWithTitle:@"取消"
                    style:UIAlertActionStyleCancel handler:nil]];
                [DYLTopVC() presentViewController:confirm animated:YES completion:nil];
            }]];
        [a addAction:[UIAlertAction actionWithTitle:@"按规则整理（容量/时间）"
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
                if (DYLDouble(kCacheMaxMB, 0) <= 0
                    && DYLDouble(kCacheAgeHrs, 0) <= 0) {
                    DYLToast(@"未设置容量上限或存放时间，无规则可执行");
                    return;
                }
                EMCacheClean(NO, ^(NSString *r) { DYLToast(r); });
            }]];
        if (sEMCacheBusy) {
            [a addAction:[UIAlertAction actionWithTitle:@"停止本次清理"
                style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
                    sEMCacheCancel = YES;
                }]];
        }
        [a addAction:[UIAlertAction actionWithTitle:@"关闭"
            style:UIAlertActionStyleCancel handler:nil]];
        if (a.popoverPresentationController)
            a.popoverPresentationController.sourceView = top.view;
        [top presentViewController:a animated:YES completion:nil];
    });
}

#pragma mark - 播放器巡检（声音增强 / 睡眠定时共用）

static void EMCollectPlayers(UIView *view, NSMutableSet<AVPlayer *> *out, int depth) {
    if (!view || depth > 16) return;
    if ([view.layer isKindOfClass:AVPlayerLayer.class]) {
        AVPlayer *p = [(AVPlayerLayer *)view.layer player];
        if (p) [out addObject:p];
    }
    for (UIView *sub in view.subviews) EMCollectPlayers(sub, out, depth + 1);
}

static NSArray<AVPlayer *> *EMCurrentPlayers(void) {
    NSMutableSet<AVPlayer *> *set = [NSMutableSet set];
    for (UIWindow *win in UIApplication.sharedApplication.windows)
        EMCollectPlayers(win, set, 0);
    return set.allObjects;
}

#pragma mark - 声音增强（MTAudioProcessingTap，+30%…+300%，软削波）

typedef struct {
    float gain;
    BOOL isFloat;
    BOOL isInt16;
} EMBoostContext;

static void EMBoostInit(MTAudioProcessingTapRef tap, void *clientInfo,
                        void **tapStorageOut) {
    EMBoostContext *ctx = calloc(1, sizeof(EMBoostContext));
    ctx->gain = *(float *)clientInfo;
    free(clientInfo); // clientInfo 为调用方 malloc 的 float，拷贝后释放
    *tapStorageOut = ctx;
}
static void EMBoostFinalize(MTAudioProcessingTapRef tap) {
    free(MTAudioProcessingTapGetStorage(tap));
}
static void EMBoostPrepare(MTAudioProcessingTapRef tap, CMItemCount maxFrames,
                           const AudioStreamBasicDescription *format) {
    EMBoostContext *ctx = MTAudioProcessingTapGetStorage(tap);
    ctx->isFloat = (format->mFormatFlags & kAudioFormatFlagIsFloat) != 0;
    ctx->isInt16 = !ctx->isFloat && format->mBitsPerChannel == 16;
    (void)maxFrames;
}
static void EMBoostUnprepare(MTAudioProcessingTapRef tap) { (void)tap; }

static float EMSoftClip(float x) {
    float a = fabsf(x);
    if (a <= 0.9f) return x;
    float y = 0.9f + 0.1f * tanhf((a - 0.9f) / 0.1f);
    return x < 0 ? -y : y;
}

static void EMBoostProcess(MTAudioProcessingTapRef tap, CMItemCount frames,
                           MTAudioProcessingTapFlags flags,
                           AudioBufferList *buffers, CMItemCount *framesOut,
                           MTAudioProcessingTapFlags *flagsOut) {
    EMBoostContext *ctx = MTAudioProcessingTapGetStorage(tap);
    OSStatus st = MTAudioProcessingTapGetSourceAudio(
        tap, frames, buffers, flagsOut, NULL, framesOut);
    if (st != noErr || !ctx || ctx->gain <= 1.0f) return;
    for (UInt32 i = 0; i < buffers->mNumberBuffers; i++) {
        AudioBuffer *buf = &buffers->mBuffers[i];
        if (!buf->mData) continue;
        if (ctx->isFloat) {
            float *samples = buf->mData;
            NSUInteger n = buf->mDataByteSize / sizeof(float);
            for (NSUInteger j = 0; j < n; j++)
                samples[j] = EMSoftClip(samples[j] * ctx->gain);
        } else if (ctx->isInt16) {
            int16_t *samples = buf->mData;
            NSUInteger n = buf->mDataByteSize / sizeof(int16_t);
            for (NSUInteger j = 0; j < n; j++) {
                float v = EMSoftClip((samples[j] / 32768.0f) * ctx->gain);
                samples[j] = (int16_t)lrintf(v * 32767.0f);
            }
        }
        // 其它格式直通，不冒险改样本。
    }
    (void)flags;
}

static const void *kEMBoostPercentKey = &kEMBoostPercentKey;
static const void *kEMBoostTapsKey = &kEMBoostTapsKey;
static NSHashTable<AVPlayerItem *> *sEMBoostItems;

static double EMBoostPercent(void) {
    double p = DYLDouble(kBoostPercent, 0);
    if (p < 30) return 0;          // 未设/过小视为未启用档位
    return MIN(p, 300);
}

static void EMApplyAudioBoost(void) {
    if (!sEMBoostItems)
        sEMBoostItems = [NSHashTable weakObjectsHashTable];
    BOOL on = EMOn(kBoost) && EMBoostPercent() > 0;
    if (!on) {
        for (AVPlayerItem *item in sEMBoostItems.allObjects) {
            item.audioMix = nil;
            objc_setAssociatedObject(item, kEMBoostPercentKey, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(item, kEMBoostTapsKey, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        [sEMBoostItems removeAllObjects];
        return;
    }
    double percent = EMBoostPercent();
    float gain = (float)(1.0 + percent / 100.0);
    for (AVPlayer *player in EMCurrentPlayers()) {
        AVPlayerItem *item = player.currentItem;
        if (!item) continue;
        NSNumber *applied = objc_getAssociatedObject(item, kEMBoostPercentKey);
        if (applied && fabs(applied.doubleValue - percent) < 0.5) continue;
        NSArray<AVPlayerItemTrack *> *tracks = item.tracks;
        NSMutableArray *params = [NSMutableArray array];
        NSMutableArray *taps = [NSMutableArray array];
        for (AVPlayerItemTrack *track in tracks) {
            if (![track.assetTrack.mediaType isEqualToString:AVMediaTypeAudio])
                continue;
            float *gainPtr = malloc(sizeof(float));
            *gainPtr = gain;
            MTAudioProcessingTapCallbacks callbacks = {
                .version = kMTAudioProcessingTapCallbacksVersion_0,
                .clientInfo = gainPtr,
                .init = EMBoostInit,
                .finalize = EMBoostFinalize,
                .prepare = EMBoostPrepare,
                .unprepare = EMBoostUnprepare,
                .process = EMBoostProcess,
            };
            MTAudioProcessingTapRef tap = NULL;
            OSStatus st = MTAudioProcessingTapCreate(
                kCFAllocatorDefault, &callbacks,
                kMTAudioProcessingTapCreationFlag_PostEffects, &tap);
            if (st != noErr || !tap) { free(gainPtr); continue; }
            AVMutableAudioMixInputParameters *param =
                [AVMutableAudioMixInputParameters
                    audioMixInputParametersWithTrack:track.assetTrack];
            param.audioTapProcessor = tap;
            [params addObject:param];
            [taps addObject:(__bridge_transfer id)tap];
        }
        if (!params.count) continue; // 无音轨（图文等）跳过，下轮再试
        AVMutableAudioMix *mix = [AVMutableAudioMix audioMix];
        mix.inputParameters = params;
        item.audioMix = mix;
        objc_setAssociatedObject(item, kEMBoostPercentKey, @(percent),
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(item, kEMBoostTapsKey, taps,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [sEMBoostItems addObject:item];
    }
}

#pragma mark - 后台共播 / 屏蔽系统播放信息

static void EMApplyBackgroundMix(void) {
    if (!EMOn(kBgMix)) return; // 关着不碰宿主音频会话
    AVAudioSession *session = AVAudioSession.sharedInstance;
    [session setCategory:AVAudioSessionCategoryPlayback
                    mode:AVAudioSessionModeDefault
                 options:AVAudioSessionCategoryOptionMixWithOthers
                   error:nil];
    [session setActive:YES error:nil];
}

static IMP sEMOrigSetNowPlaying = NULL;
static void EMSetNowPlaying(id self, SEL _cmd, NSDictionary *info) {
    void (*orig)(id, SEL, NSDictionary *) =
        (void (*)(id, SEL, NSDictionary *))sEMOrigSetNowPlaying;
    if (!orig) return;
    // 灵动岛与锁屏共用同一套系统媒体信息，屏蔽时两者同时隐藏。
    orig(self, _cmd, EMOn(kHideNowPlay) ? nil : info);
}

#pragma mark - 分享栏按钮管理 / 防误建群（文本扫描，最佳努力）

static const void *kEMHiddenByUsKey = &kEMHiddenByUsKey;

static NSString *EMViewText(UIView *view) {
    if ([view isKindOfClass:UIButton.class]) {
        NSString *t = [(UIButton *)view titleForState:UIControlStateNormal];
        if (t.length) return t;
    }
    if ([view isKindOfClass:UILabel.class]) {
        NSString *t = [(UILabel *)view text];
        if (t.length) return t;
    }
    return view.accessibilityLabel;
}

static void EMScanShareViews(UIView *view, NSSet<NSString *> *hiddenTitles,
                             BOOL hideGroup, NSArray<NSString *> *order,
                             NSMutableDictionary<NSValue *, NSMutableArray *> *byParent,
                             int depth) {
    if (!view || depth > 16) return;
    NSString *text = EMTrim(EMViewText(view) ?: @"");
    if (text.length) {
        BOOL shouldHide = (hideGroup && [text containsString:@"建群并发送"])
                       || [hiddenTitles containsObject:text];
        if (shouldHide && !view.hidden) {
            view.hidden = YES;
            objc_setAssociatedObject(view, kEMHiddenByUsKey, @YES,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (order.count && [order containsObject:text] && view.superview
            && view.constraints.count == 0) { // 有约束的视图不重排，避免破版式
            NSValue *key = [NSValue valueWithPointer:
                            (__bridge const void *)view.superview];
            NSMutableArray *group = byParent[key];
            if (!group) { group = [NSMutableArray array]; byParent[key] = group; }
            [group addObject:@{@"view": view, @"text": text}];
        }
    }
    for (UIView *sub in view.subviews)
        EMScanShareViews(sub, hiddenTitles, hideGroup, order, byParent, depth + 1);
}

static void EMUnhideOurViews(UIView *view, int depth) {
    if (!view || depth > 16) return;
    if (objc_getAssociatedObject(view, kEMHiddenByUsKey)) {
        view.hidden = NO;
        objc_setAssociatedObject(view, kEMHiddenByUsKey, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    for (UIView *sub in view.subviews) EMUnhideOurViews(sub, depth + 1);
}

static void EMShareScanTick(void) {
    BOOL menuOn = EMOn(kShareMenu);
    BOOL groupOn = EMOn(kHideGroup);
    if (!menuOn && !groupOn) return;
    NSSet *hidden = menuOn
        ? [NSSet setWithArray:EMSplitList(DYLString(kShareHidden))] : [NSSet set];
    NSArray *order = menuOn ? EMSplitList(DYLString(kShareOrder)) : @[];
    NSMutableDictionary *byParent = [NSMutableDictionary dictionary];
    for (UIWindow *win in UIApplication.sharedApplication.windows)
        EMScanShareViews(win, hidden, groupOn, order, byParent, 0);
    // 同一父视图内按期望顺序重排（仅动命中的兄弟视图）。
    for (NSMutableArray *group in byParent.allValues) {
        if (group.count < 2) continue;
        [group sortUsingComparator:^NSComparisonResult(NSDictionary *a,
                                                        NSDictionary *b) {
            NSUInteger ia = [order indexOfObject:a[@"text"]];
            NSUInteger ib = [order indexOfObject:b[@"text"]];
            return ia < ib ? NSOrderedAscending
                 : ia > ib ? NSOrderedDescending : NSOrderedSame;
        }];
        UIView *parent = [((UIView *)group.firstObject[@"view"]) superview];
        NSUInteger insertAt = NSUIntegerMax;
        for (NSDictionary *e in group)
            insertAt = MIN(insertAt,
                [parent.subviews indexOfObject:e[@"view"]]);
        if (insertAt == NSUIntegerMax) continue;
        BOOL already = YES;
        NSUInteger cursor = insertAt;
        for (NSDictionary *e in group) {
            if (cursor >= parent.subviews.count
                || parent.subviews[cursor] != e[@"view"]) { already = NO; break; }
            cursor++;
        }
        if (already) continue;
        for (NSDictionary *e in group) [(UIView *)e[@"view"] removeFromSuperview];
        for (NSDictionary *e in group) {
            [parent insertSubview:e[@"view"] atIndex:MIN(insertAt,
                                                         parent.subviews.count)];
            insertAt++;
        }
    }
}

#pragma mark - 延长拍摄（setter 探针，默认关时直通）

static NSMutableDictionary<NSString *, NSValue *> *sEMRecordOrigs;

static void EMRecordSetDuration(id self, SEL _cmd, double value) {
    NSString *key = [NSString stringWithFormat:@"%s/%@",
                     class_getName(object_getClass(self)),
                     NSStringFromSelector(_cmd)];
    IMP orig = [sEMRecordOrigs[key] pointerValue];
    if (!orig) { // 继承类未单独登记时找父类登记
        Class cls = class_getSuperclass(object_getClass(self));
        while (cls && !orig) {
            NSString *k = [NSString stringWithFormat:@"%s/%@",
                           class_getName(cls), NSStringFromSelector(_cmd)];
            orig = [sEMRecordOrigs[k] pointerValue];
            cls = class_getSuperclass(cls);
        }
    }
    if (!orig) return;
    double v = value;
    if (EMOn(kRecordLong) && v > 0 && v < 99999) v = 99999;
    ((void (*)(id, SEL, double))orig)(self, _cmd, v);
}

static void EMInstallRecordProbe(void) {
    if (!sEMRecordOrigs) sEMRecordOrigs = [NSMutableDictionary dictionary];
    NSSet<NSString *> *sels = [NSSet setWithObjects:
        @"setMaxDuration:", @"setMaxRecordDuration:", @"setMaxRecordTime:",
        @"setRecordMaxDuration:", @"setMaximumDuration:", nil];
    unsigned int count = 0;
    Class *classes = objc_copyClassList(&count);
    NSUInteger hooked = 0;
    for (unsigned int i = 0; i < count && hooked < 40; i++) {
        Class cls = classes[i];
        NSString *name = NSStringFromClass(cls);
        if (![name containsString:@"Record"]) continue;
        if (![name hasPrefix:@"AWE"] && ![name hasPrefix:@"IES"]
            && ![name containsString:@"Camera"]
            && ![name containsString:@"Capture"]) continue;
        unsigned int mcount = 0;
        Method *methods = class_copyMethodList(cls, &mcount);
        for (unsigned int j = 0; j < mcount; j++) {
            NSString *selName = NSStringFromSelector(method_getName(methods[j]));
            if (![sels containsObject:selName]) continue;
            // 只 hook double/float 参数的 setter，避免改坏整数型。
            const char *types = method_getTypeEncoding(methods[j]);
            if (!types || (!strchr(types, 'd') && !strchr(types, 'f'))) continue;
            IMP orig = NULL;
            if (DYLHook(cls, method_getName(methods[j]),
                        (IMP)EMRecordSetDuration, &orig) && orig
                && orig != (IMP)EMRecordSetDuration) {
                NSString *key = [NSString stringWithFormat:@"%@/%@", name, selName];
                if (!sEMRecordOrigs[key])
                    sEMRecordOrigs[key] = [NSValue valueWithPointer:orig];
                hooked++;
            }
        }
        free(methods);
    }
    free(classes);
}

#pragma mark - 音乐睡眠定时

static NSTimer *sEMSleepTimer;
static double sEMSleepArmedMinutes = -1;

void DYLiteExtraMediaStartMusicSleep(double minutes) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [sEMSleepTimer invalidate];
        sEMSleepTimer = nil;
        sEMSleepArmedMinutes = minutes;
        if (minutes <= 0) return;
        if (!EMOn(kSleep)) { EMNeedOn(kSleep, @"音乐睡眠定时"); return; }
        sEMSleepTimer = [NSTimer scheduledTimerWithTimeInterval:minutes * 60
            repeats:NO block:^(NSTimer *t) {
                for (AVPlayer *p in EMCurrentPlayers()) [p pause];
                DYLToast(@"睡眠定时到，已暂停播放");
                sEMSleepArmedMinutes = -1;
            }];
        DYLToast([NSString stringWithFormat:@"睡眠定时 %.0f 分钟后暂停", minutes]);
    });
}

#pragma mark - 安装 / 刷新

static NSTimer *sEMShareTimer;
static NSTimer *sEMBoostTimer;
static BOOL sEMDidLaunchCache = NO;
static BOOL sEMWasActive = NO;

void DYLiteExtraMediaRefresh(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL shareWanted = EMOn(kShareMenu) || EMOn(kHideGroup);
        if (shareWanted && !sEMShareTimer) {
            sEMShareTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                repeats:YES block:^(NSTimer *t) { EMShareScanTick(); }];
            EMShareScanTick();
        } else if (!shareWanted && sEMShareTimer) {
            [sEMShareTimer invalidate];
            sEMShareTimer = nil;
            for (UIWindow *win in UIApplication.sharedApplication.windows)
                EMUnhideOurViews(win, 0);
        }
        BOOL boostWanted = EMOn(kBoost) && EMBoostPercent() > 0;
        if (boostWanted && !sEMBoostTimer) {
            sEMBoostTimer = [NSTimer scheduledTimerWithTimeInterval:2.0
                repeats:YES block:^(NSTimer *t) { EMApplyAudioBoost(); }];
        } else if (!boostWanted && sEMBoostTimer) {
            [sEMBoostTimer invalidate];
            sEMBoostTimer = nil;
        }
        EMApplyAudioBoost();
        EMApplyBackgroundMix();
        double sleepMin = DYLDouble(kSleepMinutes, 0);
        if (EMOn(kSleep) && sleepMin > 0
            && fabs(sleepMin - sEMSleepArmedMinutes) > 0.01) {
            DYLiteExtraMediaStartMusicSleep(sleepMin);
        } else if (!EMOn(kSleep) && sEMSleepTimer) {
            DYLiteExtraMediaStartMusicSleep(0);
        }
    });
}

void DYLiteExtraMediaInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // 屏蔽系统播放信息：hook 常驻，运行时查开关。
        DYLHook(MPNowPlayingInfoCenter.class,
                @selector(setNowPlayingInfo:),
                (IMP)EMSetNowPlaying, &sEMOrigSetNowPlaying);
        EMInstallRecordProbe();

        NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
        [center addObserverForName:DYLiteSettingsChangedNotification
            object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *n) { DYLiteExtraMediaRefresh(); }];
        [center addObserverForName:UIApplicationDidBecomeActiveNotification
            object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *n) {
                EMApplyBackgroundMix();
                if (sEMWasActive && EMOn(kCacheReturn)) {
                    EMCacheClean(YES, ^(NSString *r) {
                        DYLToast([@"回前台清理：" stringByAppendingString:r]);
                    });
                }
                sEMWasActive = YES;
            }];
        [center addObserverForName:UIApplicationWillResignActiveNotification
            object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *n) { EMApplyBackgroundMix(); }];

        DYLiteExtraMediaRefresh();

        // 启动清理 / 自动整理：延迟执行避开冷启动高峰，只跑一次。
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC),
            dispatch_get_main_queue(), ^{
                if (sEMDidLaunchCache) return;
                sEMDidLaunchCache = YES;
                if (EMOn(kCacheLaunch)) {
                    EMCacheClean(YES, ^(NSString *r) {
                        DYLToast([@"启动清理：" stringByAppendingString:r]);
                    });
                } else if (EMOn(kCacheAuto)) {
                    EMCacheClean(NO, nil);
                }
            });
    });
}
