// DYLiteGapPlayback.m — self-written, see header. Periodic scan +
// unoccupied-selector hooks only; never touches selectors other DYLite
// modules own (AVPlayer play/setRate:, MPNowPlayingInfoCenter setter,
// NSURLSession dataTaskWithRequest:, model init, interaction VC).
#import "DYLiteGapPlayback.h"
#import "DYLiteCore.h"
#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <CoreMedia/CoreMedia.h>
#import <MediaPlayer/MediaPlayer.h>
#import <MediaToolbox/MediaToolbox.h> // MTAudioProcessingTap*
#import <objc/message.h>
#import <objc/runtime.h>
#import <math.h>   // fabs/round/isfinite/lrintf
#import <stdlib.h> // calloc/free

static BOOL GOn(NSString *k) { return DYLBool([@"gap.playback." stringByAppendingString:k], NO); }
static double GNum(NSString *k) { return DYLDouble([@"gap.playback." stringByAppendingString:k], 0); }

static BOOL GAnyOn(void) {
    static NSArray<NSString *> *bools;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ bools = @[@"defaultRateOn",@"autoMaster",@"pauseAtEnd",
        @"lowLikes",@"seenPerAccount",@"pinchLockHold",@"tagKeepExpand",
        @"blockViewHistory",@"blockVisitor",@"adChapterTyped",@"swipeOn",
        @"fullscreenExtend",@"backgroundMixScoped",@"hideNowPlayingStrict",
        @"pullRefreshOff",@"noAutoLiveStrict",@"singleColumnForce"]; });
    for (NSString *k in bools) if (GOn(k)) return YES;
    return GNum(@"boostScoped") > 100;
}

#pragma mark - generic model/view helpers (own implementation)

static id GVal(id obj, NSArray<NSString *> *keys) {
    if (!obj) return nil;
    for (NSString *k in keys) { id v = DYLGet(obj, k);
        if (v && v != [NSNull null]) return v; }
    return nil;
}
static double GDoubleOf(id v) {
    if ([v isKindOfClass:[NSNumber class]]) return [v doubleValue];
    if ([v isKindOfClass:[NSString class]]) return [v doubleValue];
    return 0;
}
static BOOL GTruthy(id v) {
    if (!v || v == [NSNull null]) return NO;
    if ([v isKindOfClass:[NSNumber class]]) return [v boolValue];
    if ([v isKindOfClass:[NSString class]]) return [v length] && ![v isEqualToString:@"0"];
    if ([v isKindOfClass:[NSArray class]]) return [v count] > 0;
    if ([v isKindOfClass:[NSDictionary class]]) return [v count] > 0;
    return YES;
}
static NSString *GTextOf(id v) {
    if ([v isKindOfClass:[NSString class]] && [v length]) return v;
    if ([v isKindOfClass:[NSNumber class]]) return [v stringValue];
    return nil;
}
static void GCollect(UIView *v, NSInteger d, NSMutableArray<UIView *> *out) {
    if (!v || d > 16 || out.count > 2500) return;
    [out addObject:v];
    for (UIView *s in v.subviews) GCollect(s, d + 1, out);
}
static NSArray<UIView *> *GAllViews(void) {
    NSMutableArray<UIView *> *out = [NSMutableArray array];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes)
        if ([scene isKindOfClass:[UIWindowScene class]])
            for (UIWindow *w in [(UIWindowScene *)scene windows]) GCollect(w, 0, out);
    if (!out.count)
        for (UIWindow *w in UIApplication.sharedApplication.windows) GCollect(w, 0, out);
    return out;
}
static void GCollectVCs(UIViewController *vc, NSInteger d, NSMutableArray *out) {
    if (!vc || d > 8 || out.count > 200) return;
    [out addObject:vc];
    for (UIViewController *c in vc.childViewControllers) GCollectVCs(c, d + 1, out);
    if (vc.presentedViewController) GCollectVCs(vc.presentedViewController, d + 1, out);
}
static NSArray<UIViewController *> *GAllVCs(void) {
    NSMutableArray *out = [NSMutableArray array];
    GCollectVCs(DYLTopVC(), 0, out);
    for (UIViewController *p = DYLTopVC().parentViewController; p; p = p.parentViewController)
        [out addObject:p];
    return out;
}
static BOOL GModelLike(id o) {
    if (!o || [o isKindOfClass:[NSString class]] || [o isKindOfClass:[NSNumber class]] ||
        [o isKindOfClass:[NSArray class]] || [o isKindOfClass:[NSDictionary class]] ||
        [o isKindOfClass:[UIView class]] || [o isKindOfClass:[UIViewController class]])
        return NO;
    return GVal(o, @[@"awemeId",@"aweme_id",@"itemId",@"awemeType",@"aweme_type"]) != nil;
}
static id GCurrentModel(NSArray<UIView *> *views) {
    NSArray<NSString *> *keys = @[@"awemeModel",@"currentAwemeModel",@"aweme",@"itemModel",@"currentModel",@"model"];
    for (UIViewController *vc in GAllVCs()) { id m = GVal(vc, keys); if (GModelLike(m)) return m; }
    for (UIView *v in views) {
        NSString *n = NSStringFromClass([v class]);
        if (![n containsString:@"Play"] && ![n containsString:@"Feed"] &&
            ![n containsString:@"Aweme"] && ![n containsString:@"Video"]) continue;
        id m = GVal(v, @[@"awemeModel",@"currentAwemeModel",@"aweme",@"itemModel"]);
        if (GModelLike(m)) return m;
    }
    return nil;
}
static NSString *GModelID(id m) { return GTextOf(GVal(m, @[@"awemeId",@"aweme_id",@"itemId",@"item_id",@"id"])); }
static NSInteger GModelType(id m) { return (NSInteger)GDoubleOf(GVal(m, @[@"awemeType",@"aweme_type"])); }
static double GModelLikes(id m) {
    id st = GVal(m, @[@"statistics",@"statisticsInfo",@"stats"]);
    id v = GVal(st, @[@"diggCount",@"digg_count",@"likeCount",@"like_count"]);
    if (!v) v = GVal(m, @[@"diggCount",@"digg_count",@"likeCount"]);
    return v ? GDoubleOf(v) : -1;
}
static AVPlayer *GFindPlayer(NSArray<UIView *> *views) {
    AVPlayer *fallback = nil;
    for (UIView *v in views) {
        NSString *n = NSStringFromClass([v class]);
        if (![n containsString:@"Play"] && ![n containsString:@"Video"] &&
            ![n containsString:@"Player"] && v.bounds.size.height < 200) continue;
        NSMutableArray<CALayer *> *layers = [NSMutableArray array];
        // bounded layer walk
        NSMutableArray<CALayer *> *stack = [NSMutableArray arrayWithObject:v.layer];
        while (stack.count && layers.count < 400) {
            CALayer *l = stack.lastObject; [stack removeLastObject];
            [layers addObject:l];
            for (CALayer *s in l.sublayers) [stack addObject:s];
        }
        for (CALayer *l in layers) {
            if (![l isKindOfClass:[AVPlayerLayer class]]) continue;
            AVPlayer *p = [(AVPlayerLayer *)l player];
            if (!p) continue;
            if (p.rate != 0) return p;
            if (!fallback) fallback = p;
        }
        id p = DYLGet(v, @"player");
        if ([p isKindOfClass:[AVPlayer class]]) {
            if ([(AVPlayer *)p rate] != 0) return p;
            if (!fallback) fallback = p;
        }
    }
    return fallback;
}
static UIScrollView *GFeedScroll(NSArray<UIView *> *views) {
    UIScrollView *best = nil;
    for (UIView *v in views) {
        if (![v isKindOfClass:[UIScrollView class]]) continue;
        UIScrollView *s = (UIScrollView *)v;
        CGFloat h = s.bounds.size.height;
        if (h < 400 || s.contentSize.height < h + 10) continue;
        if (!best || (s.pagingEnabled && !best.pagingEnabled) || h > best.bounds.size.height) best = s;
    }
    return best;
}
static NSString *GScope(void) { // recommend / search / profile / other
    for (UIViewController *vc in GAllVCs()) {
        NSString *n = NSStringFromClass([vc class]);
        if ([n containsString:@"Search"]) return @"search";
        if ([n containsString:@"Profile"] || [n containsString:@"UserPage"] ||
            [n containsString:@"HomePage"]) return @"profile";
    }
    return @"recommend";
}
static BOOL GCommentOpen(NSArray<UIView *> *views) {
    CGFloat screenH = UIScreen.mainScreen.bounds.size.height;
    for (UIViewController *vc in GAllVCs()) {
        NSString *n = NSStringFromClass([vc class]);
        if ([n containsString:@"Comment"] && vc.isViewLoaded && !vc.view.hidden &&
            vc.view.bounds.size.height > screenH * 0.35) return YES;
    }
    for (UIView *v in views) {
        if (v.hidden || v.alpha < 0.05) continue;
        NSString *n = NSStringFromClass([v class]);
        if (([n containsString:@"CommentList"] || [n containsString:@"CommentPanel"] ||
             [n containsString:@"CommentContainer"]) &&
            v.bounds.size.height > screenH * 0.35 &&
            v.bounds.size.width > UIScreen.mainScreen.bounds.size.width * 0.7) return YES;
    }
    return NO;
}
static BOOL GExcludedScope(void) { // camera / edit / draft / call / record
    for (UIViewController *vc in GAllVCs()) {
        NSString *n = NSStringFromClass([vc class]);
        for (NSString *w in @[@"Camera",@"Capture",@"Record",@"Edit",@"Draft",
                              @"Publish",@"Creation",@"Call",@"LiveAnchor",@"AnchorLive"])
            if ([n containsString:w]) return YES;
    }
    return NO;
}

#pragma mark - associated-object restore marks
static char kGHidden, kGInteract, kGBounces, kGFrame, kGBoostTap, kGBoostCtx, kGBoostMix;
static void GSetHidden(UIView *v, BOOL hide) {
    NSNumber *m = objc_getAssociatedObject(v, &kGHidden);
    if (hide) { if (!m) objc_setAssociatedObject(v, &kGHidden, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                v.hidden = YES; }
    else if (m) { objc_setAssociatedObject(v, &kGHidden, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                   v.hidden = NO; }
}
static void GSetInteract(UIView *v, BOOL enabled) {
    NSNumber *orig = objc_getAssociatedObject(v, &kGInteract);
    if (!enabled) { if (!orig) objc_setAssociatedObject(v, &kGInteract, @(v.userInteractionEnabled),
                                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    v.userInteractionEnabled = NO; }
    else if (orig) { objc_setAssociatedObject(v, &kGInteract, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                     v.userInteractionEnabled = orig.boolValue; }
}

#pragma mark - URL blocking for upload/download/URL tasks
static BOOL GShouldBlock(NSURL *url) {
    if (!url) return NO;
    NSString *s = url.absoluteString.lowercaseString;
    if (GOn(@"blockViewHistory"))
        for (NSString *w in @[@"view_history",@"viewhistory",@"aweme/history",@"browse_history",
                              @"play_history",@"watch_history",@"history/upload",@"history/report"])
            if ([s containsString:w]) return YES;
    if (GOn(@"blockVisitor"))
        for (NSString *w in @[@"visitor",@"profile/visit",@"homepage/visit",@"visit_record",@"visitrecord"])
            if ([s containsString:w]) return YES;
    return NO;
}
static id (*origUploadData)(id, SEL, NSURLRequest *, NSData *);
static id GUploadData(id self, SEL _c, NSURLRequest *r, NSData *d) {
    if (GShouldBlock(r.URL)) return nil;
    return origUploadData ? origUploadData(self, _c, r, d) : nil;
}
typedef void (^GCompletion)(NSData *, NSURLResponse *, NSError *);
static id (*origUploadDataC)(id, SEL, NSURLRequest *, NSData *, GCompletion);
static id GUploadDataC(id self, SEL _c, NSURLRequest *r, NSData *d, GCompletion done) {
    if (GShouldBlock(r.URL)) {
        if (done) { NSHTTPURLResponse *resp = [[NSHTTPURLResponse alloc] initWithURL:r.URL
            statusCode:200 HTTPVersion:@"HTTP/1.1" headerFields:@{}];
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ done([NSData data], resp, nil); }); }
        return nil;
    }
    return origUploadDataC ? origUploadDataC(self, _c, r, d, done) : nil;
}
static id (*origUploadFile)(id, SEL, NSURLRequest *, NSURL *);
static id GUploadFile(id self, SEL _c, NSURLRequest *r, NSURL *f) {
    if (GShouldBlock(r.URL)) return nil;
    return origUploadFile ? origUploadFile(self, _c, r, f) : nil;
}
static id (*origDownloadReq)(id, SEL, NSURLRequest *);
static id GDownloadReq(id self, SEL _c, NSURLRequest *r) {
    if (GShouldBlock(r.URL)) return nil;
    return origDownloadReq ? origDownloadReq(self, _c, r) : nil;
}
static id (*origDataURL)(id, SEL, NSURL *);
static id GDataURL(id self, SEL _c, NSURL *u) {
    if (GShouldBlock(u)) return nil;
    return origDataURL ? origDataURL(self, _c, u) : nil;
}
static id (*origDataURLC)(id, SEL, NSURL *, GCompletion);
static id GDataURLC(id self, SEL _c, NSURL *u, GCompletion done) {
    if (GShouldBlock(u)) {
        if (done) { NSHTTPURLResponse *resp = [[NSHTTPURLResponse alloc] initWithURL:u
            statusCode:200 HTTPVersion:@"HTTP/1.1" headerFields:@{}];
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ done([NSData data], resp, nil); }); }
        return nil;
    }
    return origDataURLC ? origDataURLC(self, _c, u, done) : nil;
}

#pragma mark - scoped volume boost (own audio tap)
typedef struct { float gain; AudioStreamBasicDescription fmt; BOOL known; } GBoostCtx;
static void GBoostInit(MTAudioProcessingTapRef t, void *info, void **out) { (void)t; *out = info; }
static void GBoostFin(MTAudioProcessingTapRef t) { free(MTAudioProcessingTapGetStorage(t)); }
static void GBoostPrep(MTAudioProcessingTapRef t, CMItemCount n, const AudioStreamBasicDescription *f) {
    (void)n; GBoostCtx *c = MTAudioProcessingTapGetStorage(t);
    if (c && f) { c->fmt = *f; c->known = YES; }
}
static void GBoostUnprep(MTAudioProcessingTapRef t) { (void)t; }
static void GBoostProc(MTAudioProcessingTapRef t, CMItemCount frames, MTAudioProcessingTapFlags flags,
                       AudioBufferList *io, CMItemCount *framesOut, MTAudioProcessingTapFlags *flagsOut) {
    if (MTAudioProcessingTapGetSourceAudio(t, frames, io, flagsOut, NULL, framesOut) != noErr) return;
    GBoostCtx *c = MTAudioProcessingTapGetStorage(t);
    if (!c || !c->known || c->gain <= 1.001f) return;
    BOOL isFloat = (c->fmt.mFormatFlags & kAudioFormatFlagIsFloat) != 0;
    BOOL isInt = (c->fmt.mFormatFlags & kAudioFormatFlagIsSignedInteger) != 0;
    for (UInt32 i = 0; i < io->mNumberBuffers; i++) {
        AudioBuffer *b = &io->mBuffers[i]; if (!b->mData) continue;
        if (isFloat && c->fmt.mBitsPerChannel == 32) {
            float *s = b->mData; NSUInteger n = b->mDataByteSize / sizeof(float);
            for (NSUInteger j = 0; j < n; j++) s[j] = MAX(-1.0f, MIN(1.0f, s[j] * c->gain));
        } else if (isInt && c->fmt.mBitsPerChannel == 16) {
            int16_t *s = b->mData; NSUInteger n = b->mDataByteSize / sizeof(int16_t);
            for (NSUInteger j = 0; j < n; j++) {
                int32_t v = (int32_t)lrintf(s[j] * c->gain);
                s[j] = (int16_t)MAX(-32768, MIN(32767, v));
            }
        }
    }
    (void)flags;
}
static void GApplyBoost(AVPlayerItem *item, double percent) {
    if (!item) return;
    if (percent <= 100) {
        if (objc_getAssociatedObject(item, &kGBoostTap)) {
            item.audioMix = objc_getAssociatedObject(item, &kGBoostMix);
            objc_setAssociatedObject(item, &kGBoostTap, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(item, &kGBoostCtx, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(item, &kGBoostMix, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    float gain = (float)(MIN(300, percent) / 100.0);
    NSValue *cv = objc_getAssociatedObject(item, &kGBoostCtx);
    if (cv) { GBoostCtx *c = cv.pointerValue; if (c) c->gain = gain; return; }
    AVAssetTrack *track = [item.asset tracksWithMediaType:AVMediaTypeAudio].firstObject;
    if (!track) return;
    GBoostCtx *ctx = calloc(1, sizeof(GBoostCtx)); if (!ctx) return;
    ctx->gain = gain;
    MTAudioProcessingTapCallbacks cb = { .version = kMTAudioProcessingTapCallbacksVersion_0,
        .clientInfo = ctx, .init = GBoostInit, .finalize = GBoostFin,
        .prepare = GBoostPrep, .unprepare = GBoostUnprep, .process = GBoostProc };
    MTAudioProcessingTapRef tap = NULL;
    if (MTAudioProcessingTapCreate(kCFAllocatorDefault, &cb,
            kMTAudioProcessingTapCreationFlag_PostEffects, &tap) != noErr || !tap) { free(ctx); return; }
    AVMutableAudioMixInputParameters *params =
        [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
    params.audioTapProcessor = tap;
    AVMutableAudioMix *mix = [AVMutableAudioMix audioMix];
    mix.inputParameters = @[params];
    if (item.audioMix) objc_setAssociatedObject(item, &kGBoostMix, item.audioMix,
                                                OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    item.audioMix = mix;
    objc_setAssociatedObject(item, &kGBoostTap, (__bridge id)tap, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(item, &kGBoostCtx, [NSValue valueWithPointer:ctx],
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CFRelease(tap);
}

#pragma mark - helper
@interface DYLiteGapPlaybackHelper : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, strong) NSMutableSet<NSString *> *skipped;
@property (nonatomic, copy) NSString *lastId;
@property (nonatomic, strong) NSSet<NSString *> *seenSnapshot;
@property (nonatomic, copy) NSString *seenAccountKey;
@property (nonatomic) BOOL seenWasOn;
@property (nonatomic, weak) AVPlayerItem *rateItem;
@property (nonatomic, weak) AVPlayerItem *boostItem;
@property (nonatomic, weak) UIView *gestureHost;
@property (nonatomic, strong) UIPinchGestureRecognizer *pinch;
@property (nonatomic, strong) UISwipeGestureRecognizer *swipe;
@property (nonatomic, weak) UIScrollView *lockedScroll;
@property (nonatomic) BOOL zoomLocked;
@property (nonatomic, weak) UIView *extendedFeed;
@property (nonatomic, weak) UITabBar *hiddenBar;
@property (nonatomic) BOOL pendingAdvance;
@property (nonatomic, strong) NSMutableSet<NSString *> *columnTapped;
+ (instancetype)shared;
- (void)refresh;
@end

@implementation DYLiteGapPlaybackHelper
+ (instancetype)shared {
    static DYLiteGapPlaybackHelper *h; static dispatch_once_t once;
    dispatch_once(&once, ^{ h = [[self alloc] init]; });
    return h;
}
- (instancetype)init {
    if ((self = [super init])) {
        _skipped = [NSMutableSet set]; _seenSnapshot = [NSSet set];
        _columnTapped = [NSMutableSet set];
    }
    return self;
}
- (void)refresh {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; }); return;
    }
    if (GOn(@"seenReset")) { // consumed once: clear every per-account list
        for (NSString *k in DYLDefaults().dictionaryRepresentation.allKeys)
            if ([k hasPrefix:@"gap.playback.seen."]) DYLSetString(k, nil);
        DYLSetBool(@"gap.playback.seenReset", NO);
        self.seenSnapshot = [NSSet set]; self.seenAccountKey = nil;
    }
    if (GAnyOn()) {
        if (!self.timer) {
            self.timer = [NSTimer timerWithTimeInterval:0.6 target:self
                selector:@selector(tick) userInfo:nil repeats:YES];
            [[NSRunLoop mainRunLoop] addTimer:self.timer forMode:NSRunLoopCommonModes];
        }
    } else { [self.timer invalidate]; self.timer = nil; }
    [self tick];
}

- (void)advance {
    NSArray<UIView *> *views = GAllViews();
    UIScrollView *s = GFeedScroll(views);
    if (s) {
        CGFloat page = s.bounds.size.height;
        CGFloat target = MIN(s.contentOffset.y + page, s.contentSize.height - page);
        if (target > s.contentOffset.y + 1) {
            [s setContentOffset:CGPointMake(s.contentOffset.x, target) animated:YES];
            return;
        }
    }
    for (UIViewController *vc in GAllVCs())
        for (NSString *name in @[@"playNextVideo",@"scrollToNextVideo",@"nextVideo",@"playNext"]) {
            SEL sel = NSSelectorFromString(name);
            if ([vc respondsToSelector:sel]) { ((void (*)(id, SEL))objc_msgSend)(vc, sel); return; }
        }
}

#pragma mark auto-next / pause (master + scope + comment guard)
- (void)itemEnded:(NSNotification *)note {
    AVPlayer *p = GFindPlayer(GAllViews());
    if (p && p.currentItem != note.object) return;
    NSString *scope = GScope();
    BOOL autoNext = GOn(@"autoMaster") &&
        (([scope isEqualToString:@"recommend"] && GOn(@"autoRecommend")) ||
         ([scope isEqualToString:@"search"] && GOn(@"autoSearch")) ||
         ([scope isEqualToString:@"profile"] && GOn(@"autoProfile")));
    if (autoNext) {
        if (GCommentOpen(GAllViews())) { self.pendingAdvance = YES; return; }
        dispatch_async(dispatch_get_main_queue(), ^{ [self advance]; });
        return;
    }
    // mutual exclusion: master auto-next on => pause-at-end ignored
    if (GOn(@"pauseAtEnd") && !GOn(@"autoMaster") && p && p.currentItem == note.object)
        [p pause];
}

#pragma mark gestures
- (void)ensureGestures:(UIView *)host {
    if (!host || (self.gestureHost == host && self.pinch.view == host)) return;
    [self.pinch.view removeGestureRecognizer:self.pinch];
    [self.swipe.view removeGestureRecognizer:self.swipe];
    self.pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(onPinch:)];
    self.pinch.delegate = self; self.pinch.cancelsTouchesInView = NO;
    self.swipe = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(onSwipe:)];
    self.swipe.direction = UISwipeGestureRecognizerDirectionLeft;
    self.swipe.delegate = self; self.swipe.cancelsTouchesInView = NO;
    [host addGestureRecognizer:self.pinch];
    [host addGestureRecognizer:self.swipe];
    self.gestureHost = host;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o {
    (void)g; (void)o; return YES;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    if (g != self.swipe || !GOn(@"swipeOn")) return YES;
    UIView *host = g.view; if (!host) return NO;
    CGPoint pt = [touch locationInView:host];
    if (pt.x > host.bounds.size.width * 0.85) return NO; // right-edge: official swipe
    for (UIView *v = touch.view; v && v != host; v = v.superview)
        if ([v isKindOfClass:[UIControl class]]) return NO; // controls first
    id model = GCurrentModel(GAllViews());
    NSInteger t = GModelType(model);
    if (t == 68 || t == 150) return NO; // image notes first
    return YES;
}
- (void)onPinch:(UIPinchGestureRecognizer *)g {
    if (!GOn(@"pinchLockHold")) return;
    if (g.scale > 1.05) {
        self.zoomLocked = YES;
        UIScrollView *s = GFeedScroll(GAllViews());
        if (s && s.scrollEnabled) { s.scrollEnabled = NO; self.lockedScroll = s; }
    } else if (g.scale < 0.95) {
        self.zoomLocked = NO;
        self.lockedScroll.scrollEnabled = YES; self.lockedScroll = nil;
    }
    // gesture end alone does NOT unlock while still zoomed
}
- (BOOL)tapView:(UIView *)v {
    if ([v isKindOfClass:[UIControl class]]) {
        [(UIControl *)v sendActionsForControlEvents:UIControlEventTouchUpInside]; return YES;
    }
    for (UIGestureRecognizer *r in v.gestureRecognizers) {
        if (![r isKindOfClass:[UITapGestureRecognizer class]]) continue;
        id targets = DYLGet(r, @"targets");
        if (![targets isKindOfClass:[NSArray class]]) continue;
        for (id pair in (NSArray *)targets) {
            id target = DYLGet(pair, @"target"); id av = DYLGet(pair, @"action");
            SEL action = [av isKindOfClass:[NSString class]] ? NSSelectorFromString(av)
                : [av isKindOfClass:[NSValue class]] ? (SEL)[av pointerValue] : NULL;
            if (target && action && [target respondsToSelector:action]) {
                ((void (*)(id, SEL, id))objc_msgSend)(target, action, r); return YES;
            }
        }
    }
    return NO;
}
- (void)onSwipe:(UISwipeGestureRecognizer *)g {
    if (!GOn(@"swipeOn") || !g.view) return;
    CGPoint pt = [g locationInView:g.view];
    BOOL top = pt.y < g.view.bounds.size.height / 2.0;
    NSInteger mode = (NSInteger)GNum(top ? @"swipeTopMode" : @"swipeBottomMode");
    if (mode <= 0) return;
    NSArray<UIView *> *views = GAllViews();
    if (mode == 1) { // next top channel tab
        NSMutableArray<UIButton *> *btns = [NSMutableArray array];
        for (UIView *v in views) {
            if (![v isKindOfClass:[UIButton class]] || v.hidden) continue;
            CGRect f = [v convertRect:v.bounds toView:nil];
            NSString *title = [(UIButton *)v titleForState:UIControlStateNormal];
            if (f.origin.y < 150 && f.size.width > 30 && title.length) [btns addObject:(UIButton *)v];
        }
        [btns sortUsingComparator:^NSComparisonResult(id a, id b) {
            CGFloat ax = [(UIButton *)a convertRect:[(UIButton *)a bounds]
                                             toView:nil].origin.x;
            CGFloat bx = [(UIButton *)b convertRect:[(UIButton *)b bounds]
                                             toView:nil].origin.x;
            return ax < bx ? NSOrderedAscending : NSOrderedDescending;
        }];
        for (NSUInteger i = 0; i + 1 < btns.count; i++)
            if (btns[i].selected) {
                [btns[i + 1] sendActionsForControlEvents:UIControlEventTouchUpInside]; return;
            }
    } else if (mode == 2) { // author profile via right-rail avatar
        for (UIView *v in views) {
            if (v.hidden) continue;
            CGRect f = [v convertRect:v.bounds toView:nil];
            if (f.origin.x > g.view.bounds.size.width - 110 &&
                [NSStringFromClass([v class]) containsString:@"Avatar"] &&
                ([self tapView:v] || [self tapView:v.superview])) return;
        }
    }
}

#pragma mark per-account seen
- (NSString *)accountKey {
    NSString *raw = nil;
    for (UIViewController *vc in GAllVCs()) {
        id user = GVal(vc, @[@"currentUser",@"loginUser",@"currentAccount",@"user"]);
        raw = GTextOf(GVal(user, @[@"uid",@"userId",@"user_id",@"id",@"secUid",@"sec_uid"]));
        if (raw) break;
    }
    if (!raw) raw = @"default";
    // store only a hash, never the raw account id
    NSUInteger h = 5381;
    for (NSUInteger i = 0; i < raw.length; i++) h = h * 33 + [raw characterAtIndex:i];
    return [NSString stringWithFormat:@"gap.playback.seen.%lu", (unsigned long)h];
}
- (void)reloadSeen {
    self.seenAccountKey = [self accountKey];
    NSString *raw = DYLString(self.seenAccountKey);
    self.seenSnapshot = raw.length ? [NSSet setWithArray:[raw componentsSeparatedByString:@","]]
                                   : [NSSet set];
}
- (void)recordSeen:(NSString *)mid {
    if (!mid.length) return;
    if (!self.seenAccountKey) [self reloadSeen];
    NSString *raw = DYLString(self.seenAccountKey);
    NSMutableArray<NSString *> *ids = raw.length
        ? [[raw componentsSeparatedByString:@","] mutableCopy] : [NSMutableArray array];
    if ([ids containsObject:mid]) return;
    [ids addObject:mid];
    while (ids.count > 2000) [ids removeObjectAtIndex:0];
    DYLSetString(self.seenAccountKey, [ids componentsJoinedByString:@","]);
}

#pragma mark typed ad chapters
- (void)skipTypedAdChapter:(id)model player:(AVPlayer *)player {
    if (!model || !player.currentItem) return;
    id chapters = GVal(model, @[@"chapterList",@"chapters",@"videoChapters"]);
    if (![chapters isKindOfClass:[NSArray class]])
        chapters = GVal(GVal(model, @[@"video",@"videoInfo"]),
                        @[@"chapterList",@"chapters",@"videoChapters"]);
    if (![chapters isKindOfClass:[NSArray class]]) return;
    double dur = CMTimeGetSeconds(player.currentItem.duration);
    double now = CMTimeGetSeconds(player.currentTime);
    if (!isfinite(now) || now < 0) return;
    for (id ch in (NSArray *)chapters) {
        NSString *title = GTextOf(GVal(ch, @[@"title",@"name",@"chapterTitle"]));
        NSString *type = GTextOf(GVal(ch, @[@"chapterType",@"type",@"kind"])).lowercaseString;
        BOOL marked = GTruthy(GVal(ch, @[@"isAd",@"is_ad",@"adFlag",@"isAdvertisement",@"isSponsor"])) ||
            [type containsString:@"ad"] || [type containsString:@"sponsor"] ||
            [type containsString:@"promotion"] ||
            [title containsString:@"广告"] || [title containsString:@"赞助"] ||
            [title containsString:@"推广"];
        if (!marked) continue;
        double start = GDoubleOf(GVal(ch, @[@"startTime",@"start",@"beginTime"]));
        double end = GDoubleOf(GVal(ch, @[@"endTime",@"end",@"finishTime"]));
        if (isfinite(dur) && dur > 0 && end > dur * 10) { start /= 1000.0; end /= 1000.0; }
        if (end > start && now >= start + 0.2 && now < end - 0.5) {
            [player seekToTime:CMTimeMakeWithSeconds(end + 0.1, 600)
                toleranceBefore:kCMTimeZero toleranceAfter:kCMTimePositiveInfinity
              completionHandler:nil];
            return;
        }
    }
}

#pragma mark tick
- (void)tick {
    if (![NSThread isMainThread]) return;
    NSArray<UIView *> *views = GAllViews();
    if (!views.count) return;
    AVPlayer *player = GFindPlayer(views);
    id model = GCurrentModel(views);
    NSString *mid = GModelID(model);
    NSInteger type = GModelType(model);
    NSString *scope = GScope();
    BOOL excluded = GExcludedScope();

    // pending auto-advance after comment sheet closes
    if (self.pendingAdvance && !GCommentOpen(views)) {
        self.pendingAdvance = NO;
        if (GOn(@"autoMaster")) [self advance];
    }

    // gestures
    BOOL gestureOn = GOn(@"pinchLockHold") || GOn(@"swipeOn");
    UIViewController *top = DYLTopVC();
    BOOL ownPage = [NSStringFromClass([top class]) containsString:@"DYLite"];
    if (gestureOn && !ownPage) [self ensureGestures:top.view];
    self.pinch.enabled = gestureOn && !ownPage && GOn(@"pinchLockHold");
    self.swipe.enabled = gestureOn && !ownPage && GOn(@"swipeOn");
    if (!GOn(@"pinchLockHold") || (mid.length && self.lastId.length &&
        ![mid isEqualToString:self.lastId] && self.zoomLocked)) {
        self.zoomLocked = NO;
        self.lockedScroll.scrollEnabled = YES; self.lockedScroll = nil;
    }

    // default rate: video only, on item change or host reset to 1x;
    // a held long-press rate (extra.play.longPressSpeed) is left alone.
    if (GOn(@"defaultRateOn") && player && player.rate != 0 &&
        type != 101 && type != 68 && type != 150 && !excluded) {
        double want = GNum(@"defaultRate");
        if (want <= 0) want = 1.25;
        want = MIN(3.0, MAX(1.0, round(want * 100.0) / 100.0));
        double toolSpeed = DYLDouble(@"tool.speed", 0);
        BOOL toolOwns = toolSpeed >= 0.1 && toolSpeed <= 5.0;
        double lp = DYLDouble(@"extra.play.longPressSpeed", 0);
        BOOL longPressing = DYLBool(@"extra.play.longPressSpeedOn", NO) &&
            lp >= 1.0 && fabs(player.rate - lp) < 0.01 && fabs(lp - want) > 0.01;
        BOOL newItem = self.rateItem != player.currentItem;
        if (!toolOwns && !longPressing && fabs(player.rate - want) > 0.01 &&
            (newItem || fabs(player.rate - 1.0) < 0.01))
            [player setRate:(float)want];
        if (newItem) self.rateItem = player.currentItem;
    }

    // scoped background mix + boost
    BOOL audioScopeOK = !excluded && UIApplication.sharedApplication.applicationState != UIApplicationStateBackground;
    if (GOn(@"backgroundMixScoped")) {
        AVAudioSession *s = [AVAudioSession sharedInstance];
        if (audioScopeOK) {
            BOOL mixed = (s.categoryOptions & AVAudioSessionCategoryOptionMixWithOthers) != 0;
            if (![s.category isEqualToString:AVAudioSessionCategoryPlayback] || !mixed)
                [s setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeMoviePlayback
                       options:AVAudioSessionCategoryOptionMixWithOthers error:nil];
        } else if ((s.categoryOptions & AVAudioSessionCategoryOptionMixWithOthers) != 0) {
            [s setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeMoviePlayback
                   options:0 error:nil]; // camera/edit/draft: hand session back
        }
    }
    double boost = audioScopeOK ? GNum(@"boostScoped") : 0;
    if (self.boostItem && self.boostItem != player.currentItem)
        GApplyBoost(self.boostItem, 0);
    if (player) {
        GApplyBoost(player.currentItem, boost);
        self.boostItem = boost > 100 ? player.currentItem : nil;
    }

    if (GOn(@"adChapterTyped")) [self skipTypedAdChapter:model player:player];
    if (GOn(@"hideNowPlayingStrict") &&
        [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo)
        [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = nil;

    // view-level purification
    BOOL tagKeep = GOn(@"tagKeepExpand"), noLive = GOn(@"noAutoLiveStrict");
    BOOL pullOff = GOn(@"pullRefreshOff") && [scope isEqualToString:@"recommend"];
    UITabBar *tabBar = nil;
    for (UIView *v in views) {
        NSString *name = NSStringFromClass([v class]);
        NSString *text = [v isKindOfClass:[UILabel class]] ? [(UILabel *)v text] : nil;
        if (!text.length) text = v.accessibilityLabel;
        if ([v isKindOfClass:[UITabBar class]]) tabBar = (UITabBar *)v;

        if (tagKeep || objc_getAssociatedObject(v, &kGInteract)) {
            BOOL isHashtag = [name containsString:@"Hashtag"] ||
                ([name containsString:@"Tag"] && [text containsString:@"#"]);
            BOOL isCaption = [name containsString:@"Desc"] || [name containsString:@"Caption"];
            if (isHashtag) GSetInteract(v, !tagKeep);
            else if (isCaption && tagKeep) v.userInteractionEnabled = YES; // expand/@ stay live
        }
        BOOL autoEnter = [name containsString:@"AutoEnter"] || [name containsString:@"LiveEnter"] ||
            [name containsString:@"EnterTip"] || [name containsString:@"EnterLive"] ||
            [text containsString:@"即将进入直播"] || [text containsString:@"自动进入直播"];
        if (autoEnter) { GSetHidden(v, noLive); GSetInteract(v, !noLive); }

        if ([v isKindOfClass:[UIScrollView class]]) {
            UIScrollView *s = (UIScrollView *)v;
            BOOL feed = s.bounds.size.height >= 400 && s.contentSize.height > s.bounds.size.height + 10;
            if (feed && (pullOff || objc_getAssociatedObject(s, &kGBounces))) {
                if (pullOff) {
                    if (!objc_getAssociatedObject(s, &kGBounces))
                        objc_setAssociatedObject(s, &kGBounces, @(s.bounces),
                                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    s.bounces = NO; s.refreshControl.enabled = NO;
                } else {
                    NSNumber *orig = objc_getAssociatedObject(s, &kGBounces);
                    if (orig) { s.bounces = orig.boolValue; s.refreshControl.enabled = YES;
                        objc_setAssociatedObject(s, &kGBounces, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
                }
            }
        }
        if (GOn(@"singleColumnForce") && [text isEqualToString:@"单列"] &&
            ![self.columnTapped containsObject:NSStringFromClass([top class])]) {
            [self.columnTapped addObject:NSStringFromClass([top class])];
            [self tapView:v.superview ?: v];
        }
    }

    // fullscreen: hide bar + extend feed frame, restore both on off
    UIScrollView *feed = GFeedScroll(views);
    if (GOn(@"fullscreenExtend") && tabBar && feed) {
        GSetHidden(tabBar, YES); self.hiddenBar = tabBar;
        if (!objc_getAssociatedObject(feed, &kGFrame)) {
            objc_setAssociatedObject(feed, &kGFrame,
                [NSValue valueWithCGRect:feed.frame], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CGRect f = feed.frame;
            CGFloat bottom = UIScreen.mainScreen.bounds.size.height;
            CGRect inWindow = [feed convertRect:feed.bounds toView:nil];
            if (inWindow.origin.y + f.size.height < bottom) {
                f.size.height += bottom - (inWindow.origin.y + f.size.height);
                feed.frame = f; self.extendedFeed = feed;
            }
        }
    } else {
        if (self.hiddenBar) { GSetHidden(self.hiddenBar, NO); self.hiddenBar = nil; }
        if (self.extendedFeed) {
            NSValue *orig = objc_getAssociatedObject(self.extendedFeed, &kGFrame);
            if (orig) self.extendedFeed.frame = orig.CGRectValue;
            objc_setAssociatedObject(self.extendedFeed, &kGFrame, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            self.extendedFeed = nil;
        }
    }

    // seen (per account, recommend only)
    BOOL seenOn = GOn(@"seenPerAccount");
    if (seenOn && (!self.seenWasOn || ![self.seenAccountKey isEqualToString:[self accountKey]]))
        [self reloadSeen];
    self.seenWasOn = seenOn;
    if (seenOn && self.lastId.length && ![self.lastId isEqualToString:mid])
        [self recordSeen:self.lastId];

    // feed skip: low-likes (to 1e9) / seen — recommend only, once per id
    if (model && mid.length && [scope isEqualToString:@"recommend"] &&
        ![self.skipped containsObject:mid]) {
        BOOL skip = NO;
        if (GOn(@"lowLikes")) {
            double minLikes = GNum(@"lowLikesMin");
            if (minLikes <= 0) minLikes = 1000;
            minLikes = MIN(minLikes, 1000000000.0);
            double likes = GModelLikes(model);
            if (likes >= 0 && likes < minLikes) skip = YES;
        }
        if (!skip && seenOn && [self.seenSnapshot containsObject:mid]) skip = YES;
        if (skip) {
            [self.skipped addObject:mid];
            NSString *skipId = mid;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                if ([GModelID(GCurrentModel(GAllViews())) isEqualToString:skipId])
                    [self advance];
            });
        }
    }
    if (mid.length) self.lastId = mid;
}
@end

#pragma mark - install
void DYLiteGapPlaybackRefresh(void) { [[DYLiteGapPlaybackHelper shared] refresh]; }

void DYLiteGapPlaybackInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        DYLiteGapPlaybackHelper *h = [DYLiteGapPlaybackHelper shared];
        NSNotificationCenter *c = [NSNotificationCenter defaultCenter];
        [c addObserver:h selector:@selector(refresh)
                  name:DYLiteSettingsChangedNotification object:nil];
        [c addObserver:h selector:@selector(itemEnded:)
                  name:AVPlayerItemDidPlayToEndTimeNotification object:nil];
        // KVO-immediate now-playing clear (setter hook slot is taken)
        [[MPNowPlayingInfoCenter defaultCenter] addObserver:h
            forKeyPath:@"nowPlayingInfo" options:NSKeyValueObservingOptionNew context:NULL];
        Class session = [NSURLSession class];
        struct { SEL sel; IMP imp; IMP *orig; } hooks[] = {
            { @selector(uploadTaskWithRequest:fromData:), (IMP)GUploadData, (IMP *)&origUploadData },
            { @selector(uploadTaskWithRequest:fromData:completionHandler:), (IMP)GUploadDataC, (IMP *)&origUploadDataC },
            { @selector(uploadTaskWithRequest:fromFile:), (IMP)GUploadFile, (IMP *)&origUploadFile },
            { @selector(downloadTaskWithRequest:), (IMP)GDownloadReq, (IMP *)&origDownloadReq },
            { @selector(dataTaskWithURL:), (IMP)GDataURL, (IMP *)&origDataURL },
            { @selector(dataTaskWithURL:completionHandler:), (IMP)GDataURLC, (IMP *)&origDataURLC },
        };
        for (NSUInteger i = 0; i < sizeof(hooks) / sizeof(hooks[0]); i++)
            if ([session instancesRespondToSelector:hooks[i].sel])
                DYLHook(session, hooks[i].sel, hooks[i].imp, hooks[i].orig);
        [h refresh];
    });
}

// KVO callback lives in a category so the helper interface stays small.
@implementation DYLiteGapPlaybackHelper (NowPlayingKVO)
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object
                        change:(NSDictionary *)change context:(void *)context {
    (void)change; (void)context;
    if ([keyPath isEqualToString:@"nowPlayingInfo"] && GOn(@"hideNowPlayingStrict") &&
        [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo) {
        // defer: setting inside KVO delivery would recurse
        dispatch_async(dispatch_get_main_queue(), ^{
            if (GOn(@"hideNowPlayingStrict"))
                [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = nil;
        });
    }
}
@end
