// DYLiteExtraVisual.m — module 5 gap-fill: bottom-bar style/labels/badges,
// accent colour, profile default-works tab, quiet share, playback-area
// scaling. ARC, DYLiteCore API only, no method hooks (see header for why:
// the obvious hook points are already taken and DYLHook is first-wins).
#import "DYLiteExtraVisual.h"
#import "DYLiteCore.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static NSString *const kTabStyle   = @"extra.visual.tabBarStyle";
static NSString *const kLabelsHide = @"extra.visual.tabLabelsHide";
static NSString *const kRename     = @"extra.visual.tabLabelsRename";
static NSString *const kBadgesHide = @"extra.visual.tabBadgesHide";
static NSString *const kAccent     = @"extra.visual.accent";
static NSString *const kAccentHex  = @"extra.visual.accentColor";
static NSString *const kWorks      = @"extra.visual.profileDefaultWorks";
static NSString *const kQuietShare = @"extra.visual.quietShare";
static NSString *const kScaleNick  = @"extra.visual.scaleNickname";
static NSString *const kScaleCap   = @"extra.visual.scaleCaption";
static NSString *const kScaleRight = @"extra.visual.scaleRight";

static const NSInteger kTagFrost = 0x44594C11;
static char kAssocOrigAlpha, kAssocOrigHidden, kAssocOrigText;
static char kAssocOrigBG, kAssocOrigTint, kAssocScaled, kAssocWorksTapped;

#pragma mark - Config

static double DYLEVScale(NSString *key) {
    double v = DYLDouble(key, 1.0);
    if (v <= 0) return 1.0;
    return MIN(MAX(v, 0.5), 2.0);
}
static BOOL DYLEVAnyOn(void) {
    return (NSInteger)DYLDouble(kTabStyle, 0) != 0 ||
           DYLBool(kLabelsHide, NO) || DYLString(kRename).length > 0 ||
           DYLBool(kBadgesHide, NO) || DYLBool(kAccent, NO) ||
           DYLBool(kWorks, NO) || DYLBool(kQuietShare, NO) ||
           fabs(DYLEVScale(kScaleNick) - 1.0) > 0.001 ||
           fabs(DYLEVScale(kScaleCap) - 1.0) > 0.001 ||
           fabs(DYLEVScale(kScaleRight) - 1.0) > 0.001;
}
static NSDictionary<NSString *, NSString *> *DYLEVRenameMap(void) {
    NSMutableDictionary *map = [NSMutableDictionary dictionary];
    for (NSString *pair in [DYLString(kRename) componentsSeparatedByString:@","]) {
        NSArray<NSString *> *kv = [pair componentsSeparatedByString:@"="];
        if (kv.count != 2) continue;
        NSString *from = [kv[0] stringByTrimmingCharactersInSet:
                          NSCharacterSet.whitespaceCharacterSet];
        NSString *to = [kv[1] stringByTrimmingCharactersInSet:
                        NSCharacterSet.whitespaceCharacterSet];
        if (from.length && to.length) map[from] = to;
    }
    return map;
}
static UIColor *DYLEVColorFromHex(NSString *hex) {
    if (hex.length != 7 || ![hex hasPrefix:@"#"]) return nil;
    unsigned v = 0;
    if (![[NSScanner scannerWithString:[hex substringFromIndex:1]]
            scanHexInt:&v]) return nil;
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0 alpha:1.0];
}

#pragma mark - Bounded traversal

/// Iterative DFS with depth + visited caps; block returns NO to prune
/// descending into that view's subviews.
static void DYLEVWalk(UIView *root, NSInteger maxDepth, NSInteger cap,
                      BOOL (^visit)(UIView *view, NSInteger depth)) {
    if (!root) return;
    NSMutableArray<NSArray *> *stack = [NSMutableArray arrayWithObject:@[root, @0]];
    NSInteger seen = 0;
    while (stack.count && seen < cap) {
        NSArray *item = stack.lastObject;
        [stack removeLastObject];
        UIView *view = item[0];
        NSInteger depth = [item[1] integerValue];
        seen++;
        if (!visit(view, depth)) continue;
        if (depth >= maxDepth) continue;
        for (UIView *sub in view.subviews) {
            [stack addObject:@[sub, @(depth + 1)]];
        }
    }
}
static BOOL DYLEVClassContains(UIView *view, NSString *needle) {
    return [NSStringFromClass(view.class).lowercaseString
            containsString:needle.lowercaseString];
}
static CGRect DYLEVFrameInWindow(UIView *view) {
    if (!view.window) return view.frame;
    return [view convertRect:view.bounds toView:view.window];
}

#pragma mark - Restore helpers (originals kept in associated objects)

static void DYLEVSetAlpha(UIView *view, BOOL hide) {
    NSNumber *orig = objc_getAssociatedObject(view, &kAssocOrigAlpha);
    if (hide) {
        if (!orig) objc_setAssociatedObject(view, &kAssocOrigAlpha,
                                            @(view.alpha),
                                            OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.alpha = 0;
    } else if (orig) {
        view.alpha = orig.doubleValue;
        objc_setAssociatedObject(view, &kAssocOrigAlpha, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static void DYLEVSetHidden(UIView *view, BOOL hide) {
    NSNumber *orig = objc_getAssociatedObject(view, &kAssocOrigHidden);
    if (hide) {
        if (!orig) objc_setAssociatedObject(view, &kAssocOrigHidden,
                                            @(view.hidden),
                                            OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.hidden = YES;
    } else if (orig) {
        view.hidden = orig.boolValue;
        objc_setAssociatedObject(view, &kAssocOrigHidden, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static void DYLEVSetScale(UIView *view, double scale) {
    BOOL scaled = [objc_getAssociatedObject(view, &kAssocScaled) boolValue];
    if (fabs(scale - 1.0) > 0.001) {
        view.transform = CGAffineTransformMakeScale(scale, scale);
        if (!scaled) objc_setAssociatedObject(view, &kAssocScaled, @YES,
                                              OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (scaled) {
        view.transform = CGAffineTransformIdentity;
        objc_setAssociatedObject(view, &kAssocScaled, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

#pragma mark - Bottom bar

static BOOL DYLEVIsTabBarLike(UIView *view, UIWindow *window) {
    if ([view isKindOfClass:[UITabBar class]]) return YES;
    if (!DYLEVClassContains(view, @"tabbar")) return NO;
    CGRect f = DYLEVFrameInWindow(view);
    CGFloat h = window.bounds.size.height, w = window.bounds.size.width;
    return f.size.width > w * 0.6 && f.size.height >= 36 &&
           f.size.height <= 120 && CGRectGetMinY(f) > h * 0.65;
}

static void DYLEVApplyTabBarStyle(UIView *bar) {
    NSInteger style = (NSInteger)DYLDouble(kTabStyle, 0);
    // DYLiteVisual's glass / X capsule owns the bar while either is on.
    if (DYLBool(@"visual.glass", NO) || DYLBool(@"visual.x", NO)) style = 0;
    UIView *frost = [bar viewWithTag:kTagFrost];
    if (style == 2) {
        if (!frost) {
            frost = [[UIVisualEffectView alloc] initWithEffect:
                [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
            frost.tag = kTagFrost;
            frost.userInteractionEnabled = NO;
            frost.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                                     UIViewAutoresizingFlexibleHeight;
            [bar insertSubview:frost atIndex:0];
        }
        frost.frame = bar.bounds;
    } else {
        [frost removeFromSuperview];
    }
    if ([bar isKindOfClass:[UITabBar class]]) {
        UITabBar *tab = (UITabBar *)bar;
        if (style != 0) {
            tab.backgroundImage = [UIImage new];
            tab.shadowImage = [UIImage new];
            tab.translucent = YES;
        }
        // style 0: leave images alone -- the host/Visual repaints them,
        // and we never stored the originals.
        return;
    }
    id origBG = objc_getAssociatedObject(bar, &kAssocOrigBG);
    if (style == 1) {
        if (!origBG) objc_setAssociatedObject(bar, &kAssocOrigBG,
                                              bar.backgroundColor ?: [NSNull null],
                                              OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        bar.backgroundColor = UIColor.clearColor;
    } else if (origBG) {
        bar.backgroundColor = [origBG isKindOfClass:[UIColor class]] ? origBG : nil;
        objc_setAssociatedObject(bar, &kAssocOrigBG, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void DYLEVApplyTabBarContents(UIView *bar) {
    BOOL hideLabels = DYLBool(kLabelsHide, NO);
    BOOL hideBadges = DYLBool(kBadgesHide, NO);
    NSDictionary<NSString *, NSString *> *rename = DYLEVRenameMap();
    DYLEVWalk(bar, 6, 400, ^BOOL(UIView *view, NSInteger depth) {
        if (view == bar) return YES;
        if (DYLEVClassContains(view, @"badge")) {
            DYLEVSetHidden(view, hideBadges);
            return NO;
        }
        if ([view isKindOfClass:[UILabel class]]) {
            UILabel *label = (UILabel *)view;
            NSString *orig = objc_getAssociatedObject(label, &kAssocOrigText);
            NSString *current = label.text ?: @"";
            // Remember the host's own title the first time we touch it;
            // if the host later rewrites it, follow the host.
            if (!orig || (![current isEqualToString:orig] &&
                          ![current isEqualToString:rename[orig]])) {
                orig = current;
                objc_setAssociatedObject(label, &kAssocOrigText, orig,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            BOOL looksLikeTabTitle = orig.length > 0 && orig.length <= 6;
            if (looksLikeTabTitle) {
                NSString *renamed = rename[orig];
                label.text = renamed ?: orig;
                DYLEVSetAlpha(label, hideLabels);
            }
            return NO;
        }
        return YES;
    });
}

#pragma mark - Accent

static void DYLEVApplyAccent(UIWindow *window) {
    id orig = objc_getAssociatedObject(window, &kAssocOrigTint);
    UIColor *accent = DYLBool(kAccent, NO)
        ? DYLEVColorFromHex(DYLString(kAccentHex)) : nil;
    if (accent) {
        if (!orig) objc_setAssociatedObject(window, &kAssocOrigTint,
                                            window.tintColor ?: [NSNull null],
                                            OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        window.tintColor = accent;
    } else if (orig) {
        window.tintColor = [orig isKindOfClass:[UIColor class]] ? orig : nil;
        objc_setAssociatedObject(window, &kAssocOrigTint, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

#pragma mark - Profile default works / quiet share / scaling

static BOOL DYLEVIsProfilePage(UIViewController *vc) {
    NSString *cls = NSStringFromClass(vc.class).lowercaseString;
    NSString *title = vc.title ?: @"";
    return [cls containsString:@"profile"] || [cls containsString:@"userhome"] ||
           [cls containsString:@"mine"] || [title containsString:@"主页"] ||
           [title isEqualToString:@"我"];
}

static void DYLEVApplyProfileWorks(UIViewController *vc) {
    if (!DYLBool(kWorks, NO) || !DYLEVIsProfilePage(vc)) return;
    if ([objc_getAssociatedObject(vc, &kAssocWorksTapped) boolValue]) return;
    __block UIControl *target = nil;
    DYLEVWalk(vc.view, 8, 1500, ^BOOL(UIView *view, NSInteger depth) {
        if (target) return NO;
        NSString *text = nil;
        if ([view isKindOfClass:[UIButton class]]) {
            text = [(UIButton *)view titleForState:UIControlStateNormal];
        } else if ([view isKindOfClass:[UILabel class]]) {
            text = ((UILabel *)view).text;
        }
        if ([text isEqualToString:@"作品"]) {
            UIView *v = view;
            while (v && ![v isKindOfClass:[UIControl class]]) v = v.superview;
            target = (UIControl *)v;
            return NO;
        }
        return YES;
    });
    if (!target) return;   // tab strip not built yet; next scan retries
    objc_setAssociatedObject(vc, &kAssocWorksTapped, @YES,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [target sendActionsForControlEvents:UIControlEventTouchUpInside];
}

static void DYLEVApplyQuietShare(UIViewController *vc) {
    BOOL on = DYLBool(kQuietShare, NO);
    DYLEVWalk(vc.view, 8, 1500, ^BOOL(UIView *view, NSInteger depth) {
        NSString *text = nil;
        if ([view isKindOfClass:[UIButton class]]) {
            text = [(UIButton *)view titleForState:UIControlStateNormal];
        } else if ([view isKindOfClass:[UILabel class]]) {
            text = ((UILabel *)view).text;
        }
        if (text.length &&
            ([text containsString:@"建群并发送"] ||
             [text containsString:@"建群並發送"] ||
             [text containsString:@"创建群聊并发送"])) {
            UIView *v = view;
            while (v && ![v isKindOfClass:[UIControl class]] &&
                   v != vc.view) v = v.superview;
            DYLEVSetHidden(v ?: view, on);
            return NO;
        }
        return YES;
    });
}

static void DYLEVApplyScaling(UIViewController *vc) {
    double nick = DYLEVScale(kScaleNick);
    double cap = DYLEVScale(kScaleCap);
    double right = DYLEVScale(kScaleRight);
    CGSize win = vc.view.window.bounds.size;
    if (win.width == 0) return;
    DYLEVWalk(vc.view, 8, 2000, ^BOOL(UIView *view, NSInteger depth) {
        if (view == vc.view) return YES;
        if (DYLEVClassContains(view, @"tabbar")) return NO;
        CGRect f = DYLEVFrameInWindow(view);
        if ([view isKindOfClass:[UILabel class]]) {
            UILabel *label = (UILabel *)view;
            NSString *text = label.text ?: @"";
            if ([text hasPrefix:@"@"] && text.length < 40) {
                DYLEVSetScale(label, nick);
            } else if (text.length >= 4 && label.font.pointSize <= 17 &&
                       CGRectGetMinX(f) < win.width * 0.75 &&
                       CGRectGetMinY(f) > win.height * 0.6 &&
                       CGRectGetMinY(f) < win.height * 0.92) {
                DYLEVSetScale(label, cap);
            }
            return NO;
        }
        if ([view isKindOfClass:[UIControl class]] &&
            CGRectGetMinX(f) > win.width - 96 &&
            f.size.width >= 30 && f.size.width <= 90 &&
            f.size.height >= 30 && f.size.height <= 90 &&
            CGRectGetMidY(f) > win.height * 0.15 &&
            CGRectGetMidY(f) < win.height * 0.85) {
            DYLEVSetScale(view, right);
            return NO;
        }
        return YES;
    });
}

#pragma mark - Scan / install

static NSTimer *DYLEVTimer = nil;
static BOOL DYLEVInstalled = NO;

static void DYLEVScan(void) {
    for (UIWindow *window in UIApplication.sharedApplication.windows) {
        DYLEVApplyAccent(window);
        NSMutableArray<UIView *> *bars = [NSMutableArray array];
        DYLEVWalk(window, 6, 800, ^BOOL(UIView *view, NSInteger depth) {
            if (view != window && DYLEVIsTabBarLike(view, window)) {
                [bars addObject:view];
                return NO;   // outermost bar only; contents handled below
            }
            return YES;
        });
        for (UIView *bar in bars) {
            DYLEVApplyTabBarStyle(bar);
            DYLEVApplyTabBarContents(bar);
        }
    }
    UIViewController *top = DYLTopVC();
    if (top && ![NSStringFromClass(top.class) hasPrefix:@"DYLiteExtraVisual"]) {
        DYLEVApplyProfileWorks(top);
        DYLEVApplyQuietShare(top);
        DYLEVApplyScaling(top);
    }
}

static void DYLEVReconcileTimer(void) {
    if (DYLEVAnyOn()) {
        if (!DYLEVTimer) {
            DYLEVTimer = [NSTimer scheduledTimerWithTimeInterval:1.2
                repeats:YES block:^(__unused NSTimer *t) { DYLEVScan(); }];
        }
        DYLEVScan();
    } else {
        // One last pass so every switch restores its originals, then stop.
        DYLEVScan();
        [DYLEVTimer invalidate];
        DYLEVTimer = nil;
    }
}

void DYLiteExtraVisualRefresh(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (DYLEVInstalled) DYLEVReconcileTimer();
    });
}

void DYLiteExtraVisualInstall(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!DYLEVInstalled) {
            DYLEVInstalled = YES;
            [[NSNotificationCenter defaultCenter]
                addObserverForName:DYLiteSettingsChangedNotification
                            object:nil queue:NSOperationQueue.mainQueue
                        usingBlock:^(__unused NSNotification *n) {
                            DYLEVReconcileTimer();
                        }];
            [[NSNotificationCenter defaultCenter]
                addObserverForName:UIWindowDidBecomeKeyNotification
                            object:nil queue:NSOperationQueue.mainQueue
                        usingBlock:^(__unused NSNotification *n) {
                            if (DYLEVAnyOn()) DYLEVScan();
                        }];
        }
        DYLEVReconcileTimer();
    });
}

#pragma mark - Settings panel

@interface DYLiteExtraVisualPanelVC : UITableViewController
@end

@implementation DYLiteExtraVisualPanelVC {
    NSArray<NSArray<NSDictionary *> *> *_sections;
}
- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        self.title = @"视觉补充";
        _sections = @[
            @[@{@"title": @"底栏背景", @"kind": @"style"},
              @{@"title": @"隐藏底栏文字", @"kind": @"switch", @"key": kLabelsHide},
              @{@"title": @"隐藏底栏红点", @"kind": @"switch", @"key": kBadgesHide},
              @{@"title": @"底栏改名", @"kind": @"text", @"key": kRename,
                @"hint": @"首页=主页,消息=私信"}],
            @[@{@"title": @"点缀色", @"kind": @"switch", @"key": kAccent},
              @{@"title": @"点缀色值", @"kind": @"text", @"key": kAccentHex,
                @"hint": @"#FE2C55"}],
            @[@{@"title": @"进入主页默认作品页", @"kind": @"switch", @"key": kWorks},
              @{@"title": @"分享隐藏建群并发送", @"kind": @"switch", @"key": kQuietShare}],
            @[@{@"title": @"昵称比例", @"kind": @"scale", @"key": kScaleNick},
              @{@"title": @"文案比例", @"kind": @"scale", @"key": kScaleCap},
              @{@"title": @"右侧按钮比例", @"kind": @"scale", @"key": kScaleRight}],
        ];
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                             target:self action:@selector(close)];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv {
    return _sections.count;
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return [_sections[s] count];
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return @[@"底栏", @"外观", @"主页与分享", @"播放界面比例"][s];
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if (s == 0) return @"底栏背景在液态玻璃/X样式开启时不生效。改名格式：原名=新名，逗号分隔，清空恢复。";
    if (s == 3) return @"100% 为关闭。按文字与位置启发式匹配，个别界面可能不命中。";
    return nil;
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *row = _sections[ip.section][ip.row];
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"c"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                               reuseIdentifier:@"c"];
    cell.textLabel.text = row[@"title"];
    cell.detailTextLabel.text = nil;
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    NSString *kind = row[@"kind"];
    if ([kind isEqualToString:@"switch"]) {
        UISwitch *sw = [[UISwitch alloc] init];
        sw.on = DYLBool(row[@"key"], NO);
        sw.accessibilityLabel = row[@"key"];
        [sw addTarget:self action:@selector(toggle:)
     forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
    } else if ([kind isEqualToString:@"style"]) {
        UISegmentedControl *seg = [[UISegmentedControl alloc]
            initWithItems:@[@"默认", @"透明", @"磨砂"]];
        seg.selectedSegmentIndex =
            MIN(MAX((NSInteger)DYLDouble(kTabStyle, 0), 0), 2);
        [seg addTarget:self action:@selector(styleChanged:)
      forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = seg;
    } else if ([kind isEqualToString:@"scale"]) {
        UISegmentedControl *seg = [[UISegmentedControl alloc]
            initWithItems:@[@"80%", @"100%", @"120%"]];
        double v = DYLEVScale(row[@"key"]);
        seg.selectedSegmentIndex = v < 0.95 ? 0 : (v > 1.05 ? 2 : 1);
        seg.accessibilityLabel = row[@"key"];
        [seg addTarget:self action:@selector(scaleChanged:)
      forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = seg;
    } else if ([kind isEqualToString:@"text"]) {
        cell.detailTextLabel.text = DYLString(row[@"key"]) ?: row[@"hint"];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    }
    return cell;
}
- (void)changed:(NSString *)key {
    DYLPostSettingsChanged(key);
    DYLiteExtraVisualRefresh();
}
- (void)toggle:(UISwitch *)sw {
    DYLSetBool(sw.accessibilityLabel, sw.on);
    [self changed:sw.accessibilityLabel];
}
- (void)styleChanged:(UISegmentedControl *)seg {
    DYLSetDouble(kTabStyle, seg.selectedSegmentIndex);
    [self changed:kTabStyle];
}
- (void)scaleChanged:(UISegmentedControl *)seg {
    double v = [@[@0.8, @1.0, @1.2][seg.selectedSegmentIndex] doubleValue];
    DYLSetDouble(seg.accessibilityLabel, v);
    [self changed:seg.accessibilityLabel];
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *row = _sections[ip.section][ip.row];
    if (![row[@"kind"] isEqualToString:@"text"]) return;
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:row[@"title"] message:row[@"hint"]
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = DYLString(row[@"key"]);
        tf.placeholder = row[@"hint"];
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"保存"
        style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            NSString *value = alert.textFields.firstObject.text;
            DYLSetString(row[@"key"], value.length ? value : nil);
            [weakSelf changed:row[@"key"]];
            [weakSelf.tableView reloadData];
        }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end

void DYLiteExtraVisualPresentPanel(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top) return;
        DYLiteExtraVisualPanelVC *vc = [[DYLiteExtraVisualPanelVC alloc] init];
        UINavigationController *nav =
            [[UINavigationController alloc] initWithRootViewController:vc];
        [top presentViewController:nav animated:YES completion:nil];
    });
}
