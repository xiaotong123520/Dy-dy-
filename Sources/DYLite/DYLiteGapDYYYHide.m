// DYLiteGapDYYYHide.m — DYYY 界面隐藏/净化缺口补齐（见头文件对照说明）。
// Written from scratch; DYYY (MIT, huami) credited for the feature list
// only, no code copied. Scan-based, no hooks.
#import "DYLiteGapDYYYHide.h"
#import "DYLiteCore.h"
#import <objc/runtime.h>

#pragma mark - Keys (gap.dyyyhide.*, all default off)

static NSString *const kPureHome   = @"gap.dyyyhide.pureHome";
static NSString *const kEditTags   = @"gap.dyyyhide.editTags";
static NSString *const kBottomTopic = @"gap.dyyyhide.bottomTopic";
static NSString *const kRemoveFull = @"gap.dyyyhide.removeFullscreen";
static NSString *const kRemovePlus = @"gap.dyyyhide.removeAvatarPlus";
static NSString *const kArrow      = @"gap.dyyyhide.doubleColumnArrow";
static NSString *const kNoShrink   = @"gap.dyyyhide.liveTagNoShrink";
static NSString *const kGlobalOn   = @"gap.dyyyhide.globalAlpha";
static NSString *const kGlobalVal  = @"gap.dyyyhide.globalAlphaValue";

static BOOL GHOn(NSString *key) { return DYLBool(key, NO); }
static double GHGlobalAlpha(void) {
    double v = DYLDouble(kGlobalVal, 1.0);
    if (v <= 0) return 1.0;
    return MIN(MAX(v, 0.2), 1.0);
}
static BOOL GHAnyOn(void) {
    return GHOn(kPureHome) || GHOn(kEditTags) || GHOn(kBottomTopic) ||
           GHOn(kRemoveFull) || GHOn(kRemovePlus) || GHOn(kArrow) ||
           GHOn(kNoShrink) ||
           (GHOn(kGlobalOn) && GHGlobalAlpha() < 0.999);
}

#pragma mark - Original-state bookkeeping

static char kAssocState;   // NSDictionary of originals, set once per view
static NSHashTable<UIView *> *gTouchedTable;  // weak: views may die first

static void GHTouch(UIView *view) {
    if (!gTouchedTable)
        gTouchedTable = [NSHashTable weakObjectsHashTable];
    if ([gTouchedTable containsObject:view]) return;
    [gTouchedTable addObject:view];
    objc_setAssociatedObject(view, &kAssocState, @{
        @"hidden": @(view.hidden),
        @"alpha": @(view.alpha),
        @"interaction": @(view.userInteractionEnabled),
        @"transform": [NSValue valueWithCGAffineTransform:view.transform],
    }, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void GHRestoreView(UIView *view) {
    NSDictionary *orig = objc_getAssociatedObject(view, &kAssocState);
    if (!orig) return;
    view.hidden = [orig[@"hidden"] boolValue];
    view.alpha = [orig[@"alpha"] doubleValue];
    view.userInteractionEnabled = [orig[@"interaction"] boolValue];
    view.transform = [orig[@"transform"] CGAffineTransformValue];
    objc_setAssociatedObject(view, &kAssocState, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void GHRestoreAll(void) {
    for (UIView *view in [gTouchedTable allObjects]) GHRestoreView(view);
    [gTouchedTable removeAllObjects];
}

#pragma mark - Matching helpers

static BOOL GHClassHas(UIView *view, NSArray<NSString *> *needles) {
    NSString *cls = NSStringFromClass(view.class).lowercaseString;
    for (NSString *n in needles)
        if ([cls containsString:n.lowercaseString]) return YES;
    return NO;
}
static BOOL GHIsOurs(UIView *view) {
    return [NSStringFromClass(view.class) hasPrefix:@"DYLiteGap"];
}
static BOOL GHSmall(UIView *view) {
    CGRect f = view.frame;
    return f.size.width > 0 && f.size.width <= 320 &&
           f.size.height > 0 && f.size.height <= 160;
}

/// Bounded iterative DFS over every window.
static void GHWalk(void (^visit)(UIView *view)) {
    NSMutableArray<UIView *> *stack = [NSMutableArray array];
    for (UIWindow *win in UIApplication.sharedApplication.windows)
        [stack addObject:win];
    NSInteger seen = 0;
    while (stack.count && seen < 6000) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        seen++;
        if (!GHIsOurs(view)) visit(view);
        for (UIView *sub in view.subviews) [stack addObject:sub];
    }
}

#pragma mark - 首页净化 (pureMode probe)

static BOOL gPureApplied = NO;
static void GHApplyPureMode(BOOL on) {
    // Find feed VCs in the VC tree and flip their pureMode flag if the
    // host exposes it; silently skip when it does not.
    NSMutableArray<UIViewController *> *stack = [NSMutableArray array];
    for (UIWindow *win in UIApplication.sharedApplication.windows)
        if (win.rootViewController) [stack addObject:win.rootViewController];
    NSInteger seen = 0;
    while (stack.count && seen < 400) {
        UIViewController *vc = stack.lastObject;
        [stack removeLastObject];
        seen++;
        NSString *cls = NSStringFromClass(vc.class);
        if ([cls containsString:@"Feed"] &&
            [vc respondsToSelector:NSSelectorFromString(@"setPureMode:")]) {
            @try { [vc setValue:@(on) forKey:@"pureMode"]; }
            @catch (__unused NSException *e) {}
        }
        [stack addObjectsFromArray:vc.childViewControllers];
        if (vc.presentedViewController)
            [stack addObject:vc.presentedViewController];
    }
    gPureApplied = on;
}

#pragma mark - Scan

static void GHScan(void) {
    BOOL pure = GHOn(kPureHome);
    if (pure != gPureApplied) GHApplyPureMode(pure);

    BOOL editTags = GHOn(kEditTags), topic = GHOn(kBottomTopic);
    BOOL rmFull = GHOn(kRemoveFull), rmPlus = GHOn(kRemovePlus);
    BOOL arrow = GHOn(kArrow), noShrink = GHOn(kNoShrink);
    BOOL global = GHOn(kGlobalOn) && GHGlobalAlpha() < 0.999;
    double alpha = GHGlobalAlpha();
    if (!editTags && !topic && !rmFull && !rmPlus && !arrow &&
        !noShrink && !global)
        return;

    GHWalk(^(UIView *view) {
        // 图文标签 / 底部话题: class-name containers only, smallish.
        if (editTags && GHSmall(view) &&
            GHClassHas(view, @[@"EditTags", @"NoteTagGroup",
                               @"ImageTextTag", @"PhotoTagGroup"])) {
            GHTouch(view); view.hidden = YES; return;
        }
        if (topic && GHSmall(view) &&
            GHClassHas(view, @[@"TemplateGroup", @"BottomTopic",
                               @"TopicGroup", @"HashtagGroup"])) {
            GHTouch(view); view.hidden = YES; return;
        }
        // 移除全屏观看 / 移除头像加号: whole block, hidden + untappable.
        if (rmFull && GHSmall(view) &&
            GHClassHas(view, @[@"FullScreenEntry", @"FullscreenWatch",
                               @"FullScreenWatch"])) {
            GHTouch(view);
            view.hidden = YES; view.userInteractionEnabled = NO; return;
        }
        if (rmPlus && GHSmall(view) &&
            GHClassHas(view, @[@"FollowPromptView", @"AvatarPlusView",
                               @"AddFollowView"])) {
            GHTouch(view);
            view.hidden = YES; view.userInteractionEnabled = NO; return;
        }
        // 双列箭头: only the arrow/chevron inside a double-column entry,
        // the entry itself stays visible and tappable.
        if (arrow && GHSmall(view) &&
            GHClassHas(view, @[@"DoubleColumn"]) &&
            GHClassHas(view, @[@"Arrow", @"Chevron", @"Indicator"])) {
            GHTouch(view); view.hidden = YES; return;
        }
        // 禁止直播标签收缩: re-assert visibility/opacity/scale each scan.
        if (noShrink && GHSmall(view) &&
            GHClassHas(view, @[@"LiveCapsule", @"LiveTag", @"LiveLabel"])) {
            GHTouch(view);
            view.hidden = NO;
            if (view.alpha < 0.99) view.alpha = 1.0;
            if (!CGAffineTransformIsIdentity(view.transform))
                view.transform = CGAffineTransformIdentity;
            return;
        }
        // 全局透明: top/bottom bars + right interaction containers.
        if (global &&
            GHClassHas(view, @[@"TabBar", @"TopBar", @"NavigationBar",
                               @"ChannelBar", @"InteractionView",
                               @"RightAction", @"BottomBar"])) {
            GHTouch(view); view.alpha = alpha; return;
        }
    });
}

#pragma mark - Panel

@interface DYLiteGapHidePanelVC : UIViewController
@end

@implementation DYLiteGapHidePanelVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"界面隐藏补齐";
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    NSArray<NSArray *> *rows = @[
        @[kPureHome, @"首页净化"],
        @[kEditTags, @"隐藏图文标签"],
        @[kBottomTopic, @"隐藏底部话题"],
        @[kRemoveFull, @"移除全屏观看（不可点）"],
        @[kRemovePlus, @"移除头像加号（不可点）"],
        @[kArrow, @"只隐藏双列箭头"],
        @[kNoShrink, @"禁止直播标签收缩"],
        @[kGlobalOn, @"全局透明"],
    ];
    UIScrollView *scroll = [[UIScrollView alloc]
        initWithFrame:self.view.bounds];
    scroll.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:scroll];
    CGFloat w = self.view.bounds.size.width, y = 24;
    for (NSArray *row in rows) {
        UILabel *label = [[UILabel alloc]
            initWithFrame:CGRectMake(16, y, w - 96, 36)];
        label.text = row[1];
        label.font = [UIFont systemFontOfSize:16];
        [scroll addSubview:label];
        UISwitch *sw = [[UISwitch alloc]
            initWithFrame:CGRectMake(w - 72, y + 2, 52, 32)];
        sw.on = GHOn(row[0]);
        sw.accessibilityIdentifier = row[0];
        [sw addTarget:self action:@selector(toggle:)
            forControlEvents:UIControlEventValueChanged];
        [scroll addSubview:sw];
        y += 48;
    }
    UILabel *alphaLabel = [[UILabel alloc]
        initWithFrame:CGRectMake(16, y, w - 32, 36)];
    alphaLabel.text = [NSString stringWithFormat:
        @"全局透明度 %.2f（0.2~1.0）", GHGlobalAlpha()];
    alphaLabel.font = [UIFont systemFontOfSize:16];
    [scroll addSubview:alphaLabel];
    y += 40;
    UISlider *slider = [[UISlider alloc]
        initWithFrame:CGRectMake(16, y, w - 32, 36)];
    slider.minimumValue = 0.2;
    slider.maximumValue = 1.0;
    slider.value = (float)GHGlobalAlpha();
    [slider addTarget:self action:@selector(alphaChanged:)
        forControlEvents:UIControlEventValueChanged];
    [scroll addSubview:slider];
    scroll.contentSize = CGSizeMake(w, y + 80);
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                             target:self action:@selector(close)];
}
- (void)toggle:(UISwitch *)sw {
    DYLSetBool(sw.accessibilityIdentifier, sw.isOn);
    DYLPostSettingsChanged(sw.accessibilityIdentifier);
    DYLiteGapDYYYHideRefresh();
}
- (void)alphaChanged:(UISlider *)slider {
    DYLSetDouble(kGlobalVal, slider.value);
    DYLPostSettingsChanged(kGlobalVal);
    DYLiteGapDYYYHideRefresh();
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

void DYLiteGapDYYYHidePresentPanel(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top) return;
        UINavigationController *nav = [[UINavigationController alloc]
            initWithRootViewController:[DYLiteGapHidePanelVC new]];
        [top presentViewController:nav animated:YES completion:nil];
    });
}

#pragma mark - Install / Refresh

static NSTimer *gTimer;
static BOOL gInstalled = NO;

void DYLiteGapDYYYHideRefresh(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (GHAnyOn()) {
            if (!gTimer) {
                gTimer = [NSTimer scheduledTimerWithTimeInterval:1.2
                    repeats:YES block:^(NSTimer *t) { GHScan(); }];
            }
            GHScan();
        } else {
            [gTimer invalidate]; gTimer = nil;
            if (gPureApplied) GHApplyPureMode(NO);
            GHRestoreAll();
        }
    });
}

void DYLiteGapDYYYHideInstall(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gInstalled) { DYLiteGapDYYYHideRefresh(); return; }
        gInstalled = YES;
        [[NSNotificationCenter defaultCenter]
            addObserverForName:DYLiteSettingsChangedNotification
                        object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *n) {
                        DYLiteGapDYYYHideRefresh();
                    }];
        DYLiteGapDYYYHideRefresh();
    });
}
