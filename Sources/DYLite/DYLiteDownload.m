// DYLiteDownload.m
// 见 DYLiteDownload.h。凭功能清单自写：私有模型一律经 DYLGet 做 KVC 探测，
// 探测不到就弹窗说明，不假设任何私有类名/字段一定存在。

#import "DYLiteDownload.h"
#import "DYLiteCore.h"

#import <AVFoundation/AVFoundation.h>
#import <Photos/Photos.h>
#import <objc/runtime.h>

#pragma mark - 配置键

static NSString *const kDYLKeyDownload  = @"tool.download";
static NSString *const kDYLKeyParser    = @"tool.parser";
static NSString *const kDYLKeyParserURL = @"tool.parserURL";

typedef NS_ENUM(NSInteger, DYLCollectMode) {
    DYLCollectModeVideo = 0,
    DYLCollectModeCover,
    DYLCollectModeMusic,
};

typedef NS_ENUM(NSInteger, DYLDownloadPurpose) {
    DYLDownloadPurposeVideo = 0,
    DYLDownloadPurposeCover,
    DYLDownloadPurposeMusic,
};

#pragma mark - 私有接口

@interface DYLiteDownload () <NSURLSessionDownloadDelegate, UIGestureRecognizerDelegate>
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSMutableDictionary *> *contexts;
+ (instancetype)sharedDownloader;
+ (BOOL)isPlayerLikeView:(UIView *)view;
+ (void)attachLongPressToViewIfNeeded:(UIView *)view;
+ (void)scanForPlayerViews;
+ (void)scanViewTree:(UIView *)view depth:(NSInteger)depth;
+ (id)resolveCurrentModel;
+ (void)parserURLForSource:(NSURL *)source
                completion:(void (^)(NSURL * _Nullable))completion;
+ (void)requestPhotosAuthorization:(void (^)(BOOL granted))completion;
+ (void)saveToPhotosWithChange:(void (^)(void))change
                     filePath:(NSString *)path
                  successText:(NSString *)successText;
+ (void)saveVideoFileAtPath:(NSString *)path;
+ (void)saveCoverFileAtPath:(NSString *)path;
+ (void)shareMusicFileAtPath:(NSString *)path;
- (void)scanTick:(NSTimer *)timer;
- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture;
- (void)startDownloadURL:(NSURL *)url purpose:(DYLDownloadPurpose)purpose title:(NSString *)title;
@end

static __weak id _currentModel = nil;
static BOOL _installed = NO;
static NSTimer *_scanTimer = nil;
static NSTimeInterval _lastMenuTime = 0;
static const void *kDYLAttachedKey = &kDYLAttachedKey;

#pragma mark - 基础工具

static BOOL DYLEnabled(void) {
    return DYLBool(kDYLKeyDownload, NO);          // 默认关
}

static BOOL DYLParserEnabled(void) {
    return DYLBool(kDYLKeyParser, NO);            // 默认关
}

static void DYLAlert(NSString *title, NSString *message) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top || [top isKindOfClass:[UIAlertController class]]) {
            DYLToast(message);
            return;
        }
        UIAlertController *alert =
            [UIAlertController alertControllerWithTitle:title
                                                message:message
                                         preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"知道了"
                                                  style:UIAlertActionStyleDefault
                                                handler:nil]];
        [top presentViewController:alert animated:YES completion:nil];
    });
}

/// 私有字段探测失败时的统一说明：说清试过什么、可能为什么、用户能做什么。
static void DYLProbeFailureAlert(NSString *what, NSString *triedFields) {
    DYLAlert([NSString stringWithFormat:@"没找到%@", what],
             [NSString stringWithFormat:
              @"已探测字段：%@。\n\n可能原因：当前不在视频播放页、当前作品模型尚未设置"
              @"（需宿主调用 +setCurrentModel:，或先在视频上长按一次）、"
              @"或 App 版本更新后私有字段已改名。\n请先打开一个视频再重试；"
              @"若仍失败，说明该版本的字段结构已变化，需要更新探测字段表。",
              triedFields]);
}

static BOOL DYLContains(NSString *haystack, NSString *needle) {
    return haystack.length && needle.length &&
           [haystack rangeOfString:needle].location != NSNotFound;
}

/// 把字符串/NSURL 归一化为 http(s) URL，其余一律 nil。
static NSURL *DYLHTTPURL(id value) {
    if ([value isKindOfClass:[NSURL class]]) {
        NSURL *url = (NSURL *)value;
        NSString *scheme = url.scheme.lowercaseString;
        return ([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"])
               && url.host.length ? url : nil;
    }
    if (![value isKindOfClass:[NSString class]]) return nil;
    NSString *s = [(NSString *)value stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([s hasPrefix:@"//"]) s = [@"https:" stringByAppendingString:s];
    if (![s hasPrefix:@"http://"] && ![s hasPrefix:@"https://"]) return nil;
    NSURL *url = [NSURL URLWithString:s];
    return url.host.length ? url : nil;
}

static BOOL DYLURLPathHasAnyExtension(NSURL *url, NSArray<NSString *> *exts) {
    NSString *ext = url.path.pathExtension.lowercaseString;
    return ext.length && [exts containsObject:ext];
}

static BOOL DYLIsImageURL(NSURL *url) {
    return DYLURLPathHasAnyExtension(url, @[@"jpg", @"jpeg", @"png", @"webp", @"gif", @"heic"]);
}

static BOOL DYLIsAudioURL(NSURL *url) {
    return DYLURLPathHasAnyExtension(url, @[@"mp3", @"m4a", @"aac", @"wav", @"ogg", @"flac"]);
}

static BOOL DYLIsVideoFileURL(NSURL *url) {
    return DYLURLPathHasAnyExtension(url, @[@"mp4", @"mov", @"m4v", @"webm"]);
}

static double DYLNumberValue(id value) {
    if ([value isKindOfClass:[NSNumber class]]) return [(NSNumber *)value doubleValue];
    if ([value isKindOfClass:[NSString class]]) return [(NSString *)value doubleValue];
    return 0;
}

/// 统一取值：字典直接取，其余走 DYLGet 安全 KVC。
static id DYLValue(id object, NSString *key) {
    if (!object || !key.length) return nil;
    if ([object isKindOfClass:[NSDictionary class]]) return [(NSDictionary *)object objectForKey:key];
    if ([object isKindOfClass:[NSArray class]] ||
        [object isKindOfClass:[NSString class]] ||
        [object isKindOfClass:[NSNumber class]] ||
        [object isKindOfClass:[NSURL class]]) return nil;
    return DYLGet(object, key);
}

/// 从一个节点提取码率/分辨率提示，换算成评分点数（码率为主）。
static double DYLHintFromNode(id node) {
    double hint = 0;
    for (NSString *key in @[@"bitRate", @"bit_rate", @"bitrate", @"BR", @"br"]) {
        double v = DYLNumberValue(DYLValue(node, key));
        if (v > 0) {
            // >10000 视为 bps 换算成 kbps；否则视为已是 kbps。
            hint = MAX(hint, v > 10000 ? v / 1000.0 : v);
            break;
        }
    }
    double w = DYLNumberValue(DYLValue(node, @"width"));
    double h = DYLNumberValue(DYLValue(node, @"height"));
    if (w <= 0) w = DYLNumberValue(DYLValue(node, @"videoWidth"));
    if (h <= 0) h = DYLNumberValue(DYLValue(node, @"videoHeight"));
    if (w > 0 && h > 0) hint += (w * h) / 100000.0;   // 分辨率只作次要参考
    return hint;
}

#pragma mark - 候选 URL 收集（KVC 探测核心）

static NSArray<NSString *> *DYLKeysForMode(DYLCollectMode mode) {
    switch (mode) {
        case DYLCollectModeVideo:
            return @[@"bitRate", @"bit_rate", @"bitRateList", @"bit_rate_list",
                     @"video", @"playAddr", @"play_addr",
                     @"downloadAddr", @"download_addr",
                     @"h264PlayAddr", @"h265PlayAddr", @"videoPlayAddr",
                     @"playApi", @"play_url", @"playUrl",
                     @"downloadUrl", @"download_url", @"videoUrl", @"video_url",
                     @"noWatermarkUrl", @"no_watermark_url",
                     @"data", @"result", @"aweme", @"item",
                     @"urlList", @"url_list", @"url"];
        case DYLCollectModeCover:
            return @[@"originCover", @"origin_cover", @"cover",
                     @"dynamicCover", @"dynamic_cover",
                     @"coverUrl", @"cover_url", @"video",
                     @"data", @"result", @"aweme", @"item",
                     @"urlList", @"url_list", @"url"];
        case DYLCollectModeMusic:
            return @[@"music", @"musicInfo", @"music_info", @"audio", @"song",
                     @"audioUrl", @"audio_url", @"musicUrl", @"music_url",
                     @"playUrl", @"play_url",
                     @"data", @"result", @"aweme", @"item",
                     @"urlList", @"url_list", @"url", @"uri"];
    }
    return @[];
}

/// 字典里不在固定表内、但名字像目标资源的键也纳入（兼容解析接口的 JSON）。
static BOOL DYLKeyRelevantForMode(NSString *key, DYLCollectMode mode) {
    NSString *k = key.lowercaseString;
    // 与目标无关的分支一律不进，避免把头像/作者/评论里的 URL 误当资源。
    for (NSString *bad in @[@"author", @"user", @"avatar", @"comment",
                            @"statistic", @"shareinfo", @"share_info", @"poi"]) {
        if (DYLContains(k, bad)) return NO;
    }
    switch (mode) {
        case DYLCollectModeVideo:
            if (DYLContains(k, @"cover") || DYLContains(k, @"music") ||
                DYLContains(k, @"audio") || DYLContains(k, @"thumb")) return NO;
            return DYLContains(k, @"play") || DYLContains(k, @"download") ||
                   DYLContains(k, @"video") || DYLContains(k, @"url") ||
                   DYLContains(k, @"bitrate") || DYLContains(k, @"bit_rate");
        case DYLCollectModeCover:
            return DYLContains(k, @"cover") || DYLContains(k, @"poster") ||
                   DYLContains(k, @"url");
        case DYLCollectModeMusic:
            if (DYLContains(k, @"cover") || DYLContains(k, @"avatar")) return NO;
            return DYLContains(k, @"music") || DYLContains(k, @"audio") ||
                   DYLContains(k, @"song") || DYLContains(k, @"play") ||
                   DYLContains(k, @"url");
    }
    return NO;
}

static double DYLScoreForURL(NSURL *url, NSString *path, double hint, DYLCollectMode mode) {
    double score = hint;
    NSString *p = path.lowercaseString;
    NSString *u = url.absoluteString.lowercaseString;

    switch (mode) {
        case DYLCollectModeVideo:
            if (DYLContains(p, @"downloadaddr") || DYLContains(p, @"download_url") ||
                DYLContains(p, @"nowatermark") || DYLContains(p, @"no_watermark")) score += 400;
            if (DYLContains(p, @"playaddr") || DYLContains(p, @"playapi")) score += 300;
            if (DYLContains(p, @"bitrate") || DYLContains(p, @"bit_rate")) score += 200;
            if (DYLIsVideoFileURL(url)) score += 150;
            if (DYLContains(u, @"mime_type=video") || DYLContains(u, @".mp4")) score += 100;
            // 带水印标记的地址重罚，宁可选次高码率的无水印地址。
            if (DYLContains(u, @"watermark") || DYLContains(u, @"wm=1") ||
                DYLContains(p, @"watermark")) score -= 100000;
            break;
        case DYLCollectModeCover:
            if (DYLContains(p, @"origincover") || DYLContains(p, @"origin_cover")) score += 400;
            else if (DYLContains(p, @"cover")) score += 300;
            if (DYLContains(p, @"dynamiccover")) score -= 50;  // 动图封面次选
            if (DYLIsImageURL(url)) score += 150;
            break;
        case DYLCollectModeMusic:
            if (DYLContains(p, @"music") || DYLContains(p, @"audio")) score += 300;
            if (DYLIsAudioURL(url)) score += 200;
            break;
    }
    return score;
}

static BOOL DYLLeafAcceptable(NSURL *url, NSString *path, DYLCollectMode mode) {
    NSString *p = path.lowercaseString;
    switch (mode) {
        case DYLCollectModeVideo:
            return !DYLIsImageURL(url) && !DYLIsAudioURL(url);
        case DYLCollectModeCover:
            if (DYLIsVideoFileURL(url) || DYLIsAudioURL(url)) return NO;
            // 无扩展名的 CDN 地址只在封面路径下才接受。
            return DYLIsImageURL(url) || DYLContains(p, @"cover") || DYLContains(p, @"poster");
        case DYLCollectModeMusic:
            if (DYLIsImageURL(url) || DYLIsVideoFileURL(url)) return NO;
            return DYLIsAudioURL(url) || DYLContains(p, @"music") ||
                   DYLContains(p, @"audio") || DYLContains(p, @"playurl") ||
                   DYLContains(p, @"play_url");
    }
    return NO;
}

/// 深度受限、带环路保护地遍历模型图，收集候选 URL 及评分。
static void DYLCollect(id node, NSInteger depth, NSString *path, double hint,
                       NSMutableSet<NSValue *> *visited,
                       NSMutableArray<NSMutableDictionary *> *out,
                       DYLCollectMode mode) {
    if (!node || depth > 8) return;

    NSURL *leaf = DYLHTTPURL(node);
    if (leaf) {
        if (DYLLeafAcceptable(leaf, path, mode)) {
            [out addObject:[@{@"url": leaf,
                              @"score": @(DYLScoreForURL(leaf, path, hint, mode))}
                            mutableCopy]];
        }
        return;
    }
    if ([node isKindOfClass:[NSString class]] ||
        [node isKindOfClass:[NSNumber class]] ||
        [node isKindOfClass:[NSURL class]]) return;

    if ([node isKindOfClass:[NSArray class]]) {
        NSArray *array = (NSArray *)node;
        NSUInteger limit = MIN(array.count, (NSUInteger)64);
        for (NSUInteger i = 0; i < limit; i++) {
            DYLCollect(array[i], depth + 1,
                       [NSString stringWithFormat:@"%@[%lu]", path, (unsigned long)i],
                       hint, visited, out, mode);
        }
        return;
    }

    NSValue *identity = [NSValue valueWithPointer:(__bridge const void *)node];
    if ([visited containsObject:identity]) return;
    [visited addObject:identity];

    double localHint = MAX(hint, DYLHintFromNode(node));
    NSArray<NSString *> *keys = DYLKeysForMode(mode);
    NSMutableSet<NSString *> *tried = [NSMutableSet set];

    for (NSString *key in keys) {
        [tried addObject:key];
        id value = DYLValue(node, key);
        if (!value) continue;
        // bitRate 键在某些节点上是数值（已计入 hint），在另一些节点上是数组；
        // 只有容器/字符串才继续下钻。
        if ([value isKindOfClass:[NSNumber class]]) continue;
        DYLCollect(value, depth + 1,
                   path.length ? [path stringByAppendingFormat:@".%@", key] : key,
                   localHint, visited, out, mode);
    }

    // 字典额外扫描名字相关的键（主要服务于自定义解析接口返回的 JSON）。
    if ([node isKindOfClass:[NSDictionary class]]) {
        for (id rawKey in [(NSDictionary *)node allKeys]) {
            if (![rawKey isKindOfClass:[NSString class]]) continue;
            NSString *key = (NSString *)rawKey;
            if ([tried containsObject:key]) continue;
            if (!DYLKeyRelevantForMode(key, mode)) continue;
            id value = [(NSDictionary *)node objectForKey:key];
            if (!value || [value isKindOfClass:[NSNumber class]]) continue;
            DYLCollect(value, depth + 1,
                       path.length ? [path stringByAppendingFormat:@".%@", key] : key,
                       localHint, visited, out, mode);
        }
    }
}

/// 在模型（或解析 JSON）里找评分最高的资源 URL；找不到返回 nil。
static NSURL *DYLBestURL(id root, DYLCollectMode mode) {
    if (!root) return nil;
    NSMutableArray<NSMutableDictionary *> *candidates = [NSMutableArray array];
    DYLCollect(root, 0, @"", 0, [NSMutableSet set], candidates, mode);
    if (!candidates.count) return nil;

    // 同一 URL 只保留最高分。
    NSMutableDictionary<NSString *, NSMutableDictionary *> *byURL = [NSMutableDictionary dictionary];
    for (NSMutableDictionary *c in candidates) {
        NSString *key = [(NSURL *)c[@"url"] absoluteString];
        NSMutableDictionary *old = byURL[key];
        if (!old || [c[@"score"] doubleValue] > [old[@"score"] doubleValue]) byURL[key] = c;
    }
    NSArray<NSMutableDictionary *> *sorted =
        [byURL.allValues sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            double sa = [a[@"score"] doubleValue], sb = [b[@"score"] doubleValue];
            return sa < sb ? NSOrderedDescending : (sa > sb ? NSOrderedAscending : NSOrderedSame);
        }];
    NSLog(@"[DYLiteDownload] mode=%ld candidates=%lu",
          (long)mode, (unsigned long)sorted.count);
    return sorted.firstObject[@"url"];
}

/// 找作品的分享/网页地址，供自定义解析模板的 {url} 使用。
static NSURL *DYLFindSourceURL(id node, NSInteger depth, NSMutableSet<NSValue *> *visited) {
    if (!node || depth > 5) return nil;
    NSURL *leaf = DYLHTTPURL(node);
    if (leaf) {
        return (!DYLIsImageURL(leaf) && !DYLIsAudioURL(leaf) && !DYLIsVideoFileURL(leaf))
               ? leaf : nil;
    }
    if ([node isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)node) {
            NSURL *found = DYLFindSourceURL(item, depth + 1, visited);
            if (found) return found;
        }
        return nil;
    }
    if ([node isKindOfClass:[NSString class]] ||
        [node isKindOfClass:[NSNumber class]] ||
        [node isKindOfClass:[NSURL class]]) return nil;

    NSValue *identity = [NSValue valueWithPointer:(__bridge const void *)node];
    if ([visited containsObject:identity]) return nil;
    [visited addObject:identity];

    for (NSString *key in @[@"shareUrl", @"share_url", @"shareURL",
                            @"webpageUrl", @"webUrl", @"itemUrl", @"awemeUrl",
                            @"shareInfo", @"share_info", @"url"]) {
        id value = DYLValue(node, key);
        if (!value || [value isKindOfClass:[NSNumber class]]) continue;
        NSURL *found = DYLFindSourceURL(value, depth + 1, visited);
        if (found) return found;
    }
    return nil;
}

#pragma mark - 当前模型解析 / 反查

/// 判断一个对象是否像作品模型：至少能探到 video / music / cover 之一。
static BOOL DYLLooksLikeModel(id object) {
    if (!object) return NO;
    if ([object isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)object;
        return dict[@"video"] || dict[@"music"] || dict[@"cover"] ||
               dict[@"playAddr"] || dict[@"downloadAddr"];
    }
    if ([object isKindOfClass:[NSString class]] ||
        [object isKindOfClass:[NSNumber class]] ||
        [object isKindOfClass:[NSArray class]] ||
        [object isKindOfClass:[UIView class]] ||
        [object isKindOfClass:[UIViewController class]]) return NO;
    return DYLValue(object, @"video") || DYLValue(object, @"music") ||
           DYLValue(object, @"cover") || DYLValue(object, @"playAddr") ||
           DYLValue(object, @"downloadAddr");
}

static id DYLModelFromHolder(id holder) {
    if (!holder) return nil;
    for (NSString *key in @[@"model", @"awemeModel", @"aweme", @"videoModel",
                            @"itemModel", @"dataModel", @"cellModel", @"item"]) {
        id value = DYLValue(holder, key);
        if (DYLLooksLikeModel(value)) return value;
    }
    return nil;
}

/// 沿手势 View 的 superview 链 + 响应链反查模型。
static id DYLModelFromViewChain(UIView *view) {
    UIView *current = view;
    for (NSInteger i = 0; current && i < 16; i++) {
        id model = DYLModelFromHolder(current);
        if (model) return model;
        current = current.superview;
    }
    UIResponder *responder = view;
    for (NSInteger i = 0; responder && i < 16; i++) {
        if ([responder isKindOfClass:[UIViewController class]]) {
            id model = DYLModelFromHolder(responder);
            if (model) return model;
        }
        responder = responder.nextResponder;
    }
    return nil;
}

/// 在 View 树里有限深度搜索模型（下载入口没有手势 View 时用）。
static id DYLModelFromViewTree(UIView *view, NSInteger depth, NSMutableSet<NSValue *> *visited) {
    if (!view || depth > 10) return nil;
    NSValue *identity = [NSValue valueWithPointer:(__bridge const void *)view];
    if ([visited containsObject:identity]) return nil;
    [visited addObject:identity];

    id model = DYLModelFromHolder(view);
    if (model) return model;
    for (UIView *subview in view.subviews) {
        model = DYLModelFromViewTree(subview, depth + 1, visited);
        if (model) return model;
    }
    return nil;
}

#pragma mark - UIView 分类（仅用于发现新出现的播放 View）

@interface UIView (DYLiteDownloadPrivate)
- (void)dyl_didMoveToWindow;
@end

@implementation UIView (DYLiteDownloadPrivate)
- (void)dyl_didMoveToWindow {
    // install 后与原实现交换，这里调用的是原 -didMoveToWindow。
    [self dyl_didMoveToWindow];
    if (!self.window || !DYLEnabled()) return;
    if ([DYLiteDownload isPlayerLikeView:self]) {
        UIView *view = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [DYLiteDownload attachLongPressToViewIfNeeded:view];
        });
    }
}
@end

#pragma mark - DYLiteDownload

@implementation DYLiteDownload

+ (instancetype)sharedDownloader {
    static DYLiteDownload *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[DYLiteDownload alloc] init];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _contexts = [NSMutableDictionary dictionary];
        NSURLSessionConfiguration *config =
            [NSURLSessionConfiguration defaultSessionConfiguration];
        config.timeoutIntervalForRequest = 60;
        config.timeoutIntervalForResource = 600;
        // delegate 回调走主队列：进度 toast / 弹窗 / 相册保存都免再切线程。
        _session = [NSURLSession sessionWithConfiguration:config
                                                 delegate:self
                                            delegateQueue:[NSOperationQueue mainQueue]];
    }
    return self;
}

#pragma mark 安装与长按手势

+ (void)install {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self install]; });
        return;
    }
    if (_installed) return;
    _installed = YES;

    // 一次性方法交换：新播放 View 上屏时立刻附加手势（无 Substrate）。
    Method original = class_getInstanceMethod([UIView class], @selector(didMoveToWindow));
    Method swizzled = class_getInstanceMethod([UIView class], @selector(dyl_didMoveToWindow));
    if (original && swizzled) method_exchangeImplementations(original, swizzled);

    // 兜底巡检：交换漏掉的、或尺寸后才变大的播放 View 靠它补上。
    // 开关关闭时 scanForPlayerViews 直接返回，不做遍历。
    _scanTimer = [NSTimer timerWithTimeInterval:2.0
                                         target:[self sharedDownloader]
                                       selector:@selector(scanTick:)
                                       userInfo:nil
                                        repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:_scanTimer forMode:NSRunLoopCommonModes];

    [self scanForPlayerViews];
}

- (void)scanTick:(NSTimer *)timer {
    [DYLiteDownload scanForPlayerViews];
}

+ (BOOL)isPlayerLikeView:(UIView *)view {
    if (!view) return NO;
    NSString *name = NSStringFromClass([view class]).lowercaseString;
    for (NSString *hint in @[@"player", @"videoplay", @"playview",
                             @"videoengine", @"videoview", @"awemeplay", @"feedplay"]) {
        if (DYLContains(name, hint)) return YES;
    }
    if ([view.layer isKindOfClass:[AVPlayerLayer class]]) return YES;
    for (CALayer *sublayer in view.layer.sublayers) {
        if ([sublayer isKindOfClass:[AVPlayerLayer class]]) return YES;
    }
    return NO;
}

+ (void)attachLongPressToViewIfNeeded:(UIView *)view {
    if (!view || !DYLEnabled()) return;
    if (objc_getAssociatedObject(view, kDYLAttachedKey)) return;
    // 太小的多半是缩略图/图标，等它长大后巡检再补。
    if (view.bounds.size.width < 160 || view.bounds.size.height < 160) return;

    UILongPressGestureRecognizer *gesture =
        [[UILongPressGestureRecognizer alloc]
            initWithTarget:[self sharedDownloader]
                    action:@selector(handleLongPress:)];
    gesture.minimumPressDuration = 0.55;
    gesture.numberOfTouchesRequired = 1;
    gesture.cancelsTouchesInView = NO;   // 不抢宿主 App 自己的触摸
    gesture.delegate = [self sharedDownloader];
    [view addGestureRecognizer:gesture];
    objc_setAssociatedObject(view, kDYLAttachedKey, @YES,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

+ (void)scanViewTree:(UIView *)view depth:(NSInteger)depth {
    if (!view || depth > 14) return;
    if ([self isPlayerLikeView:view]) [self attachLongPressToViewIfNeeded:view];
    for (UIView *subview in view.subviews) {
        [self scanViewTree:subview depth:depth + 1];
    }
}

+ (void)scanForPlayerViews {
    if (!DYLEnabled()) return;
    NSMutableArray<UIWindow *> *windows = [NSMutableArray array];
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            [windows addObjectsFromArray:[(UIWindowScene *)scene windows]];
        }
    } else {
        [windows addObjectsFromArray:[UIApplication sharedApplication].windows];
    }
    for (UIWindow *window in windows) {
        if (!window.hidden) [self scanViewTree:window depth:0];
    }
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
    if (!DYLEnabled() || gesture.state != UIGestureRecognizerStateBegan) return;

    // 嵌套的多个播放 View 可能同时触发，只弹一次。
    NSTimeInterval now = [NSDate date].timeIntervalSince1970;
    if (now - _lastMenuTime < 0.8) return;
    _lastMenuTime = now;

    id model = DYLModelFromViewChain(gesture.view);
    if (model) _currentModel = model;

    UIViewController *top = DYLTopVC();
    if (!top || [top isKindOfClass:[UIAlertController class]]) return;

    UIAlertController *menu =
        [UIAlertController alertControllerWithTitle:@"下载"
                                            message:nil
                                     preferredStyle:UIAlertControllerStyleActionSheet];
    [menu addAction:[UIAlertAction actionWithTitle:@"下载无水印视频"
                                             style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction *action) {
                                               [DYLiteDownload downloadCurrent];
                                           }]];
    [menu addAction:[UIAlertAction actionWithTitle:@"保存封面"
                                             style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction *action) {
                                               [DYLiteDownload downloadCover];
                                           }]];
    [menu addAction:[UIAlertAction actionWithTitle:@"导出背景音乐"
                                             style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction *action) {
                                               [DYLiteDownload downloadMusic];
                                           }]];
    [menu addAction:[UIAlertAction actionWithTitle:@"取消"
                                             style:UIAlertActionStyleCancel
                                           handler:nil]];
    if (menu.popoverPresentationController) {
        menu.popoverPresentationController.sourceView = gesture.view;
        menu.popoverPresentationController.sourceRect = gesture.view.bounds;
    }
    [top presentViewController:menu animated:YES completion:nil];
}

#pragma mark 当前模型

+ (void)setCurrentModel:(id)model {
    _currentModel = model;
}

/// 当前模型：优先宿主设置的；没有就从顶层页面反查并缓存。
+ (id)resolveCurrentModel {
    if (_currentModel) return _currentModel;
    UIViewController *top = DYLTopVC();
    id model = DYLModelFromHolder(top);
    if (!model && top.view) {
        model = DYLModelFromViewTree(top.view, 0, [NSMutableSet set]);
    }
    if (model) _currentModel = model;
    return model;
}

#pragma mark 自定义解析（tool.parser，默认关）

/// 用用户自填模板解析。模板不含 {url}、非 http(s)、请求失败或
/// 响应里找不到视频 URL 时，completion(nil)，由调用方回退本地探测。
/// 不内置任何接口/Key；请求不带 Cookie（ephemeral 会话 + 禁止接受）。
+ (void)parserURLForSource:(NSURL *)source
                completion:(void (^)(NSURL * _Nullable))completion {
    NSString *template = [DYLString(kDYLKeyParserURL)
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!template.length || !DYLContains(template, @"{url}") || !source) {
        if (!template.length) {
            DYLToast(@"未填写解析模板（tool.parserURL），已回退本地下载");
        } else if (!DYLContains(template, @"{url}")) {
            DYLToast(@"解析模板缺少 {url} 占位符，已回退本地下载");
        }
        completion(nil);
        return;
    }

    NSMutableCharacterSet *allowed = [NSMutableCharacterSet alphanumericCharacterSet];
    [allowed addCharactersInString:@"-._~"];
    NSString *encoded =
        [source.absoluteString stringByAddingPercentEncodingWithAllowedCharacters:allowed];
    NSString *filled = [template stringByReplacingOccurrencesOfString:@"{url}"
                                                           withString:encoded ?: @""];
    NSURL *requestURL = DYLHTTPURL(filled);
    if (!requestURL) {
        DYLToast(@"解析模板不是有效的 http(s) 地址，已回退本地下载");
        completion(nil);
        return;
    }

    NSURLSessionConfiguration *config =
        [NSURLSessionConfiguration ephemeralSessionConfiguration];
    config.HTTPCookieStorage = nil;
    config.HTTPCookieAcceptPolicy = NSHTTPCookieAcceptPolicyNever;
    config.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    config.timeoutIntervalForRequest = 20;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:config];

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:requestURL];
    request.HTTPMethod = @"GET";
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    // 明确不设置 Cookie / Authorization：不向用户自填接口上传登录态。

    DYLToast(@"正在用自定义解析接口解析…");
    [[session dataTaskWithRequest:request
                completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSURL *result = nil;
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        if (!error && data.length && status >= 200 && status < 400) {
            id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if (json) result = DYLBestURL(json, DYLCollectModeVideo);
            if (!result) {
                NSString *body = [[NSString alloc] initWithData:data
                                                       encoding:NSUTF8StringEncoding];
                result = DYLHTTPURL(body);
                if (!result && body.length) {
                    // 纯文本响应里捞第一个像视频的 URL。
                    NSRegularExpression *regex =
                        [NSRegularExpression regularExpressionWithPattern:@"https?://[^\\s\"'<>]+"
                                                                  options:0 error:nil];
                    for (NSTextCheckingResult *match in
                         [regex matchesInString:body options:0
                                          range:NSMakeRange(0, body.length)]) {
                        NSURL *candidate =
                            DYLHTTPURL([body substringWithRange:match.range]);
                        if (candidate && !DYLIsImageURL(candidate) &&
                            !DYLIsAudioURL(candidate)) {
                            result = candidate;
                            break;
                        }
                    }
                }
            }
        }
        [session finishTasksAndInvalidate];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!result) DYLToast(@"自定义解析未返回可用地址，已回退本地下载");
            completion(result);
        });
    }] resume];
}

#pragma mark 下载引擎（进度 toast）

- (void)startDownloadURL:(NSURL *)url
                 purpose:(DYLDownloadPurpose)purpose
                   title:(NSString *)title {
    if (!url) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        DYLToast([NSString stringWithFormat:@"%@：开始下载…", title]);
        NSURLSessionDownloadTask *task = [self.session downloadTaskWithURL:url];
        self.contexts[@(task.taskIdentifier)] =
            [@{@"purpose": @(purpose),
               @"title": title,
               @"sourceURL": url,
               @"lastPercent": @(-1),
               @"finished": @NO} mutableCopy];
        [task resume];
    });
}

- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)task
      didWriteData:(int64_t)bytesWritten
 totalBytesWritten:(int64_t)totalBytesWritten
totalBytesExpectedToWrite:(int64_t)totalBytesExpectedToWrite {
    NSMutableDictionary *context = self.contexts[@(task.taskIdentifier)];
    if (!context || totalBytesExpectedToWrite <= 0) return;
    NSInteger percent =
        (NSInteger)((double)totalBytesWritten / (double)totalBytesExpectedToWrite * 100.0);
    percent = MIN(MAX(percent, 0), 100);
    NSInteger last = [context[@"lastPercent"] integerValue];
    // 每涨 10% 报一次，避免 toast 刷屏。
    if (percent >= last + 10 || (percent == 100 && last < 100)) {
        context[@"lastPercent"] = @(percent);
        DYLToast([NSString stringWithFormat:@"%@：%ld%%",
                  context[@"title"], (long)percent]);
    }
}

- (NSString *)extensionForContext:(NSDictionary *)context
                         response:(NSURLResponse *)response {
    NSSet<NSString *> *known = [NSSet setWithArray:
        @[@"mp4", @"mov", @"m4v", @"jpg", @"jpeg", @"png", @"webp",
          @"mp3", @"m4a", @"aac", @"wav"]];
    NSString *suggested = response.suggestedFilename.pathExtension.lowercaseString;
    if ([known containsObject:suggested]) return suggested;
    NSString *fromURL = [(NSURL *)context[@"sourceURL"] path].pathExtension.lowercaseString;
    if ([known containsObject:fromURL]) return fromURL;
    switch ([context[@"purpose"] integerValue]) {
        case DYLDownloadPurposeCover: return @"jpg";
        case DYLDownloadPurposeMusic: return @"mp3";
        default:                      return @"mp4";
    }
}

- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)task
didFinishDownloadingToURL:(NSURL *)location {
    NSMutableDictionary *context = self.contexts[@(task.taskIdentifier)];
    if (!context) return;
    context[@"finished"] = @YES;

    // location 在本回调返回后即被系统删除，必须同步拷走。
    NSString *dir = [NSTemporaryDirectory()
        stringByAppendingPathComponent:@"DYLiteDownload"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    NSString *ext = [self extensionForContext:context response:task.response];
    NSString *fileName = [NSString stringWithFormat:@"%@.%@",
                          [NSUUID UUID].UUIDString, ext];
    NSString *path = [dir stringByAppendingPathComponent:fileName];
    NSError *copyError = nil;
    if (![[NSFileManager defaultManager] copyItemAtPath:location.path
                                                 toPath:path
                                                  error:&copyError]) {
        DYLAlert(@"保存下载文件失败",
                 copyError.localizedDescription ?: @"临时文件拷贝失败，请重试。");
        return;
    }

    DYLDownloadPurpose purpose = [context[@"purpose"] integerValue];
    switch (purpose) {
        case DYLDownloadPurposeVideo:
            [DYLiteDownload saveVideoFileAtPath:path];
            break;
        case DYLDownloadPurposeCover:
            [DYLiteDownload saveCoverFileAtPath:path];
            break;
        case DYLDownloadPurposeMusic:
            [DYLiteDownload shareMusicFileAtPath:path];
            break;
    }
}

- (void)URLSession:(NSURLSession *)session
              task:(NSURLSessionTask *)task
didCompleteWithError:(NSError *)error {
    NSMutableDictionary *context = self.contexts[@(task.taskIdentifier)];
    [self.contexts removeObjectForKey:@(task.taskIdentifier)];
    if (!error || !context || [context[@"finished"] boolValue]) return;
    if (error.code == NSURLErrorCancelled) {
        DYLToast([NSString stringWithFormat:@"%@：已取消", context[@"title"]]);
        return;
    }
    DYLAlert([NSString stringWithFormat:@"%@失败", context[@"title"]],
             error.localizedDescription ?: @"网络请求失败，请检查网络后重试。");
}

#pragma mark 相册保存 / 音乐分享

+ (void)requestPhotosAuthorization:(void (^)(BOOL granted))completion {
    void (^handle)(PHAuthorizationStatus) = ^(PHAuthorizationStatus status) {
        BOOL granted = (status == PHAuthorizationStatusAuthorized);
        if (@available(iOS 14.0, *)) {
            granted = granted || (status == PHAuthorizationStatusLimited);
        }
        dispatch_async(dispatch_get_main_queue(), ^{ completion(granted); });
    };
    if (@available(iOS 14.0, *)) {
        [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelReadWrite
                                                   handler:handle];
    } else {
        [PHPhotoLibrary requestAuthorization:handle];
    }
}

+ (void)saveToPhotosWithChange:(void (^)(void))change
                     filePath:(NSString *)path
                  successText:(NSString *)successText {
    [self requestPhotosAuthorization:^(BOOL granted) {
        if (!granted) {
            DYLAlert(@"没有相册权限",
                     @"请在系统「设置 → 隐私与安全性 → 照片」中允许访问相册后重试。");
            [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
            return;
        }
        [[PHPhotoLibrary sharedPhotoLibrary] performChanges:change
                                          completionHandler:^(BOOL success, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (success) {
                    DYLToast(successText);
                } else {
                    DYLAlert(@"存入相册失败",
                             error.localizedDescription ?: @"系统相册拒绝了这次保存，请重试。");
                }
                [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
            });
        }];
    }];
}

+ (void)saveVideoFileAtPath:(NSString *)path {
    NSURL *fileURL = [NSURL fileURLWithPath:path];
    [self saveToPhotosWithChange:^{
        [PHAssetCreationRequest creationRequestForAssetFromVideoAtFileURL:fileURL];
    } filePath:path successText:@"视频已保存到相册"];
}

+ (void)saveCoverFileAtPath:(NSString *)path {
    NSURL *fileURL = [NSURL fileURLWithPath:path];
    [self saveToPhotosWithChange:^{
        [PHAssetCreationRequest creationRequestForAssetFromImageAtFileURL:fileURL];
    } filePath:path successText:@"封面已保存到相册"];
}

+ (void)shareMusicFileAtPath:(NSString *)path {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top) {
            DYLToast([NSString stringWithFormat:@"音乐已下载到临时目录：%@", path]);
            return;
        }
        UIActivityViewController *share =
            [[UIActivityViewController alloc]
                initWithActivityItems:@[[NSURL fileURLWithPath:path]]
                applicationActivities:nil];
        if (share.popoverPresentationController) {
            share.popoverPresentationController.sourceView = top.view;
            share.popoverPresentationController.sourceRect =
                CGRectMake(CGRectGetMidX(top.view.bounds),
                           CGRectGetMidY(top.view.bounds), 1, 1);
        }
        [top presentViewController:share animated:YES completion:nil];
        // 文件留在临时目录供分享面板读取，系统会自行清理，不在此删除。
    });
}

#pragma mark 对外入口

+ (void)downloadCurrent {
    if (!DYLEnabled()) {
        DYLToast(@"下载功能未开启（tool.download）");
        return;
    }
    id model = [self resolveCurrentModel];
    if (!model) {
        DYLProbeFailureAlert(@"当前作品模型",
                             @"model / awemeModel / videoModel 等（响应链与 View 树）");
        return;
    }

    NSURL *localURL = DYLBestURL(model, DYLCollectModeVideo);

    if (DYLParserEnabled()) {
        NSURL *source = DYLFindSourceURL(model, 0, [NSMutableSet set]) ?: localURL;
        if (!source) {
            DYLProbeFailureAlert(@"视频地址",
                                 @"shareUrl / video.playAddr.urlList / downloadAddr 等");
            return;
        }
        [self parserURLForSource:source completion:^(NSURL *parsedURL) {
            NSURL *target = parsedURL ?: localURL;
            if (!target) {
                DYLProbeFailureAlert(@"视频地址",
                    @"video.bitRate / playAddr.urlList / downloadAddr.urlList，"
                    @"且自定义解析接口也未返回可用地址");
                return;
            }
            [[self sharedDownloader] startDownloadURL:target
                                             purpose:DYLDownloadPurposeVideo
                                               title:@"视频下载"];
        }];
        return;
    }

    if (!localURL) {
        DYLProbeFailureAlert(@"视频地址",
                             @"video.bitRate / playAddr.urlList / downloadAddr.urlList");
        return;
    }
    [[self sharedDownloader] startDownloadURL:localURL
                                     purpose:DYLDownloadPurposeVideo
                                       title:@"视频下载"];
}

+ (void)downloadCover {
    if (!DYLEnabled()) {
        DYLToast(@"下载功能未开启（tool.download）");
        return;
    }
    id model = [self resolveCurrentModel];
    if (!model) {
        DYLProbeFailureAlert(@"当前作品模型",
                             @"model / awemeModel / videoModel 等（响应链与 View 树）");
        return;
    }
    NSURL *coverURL = DYLBestURL(model, DYLCollectModeCover);
    if (!coverURL) {
        DYLProbeFailureAlert(@"封面地址",
                             @"originCover.urlList / cover.urlList / dynamicCover.urlList");
        return;
    }
    [[self sharedDownloader] startDownloadURL:coverURL
                                     purpose:DYLDownloadPurposeCover
                                       title:@"封面保存"];
}

+ (void)downloadMusic {
    if (!DYLEnabled()) {
        DYLToast(@"下载功能未开启（tool.download）");
        return;
    }
    id model = [self resolveCurrentModel];
    if (!model) {
        DYLProbeFailureAlert(@"当前作品模型",
                             @"model / awemeModel / videoModel 等（响应链与 View 树）");
        return;
    }
    NSURL *musicURL = DYLBestURL(model, DYLCollectModeMusic);
    if (!musicURL) {
        DYLProbeFailureAlert(@"背景音乐地址",
                             @"music.playUrl.urlList / musicInfo / audio 等；"
                             @"该作品也可能本身没有背景音乐");
        return;
    }
    [[self sharedDownloader] startDownloadURL:musicURL
                                     purpose:DYLDownloadPurposeMusic
                                       title:@"音乐导出"];
}

@end
