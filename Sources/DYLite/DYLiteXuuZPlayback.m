// DYLiteXuuZPlayback.m — self-written, see header. Scan-only module:
// no method hooks, so it cannot collide with selectors other DYLite
// modules own. All keys "xuuz.play.", default OFF.
#import "DYLiteXuuZPlayback.h"
#import "DYLiteCore.h"
#import <objc/runtime.h>

static BOOL XPOn(NSString *k) {
    return DYLBool([@"xuuz.play." stringByAppendingString:k], NO);
}

#pragma mark - hide categories (bitmask: one view may match several)

typedef NS_OPTIONS(NSUInteger, XPCategory) {
    XPCatNoAutoLive    = 1 << 0,
    XPCatNoProfileShop = 1 << 1,
    XPCatHideLiveClose = 1 << 2,
    XPCatHideClearExit = 1 << 3,
};

static XPCategory XPEnabledMask(void) {
    XPCategory m = 0;
    if (XPOn(@"noAutoLive"))    m |= XPCatNoAutoLive;
    if (XPOn(@"noProfileShop")) m |= XPCatNoProfileShop;
    if (XPOn(@"hideLiveClose")) m |= XPCatHideLiveClose;
    if (XPOn(@"hideClearExit")) m |= XPCatHideClearExit;
    return m;
}
static BOOL XPAnyOn(void) {
    return XPEnabledMask() != 0 || XPOn(@"hqSaveHint");
}

// Restore bookkeeping: original hidden / interaction of views WE hid.
static char kXPOrigHidden, kXPOrigInteract;
static NSHashTable<UIView *> *XPTrackedViews(void) {
    static NSHashTable *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [NSHashTable weakObjectsHashTable]; });
    return t;
}

#pragma mark - lightweight toast (non-modal, non-interactive)

static const NSInteger kXPToastTag = 0x5850555A; // 'XPUZ'

static void XPToast(NSString *message) {
    if (!message.length) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = nil;
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows)
                if (w.isKeyWindow) win = w;
        }
        if (!win) win = UIApplication.sharedApplication.windows.firstObject;
        if (!win) return;
        [[win viewWithTag:kXPToastTag] removeFromSuperview];

        UILabel *label = [[UILabel alloc] init];
        label.tag = kXPToastTag;
        label.text = message;
        label.font = [UIFont systemFontOfSize:14];
        label.textColor = UIColor.whiteColor;
        label.textAlignment = NSTextAlignmentCenter;
        label.numberOfLines = 0;
        label.backgroundColor = [UIColor colorWithWhite:0 alpha:0.78];
        label.layer.cornerRadius = 10;
        label.layer.masksToBounds = YES;
        label.userInteractionEnabled = NO;

        CGFloat maxW = win.bounds.size.width - 64;
        CGSize fit = [label sizeThatFits:CGSizeMake(maxW - 24, CGFLOAT_MAX)];
        CGFloat w = MIN(maxW, fit.width + 24);
        CGFloat h = fit.height + 18;
        CGFloat bottom = win.bounds.size.height - win.safeAreaInsets.bottom - 96;
        label.frame = CGRectMake((win.bounds.size.width - w) / 2, bottom - h, w, h);
        label.alpha = 0;
        [win addSubview:label];
        [UIView animateWithDuration:0.2 animations:^{ label.alpha = 1; }];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.2 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [UIView animateWithDuration:0.25 animations:^{ label.alpha = 0; }
                             completion:^(__unused BOOL done) {
                                 [label removeFromSuperview];
                             }];
        });
    });
}

#pragma mark - view / VC collection & text extraction

static void XPCollect(UIView *v, NSInteger depth, NSMutableArray<UIView *> *out) {
    if (!v || depth > 18 || out.count > 3000) return;
    [out addObject:v];
    for (UIView *s in v.subviews) XPCollect(s, depth + 1, out);
}
static NSArray<UIView *> *XPAllViews(void) {
    NSMutableArray<UIView *> *out = [NSMutableArray array];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes)
        if ([scene isKindOfClass:[UIWindowScene class]])
            for (UIWindow *w in [(UIWindowScene *)scene windows])
                if (!w.hidden) XPCollect(w, 0, out);
    if (!out.count)
        for (UIWindow *w in UIApplication.sharedApplication.windows)
            if (!w.hidden) XPCollect(w, 0, out);
    return out;
}
static void XPCollectVCs(UIViewController *vc, NSInteger depth, NSMutableArray *out) {
    if (!vc || depth > 8 || out.count > 200) return;
    [out addObject:vc];
    for (UIViewController *c in vc.childViewControllers) XPCollectVCs(c, depth + 1, out);
    if (vc.presentedViewController) XPCollectVCs(vc.presentedViewController, depth + 1, out);
}
static NSArray<UIViewController *> *XPAllVCs(void) {
    NSMutableArray *out = [NSMutableArray array];
    UIViewController *top = DYLTopVC();
    XPCollectVCs(top, 0, out);
    for (UIViewController *p = top.parentViewController; p; p = p.parentViewController)
        [out addObject:p];
    return out;
}

/// Visible text of a view: label / button title / custom title|text /
/// accessibility label. nil when the view carries no readable text.
static NSString *XPTextOf(UIView *v) {
    NSString *t = nil;
    if ([v isKindOfClass:[UILabel class]]) {
        UILabel *l = (UILabel *)v;
        t = l.text.length ? l.text : l.attributedText.string;
    } else if ([v isKindOfClass:[UIButton class]]) {
        UIButton *b = (UIButton *)v;
        t = b.currentTitle.length ? b.currentTitle : b.titleLabel.text;
    }
    if (!t.length && [v respondsToSelector:@selector(title)]) {
        id title = DYLGet(v, @"title");
        if ([title isKindOfClass:[NSString class]]) t = title;
    }
    if (!t.length && [v respondsToSelector:@selector(text)]) {
        id text = DYLGet(v, @"text");
        if ([text isKindOfClass:[NSString class]]) t = text;
    }
    if (!t.length) t = v.accessibilityLabel;
    if (t.length > 80) t = [t substringToIndex:80];
    return t.length ? t : nil;
}

static BOOL XPContainsAny(NSString *s, NSArray<NSString *> *words) {
    if (!s.length) return NO;
    for (NSString *w in words) if ([s containsString:w]) return YES;
    return NO;
}

/// Effectively on screen, ignoring hidden levels that WE caused (so a
/// view we hid keeps matching and stays hidden until switch/context ends).
static BOOL XPVisible(UIView *v) {
    if (!v.window || v.alpha < 0.05) return NO;
    if (CGRectIsEmpty(v.bounds)) return NO;
    for (UIView *a = v; a; a = a.superview) {
        if (a.hidden && ![XPTrackedViews() containsObject:a]) return NO;
        if (a.alpha < 0.02) return NO;
    }
    return YES;
}
static BOOL XPOwnView(UIView *v) {
    if (v.tag == kXPToastTag) return YES;
    return [NSStringFromClass([v class]) hasPrefix:@"DYLite"];
}
/// Tappable ancestor (button/control or small container) for a matched
/// label, constrained so we never hide a whole bar/panel by climbing.
static UIView *XPTappableAncestor(UIView *v) {
    UIView *best = v;
    for (UIView *a = v.superview; a; a = a.superview) {
        CGSize s = a.bounds.size;
        CGFloat screenW = UIScreen.mainScreen.bounds.size.width;
        if (s.height > 90 || s.width > screenW * 0.45) break;
        best = a;
        if ([a isKindOfClass:[UIControl class]]) break;
    }
    return best;
}

#pragma mark - feature matchers

/// Auto-enter-live tip / countdown (not the live card itself).
static BOOL XPIsAutoLiveTip(UIView *v, NSString *name, NSString *text) {
    if (XPContainsAny(text, @[@"即将进入直播", @"自动进入直播",
                              @"正在进入直播间", @"秒后进入直播",
                              @"秒后自动进入"]))
        return YES;
    if (XPContainsAny(name, @[@"AutoEnter", @"LiveAutoEnter", @"AutoJumpLive",
                              @"EnterLiveTip", @"LiveEnterTip",
                              @"LiveEnterCountdown", @"AutoEnterLive"]))
        return YES;
    // Live + enter/countdown/tip combination, small overlay only.
    if ([name containsString:@"Live"] &&
        XPContainsAny(name, @[@"Countdown", @"EnterTip", @"AutoTip"]) &&
        v.bounds.size.height <= 160)
        return YES;
    return NO;
}
static BOOL XPIsLiveEnterButton(NSString *name, NSString *text) {
    if (XPContainsAny(text, @[@"进入直播间", @"点击进入直播", @"进入直播"]))
        return YES;
    return XPContainsAny(name, @[@"LiveEnterButton", @"EnterLiveButton",
                                 @"LiveEntryButton"]);
}

/// Shop tab / entry on a profile page (caller checked profile context).
static BOOL XPIsProfileShop(UIView *v, NSString *name, NSString *text) {
    if (v.bounds.size.height > 90) return NO;
    if (text && [text containsString:@"橱窗"] && text.length <= 8)
        return YES; // 橱窗 / 进橱窗 / 逛橱窗 tab or entry
    if (XPContainsAny(name, @[@"ProfileShop", @"ShopTab", @"StoreTab",
                              @"EcommerceTab", @"ShopEntry", @"StoreEntry"]))
        return YES;
    return NO;
}

/// Live-room top-right close button (caller checked live context, or the
/// class name is self-describing). Geometry + close signal both required,
/// so share/more buttons in the same corner are left alone.
static BOOL XPIsLiveClose(UIView *v, NSString *name, NSString *text, BOOL liveContext) {
    if (!v.window) return NO;
    CGSize s = v.bounds.size;
    if (s.width > 64 || s.height > 64 || s.width < 16 || s.height < 16) return NO;
    CGRect inWindow = [v convertRect:v.bounds toView:nil];
    CGFloat screenW = v.window.bounds.size.width;
    CGFloat topLimit = v.window.safeAreaInsets.top + 96;
    if (inWindow.origin.y > topLimit) return NO;
    if (CGRectGetMaxX(inWindow) < screenW * 0.82) return NO;
    BOOL closeSignal = XPContainsAny(name, @[@"Close", @"Exit", @"Dismiss"]) ||
                       XPContainsAny(text, @[@"关闭", @"退出直播"]);
    if (!closeSignal) return NO;
    if (liveContext) return YES;
    return [name containsString:@"Live"]; // self-describing class only
}

/// Exit-clear-screen button shown while clear-screen (清屏) is active.
static BOOL XPIsClearExit(UIView *v, NSString *name, NSString *text) {
    if (v.bounds.size.height > 90) return NO;
    if (text && [text containsString:@"退出清屏"]) return YES;
    BOOL clearClass = XPContainsAny(name, @[@"ClearScreen", @"CleanScreen",
                                            @"ClearMode", @"PureMode",
                                            @"ImmersiveMode"]);
    if (clearClass && XPContainsAny(name, @[@"Exit", @"Close", @"Button"]))
        return YES;
    if (text && [text containsString:@"清屏"] && text.length <= 8 &&
        XPContainsAny(name, @[@"Exit", @"Close"]))
        return YES;
    return NO;
}

/// Save / download / quality-picker UI appearance (hint only).
static BOOL XPIsSaveUI(UIView *v, NSString *name, NSString *text) {
    if (text && XPContainsAny(text, @[@"保存视频", @"保存到相册", @"下载视频",
                                      @"选择画质", @"画质选择", @"更高画质",
                                      @"保存作品", @"保存本地"]))
        return YES;
    if (text && ([text isEqualToString:@"原画"] || [text isEqualToString:@"超清"]) &&
        XPContainsAny(name, @[@"Quality", @"Download", @"Save", @"Resolution"]))
        return YES;
    if (XPContainsAny(name, @[@"DownloadQuality", @"SaveQuality",
                              @"QualityPicker", @"QualitySelect"]))
        return YES;
    return NO;
}

#pragma mark - helper

@interface DYLiteXuuZPlaybackHelper : NSObject
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, strong) NSHashTable<UIView *> *toastedTips;
@property (nonatomic, strong) NSHashTable<UIView *> *toastedSaveUI;
@property (nonatomic, strong) NSDate *lastLiveToast;
@property (nonatomic, strong) NSDate *lastSaveToast;
+ (instancetype)shared;
- (void)refresh;
- (void)tick;
@end

@implementation DYLiteXuuZPlaybackHelper
+ (instancetype)shared {
    static DYLiteXuuZPlaybackHelper *h;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ h = [[self alloc] init]; });
    return h;
}
- (instancetype)init {
    if ((self = [super init])) {
        _toastedTips = [NSHashTable weakObjectsHashTable];
        _toastedSaveUI = [NSHashTable weakObjectsHashTable];
    }
    return self;
}

- (void)refresh {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; });
        return;
    }
    if (XPAnyOn()) {
        if (!self.timer) {
            self.timer = [NSTimer timerWithTimeInterval:0.5 target:self
                selector:@selector(tick) userInfo:nil repeats:YES];
            [[NSRunLoop mainRunLoop] addTimer:self.timer
                                      forMode:NSRunLoopCommonModes];
        }
    } else {
        [self.timer invalidate];
        self.timer = nil;
    }
    [self tick]; // apply now; with all switches off this restores everything
}

/// Apply desired hide-mask per view; restore tracked views no longer matched.
- (void)applyMatches:(NSMapTable<UIView *, NSNumber *> *)matches
             enabled:(XPCategory)enabled {
    NSMutableSet<UIView *> *unionSet =
        [NSMutableSet setWithArray:[XPTrackedViews() allObjects]];
    for (UIView *v in matches) [unionSet addObject:v];

    for (UIView *v in unionSet) {
        XPCategory desired = (XPCategory)[matches objectForKey:v].unsignedIntegerValue
                             & enabled;
        if (desired) {
            if (![XPTrackedViews() containsObject:v]) {
                objc_setAssociatedObject(v, &kXPOrigHidden, @(v.hidden),
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                objc_setAssociatedObject(v, &kXPOrigInteract,
                                         @(v.userInteractionEnabled),
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                [XPTrackedViews() addObject:v];
            }
            v.hidden = YES;
            // Tip / shop entry must also stop swallowing taps while hidden
            // state is being re-applied by the host; pure hide categories
            // (close / clear-exit) keep their original interaction flag.
            if (desired & (XPCatNoAutoLive | XPCatNoProfileShop))
                v.userInteractionEnabled = NO;
        } else if ([XPTrackedViews() containsObject:v]) {
            NSNumber *origHidden = objc_getAssociatedObject(v, &kXPOrigHidden);
            NSNumber *origInteract = objc_getAssociatedObject(v, &kXPOrigInteract);
            v.hidden = origHidden ? origHidden.boolValue : NO;
            if (origInteract) v.userInteractionEnabled = origInteract.boolValue;
            objc_setAssociatedObject(v, &kXPOrigHidden, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(v, &kXPOrigInteract, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [XPTrackedViews() removeObject:v];
        }
    }
}

- (void)tick {
    XPCategory enabled = XPEnabledMask();
    BOOL hqHint = XPOn(@"hqSaveHint");
    NSMapTable<UIView *, NSNumber *> *matches =
        [NSMapTable weakToStrongObjectsMapTable];
    void (^addMatch)(UIView *, XPCategory) = ^(UIView *v, XPCategory cat) {
        if (!v || XPOwnView(v)) return;
        NSUInteger cur = [matches objectForKey:v].unsignedIntegerValue;
        [matches setObject:@(cur | cat) forKey:v];
    };

    // Context from the VC stack; DYLite's own pages match nothing, so
    // toggling a switch off in settings restores views behind the sheet.
    BOOL ownPage = NO, profileContext = NO, liveContext = NO;
    for (UIViewController *vc in XPAllVCs()) {
        NSString *n = NSStringFromClass([vc class]);
        if ([n hasPrefix:@"DYLite"]) ownPage = YES;
        if (XPContainsAny(n, @[@"Profile", @"UserPage", @"HomePage",
                               @"AuthorHome", @"UserHome"]))
            profileContext = YES;
        if (XPContainsAny(n, @[@"LiveRoom", @"LiveAudience", @"LivePlay",
                               @"LiveViewController", @"LiveContainer"]) &&
            !XPContainsAny(n, @[@"Anchor", @"Camera", @"Record"]))
            liveContext = YES;
    }

    NSMutableArray<UIView *> *tips = [NSMutableArray array];
    NSMutableArray<UIView *> *saveUI = [NSMutableArray array];

    if (!ownPage && (enabled || hqHint)) {
        NSArray<UIView *> *views = XPAllViews();
        for (UIView *v in views) {
            if (XPOwnView(v) || !XPVisible(v)) continue;
            NSString *name = NSStringFromClass([v class]);
            NSString *text = XPTextOf(v);

            if ((enabled & XPCatNoAutoLive) && XPIsAutoLiveTip(v, name, text)) {
                addMatch(v, XPCatNoAutoLive);
                [tips addObject:v];
            }
            if ((enabled & XPCatNoProfileShop) && profileContext &&
                XPIsProfileShop(v, name, text))
                addMatch(XPTappableAncestor(v), XPCatNoProfileShop);
            if ((enabled & XPCatHideLiveClose) &&
                XPIsLiveClose(v, name, text, liveContext)) {
                // Matched view may be the icon/label inside the close
                // button: climb to its control, but only within a small
                // square so neighbouring top-bar buttons stay visible.
                UIView *target = v;
                for (UIView *a = v.superview; a; a = a.superview) {
                    if (a.bounds.size.width > 72 || a.bounds.size.height > 72)
                        break;
                    target = a;
                    if ([a isKindOfClass:[UIControl class]]) break;
                }
                addMatch(target, XPCatHideLiveClose);
            }
            if ((enabled & XPCatHideClearExit) && XPIsClearExit(v, name, text))
                addMatch(XPTappableAncestor(v), XPCatHideClearExit);
            if (hqHint && XPIsSaveUI(v, name, text))
                [saveUI addObject:v];
        }

        // Entry buttons belonging to an auto-enter tip (inside it, or in
        // the tip's immediate container) are hidden with the tip. A live
        // card's own manual entry elsewhere on screen is untouched.
        if ((enabled & XPCatNoAutoLive) && tips.count) {
            NSHashTable<UIView *> *tipSet = [NSHashTable weakObjectsHashTable];
            for (UIView *tip in tips) {
                [tipSet addObject:tip];
                if (tip.superview) [tipSet addObject:tip.superview];
            }
            for (UIView *v in views) {
                if (XPOwnView(v) || !XPVisible(v)) continue;
                if (!XPIsLiveEnterButton(NSStringFromClass([v class]), XPTextOf(v)))
                    continue;
                for (UIView *a = v; a; a = a.superview)
                    if ([tipSet containsObject:a]) {
                        addMatch(XPTappableAncestor(v), XPCatNoAutoLive);
                        break;
                    }
            }
        }
    }

    [self applyMatches:matches enabled:enabled];

    // Toasts: once per appearance, with cooldown; reset when UI goes away
    // so the next appearance can remind again.
    if (tips.count) {
        BOOL fresh = NO;
        for (UIView *tip in tips)
            if (![self.toastedTips containsObject:tip]) {
                [self.toastedTips addObject:tip];
                fresh = YES;
            }
        if (fresh && (!self.lastLiveToast ||
                      [self.lastLiveToast timeIntervalSinceNow] < -20)) {
            self.lastLiveToast = [NSDate date];
            XPToast(@"已拦截自动进入直播提示，手动点击直播卡仍可进入");
        }
    } else {
        [self.toastedTips removeAllObjects];
    }

    if (saveUI.count) {
        BOOL fresh = NO;
        for (UIView *v in saveUI)
            if (![self.toastedSaveUI containsObject:v]) {
                [self.toastedSaveUI addObject:v];
                fresh = YES;
            }
        if (fresh && (!self.lastSaveToast ||
                      [self.lastSaveToast timeIntervalSinceNow] < -15)) {
            self.lastSaveToast = [NSDate date];
            XPToast(@"保存提示：如可选画质，请选最高画质 / 原画再保存");
        }
    } else {
        [self.toastedSaveUI removeAllObjects];
    }
}
@end

#pragma mark - install

void DYLiteXuuZPlaybackInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        DYLiteXuuZPlaybackHelper *h = [DYLiteXuuZPlaybackHelper shared];
        [[NSNotificationCenter defaultCenter] addObserver:h
            selector:@selector(refresh)
                name:DYLiteSettingsChangedNotification object:nil];
        [h refresh];
    });
}
