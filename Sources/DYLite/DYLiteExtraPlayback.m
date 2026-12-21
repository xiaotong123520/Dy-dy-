// DYLiteExtraPlayback.m
// 自写实现，见 DYLiteExtraPlayback.h 的分工与键名说明。
// 核心思路：不与 DYLitePlayback 抢同一 selector；靠周期扫描发现当前
// 模型/播放器/视图，靠附加手势与未占用的系统类 hook 完成功能。
// 所有开关默认关；全关时不启动扫描、不改任何视图。

#import "DYLiteExtraPlayback.h"
#import "DYLiteCore.h"

#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <CoreMedia/CoreMedia.h>
#import <MediaPlayer/MediaPlayer.h>
#import <objc/message.h>
#import <objc/runtime.h>

#pragma mark - 配置读取

static BOOL XPOn(NSString *key) { return DYLBool(key, NO); }
static double XPDouble(NSString *key) { return DYLDouble(key, 0); }

static BOOL XPAnyEnabled(void) {
    static NSArray<NSString *> *boolKeys = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        boolKeys = @[
            @"extra.play.lowLikes", @"extra.play.suspectedAd",
            @"extra.play.seenFilter", @"extra.play.pauseAtEnd",
            @"extra.play.autoNextRecommend", @"extra.play.autoNextSearch",
            @"extra.play.autoNextProfile", @"extra.play.skipAdChapter",
            @"extra.play.longPressSpeedOn", @"extra.play.backgroundMix",
            @"extra.play.hideNowPlaying", @"extra.play.tagNoJump",
            @"extra.play.homeRetapKeep", @"extra.play.disablePullRefresh",
            @"extra.play.singleColumn", @"extra.play.noAutoLive",
            @"extra.play.hideLiveEnter", @"extra.play.pinchLock",
            @"extra.play.fullscreen", @"extra.play.tabBarClear",
            @"extra.play.hideTabBadge", @"extra.play.tabTextHide",
            @"extra.play.scaleOn", @"extra.play.blockViewHistory",
            @"extra.play.blockVisitor",
        ];
    });
    for (NSString *key in boolKeys) if (XPOn(key)) return YES;
    if (XPDouble(@"extra.play.liveCardStay") > 0) return YES;
    if (XPDouble(@"extra.play.volumeBoost") > 100) return YES;
    if (XPDouble(@"extra.play.swipeTopMode") > 0) return YES;
    if (XPDouble(@"extra.play.swipeBottomMode") > 0) return YES;
    if (DYLString(@"extra.play.tabTextRename").length > 0) return YES;
    return NO;
}

#pragma mark - 通用取值（模型字段多路兜底）

static id XPValue(id obj, NSArray<NSString *> *keys) {
    if (!obj) return nil;
    for (NSString *key in keys) {
        id v = DYLGet(obj, key);
        if (v && v != [NSNull null]) return v;
    }
    return nil;
}

static BOOL XPTruthy(id v) {
    if (!v || v == [NSNull null]) return NO;
    if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v boolValue];
    if ([v isKindOfClass:[NSString class]])
        return [(NSString *)v length] > 0 && ![(NSString *)v isEqualToString:@"0"];
    if ([v isKindOfClass:[NSArray class]]) return [(NSArray *)v count] > 0;
    if ([v isKindOfClass:[NSDictionary class]]) return [(NSDictionary *)v count] > 0;
    return YES; // 非空模型对象
}

static double XPNumber(id v) {
    if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v doubleValue];
    if ([v isKindOfClass:[NSString class]]) return [(NSString *)v doubleValue];
    return 0;
}

static NSString *XPText(id v) {
    if ([v isKindOfClass:[NSString class]] && [(NSString *)v length] > 0) return v;
    if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v stringValue];
    return nil;
}

static NSString *XPModelID(id model) {
    return XPText(XPValue(model, @[@"awemeId", @"aweme_id", @"itemId",
                                   @"item_id", @"id"]));
}

static NSInteger XPModelType(id model) {
    return (NSInteger)XPNumber(XPValue(model, @[@"awemeType", @"aweme_type"]));
}

static NSString *XPModelDesc(id model) {
    return XPText(XPValue(model, @[@"descriptionString", @"desc", @"title"]));
}

/// 点赞数；取不到返回 -1（未知不等于 0，不能据此过滤）。
static double XPModelLikes(id model) {
    id stats = XPValue(model, @[@"statistics", @"statisticsInfo", @"stats"]);
    id v = XPValue(stats, @[@"diggCount", @"digg_count", @"likeCount",
                            @"like_count"]);
    if (!v) v = XPValue(model, @[@"diggCount", @"digg_count", @"likeCount"]);
    if (!v) return -1;
    return XPNumber(v);
}

#pragma mark - 视图树扫描

static void XPCollectViews(UIView *view, NSInteger depth,
                           NSMutableArray<UIView *> *out) {
    if (!view || depth > 14 || out.count > 2000) return;
    [out addObject:view];
    for (UIView *sub in view.subviews) XPCollectViews(sub, depth + 1, out);
}

static NSArray<UIView *> *XPAllViews(void) {
    NSMutableArray<UIView *> *out = [NSMutableArray array];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *window in [(UIWindowScene *)scene windows])
            XPCollectViews(window, 0, out);
    }
    if (out.count == 0) {
        for (UIWindow *window in UIApplication.sharedApplication.windows)
            XPCollectViews(window, 0, out);
    }
    return out;
}

static UITabBar *XPFindTabBar(NSArray<UIView *> *views) {
    for (UIView *view in views)
        if ([view isKindOfClass:[UITabBar class]]) return (UITabBar *)view;
    return nil;
}

/// 信息流纵向分页滚动视图：够高、内容超出一页，优先分页开启者。
static UIScrollView *XPFindFeedScrollView(NSArray<UIView *> *views) {
    UIScrollView *best = nil;
    for (UIView *view in views) {
        if (![view isKindOfClass:[UIScrollView class]]) continue;
        UIScrollView *scroll = (UIScrollView *)view;
        CGFloat h = scroll.bounds.size.height;
        if (h < 400 || scroll.contentSize.height < h + 10) continue;
        if (!best || (scroll.pagingEnabled && !best.pagingEnabled) ||
            h > best.bounds.size.height)
            best = scroll;
    }
    return best;
}

static void XPCollectLayers(CALayer *layer, NSInteger depth,
                            NSMutableArray<CALayer *> *out) {
    if (!layer || depth > 14 || out.count > 2000) return;
    [out addObject:layer];
    for (CALayer *sub in layer.sublayers) XPCollectLayers(sub, depth + 1, out);
}

/// 当前播放器：优先正在播放的 AVPlayerLayer，其次任意带 player 的播放视图。
static AVPlayer *XPFindPlayer(NSArray<UIView *> *views) {
    AVPlayer *fallback = nil;
    for (UIView *view in views) {
        NSString *viewName = NSStringFromClass([view class]);
        BOOL playish = [viewName containsString:@"Play"] ||
                       [viewName containsString:@"Video"] ||
                       [viewName containsString:@"Player"];
        if (!playish && view.bounds.size.height < 200) continue;
        NSMutableArray<CALayer *> *layers = [NSMutableArray array];
        XPCollectLayers(view.layer, 0, layers);
        for (CALayer *layer in layers) {
            if (![layer isKindOfClass:[AVPlayerLayer class]]) continue;
            AVPlayer *player = [(AVPlayerLayer *)layer player];
            if (!player) continue;
            if (player.rate != 0) return player;
            if (!fallback) fallback = player;
        }
        if (playish) {
            id player = DYLGet(view, @"player");
            if ([player isKindOfClass:[AVPlayer class]]) {
                if ([(AVPlayer *)player rate] != 0) return player;
                if (!fallback) fallback = player;
            }
        }
    }
    return fallback;
}

static BOOL XPIsModelLike(id obj) {
    if (!obj || [obj isKindOfClass:[NSString class]] ||
        [obj isKindOfClass:[NSNumber class]] ||
        [obj isKindOfClass:[NSArray class]] ||
        [obj isKindOfClass:[NSDictionary class]] ||
        [obj isKindOfClass:[UIView class]] ||
        [obj isKindOfClass:[UIViewController class]])
        return NO;
    return XPModelID(obj) != nil || XPModelDesc(obj) != nil ||
           XPValue(obj, @[@"awemeType", @"aweme_type"]) != nil;
}

static id XPModelFromObject(id obj, BOOL allowGenericModelKey) {
    NSArray<NSString *> *keys = allowGenericModelKey
        ? @[@"awemeModel", @"currentAwemeModel", @"aweme", @"itemModel",
            @"currentModel", @"model"]
        : @[@"awemeModel", @"currentAwemeModel", @"aweme", @"itemModel"];
    id model = XPValue(obj, keys);
    return XPIsModelLike(model) ? model : nil;
}

static void XPCollectVCs(UIViewController *vc, NSInteger depth,
                         NSMutableArray<UIViewController *> *out) {
    if (!vc || depth > 8 || out.count > 200) return;
    [out addObject:vc];
    for (UIViewController *child in vc.childViewControllers)
        XPCollectVCs(child, depth + 1, out);
    if (vc.presentedViewController)
        XPCollectVCs(vc.presentedViewController, depth + 1, out);
}

/// 当前作品模型：先查 VC 树（含父链），再查播放相关视图的 awemeModel。
static id XPFindCurrentModel(NSArray<UIView *> *views) {
    NSMutableArray<UIViewController *> *vcs = [NSMutableArray array];
    XPCollectVCs(DYLTopVC(), 0, vcs);
    UIViewController *parent = DYLTopVC().parentViewController;
    while (parent) {
        [vcs addObject:parent];
        parent = parent.parentViewController;
    }
    for (UIViewController *vc in vcs) {
        id model = XPModelFromObject(vc, YES);
        if (model) return model;
    }
    for (UIView *view in views) {
        NSString *name = NSStringFromClass([view class]);
        if (![name containsString:@"Play"] && ![name containsString:@"Feed"] &&
            ![name containsString:@"Aweme"] && ![name containsString:@"Video"])
            continue;
        id model = XPModelFromObject(view, NO);
        if (model) return model;
    }
    return nil;
}

#pragma mark - 关联对象标记（只还原自己改过的视图）

static char kXPHiddenKey;        // NSNumber YES：被本模块隐藏
static char kXPInteractKey;      // NSNumber：原始 userInteractionEnabled
static char kXPTransformKey;     // NSValue：原始 transform
static char kXPAlphaKey;         // NSNumber：原始 alpha（底栏文字）
static char kXPOrigTextKey;      // NSString：原始文字（底栏改名）
static char kXPTabBarOrigKey;    // NSDictionary：底栏原始背景
static char kXPRefreshKey;       // NSNumber YES：刷新控件被本模块禁用
static char kXPBoostTapKey;      // MTAudioProcessingTapRef
static char kXPBoostCtxKey;      // NSValue 指针：增益上下文
static char kXPOrigMixKey;       // AVAudioMix：宿主原始 audioMix

static void XPSetHiddenByUs(UIView *view, BOOL hide) {
    NSNumber *marked = objc_getAssociatedObject(view, &kXPHiddenKey);
    if (hide) {
        if (!marked)
            objc_setAssociatedObject(view, &kXPHiddenKey, @YES,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.hidden = YES;
    } else if (marked) {
        objc_setAssociatedObject(view, &kXPHiddenKey, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.hidden = NO;
    }
}

static void XPSetInteractionByUs(UIView *view, BOOL enabled) {
    NSNumber *orig = objc_getAssociatedObject(view, &kXPInteractKey);
    if (!enabled) {
        if (!orig)
            objc_setAssociatedObject(view, &kXPInteractKey,
                                     @(view.userInteractionEnabled),
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.userInteractionEnabled = NO;
    } else if (orig) {
        objc_setAssociatedObject(view, &kXPInteractKey, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.userInteractionEnabled = orig.boolValue;
    }
}

static void XPSetScaleByUs(UIView *view, double percent) {
    NSValue *orig = objc_getAssociatedObject(view, &kXPTransformKey);
    if (percent > 0 && fabs(percent - 100) > 0.5) {
        if (!orig) {
            orig = [NSValue valueWithCGAffineTransform:view.transform];
            objc_setAssociatedObject(view, &kXPTransformKey, orig,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        double s = MIN(150, MAX(50, percent)) / 100.0;
        view.transform = CGAffineTransformConcat(
            orig.CGAffineTransformValue, CGAffineTransformMakeScale(s, s));
    } else if (orig) {
        objc_setAssociatedObject(view, &kXPTransformKey, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.transform = orig.CGAffineTransformValue;
    }
}

#pragma mark - 音量增强（音频处理 tap 放大 PCM）

typedef struct {
    float gain;
    AudioStreamBasicDescription format;
    BOOL formatKnown;
} XPBoostContext;

static void XPBoostInit(MTAudioProcessingTapRef tap, void *clientInfo,
                        void **tapStorageOut) {
    (void)tap;
    *tapStorageOut = clientInfo;
}

static void XPBoostFinalize(MTAudioProcessingTapRef tap) {
    XPBoostContext *ctx =
        (XPBoostContext *)MTAudioProcessingTapGetStorage(tap);
    free(ctx);
}

static void XPBoostPrepare(MTAudioProcessingTapRef tap, CMItemCount maxFrames,
                           const AudioStreamBasicDescription *format) {
    (void)maxFrames;
    XPBoostContext *ctx =
        (XPBoostContext *)MTAudioProcessingTapGetStorage(tap);
    if (ctx && format) {
        ctx->format = *format;
        ctx->formatKnown = YES;
    }
}

static void XPBoostUnprepare(MTAudioProcessingTapRef tap) { (void)tap; }

static void XPBoostProcess(MTAudioProcessingTapRef tap, CMItemCount frames,
                           MTAudioProcessingTapFlags flags,
                           AudioBufferList *bufferListInOut,
                           CMItemCount *framesOut,
                           MTAudioProcessingTapFlags *flagsOut) {
    OSStatus status = MTAudioProcessingTapGetSourceAudio(
        tap, frames, bufferListInOut, flagsOut, NULL, framesOut);
    if (status != noErr) return;
    XPBoostContext *ctx =
        (XPBoostContext *)MTAudioProcessingTapGetStorage(tap);
    if (!ctx || !ctx->formatKnown || ctx->gain <= 1.001f) return;
    BOOL isFloat =
        (ctx->format.mFormatFlags & kAudioFormatFlagIsFloat) != 0;
    BOOL isSignedInt =
        (ctx->format.mFormatFlags & kAudioFormatFlagIsSignedInteger) != 0;
    for (UInt32 i = 0; i < bufferListInOut->mNumberBuffers; i++) {
        AudioBuffer *buffer = &bufferListInOut->mBuffers[i];
        if (!buffer->mData) continue;
        if (isFloat && ctx->format.mBitsPerChannel == 32) {
            float *samples = (float *)buffer->mData;
            NSUInteger count = buffer->mDataByteSize / sizeof(float);
            for (NSUInteger j = 0; j < count; j++) {
                float v = samples[j] * ctx->gain;
                samples[j] = MAX(-1.0f, MIN(1.0f, v)); // 硬限幅防爆音
            }
        } else if (isSignedInt && ctx->format.mBitsPerChannel == 16) {
            int16_t *samples = (int16_t *)buffer->mData;
            NSUInteger count = buffer->mDataByteSize / sizeof(int16_t);
            for (NSUInteger j = 0; j < count; j++) {
                int32_t v = (int32_t)lrintf(samples[j] * ctx->gain);
                samples[j] = (int16_t)MAX(-32768, MIN(32767, v));
            }
        }
        // 其他格式原样透传，不猜测采样布局。
    }
    (void)flags;
}

/// 给播放条目挂/摘增益 tap。percent<=100 表示摘除并还原宿主 audioMix。
static void XPApplyVolumeBoostToItem(AVPlayerItem *item, double percent) {
    if (!item) return;
    if (percent <= 100) {
        if (objc_getAssociatedObject(item, &kXPBoostTapKey)) {
            item.audioMix = objc_getAssociatedObject(item, &kXPOrigMixKey);
            objc_setAssociatedObject(item, &kXPBoostTapKey, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(item, &kXPBoostCtxKey, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(item, &kXPOrigMixKey, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    float gain = (float)(MIN(300, percent) / 100.0);
    NSValue *ctxValue = objc_getAssociatedObject(item, &kXPBoostCtxKey);
    if (ctxValue) { // 已挂载，只更新增益
        XPBoostContext *ctx = (XPBoostContext *)ctxValue.pointerValue;
        if (ctx) ctx->gain = gain;
        return;
    }
    AVAssetTrack *track =
        [item.asset tracksWithMediaType:AVMediaTypeAudio].firstObject;
    if (!track) return;
    XPBoostContext *ctx = calloc(1, sizeof(XPBoostContext));
    if (!ctx) return;
    ctx->gain = gain;
    MTAudioProcessingTapCallbacks callbacks = {
        .version = kMTAudioProcessingTapCallbacksVersion_0,
        .clientInfo = ctx,
        .init = XPBoostInit,
        .finalize = XPBoostFinalize,
        .prepare = XPBoostPrepare,
        .unprepare = XPBoostUnprepare,
        .process = XPBoostProcess,
    };
    MTAudioProcessingTapRef tap = NULL;
    OSStatus status = MTAudioProcessingTapCreate(
        kCFAllocatorDefault, &callbacks,
        kMTAudioProcessingTapCreationFlag_PostEffects, &tap);
    if (status != noErr || !tap) {
        free(ctx);
        return;
    }
    AVMutableAudioMixInputParameters *params =
        [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
    params.audioTapProcessor = tap;
    AVMutableAudioMix *mix = [AVMutableAudioMix audioMix];
    mix.inputParameters = @[params];
    if (item.audioMix)
        objc_setAssociatedObject(item, &kXPOrigMixKey, item.audioMix,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    item.audioMix = mix;
    objc_setAssociatedObject(item, &kXPBoostTapKey, (__bridge id)tap,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(item, &kXPBoostCtxKey,
                             [NSValue valueWithPointer:ctx],
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CFRelease(tap); // 关联对象与 inputParameters 各持有一份引用
}

static void XPApplyVolumeBoost(AVPlayer *player, double percent) {
    XPApplyVolumeBoostToItem(player.currentItem, percent);
}

#pragma mark - 未占用 selector 的 hook

static void (*origSetNowPlayingInfo)(id, SEL, NSDictionary *);
static void XPSetNowPlayingInfo(id self, SEL _cmd, NSDictionary *info) {
    if (XPOn(@"extra.play.hideNowPlaying")) info = nil;
    if (origSetNowPlayingInfo) origSetNowPlayingInfo(self, _cmd, info);
}

static BOOL XPShouldBlockURL(NSURL *url) {
    if (!url) return NO;
    NSString *s = url.absoluteString.lowercaseString;
    if (XPOn(@"extra.play.blockViewHistory")) {
        static NSArray<NSString *> *words = nil;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            words = @[@"view_history", @"viewhistory", @"aweme/history",
                      @"browse_history", @"play_history", @"watch_history",
                      @"history/upload", @"history/report"];
        });
        for (NSString *w in words) if ([s containsString:w]) return YES;
    }
    if (XPOn(@"extra.play.blockVisitor")) {
        static NSArray<NSString *> *words = nil;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            words = @[@"visitor", @"profile/visit", @"homepage/visit",
                      @"visit_record", @"visitrecord"];
        });
        for (NSString *w in words) if ([s containsString:w]) return YES;
    }
    return NO;
}

static id (*origDataTaskReq)(id, SEL, NSURLRequest *);
static id XPDataTaskReq(id self, SEL _cmd, NSURLRequest *request) {
    if (XPShouldBlockURL(request.URL)) return nil; // [nil resume] 安全
    return origDataTaskReq ? origDataTaskReq(self, _cmd, request) : nil;
}

typedef void (^XPDataCompletion)(NSData *, NSURLResponse *, NSError *);
static id (*origDataTaskReqCompletion)(id, SEL, NSURLRequest *,
                                       XPDataCompletion);
static id XPDataTaskReqCompletion(id self, SEL _cmd, NSURLRequest *request,
                                  XPDataCompletion completion) {
    if (XPShouldBlockURL(request.URL)) {
        if (completion) {
            // 回一个空的 200，避免宿主流程卡在等待回调；不发真实请求。
            NSHTTPURLResponse *resp = [[NSHTTPURLResponse alloc]
                initWithURL:request.URL statusCode:200 HTTPVersion:@"HTTP/1.1"
               headerFields:@{}];
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                completion([NSData data], resp, nil);
            });
        }
        return nil;
    }
    return origDataTaskReqCompletion
        ? origDataTaskReqCompletion(self, _cmd, request, completion)
        : nil;
}

// 首页重按保留：动态 hook 底栏 delegate 类（类名未知，运行时发现）。
static NSMutableDictionary<NSString *, NSValue *> *XPTabOrigMap(void) {
    static NSMutableDictionary *map = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ map = [NSMutableDictionary dictionary]; });
    return map;
}
static __weak UITabBarItem *gLastTabItem;
static NSInteger gLastTabIndex = -1;

static void XPTabDidSelectItem(id self, SEL _cmd, UITabBar *tabBar,
                               UITabBarItem *item) {
    BOOL retap = (item != nil && item == gLastTabItem);
    BOOL home = [item.title containsString:@"首页"] ||
                [tabBar.items indexOfObject:item] == 0;
    gLastTabItem = item;
    if (retap && home && XPOn(@"extra.play.homeRetapKeep")) return; // 吞掉重按
    NSValue *orig = XPTabOrigMap()[NSStringFromClass([self class])];
    if (orig) {
        void (*fn)(id, SEL, UITabBar *, UITabBarItem *) =
            (void (*)(id, SEL, UITabBar *, UITabBarItem *))orig.pointerValue;
        fn(self, _cmd, tabBar, item);
    }
}

static void XPTabDidSelectVC(id self, SEL _cmd,
                             UITabBarController *controller,
                             UIViewController *vc) {
    NSInteger index = (NSInteger)[controller.viewControllers indexOfObject:vc];
    BOOL retap = (index != NSNotFound && index == gLastTabIndex);
    gLastTabIndex = index;
    if (retap && index == 0 && XPOn(@"extra.play.homeRetapKeep")) return;
    NSString *key = [NSStringFromClass([self class]) stringByAppendingString:@"#vc"];
    NSValue *orig = XPTabOrigMap()[key];
    if (orig) {
        void (*fn)(id, SEL, UITabBarController *, UIViewController *) =
            (void (*)(id, SEL, UITabBarController *, UIViewController *))
                orig.pointerValue;
        fn(self, _cmd, controller, vc);
    }
}

static void XPInstallTabDelegateHooks(UITabBar *tabBar) {
    if (!tabBar) return;
    // 记录当前选中项，供重按判断（hook 未装时也保持新鲜）。
    if (tabBar.selectedItem) gLastTabItem = tabBar.selectedItem;
    id delegate = tabBar.delegate;
    if (!delegate) return;
    Class cls = [delegate class];
    NSString *name = NSStringFromClass(cls);
    SEL sel = @selector(tabBar:didSelectItem:);
    if (!XPTabOrigMap()[name] && [cls instancesRespondToSelector:sel]) {
        IMP orig = NULL;
        if (DYLHook(cls, sel, (IMP)XPTabDidSelectItem, &orig) && orig)
            XPTabOrigMap()[name] = [NSValue valueWithPointer:(void *)orig];
    }
    SEL vcSel = @selector(tabBarController:didSelectViewController:);
    NSString *vcKey = [name stringByAppendingString:@"#vc"];
    if (!XPTabOrigMap()[vcKey] && [cls instancesRespondToSelector:vcSel]) {
        IMP orig = NULL;
        if (DYLHook(cls, vcSel, (IMP)XPTabDidSelectVC, &orig) && orig)
            XPTabOrigMap()[vcKey] = [NSValue valueWithPointer:(void *)orig];
    }
}

#pragma mark - 疑似广告 / 广告章节判定

static BOOL XPIsSuspectedAd(id model) {
    if (XPTruthy(XPValue(model, @[@"commerceInfo", @"promotionInfo",
                                  @"adInfo", @"isPromotion", @"isCommerce",
                                  @"isPromoted"])))
        return YES;
    NSString *desc = XPModelDesc(model);
    if (!desc) return NO;
    static NSArray<NSString *> *words = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        words = @[@"广告", @"推广", @"带货", @"小黄车", @"橱窗", @"点击购买",
                  @"限时优惠", @"优惠券", @"直播间下单", @"厂家直销",
                  @"招商加盟", @"点击链接购买"];
    });
    for (NSString *w in words) if ([desc containsString:w]) return YES;
    return NO;
}

/// 模型章节里标题含“广告”且当前进度落在其中的，跳到章节末尾。
static void XPSkipAdChapterIfNeeded(id model, AVPlayer *player) {
    if (!model || !player || !player.currentItem) return;
    id chapters = XPValue(model, @[@"chapterList", @"chapters",
                                   @"videoChapters"]);
    if (![chapters isKindOfClass:[NSArray class]]) {
        id video = XPValue(model, @[@"video", @"videoInfo"]);
        chapters = XPValue(video, @[@"chapterList", @"chapters",
                                    @"videoChapters"]);
    }
    if (![chapters isKindOfClass:[NSArray class]]) return;
    double duration = CMTimeGetSeconds(player.currentItem.duration);
    double now = CMTimeGetSeconds(player.currentTime);
    if (!isfinite(now) || now < 0) return;
    for (id chapter in (NSArray *)chapters) {
        NSString *title = XPText(XPValue(chapter, @[@"title", @"name",
                                                    @"chapterTitle"]));
        if (![title containsString:@"广告"]) continue;
        double start = XPNumber(XPValue(chapter, @[@"startTime", @"start",
                                                   @"beginTime"]));
        double end = XPNumber(XPValue(chapter, @[@"endTime", @"end",
                                                 @"finishTime"]));
        // 章节时间常见为毫秒：明显超过总时长时按毫秒换算。
        if (isfinite(duration) && duration > 0 && end > duration * 10) {
            start /= 1000.0;
            end /= 1000.0;
        }
        if (end > start && now >= start + 0.2 && now < end - 0.5) {
            [player seekToTime:CMTimeMakeWithSeconds(end + 0.1, 600)
                toleranceBefore:kCMTimeZero
                 toleranceAfter:kCMTimePositiveInfinity
              completionHandler:nil];
            return;
        }
    }
}

#pragma mark - Helper

@interface DYLiteExtraPlaybackHelper : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, strong) NSMutableSet<NSString *> *skippedIds;
@property (nonatomic, strong) NSMutableSet<NSString *> *liveAdvancedIds;
@property (nonatomic, strong) NSSet<NSString *> *seenSnapshot;
@property (nonatomic, copy) NSString *lastModelId;
@property (nonatomic, copy) NSString *liveCardId;
@property (nonatomic, strong) NSDate *liveCardSince;
@property (nonatomic) BOOL seenWasOn;
@property (nonatomic, weak) UIView *gestureHostView;
@property (nonatomic, strong) UILongPressGestureRecognizer *longPress;
@property (nonatomic, strong) UIPinchGestureRecognizer *pinch;
@property (nonatomic, strong) UISwipeGestureRecognizer *swipeLeft;
@property (nonatomic, weak) UIScrollView *pinchLockedScroll;
@property (nonatomic) float rateBeforeLongPress;
@property (nonatomic, weak) AVPlayerItem *boostItem;
+ (instancetype)shared;
- (void)refresh;
- (void)tick;
- (void)advanceToNext;
@end

@implementation DYLiteExtraPlaybackHelper

+ (instancetype)shared {
    static DYLiteExtraPlaybackHelper *helper = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ helper = [[self alloc] init]; });
    return helper;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _skippedIds = [NSMutableSet set];
        _liveAdvancedIds = [NSMutableSet set];
        _seenSnapshot = [NSSet set];
    }
    return self;
}

- (void)reloadSeenSnapshot {
    NSString *raw = DYLString(@"extra.play.seenIds");
    if (raw.length == 0) {
        self.seenSnapshot = [NSSet set];
        return;
    }
    self.seenSnapshot = [NSSet setWithArray:
        [raw componentsSeparatedByString:@","]];
}

- (void)recordSeenId:(NSString *)modelId {
    if (modelId.length == 0) return;
    NSString *raw = DYLString(@"extra.play.seenIds");
    NSMutableArray<NSString *> *ids = raw.length
        ? [[raw componentsSeparatedByString:@","] mutableCopy]
        : [NSMutableArray array];
    if ([ids containsObject:modelId]) return;
    [ids addObject:modelId];
    while (ids.count > 2000) [ids removeObjectAtIndex:0];
    DYLSetString(@"extra.play.seenIds", [ids componentsJoinedByString:@","]);
}

- (void)refresh {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; });
        return;
    }
    if (XPAnyEnabled()) {
        if (!self.timer) {
            self.timer = [NSTimer timerWithTimeInterval:0.7
                                                 target:self
                                               selector:@selector(tick)
                                               userInfo:nil
                                                repeats:YES];
            [[NSRunLoop mainRunLoop] addTimer:self.timer
                                      forMode:NSRunLoopCommonModes];
        }
    } else {
        [self.timer invalidate];
        self.timer = nil;
    }
    [self tick]; // 立即应用 / 还原一次，关掉最后一个开关也能恢复原状
}

#pragma mark 切下一条

- (void)advanceToNext {
    NSArray<UIView *> *views = XPAllViews();
    UIScrollView *scroll = XPFindFeedScrollView(views);
    if (scroll) {
        CGFloat page = scroll.bounds.size.height;
        CGFloat maxY = scroll.contentSize.height - page;
        CGFloat targetY = MIN(scroll.contentOffset.y + page, maxY);
        if (targetY > scroll.contentOffset.y + 1) {
            [scroll setContentOffset:CGPointMake(scroll.contentOffset.x,
                                                 targetY)
                            animated:YES];
            return;
        }
    }
    UIViewController *vc = DYLTopVC();
    while (vc) {
        for (NSString *name in @[@"playNextVideo", @"scrollToNextVideo",
                                 @"nextVideo", @"playNext"]) {
            SEL sel = NSSelectorFromString(name);
            if ([vc respondsToSelector:sel]) {
                ((void (*)(id, SEL))objc_msgSend)(vc, sel);
                return;
            }
        }
        vc = vc.parentViewController;
    }
}

#pragma mark 播完处理（分页面连播 / 播完自动暂停）

- (NSString *)currentScope {
    UIViewController *vc = DYLTopVC();
    while (vc) {
        NSString *name = NSStringFromClass([vc class]);
        if ([name containsString:@"Search"]) return @"search";
        if ([name containsString:@"Profile"] ||
            [name containsString:@"UserPage"] ||
            [name containsString:@"HomePage"])
            return @"profile";
        vc = vc.parentViewController;
    }
    return @"recommend";
}

- (void)playerItemDidPlayToEnd:(NSNotification *)note {
    AVPlayer *endPlayer = XPFindPlayer(XPAllViews());
    if (endPlayer && endPlayer.currentItem != note.object) return;
    NSString *scope = [self currentScope];
    BOOL autoNext =
        ([scope isEqualToString:@"search"] &&
         XPOn(@"extra.play.autoNextSearch")) ||
        ([scope isEqualToString:@"profile"] &&
         XPOn(@"extra.play.autoNextProfile")) ||
        ([scope isEqualToString:@"recommend"] &&
         XPOn(@"extra.play.autoNextRecommend"));
    if (autoNext) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self advanceToNext];
        });
        return;
    }
    if (!XPOn(@"extra.play.pauseAtEnd")) return;
    if (DYLBool(@"tool.autoplay", NO)) return; // 已有连播优先
    if (endPlayer && endPlayer.currentItem == note.object)
        [endPlayer pause];
}

#pragma mark 手势（长按倍速 / 捏合锁定 / 半屏左滑）

- (void)ensureGesturesOnView:(UIView *)host {
    if (!host) return;
    if (self.gestureHostView == host && self.longPress.view == host) return;
    [self.longPress.view removeGestureRecognizer:self.longPress];
    [self.pinch.view removeGestureRecognizer:self.pinch];
    [self.swipeLeft.view removeGestureRecognizer:self.swipeLeft];

    self.longPress = [[UILongPressGestureRecognizer alloc]
        initWithTarget:self action:@selector(handleLongPress:)];
    self.longPress.minimumPressDuration = 0.35;
    self.longPress.delegate = self;
    self.longPress.cancelsTouchesInView = NO;

    self.pinch = [[UIPinchGestureRecognizer alloc]
        initWithTarget:self action:@selector(handlePinch:)];
    self.pinch.delegate = self;
    self.pinch.cancelsTouchesInView = NO;

    self.swipeLeft = [[UISwipeGestureRecognizer alloc]
        initWithTarget:self action:@selector(handleSwipeLeft:)];
    self.swipeLeft.direction = UISwipeGestureRecognizerDirectionLeft;
    self.swipeLeft.delegate = self;
    self.swipeLeft.cancelsTouchesInView = NO;

    [host addGestureRecognizer:self.longPress];
    [host addGestureRecognizer:self.pinch];
    [host addGestureRecognizer:self.swipeLeft];
    self.gestureHostView = host;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:
        (UIGestureRecognizer *)other {
    (void)gestureRecognizer; (void)other;
    return YES; // 与宿主手势并存，不抢占
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
    if (!XPOn(@"extra.play.longPressSpeedOn")) return;
    // tool.speed 已设置时 DYLitePlayback 会把所有 setRate 改写为滑杆值，
    // 此时长按倍速让位，避免两个模块互相打架。
    double toolSpeed = DYLDouble(@"tool.speed", 0);
    if (toolSpeed >= 0.1 && toolSpeed <= 5.0) return;
    AVPlayer *player = XPFindPlayer(XPAllViews());
    if (!player) return;
    if (gesture.state == UIGestureRecognizerStateBegan) {
        double speed = XPDouble(@"extra.play.longPressSpeed");
        if (speed <= 0) speed = 2.0;
        speed = MIN(3.0, MAX(1.0, speed));
        self.rateBeforeLongPress = player.rate;
        if (player.rate != 0) [player setRate:(float)speed];
    } else if (gesture.state == UIGestureRecognizerStateEnded ||
               gesture.state == UIGestureRecognizerStateCancelled ||
               gesture.state == UIGestureRecognizerStateFailed) {
        if (player.rate != 0)
            [player setRate:self.rateBeforeLongPress > 0
                                 ? self.rateBeforeLongPress : 1.0f];
    }
}

- (void)handlePinch:(UIPinchGestureRecognizer *)gesture {
    if (!XPOn(@"extra.play.pinchLock")) return;
    if (gesture.state == UIGestureRecognizerStateChanged &&
        gesture.scale > 1.05 && !self.pinchLockedScroll) {
        UIScrollView *scroll = XPFindFeedScrollView(XPAllViews());
        if (scroll && scroll.scrollEnabled) {
            scroll.scrollEnabled = NO;
            self.pinchLockedScroll = scroll;
        }
    } else if (gesture.state == UIGestureRecognizerStateEnded ||
               gesture.state == UIGestureRecognizerStateCancelled ||
               gesture.state == UIGestureRecognizerStateFailed ||
               gesture.scale < 0.95) {
        self.pinchLockedScroll.scrollEnabled = YES;
        self.pinchLockedScroll = nil;
    }
}

- (BOOL)tapView:(UIView *)view {
    if (!view) return NO;
    if ([view isKindOfClass:[UIControl class]]) {
        [(UIControl *)view
            sendActionsForControlEvents:UIControlEventTouchUpInside];
        return YES;
    }
    for (UIGestureRecognizer *recognizer in view.gestureRecognizers) {
        if (![recognizer isKindOfClass:[UITapGestureRecognizer class]])
            continue;
        id targets = DYLGet(recognizer, @"targets");
        if (![targets isKindOfClass:[NSArray class]]) continue;
        for (id pair in (NSArray *)targets) {
            id target = DYLGet(pair, @"target");
            id actionValue = DYLGet(pair, @"action");
            SEL action = NULL;
            if ([actionValue isKindOfClass:[NSString class]])
                action = NSSelectorFromString(actionValue);
            else if ([actionValue isKindOfClass:[NSValue class]])
                action = (SEL)[actionValue pointerValue];
            if (target && action && [target respondsToSelector:action]) {
                ((void (*)(id, SEL, id))objc_msgSend)(target, action,
                                                      recognizer);
                return YES;
            }
        }
    }
    return NO;
}

- (void)handleSwipeLeft:(UISwipeGestureRecognizer *)gesture {
    UIView *host = gesture.view;
    if (!host) return;
    CGPoint point = [gesture locationInView:host];
    BOOL topHalf = point.y < host.bounds.size.height / 2.0;
    NSInteger mode = (NSInteger)XPDouble(topHalf
        ? @"extra.play.swipeTopMode" : @"extra.play.swipeBottomMode");
    if (mode <= 0) return;
    NSArray<UIView *> *views = XPAllViews();
    if (mode == 1) {
        // 切换导航栏：点按顶部导航区当前选中项的下一个按钮。
        NSMutableArray<UIButton *> *buttons = [NSMutableArray array];
        for (UIView *view in views) {
            if (![view isKindOfClass:[UIButton class]] || view.hidden)
                continue;
            CGRect frame = [view convertRect:view.bounds toView:nil];
            NSString *title = [(UIButton *)view titleForState:
                                   UIControlStateNormal];
            if (frame.origin.y < 150 && frame.size.width > 30 &&
                title.length > 0)
                [buttons addObject:(UIButton *)view];
        }
        [buttons sortUsingComparator:^NSComparisonResult(UIButton *a,
                                                         UIButton *b) {
            CGFloat ax = [a convertRect:a.bounds toView:nil].origin.x;
            CGFloat bx = [b convertRect:b.bounds toView:nil].origin.x;
            return ax < bx ? NSOrderedAscending : NSOrderedDescending;
        }];
        for (NSUInteger i = 0; i < buttons.count; i++) {
            if (buttons[i].selected && i + 1 < buttons.count) {
                [buttons[i + 1] sendActionsForControlEvents:
                                     UIControlEventTouchUpInside];
                return;
            }
        }
    } else if (mode == 2) {
        // 进入作者主页：点按右侧栏头像，找不到再试昵称区域。
        UIView *fallback = nil;
        for (UIView *view in views) {
            if (view.hidden) continue;
            NSString *name = NSStringFromClass([view class]);
            CGRect frame = [view convertRect:view.bounds toView:nil];
            BOOL rightSide = frame.origin.x >
                             host.bounds.size.width - 110;
            if (rightSide && [name containsString:@"Avatar"]) {
                if ([self tapView:view]) return;
                fallback = view;
            }
        }
        if (fallback) [self tapView:fallback.superview];
    }
}

#pragma mark 底栏（全屏 / 透明 / 红点 / 文字）

- (NSDictionary<NSString *, NSString *> *)tabRenameMap {
    NSString *raw = DYLString(@"extra.play.tabTextRename");
    if (raw.length == 0) return @{};
    NSMutableDictionary *map = [NSMutableDictionary dictionary];
    for (NSString *piece in [raw componentsSeparatedByString:@","]) {
        NSArray<NSString *> *pair = [piece componentsSeparatedByString:@"="];
        if (pair.count == 2 && [pair[0] length] > 0)
            map[pair[0]] = pair[1];
    }
    return map;
}

- (void)applyTabBar:(UITabBar *)tabBar views:(NSArray<UIView *> *)views {
    if (!tabBar) return;
    // 全屏播放：隐藏底栏使画面延伸至底部（宿主布局若不跟随，至少底栏消失）。
    XPSetHiddenByUs(tabBar, XPOn(@"extra.play.fullscreen"));

    // 底栏背景透明：保存原始外观，关闭时还原。
    NSDictionary *orig = objc_getAssociatedObject(tabBar, &kXPTabBarOrigKey);
    if (XPOn(@"extra.play.tabBarClear")) {
        if (!orig) {
            NSMutableDictionary *saved = [NSMutableDictionary dictionary];
            if (tabBar.backgroundImage) saved[@"bg"] = tabBar.backgroundImage;
            if (tabBar.shadowImage) saved[@"shadow"] = tabBar.shadowImage;
            saved[@"translucent"] = @(tabBar.translucent);
            if (tabBar.backgroundColor) saved[@"color"] = tabBar.backgroundColor;
            objc_setAssociatedObject(tabBar, &kXPTabBarOrigKey, saved,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        tabBar.backgroundImage = [UIImage new];
        tabBar.shadowImage = [UIImage new];
        tabBar.translucent = YES;
        tabBar.backgroundColor = [UIColor clearColor];
    } else if (orig) {
        tabBar.backgroundImage = orig[@"bg"];
        tabBar.shadowImage = orig[@"shadow"];
        tabBar.translucent = [orig[@"translucent"] boolValue];
        tabBar.backgroundColor = orig[@"color"];
        objc_setAssociatedObject(tabBar, &kXPTabBarOrigKey, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    NSDictionary<NSString *, NSString *> *rename = [self tabRenameMap];
    BOOL hideText = XPOn(@"extra.play.tabTextHide");
    BOOL hideBadge = XPOn(@"extra.play.hideTabBadge");
    for (UIView *view in views) {
        // 只处理底栏子树
        BOOL inTabBar = NO;
        for (UIView *p = view; p; p = p.superview)
            if (p == tabBar) { inTabBar = YES; break; }
        if (!inTabBar) continue;
        NSString *name = NSStringFromClass([view class]);
        if ([name containsString:@"Badge"])
            XPSetHiddenByUs(view, hideBadge);
        if ([view isKindOfClass:[UILabel class]]) {
            UILabel *label = (UILabel *)view;
            NSNumber *origAlpha =
                objc_getAssociatedObject(label, &kXPAlphaKey);
            if (hideText) {
                if (!origAlpha)
                    objc_setAssociatedObject(label, &kXPAlphaKey,
                                             @(label.alpha),
                                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                label.alpha = 0;
            } else if (origAlpha) {
                label.alpha = origAlpha.doubleValue;
                objc_setAssociatedObject(label, &kXPAlphaKey, nil,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            NSString *origText =
                objc_getAssociatedObject(label, &kXPOrigTextKey);
            NSString *baseText = origText ?: label.text;
            NSString *renamed = baseText ? rename[baseText] : nil;
            if (renamed) {
                if (!origText)
                    objc_setAssociatedObject(label, &kXPOrigTextKey,
                                             label.text ?: @"",
                                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                if (![label.text isEqualToString:renamed])
                    label.text = renamed;
            } else if (origText) {
                label.text = origText;
                objc_setAssociatedObject(label, &kXPOrigTextKey, nil,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
    }
}

#pragma mark 净化 / 比例 / 下拉刷新（逐视图应用，关闭即还原）

- (void)applyViews:(NSArray<UIView *> *)views {
    BOOL hideLiveEnter = XPOn(@"extra.play.hideLiveEnter");
    BOOL noAutoLive = XPOn(@"extra.play.noAutoLive");
    BOOL singleColumn = XPOn(@"extra.play.singleColumn");
    BOOL tagNoJump = XPOn(@"extra.play.tagNoJump");
    BOOL disablePull = XPOn(@"extra.play.disablePullRefresh");
    BOOL scaleOn = XPOn(@"extra.play.scaleOn");
    double scaleRight = scaleOn ? XPDouble(@"extra.play.scaleRight") : 0;
    double scaleNick = scaleOn ? XPDouble(@"extra.play.scaleNick") : 0;
    double scaleDesc = scaleOn ? XPDouble(@"extra.play.scaleDesc") : 0;
    CGFloat screenH = UIScreen.mainScreen.bounds.size.height;

    for (UIView *view in views) {
        NSString *name = NSStringFromClass([view class]);
        NSString *text = nil;
        if ([view isKindOfClass:[UILabel class]])
            text = [(UILabel *)view text];
        if (text.length == 0) text = view.accessibilityLabel;

        BOOL isLiveEnter = text.length > 0 &&
            ([text containsString:@"进入直播"] ||
             [text containsString:@"点击进入直播间"]);
        if (isLiveEnter || objc_getAssociatedObject(view, &kXPHiddenKey)) {
            // 隐藏类标记共用：只在对应功能开启时隐藏，任一相关功能关闭且
            // 该视图不再命中时由下方统一判断还原，避免误还原底栏等。
            if (isLiveEnter) XPSetHiddenByUs(view, hideLiveEnter);
        }
        if (isLiveEnter) XPSetInteractionByUs(view, !noAutoLive);

        BOOL isDoubleColumn = [text containsString:@"双列"] ||
            [name containsString:@"DoubleColumn"] ||
            [name containsString:@"TwoColumn"];
        if (isDoubleColumn) XPSetHiddenByUs(view, singleColumn);

        BOOL isTag = [name containsString:@"Hashtag"] ||
            ([name containsString:@"Tag"] && [text containsString:@"#"]);
        if (!isTag && [text containsString:@"#"] &&
            ([name containsString:@"Desc"] ||
             [name containsString:@"Caption"])) {
            CGRect frame = [view convertRect:view.bounds toView:nil];
            isTag = frame.origin.y > screenH * 0.5;
        }
        if (isTag) XPSetInteractionByUs(view, !tagNoJump);

        if ([view isKindOfClass:[UIScrollView class]]) {
            UIRefreshControl *refresh =
                [(UIScrollView *)view refreshControl];
            if (refresh) {
                if (disablePull) {
                    if (!objc_getAssociatedObject(refresh, &kXPRefreshKey))
                        objc_setAssociatedObject(refresh, &kXPRefreshKey,
                                                 @YES,
                                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    refresh.enabled = NO;
                } else if (objc_getAssociatedObject(refresh,
                                                     &kXPRefreshKey)) {
                    refresh.enabled = YES;
                    objc_setAssociatedObject(refresh, &kXPRefreshKey, nil,
                                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
            }
        }

        // 播放界面比例：右侧栏取点赞等按钮的父容器，昵称/文案按类名。
        if ([name isEqualToString:@"AWEFeedVideoButton"] && view.superview)
            XPSetScaleByUs(view.superview, scaleRight);
        if ([name containsString:@"Nickname"] ||
            [name containsString:@"AuthorName"] ||
            [name containsString:@"UserNameLabel"])
            XPSetScaleByUs(view, scaleNick);
        if ([name containsString:@"DescLabel"] ||
            [name containsString:@"CaptionLabel"] ||
            [name containsString:@"DescriptionLabel"])
            XPSetScaleByUs(view, scaleDesc);
    }
}

#pragma mark 周期扫描

- (void)tick {
    if (![NSThread isMainThread]) return;
    NSArray<UIView *> *views = XPAllViews();
    if (views.count == 0) return;
    UITabBar *tabBar = XPFindTabBar(views);
    AVPlayer *player = XPFindPlayer(views);
    id model = XPFindCurrentModel(views);
    NSString *modelId = XPModelID(model);

    [self applyTabBar:tabBar views:views];
    [self applyViews:views];

    if (XPOn(@"extra.play.homeRetapKeep")) XPInstallTabDelegateHooks(tabBar);
    else if (tabBar.selectedItem) gLastTabItem = tabBar.selectedItem;

    // 手势：仅任一手势功能开启时才挂到顶层 VC 视图（全关不改宿主视图），
    // 且不挂在 DYLite 自己的设置页上。
    BOOL gestureOn = XPOn(@"extra.play.longPressSpeedOn") ||
                     XPOn(@"extra.play.pinchLock") ||
                     XPDouble(@"extra.play.swipeTopMode") > 0 ||
                     XPDouble(@"extra.play.swipeBottomMode") > 0;
    UIViewController *topVC = DYLTopVC();
    BOOL ownPage = [NSStringFromClass([topVC class])
                       containsString:@"DYLite"];
    if (gestureOn && !ownPage) [self ensureGesturesOnView:topVC.view];
    self.longPress.enabled = gestureOn && !ownPage &&
                             XPOn(@"extra.play.longPressSpeedOn");
    self.pinch.enabled = gestureOn && !ownPage &&
                         XPOn(@"extra.play.pinchLock");
    self.swipeLeft.enabled = gestureOn && !ownPage &&
        (XPDouble(@"extra.play.swipeTopMode") > 0 ||
         XPDouble(@"extra.play.swipeBottomMode") > 0);
    if (!XPOn(@"extra.play.pinchLock") && self.pinchLockedScroll) {
        self.pinchLockedScroll.scrollEnabled = YES;
        self.pinchLockedScroll = nil;
    }

    if (XPOn(@"extra.play.hideNowPlaying"))
        [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = nil;

    if (XPOn(@"extra.play.backgroundMix")) {
        AVAudioSession *session = [AVAudioSession sharedInstance];
        BOOL mixed = (session.categoryOptions &
                      AVAudioSessionCategoryOptionMixWithOthers) != 0;
        if (![session.category isEqualToString:
                  AVAudioSessionCategoryPlayback] || !mixed) {
            [session setCategory:AVAudioSessionCategoryPlayback
                            mode:AVAudioSessionModeMoviePlayback
                         options:AVAudioSessionCategoryOptionMixWithOthers
                           error:nil];
        }
    }

    if (self.boostItem && self.boostItem != player.currentItem)
        XPApplyVolumeBoostToItem(self.boostItem, 0); // 切条后摘掉旧条目的 tap
    if (player) {
        XPApplyVolumeBoost(player, XPDouble(@"extra.play.volumeBoost"));
        self.boostItem = XPDouble(@"extra.play.volumeBoost") > 100
            ? player.currentItem : nil;
        if (XPOn(@"extra.play.skipAdChapter"))
            XPSkipAdChapterIfNeeded(model, player);
    }

    // 已看记录：离开一条时记录上一条；快照只含本次启动前（或开关刚打开时）
    // 的记录，所以同一次刷流里下滑回看不会被立刻跳走。
    BOOL seenOn = XPOn(@"extra.play.seenFilter");
    if (seenOn && !self.seenWasOn) [self reloadSeenSnapshot];
    self.seenWasOn = seenOn;
    if (seenOn && self.lastModelId.length > 0 &&
        ![self.lastModelId isEqualToString:modelId])
        [self recordSeenId:self.lastModelId];
    if (modelId.length > 0) self.lastModelId = modelId;

    // Feed 自动跳过（低赞 / 疑似广告 / 看过）：每条每会话只跳一次，
    // 下滑回看时不再跳，与 DY778 疑似广告“支持下滑回看”一致。
    if (model && modelId.length > 0 &&
        ![self.skippedIds containsObject:modelId]) {
        BOOL shouldSkip = NO;
        if (XPOn(@"extra.play.lowLikes")) {
            double minLikes = XPDouble(@"extra.play.lowLikesMin");
            if (minLikes <= 0) minLikes = 1000;
            double likes = XPModelLikes(model);
            if (likes >= 0 && likes < minLikes) shouldSkip = YES;
        }
        if (!shouldSkip && XPOn(@"extra.play.suspectedAd") &&
            XPIsSuspectedAd(model))
            shouldSkip = YES;
        if (!shouldSkip && seenOn &&
            [self.seenSnapshot containsObject:modelId])
            shouldSkip = YES;
        if (shouldSkip) {
            [self.skippedIds addObject:modelId];
            NSString *skipId = modelId;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                         (int64_t)(0.35 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                // 延迟期间用户已手动滑走则不再干预。
                id current = XPFindCurrentModel(XPAllViews());
                if ([XPModelID(current) isEqualToString:skipId])
                    [self advanceToNext];
            });
        }
    }

    // 直播卡片停留：同一张直播卡片停留够久自动切下一条（每张一次）。
    double stay = XPDouble(@"extra.play.liveCardStay");
    if (stay > 0 && model && XPModelType(model) == 101 &&
        modelId.length > 0) {
        stay = MIN(15, MAX(3, stay));
        if (![self.liveCardId isEqualToString:modelId]) {
            self.liveCardId = modelId;
            self.liveCardSince = [NSDate date];
        } else if (![self.liveAdvancedIds containsObject:modelId] &&
                   [[NSDate date] timeIntervalSinceDate:self.liveCardSince] >=
                       stay) {
            [self.liveAdvancedIds addObject:modelId];
            [self advanceToNext];
        }
    } else {
        self.liveCardId = nil;
        self.liveCardSince = nil;
    }
}

@end

#pragma mark - 安装入口

void DYLiteExtraPlaybackInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        DYLiteExtraPlaybackHelper *helper =
            [DYLiteExtraPlaybackHelper shared];
        [helper reloadSeenSnapshot];
        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        [center addObserver:helper
                   selector:@selector(refresh)
                       name:DYLiteSettingsChangedNotification
                     object:nil];
        [center addObserver:helper
                   selector:@selector(playerItemDidPlayToEnd:)
                       name:AVPlayerItemDidPlayToEndTimeNotification
                     object:nil];

        // 未被其他模块占用的系统类入口；开关关闭时全部透传。
        Class nowPlaying = [MPNowPlayingInfoCenter class];
        if ([nowPlaying instancesRespondToSelector:
                            @selector(setNowPlayingInfo:)])
            DYLHook(nowPlaying, @selector(setNowPlayingInfo:),
                    (IMP)XPSetNowPlayingInfo, (IMP *)&origSetNowPlayingInfo);
        Class session = [NSURLSession class];
        if ([session instancesRespondToSelector:
                         @selector(dataTaskWithRequest:)])
            DYLHook(session, @selector(dataTaskWithRequest:),
                    (IMP)XPDataTaskReq, (IMP *)&origDataTaskReq);
        SEL completionSel = @selector(dataTaskWithRequest:completionHandler:);
        if ([session instancesRespondToSelector:completionSel])
            DYLHook(session, completionSel, (IMP)XPDataTaskReqCompletion,
                    (IMP *)&origDataTaskReqCompletion);

        [helper refresh];
    });
}

void DYLiteExtraPlaybackRefresh(void) {
    [[DYLiteExtraPlaybackHelper shared] refresh];
}

void DYLiteExtraPlaybackClearSeenHistory(void) {
    DYLSetString(@"extra.play.seenIds", nil);
    DYLiteExtraPlaybackHelper *helper = [DYLiteExtraPlaybackHelper shared];
    helper.seenSnapshot = [NSSet set];
    [helper.skippedIds removeAllObjects];
}
