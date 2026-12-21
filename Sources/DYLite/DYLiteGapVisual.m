// DYLiteGapVisual.m — gap-fill 8/10 visual/skin/Ins/X/orbit fine grain.
// ARC, DYLiteCore API only, no method hooks (see header). Bounded scans
// on a 1.2s timer that runs only while a gap.visual.* switch is on.
#import "DYLiteGapVisual.h"
#import "DYLiteCore.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static NSString *const kSepWall   = @"gap.visual.separateWallpaper";
static NSString *const kWallBlur  = @"gap.visual.wallpaperBlur";
static NSString *const kCmtWall   = @"gap.visual.commentWallpaper";
static NSString *const kCmtBlur   = @"gap.visual.commentBlur";
static NSString *const kMsgStyle  = @"gap.visual.msgListStyle";
static NSString *const kMsgHead   = @"gap.visual.msgHeaderMode";
static NSString *const kBubble    = @"gap.visual.chatBubbleStyle";
static NSString *const kDockPreset= @"gap.visual.dockIconPreset";
static NSString *const kDockIcons = @"gap.visual.dockCustomIcons";
static NSString *const kDockScale = @"gap.visual.dockScale";
static NSString *const kDockLen   = @"gap.visual.dockLength";
static NSString *const kMarquee   = @"gap.visual.dockMarquee";
static NSString *const kCollapse  = @"gap.visual.dockAutoCollapse";
static NSString *const kCollapseS = @"gap.visual.dockCollapseSec";
static NSString *const kDockGlow  = @"gap.visual.dockGlow";
static NSString *const kFab       = @"gap.visual.fabButton";
static NSString *const kFabSide   = @"gap.visual.fabSide";
static NSString *const kRail      = @"gap.visual.homeRail";
static NSString *const kRailOffY  = @"gap.visual.homeRailOffsetY";
static NSString *const kRailAlpha = @"gap.visual.homeRailAlpha";
static NSString *const kChanPill  = @"gap.visual.channelPill";
static NSString *const kMist      = @"gap.visual.featherMist";
static NSString *const kLiquid    = @"gap.visual.liquidSurfaces";
static NSString *const kOrbit     = @"gap.visual.orbitArc";
static NSString *const kOrbitGlow = @"gap.visual.orbitGlowHex";
static NSString *const kOrbitHover= @"gap.visual.orbitIdleHover";
static NSString *const kOrbitDim  = @"gap.visual.orbitPressDim";
static NSString *const kOrbitLink = @"gap.visual.orbitLinkDim";
static NSString *const kLogoText  = @"gap.visual.insLogoText";
static NSString *const kTagHex    = @"gap.visual.insTagColorHex";
static NSString *const kFeedChip  = @"gap.visual.insFeedChip";
static NSString *const kFeedCity  = @"gap.visual.insFeedCity";
static NSString *const kRsAlpha   = @"gap.visual.rightStackAlpha";
static NSString *const kRsOffX    = @"gap.visual.rightStackOffsetX";
static NSString *const kRsOffY    = @"gap.visual.rightStackOffsetY";
static NSString *const kRsScale   = @"gap.visual.rightStackScale";
static NSString *const kIntAlpha  = @"gap.visual.interactionAlpha";
static NSString *const kDescAlpha = @"gap.visual.descAlpha";
static NSString *const kNickHex   = @"gap.visual.nicknameColorHex";
static NSString *const kCapHex    = @"gap.visual.captionColorHex";
static NSString *const kProgress  = @"gap.visual.progressStyle";
static NSString *const kTopAlpha  = @"gap.visual.topBarAlpha";
static NSString *const kTabHaptic = @"gap.visual.tabHaptic";
static NSString *const kToastCtr  = @"gap.visual.toastCenter";
static NSString *const kNumUnit   = @"gap.visual.numberUnitStyle";
static NSString *const kStartTab  = @"gap.visual.startupTab";

static const NSInteger kTagWash = 0x44594701, kTagMist = 0x44594702;
static const NSInteger kTagRail = 0x44594703, kTagPill = 0x44594704;
static const NSInteger kTagFab  = 0x44594705, kTagOrbit = 0x44594706;
static const NSInteger kTagChip = 0x44594707, kTagDim  = 0x44594708;
static char kAAlpha, kAHidden, kAText, kAColor, kATint, kARadius, kAImage;
static char kATransform, kAShadow, kAMarquee;

static BOOL DGVOn(NSString *k) { return DYLBool(k, NO); }
static NSInteger DGVMode(NSString *k) { return (NSInteger)DYLDouble(k, 0); }
static double DGVUnit(NSString *k, double dflt) {
    double v = DYLDouble(k, dflt); return MIN(MAX(v, 0.0), 1.0);
}
static BOOL DGVAnyOn(void) {
    if (DGVOn(kSepWall) || DGVOn(kCmtWall) || DGVOn(kMarquee) ||
        DGVOn(kCollapse) || DGVOn(kDockGlow) || DGVOn(kFab) ||
        DGVOn(kRail) || DGVOn(kChanPill) || DGVOn(kMist) ||
        DGVOn(kOrbit) || DGVOn(kFeedChip) || DGVOn(kTabHaptic) ||
        DGVOn(kToastCtr)) return YES;
    if (DGVMode(kMsgStyle) || DGVMode(kMsgHead) || DGVMode(kBubble) ||
        DGVMode(kDockPreset) || DGVMode(kLiquid) || DGVMode(kProgress) ||
        DGVMode(kNumUnit)) return YES;
    if (DYLString(kDockIcons).length || DYLString(kLogoText).length ||
        DYLString(kTagHex).length || DYLString(kNickHex).length ||
        DYLString(kCapHex).length) return YES;
    if (fabs(DYLDouble(kDockScale, 1) - 1) > .001 ||
        fabs(DYLDouble(kDockLen, 0)) > .001 ||
        fabs(DYLDouble(kRsAlpha, 1) - 1) > .001 ||
        fabs(DYLDouble(kRsOffX, 0)) > .001 ||
        fabs(DYLDouble(kRsOffY, 0)) > .001 ||
        fabs(DYLDouble(kRsScale, 1) - 1) > .001 ||
        fabs(DYLDouble(kIntAlpha, 1) - 1) > .001 ||
        fabs(DYLDouble(kDescAlpha, 1) - 1) > .001 ||
        fabs(DYLDouble(kTopAlpha, 1) - 1) > .001) return YES;
    return DYLDouble(kStartTab, -1) >= 0;
}
static UIColor *DGVHex(NSString *hex) {
    if (hex.length != 7 || ![hex hasPrefix:@"#"]) return nil;
    unsigned v = 0;
    if (![[NSScanner scannerWithString:[hex substringFromIndex:1]]
            scanHexInt:&v]) return nil;
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0 alpha:1];
}
static void DGVWalk(UIView *root, NSInteger depth, NSInteger cap,
                    BOOL (^visit)(UIView *, NSInteger)) {
    if (!root) return;
    NSMutableArray *stack = [NSMutableArray arrayWithObject:@[root, @0]];
    NSInteger seen = 0;
    while (stack.count && seen < cap) {
        NSArray *it = stack.lastObject; [stack removeLastObject];
        UIView *v = it[0]; NSInteger d = [it[1] integerValue]; seen++;
        if (!visit(v, d)) continue;
        if (d >= depth) continue;
        for (UIView *s in v.subviews) [stack addObject:@[s, @(d + 1)]];
    }
}
static BOOL DGVCls(UIView *v, NSString *n) {
    return [NSStringFromClass(v.class).lowercaseString
            containsString:n.lowercaseString];
}
static CGRect DGVWin(UIView *v) {
    return v.window ? [v convertRect:v.bounds toView:v.window] : v.frame;
}
static NSArray<UIWindow *> *DGVWindows(void) {
    NSMutableArray *out = [NSMutableArray array];
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows)
            if (!w.hidden && w.alpha > 0) [out addObject:w];
    }
    return out;
}
// Save-once / restore helpers.
static void DGVSetAlpha(UIView *v, double a, BOOL apply) {
    NSNumber *o = objc_getAssociatedObject(v, &kAAlpha);
    if (apply) {
        if (!o) objc_setAssociatedObject(v, &kAAlpha, @(v.alpha),
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        v.alpha = a;
    } else if (o) {
        v.alpha = o.doubleValue;
        objc_setAssociatedObject(v, &kAAlpha, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static void DGVSetHidden(UIView *v, BOOL apply) {
    NSNumber *o = objc_getAssociatedObject(v, &kAHidden);
    if (apply) {
        if (!o) objc_setAssociatedObject(v, &kAHidden, @(v.hidden),
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        v.hidden = YES;
    } else if (o) {
        v.hidden = o.boolValue;
        objc_setAssociatedObject(v, &kAHidden, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static void DGVSetTransform(UIView *v, CGAffineTransform t, BOOL apply) {
    NSValue *o = objc_getAssociatedObject(v, &kATransform);
    if (apply) {
        if (!o) objc_setAssociatedObject(v, &kATransform,
                    [NSValue valueWithCGAffineTransform:v.transform],
                    OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        v.transform = t;
    } else if (o) {
        v.transform = o.CGAffineTransformValue;
        objc_setAssociatedObject(v, &kATransform, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static void DGVSetRadius(UIView *v, CGFloat r, BOOL apply) {
    NSNumber *o = objc_getAssociatedObject(v, &kARadius);
    if (apply) {
        if (!o) objc_setAssociatedObject(v, &kARadius,
                    @(v.layer.cornerRadius),
                    OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        v.layer.cornerRadius = r; v.layer.masksToBounds = YES;
    } else if (o) {
        v.layer.cornerRadius = o.doubleValue;
        objc_setAssociatedObject(v, &kARadius, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static void DGVSetLabelColor(UILabel *l, UIColor *c, BOOL apply) {
    UIColor *o = objc_getAssociatedObject(l, &kAColor);
    if (apply && c) {
        if (!o) objc_setAssociatedObject(l, &kAColor, l.textColor ?: UIColor.labelColor,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        l.textColor = c;
    } else if (o) {
        l.textColor = o;
        objc_setAssociatedObject(l, &kAColor, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static UIView *DGVOverlay(UIView *host, NSInteger tag, BOOL want,
                          UIView * (^make)(void)) {
    UIView *old = [host viewWithTag:tag];
    if (!want) { [old removeFromSuperview]; return nil; }
    if (old) return old;
    UIView *v = make(); v.tag = tag; v.userInteractionEnabled = NO;
    [host insertSubview:v atIndex:0];
    return v;
}

#pragma mark - Overlays owned by this module

static NSTimeInterval gLastTabChange, gInstallTime;
static NSInteger gLastTab = -1; static BOOL gStartDone;

static void DGVApplyOverlays(UIWindow *win) {
    CGRect b = win.bounds;
    // Per-page wallpaper wash: hue derived from top VC class name.
    BOOL sep = DGVOn(kSepWall);
    UIView *wash = DGVOverlay(win, kTagWash, sep, ^{
        return [[UIView alloc] initWithFrame:b];
    });
    if (wash) {
        NSString *name = NSStringFromClass(DYLTopVC().class) ?: @"";
        CGFloat hue = (name.hash % 360) / 360.0;
        double blur = DGVUnit(kWallBlur, 0.22);
        wash.frame = b;
        wash.backgroundColor = [UIColor colorWithHue:hue saturation:0.35
                                          brightness:0.9
                                               alpha:0.10 + blur * 0.25];
    }
    // Feather mist: top+bottom gradient strips.
    UIView *mist = DGVOverlay(win, kTagMist, DGVOn(kMist), ^{
        UIView *v = [[UIView alloc] initWithFrame:b];
        for (int i = 0; i < 2; i++) {
            CAGradientLayer *g = [CAGradientLayer layer];
            g.colors = @[(id)[UIColor.blackColor colorWithAlphaComponent:.28].CGColor,
                         (id)UIColor.clearColor.CGColor];
            if (i) { g.startPoint = CGPointMake(.5, 1); g.endPoint = CGPointMake(.5, 0); }
            [v.layer addSublayer:g];
        }
        return v;
    });
    if (mist) {
        mist.frame = b;
        NSArray *layers = mist.layer.sublayers;
        if (layers.count == 2) {
            ((CALayer *)layers[0]).frame = CGRectMake(0, 0, b.size.width, 90);
            ((CALayer *)layers[1]).frame =
                CGRectMake(0, b.size.height - 110, b.size.width, 110);
        }
    }
    // Independent floating button.
    UIButton *fab = (UIButton *)[win viewWithTag:kTagFab];
    if (!DGVOn(kFab)) { [fab removeFromSuperview]; fab = nil; }
    else if (!fab) {
        fab = [UIButton buttonWithType:UIButtonTypeSystem];
        fab.tag = kTagFab;
        [fab setImage:[UIImage systemImageNamed:@"arrow.up.circle.fill"]
             forState:UIControlStateNormal];
        fab.backgroundColor = [UIColor.systemBackgroundColor
                               colorWithAlphaComponent:.85];
        fab.layer.cornerRadius = 24;
        [fab addTarget:[UIApplication sharedApplication]
                action:@selector(dgvFabTap:) forControlEvents:UIControlEventTouchUpInside];
        [win addSubview:fab];
    }
    if (fab) {
        BOOL left = DGVMode(kFabSide) == 1;
        fab.frame = CGRectMake(left ? 14 : b.size.width - 62,
                               b.size.height - 170, 48, 48);
        [win bringSubviewToFront:fab];
    }
    // Feed date/city chip.
    UILabel *chip = (UILabel *)[win viewWithTag:kTagChip];
    if (!DGVOn(kFeedChip)) { [chip removeFromSuperview]; chip = nil; }
    else if (!chip) {
        chip = [[UILabel alloc] init];
        chip.tag = kTagChip; chip.font = [UIFont systemFontOfSize:11];
        chip.textColor = UIColor.whiteColor; chip.textAlignment = NSTextAlignmentCenter;
        chip.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:.45];
        chip.layer.cornerRadius = 9; chip.layer.masksToBounds = YES;
        chip.userInteractionEnabled = NO;
        [win addSubview:chip];
    }
    if (chip) {
        NSDateFormatter *f = [[NSDateFormatter alloc] init];
        f.dateFormat = @"MM-dd";
        NSString *city = DYLString(kFeedCity);
        chip.text = city.length
            ? [NSString stringWithFormat:@"%@ · %@", [f stringFromDate:NSDate.date], city]
            : [f stringFromDate:NSDate.date];
        chip.frame = CGRectMake(14, b.size.height - 190, 96, 20);
    }
    // Orbit arc button + fan-out shortcuts.
    UIButton *orbit = (UIButton *)[win viewWithTag:kTagOrbit];
    if (!DGVOn(kOrbit)) {
        [orbit removeFromSuperview];
        [[win viewWithTag:kTagDim] removeFromSuperview];
        for (int i = 0; i < 4; i++)
            [[win viewWithTag:kTagOrbit + 10 + i] removeFromSuperview];
    } else {
        if (!orbit) {
            orbit = [UIButton buttonWithType:UIButtonTypeSystem];
            orbit.tag = kTagOrbit;
            [orbit setImage:[UIImage systemImageNamed:@"circle.dotted"]
                   forState:UIControlStateNormal];
            orbit.backgroundColor = [UIColor.systemBackgroundColor
                                     colorWithAlphaComponent:.85];
            orbit.layer.cornerRadius = 26;
            orbit.layer.shadowOpacity = .8; orbit.layer.shadowRadius = 12;
            orbit.layer.shadowOffset = CGSizeZero;
            [orbit addTarget:[UIApplication sharedApplication]
                      action:@selector(dgvOrbitTap:)
            forControlEvents:UIControlEventTouchUpInside];
            UILongPressGestureRecognizer *lp =
                [[UILongPressGestureRecognizer alloc]
                    initWithTarget:[UIApplication sharedApplication]
                            action:@selector(dgvOrbitLong:)];
            [orbit addGestureRecognizer:lp];
            [win addSubview:orbit];
        }
        orbit.frame = CGRectMake(b.size.width - 66, b.size.height * .55, 52, 52);
        orbit.layer.shadowColor =
            (DGVHex(DYLString(kOrbitGlow)) ?: UIColor.systemPinkColor).CGColor;
        if (DGVOn(kOrbitHover) &&
            ![orbit.layer animationForKey:@"dgvHover"]) {
            CABasicAnimation *a =
                [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
            a.fromValue = @(-4); a.toValue = @(4); a.duration = 1.6;
            a.autoreverses = YES; a.repeatCount = HUGE_VALF;
            [orbit.layer addAnimation:a forKey:@"dgvHover"];
        } else if (!DGVOn(kOrbitHover)) {
            [orbit.layer removeAnimationForKey:@"dgvHover"];
        }
        [win bringSubviewToFront:orbit];
    }
}

#pragma mark - Scan pass

static BOOL DGVIsTabBar(UIView *v, UIWindow *w) {
    if ([v isKindOfClass:UITabBar.class]) return YES;
    CGRect f = DGVWin(v);
    return DGVCls(v, @"tabbar") && f.origin.y > w.bounds.size.height - 120 &&
           f.size.width > w.bounds.size.width * .6;
}
static BOOL DGVIsRightColumn(UIView *v, UIWindow *w) {
    CGRect f = DGVWin(v);
    return f.size.width >= 44 && f.size.width <= 110 &&
           f.size.height >= 180 && f.size.height <= w.bounds.size.height * .8 &&
           CGRectGetMaxX(f) > w.bounds.size.width - 24 &&
           f.origin.y > 80 && (DGVCls(v, @"interaction") ||
           DGVCls(v, @"right") || DGVCls(v, @"action") || DGVCls(v, @"stack"));
}

static void DGVScanWindow(UIWindow *win) {
    DGVApplyOverlays(win);
    CGFloat W = win.bounds.size.width, H = win.bounds.size.height;
    NSInteger preset = DGVMode(kDockPreset), liquid = DGVMode(kLiquid);
    NSInteger msgStyle = DGVMode(kMsgStyle), bubble = DGVMode(kBubble);
    NSInteger progress = DGVMode(kProgress), numUnit = DGVMode(kNumUnit);
    double dockScale = MIN(MAX(DYLDouble(kDockScale, 1), .7), 1.25);
    double dockLen = DYLDouble(kDockLen, 0);
    BOOL collapse = DGVOn(kCollapse);
    double idleSec = MAX(DYLDouble(kCollapseS, 8), 2);
    BOOL collapsed = collapse &&
        (NSDate.date.timeIntervalSince1970 - gInstallTime > idleSec);
    UIColor *nickC = DGVHex(DYLString(kNickHex));
    UIColor *capC = DGVHex(DYLString(kCapHex));
    UIColor *tagC = DGVHex(DYLString(kTagHex));
    NSString *logo = DYLString(kLogoText);
    NSSet *linkDim = [NSSet setWithArray:
        [DYLString(kOrbitLink) componentsSeparatedByString:@","]];
    BOOL orbitOn = DGVOn(kOrbit);

    // Custom dock icons map: slot keyword -> SF symbol.
    NSMutableDictionary *iconMap = [NSMutableDictionary dictionary];
    for (NSString *pair in [DYLString(kDockIcons)
                            componentsSeparatedByString:@","]) {
        NSArray *kv = [pair componentsSeparatedByString:@"="];
        if (kv.count == 2) iconMap[[kv[0] stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceCharacterSet]] =
            [kv[1] stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceCharacterSet];
    }
    static NSDictionary *slotWords;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        slotWords = @{@"home": @[@"首页"], @"friends": @[@"朋友"],
                      @"publish": @[@"发布", @"拍摄"], @"msg": @[@"消息"],
                      @"me": @[@"我", @"我的"], @"search": @[@"搜索"]};
    });

    DGVWalk(win, 14, 6000, ^BOOL(UIView *v, NSInteger depth) {
        if (v.tag >= kTagWash && v.tag <= kTagDim + 20) return NO;
        CGRect f = DGVWin(v);
        NSString *cls = NSStringFromClass(v.class).lowercaseString;

        if (DGVIsTabBar(v, win)) {
            double s = dockScale;
            if (collapsed) s *= .72;
            BOOL applyT = fabs(s - 1) > .001 || fabs(dockLen) > .001;
            double sx = s * (dockLen ? MAX(.5, 1 - dockLen * 2 / W) : 1);
            CGAffineTransform t = CGAffineTransformMakeScale(sx, s);
            DGVSetTransform(v, t, applyT);
            DGVSetAlpha(v, collapsed ? .55 : 1.0, collapse);
            if (orbitOn && [linkDim containsObject:@"bottomTab"])
                DGVSetAlpha(v, .35, YES);
            // Glow shadow.
            if (DGVOn(kDockGlow)) {
                v.layer.shadowColor = UIColor.systemPinkColor.CGColor;
                v.layer.shadowOpacity = .45; v.layer.shadowRadius = 14;
                v.layer.shadowOffset = CGSizeMake(0, -2);
            } else if (v.layer.shadowOpacity == .45) {
                v.layer.shadowOpacity = 0;
            }
            // Preset backdrop radius on bar background-ish subviews.
            if (preset >= 3) DGVSetRadius(v, preset == 4 ? 26 : 16, YES);
            else DGVSetRadius(v, 0, NO);
            // Tab haptic + startup tab via UITabBar selection.
            if ([v isKindOfClass:UITabBar.class]) {
                UITabBar *bar = (UITabBar *)v;
                NSInteger idx = bar.items ? (NSInteger)[bar.items
                    indexOfObject:bar.selectedItem] : -1;
                if (DGVOn(kTabHaptic) && idx >= 0 && gLastTab >= 0 &&
                    idx != gLastTab) {
                    [[[UISelectionFeedbackGenerator alloc] init]
                        selectionChanged];
                }
                if (idx >= 0) gLastTab = idx;
                NSInteger start = (NSInteger)DYLDouble(kStartTab, -1);
                if (!gStartDone && start >= 0 && bar.items.count > (NSUInteger)start) {
                    gStartDone = YES;
                    // Delegate-less selection only moves the highlight;
                    // also tap the item's button view when findable.
                    bar.selectedItem = bar.items[start];
                    DGVWalk(bar, 4, 200, ^BOOL(UIView *sv, NSInteger d) {
                        if ([sv isKindOfClass:UIControl.class] &&
                            DGVWin(sv).origin.x >=
                                W * start / MAX(bar.items.count, 1) &&
                            DGVWin(sv).origin.x <
                                W * (start + 1) / MAX(bar.items.count, 1)) {
                            [(UIControl *)sv sendActionsForControlEvents:
                                UIControlEventTouchUpInside];
                            return NO;
                        }
                        return YES;
                    });
                }
            }
        }

        // Right action column: rail backdrop + stack transform/alpha.
        if (DGVIsRightColumn(v, win)) {
            double a = DGVUnit(kRsAlpha, 1);
            DGVSetAlpha(v, a, fabs(a - 1) > .001);
            double sc = MIN(MAX(DYLDouble(kRsScale, 1), .5), 1.6);
            double ox = DYLDouble(kRsOffX, 0), oy = DYLDouble(kRsOffY, 0);
            BOOL applyT = fabs(sc - 1) > .001 || fabs(ox) > .001 ||
                          fabs(oy) > .001;
            CGAffineTransform t = CGAffineTransformMakeScale(sc, sc);
            t = CGAffineTransformTranslate(t, ox / MAX(sc, .01),
                                           oy / MAX(sc, .01));
            DGVSetTransform(v, t, applyT);
            UIView *rail = DGVOverlay(v.superview ?: win, kTagRail,
                                      DGVOn(kRail), ^{
                UIVisualEffectView *e = [[UIVisualEffectView alloc]
                    initWithEffect:[UIBlurEffect effectWithStyle:
                                    UIBlurEffectStyleSystemThinMaterial]];
                e.layer.cornerRadius = 28; e.layer.masksToBounds = YES;
                return e;
            });
            if (rail && v.superview) {
                rail.frame = CGRectInset(
                    CGRectOffset(v.frame, 0, DYLDouble(kRailOffY, 0)),
                    -6, -8);
                rail.alpha = DGVUnit(kRailAlpha, .35) + .3;
            }
            double ia = DGVUnit(kIntAlpha, 1);
            if (fabs(ia - 1) > .001)
                for (UIView *sub in v.subviews)
                    if ([sub isKindOfClass:UIImageView.class] ||
                        [sub isKindOfClass:UIButton.class])
                        DGVSetAlpha(sub, ia, YES);
        }

        // Top channel row: pill backdrop + alpha + tag tint (labels below).
        BOOL topRow = f.origin.y < 130 && f.size.height >= 28 &&
                      f.size.height <= 64 && f.size.width > W * .5 &&
                      ([cls containsString:@"channel"] ||
                       [cls containsString:@"topbar"] ||
                       [cls containsString:@"navigation"]);
        if (topRow) {
            double ta = DGVUnit(kTopAlpha, 1);
            DGVSetAlpha(v, (orbitOn && [linkDim containsObject:@"topBar"])
                           ? .35 : ta,
                        fabs(ta - 1) > .001 ||
                        (orbitOn && [linkDim containsObject:@"topBar"]));
            UIView *pill = DGVOverlay(v.superview ?: win, kTagPill,
                                      DGVOn(kChanPill), ^{
                UIVisualEffectView *e = [[UIVisualEffectView alloc]
                    initWithEffect:[UIBlurEffect effectWithStyle:
                                    UIBlurEffectStyleSystemThinMaterial]];
                e.layer.cornerRadius = 18; e.layer.masksToBounds = YES;
                return e;
            });
            if (pill && v.superview) pill.frame = CGRectInset(v.frame, 10, 2);
            if (liquid) DGVSetRadius(v, liquid == 2 ? 20 : 14, YES);
        }

        // Liquid surfaces: nav / bottom input / share / toast containers.
        if (liquid && ([cls containsString:@"inputbar"] ||
                       [cls containsString:@"sharepanel"] ||
                       [cls containsString:@"toast"] ||
                       [v isKindOfClass:UINavigationBar.class])) {
            DGVSetRadius(v, liquid == 2 ? 22 : 16, YES);
            DGVSetAlpha(v, liquid == 2 ? .92 : .97, YES);
        }
        // Toast toward centre.
        if ([cls containsString:@"toast"] && f.size.height < 90) {
            BOOL apply = DGVOn(kToastCtr);
            double dy = apply ? (H * .5 - CGRectGetMidY(f)) : 0;
            DGVSetTransform(v, CGAffineTransformMakeTranslation(0, dy),
                            apply && fabs(dy) > 4);
        }
        // Progress-like thin bars.
        if (([cls containsString:@"progress"] || f.size.height <= 3) &&
            f.size.width > W * .5 && f.origin.y > H * .6) {
            if (progress == 3) DGVSetHidden(v, YES);
            else {
                DGVSetHidden(v, NO);
                if (progress == 1)
                    DGVSetTransform(v, CGAffineTransformMakeScale(1, .5), YES);
                else if (progress == 2) {
                    v.layer.shadowColor = UIColor.systemPinkColor.CGColor;
                    v.layer.shadowOpacity = .9; v.layer.shadowRadius = 6;
                    v.layer.shadowOffset = CGSizeZero;
                } else DGVSetTransform(v, CGAffineTransformIdentity, NO);
            }
            if (orbitOn && [linkDim containsObject:@"progress"])
                DGVSetAlpha(v, .3, YES);
        }
        // Message list cells / chat bubbles.
        if (msgStyle && [v isKindOfClass:UITableViewCell.class] &&
            f.size.height >= 52 && f.size.height <= 110) {
            DGVSetRadius(((UITableViewCell *)v).contentView, msgStyle == 1 ? 16 : 6, YES);
            if (msgStyle == 2)
                DGVSetTransform(((UITableViewCell *)v).contentView,
                    CGAffineTransformMakeScale(1, .88), YES);
        }
        if (bubble && ([cls containsString:@"bubble"] ||
                       [cls containsString:@"messagecell"])) {
            DGVSetRadius(v, bubble == 2 ? f.size.height / 2 : 20, YES);
        }
        // Message header card (heuristic: wide card near top w/ daily text
        // is handled at label level; here compact/hide wide top cards on
        // message-ish pages).
        if (DGVMode(kMsgHead) && f.origin.y > 90 && f.origin.y < 220 &&
            f.size.width > W * .8 && f.size.height >= 60 &&
            f.size.height <= 160 &&
            ([cls containsString:@"header"] || [cls containsString:@"card"])) {
            if (DGVMode(kMsgHead) == 2) DGVSetHidden(v, YES);
            else DGVSetTransform(v, CGAffineTransformMakeScale(1, .6), YES);
        }
        // Comment sheet wash.
        if (DGVOn(kCmtWall) &&
            ([cls containsString:@"comment"] &&
             f.size.height > H * .35 && f.size.width > W * .8)) {
            UIView *w2 = DGVOverlay(v, kTagWash + 40, YES, ^{
                return [[UIView alloc] initWithFrame:v.bounds];
            });
            if (w2) {
                w2.frame = v.bounds;
                w2.backgroundColor = [UIColor.systemPinkColor
                    colorWithAlphaComponent:.05 + DGVUnit(kCmtBlur, 0) * .2];
            }
        }

        if ([v isKindOfClass:UILabel.class]) {
            UILabel *l = (UILabel *)v;
            NSString *text = l.text ?: @"";
            // Ins logo text: top-left short title.
            if (logo.length && f.origin.y < 120 && f.origin.x < 90 &&
                text.length && text.length <= 8) {
                if (!objc_getAssociatedObject(l, &kAText))
                    objc_setAssociatedObject(l, &kAText, text,
                        OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                if (![text isEqualToString:logo]) l.text = logo;
            } else {
                NSString *orig = objc_getAssociatedObject(l, &kAText);
                if (orig && [text isEqualToString:logo]) l.text = orig;
            }
            // Tag tint on top row labels.
            if (tagC && f.origin.y < 130 && text.length <= 6)
                DGVSetLabelColor(l, tagC, YES);
            // Nickname (bold, left, lower third) / caption colours.
            BOOL lowerLeft = f.origin.x < W * .7 && f.origin.y > H * .55;
            if (nickC && lowerLeft && text.length <= 24 &&
                ([l.font.fontName containsString:@"Semibold"] ||
                 l.font.pointSize >= 15))
                DGVSetLabelColor(l, nickC, YES);
            else if (capC && lowerLeft && text.length > 8)
                DGVSetLabelColor(l, capC, YES);
            // Description alpha.
            double da = DGVUnit(kDescAlpha, 1);
            if (lowerLeft && text.length > 8)
                DGVSetAlpha(l, da, fabs(da - 1) > .001);
            // Number unit style on pure count labels.
            if (numUnit && text.length <= 10 &&
                [text rangeOfCharacterFromSet:
                    NSCharacterSet.decimalDigitCharacterSet].location != NSNotFound &&
                ([text containsString:@"万"] || [text containsString:@"千"])) {
                NSString *t = text;
                if (numUnit == 1)
                    t = [[t stringByReplacingOccurrencesOfString:@"万"
                                                      withString:@"w"]
                         stringByReplacingOccurrencesOfString:@"千"
                                                   withString:@"k"];
                else
                    t = [[t stringByReplacingOccurrencesOfString:@"万"
                                                      withString:@""]
                         stringByReplacingOccurrencesOfString:@"千"
                                                   withString:@""];
                if (![t isEqualToString:text]) l.text = t;
            }
            // Dock marquee: bottom labels slide horizontally.
            if (f.origin.y > H - 90 && text.length) {
                if (DGVOn(kMarquee) &&
                    ![l.layer animationForKey:@"dgvMarquee"]) {
                    CABasicAnimation *a = [CABasicAnimation
                        animationWithKeyPath:@"transform.translation.x"];
                    a.fromValue = @(-6); a.toValue = @(6); a.duration = 1.4;
                    a.autoreverses = YES; a.repeatCount = HUGE_VALF;
                    [l.layer addAnimation:a forKey:@"dgvMarquee"];
                } else if (!DGVOn(kMarquee)) {
                    [l.layer removeAnimationForKey:@"dgvMarquee"];
                }
                // Custom dock icon: label identifies the slot; swap the
                // nearest sibling image view's image for an SF symbol.
                if (iconMap.count && v.superview) {
                    for (NSString *slot in iconMap) {
                        BOOL hit = NO;
                        for (NSString *w in slotWords[slot] ?: @[])
                            if ([text isEqualToString:w]) hit = YES;
                        if (!hit) continue;
                        UIImage *img = [UIImage systemImageNamed:iconMap[slot]];
                        if (!img) continue;
                        for (UIView *sib in v.superview.subviews) {
                            if (![sib isKindOfClass:UIImageView.class])
                                continue;
                            UIImageView *iv = (UIImageView *)sib;
                            if (!objc_getAssociatedObject(iv, &kAImage) &&
                                iv.image)
                                objc_setAssociatedObject(iv, &kAImage,
                                    iv.image,
                                    OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                            iv.image = img;
                        }
                    }
                }
            }
            // Left-info orbit link dim.
            if (orbitOn && [linkDim containsObject:@"leftInfo"] && lowerLeft)
                DGVSetAlpha(l, .35, YES);
        }
        // Dock icon preset tint on bottom image views.
        if (preset && [v isKindOfClass:UIImageView.class] &&
            f.origin.y > H - 90 && f.size.width <= 40) {
            UIColor *tint = preset == 1 ? UIColor.secondaryLabelColor
                          : preset == 2 ? UIColor.labelColor
                                        : UIColor.systemPinkColor;
            if (!objc_getAssociatedObject(v, &kATint))
                objc_setAssociatedObject(v, &kATint,
                    v.tintColor ?: UIColor.labelColor,
                    OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            v.tintColor = tint;
        }
        return YES;
    });
}

#pragma mark - Install / panel

static NSTimer *gTimer; static BOOL gInstalled;

static void DGVRefresh(void) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ DGVRefresh(); });
        return;
    }
    for (UIWindow *w in DGVWindows()) DGVScanWindow(w);
    if (DGVAnyOn() && !gTimer) {
        gTimer = [NSTimer scheduledTimerWithTimeInterval:1.2 repeats:YES
            block:^(NSTimer *t) {
                if (!DGVAnyOn()) { [t invalidate]; gTimer = nil; }
                for (UIWindow *w in DGVWindows()) DGVScanWindow(w);
            }];
    } else if (!DGVAnyOn() && gTimer) {
        [gTimer invalidate]; gTimer = nil;
    }
}
void DYLiteGapVisualRefresh(void) { if (gInstalled) DGVRefresh(); }

void DYLiteGapVisualInstall(void) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(),
                       ^{ DYLiteGapVisualInstall(); });
        return;
    }
    if (gInstalled) { DGVRefresh(); return; }
    gInstalled = YES;
    gInstallTime = NSDate.date.timeIntervalSince1970;
    [[NSNotificationCenter defaultCenter]
        addObserverForName:DYLiteSettingsChangedNotification object:nil
                     queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *n) {
                    gInstallTime = NSDate.date.timeIntervalSince1970;
                    DGVRefresh();
                }];
    DGVRefresh();
}

// Button actions live on UIApplication via a category-free trick:
// install them once with class_addMethod in +load-free fashion below.
@interface UIApplication (DYLiteGapVisualActions)
- (void)dgvFabTap:(id)sender;
- (void)dgvOrbitTap:(id)sender;
- (void)dgvOrbitLong:(UILongPressGestureRecognizer *)g;
@end
@implementation UIApplication (DYLiteGapVisualActions)
- (void)dgvFabTap:(id)sender {
    for (UIWindow *w in DGVWindows())
        DGVWalk(w, 10, 2000, ^BOOL(UIView *v, NSInteger d) {
            if ([v isKindOfClass:UIScrollView.class] &&
                v.bounds.size.height > w.bounds.size.height * .6) {
                [(UIScrollView *)v setContentOffset:CGPointZero animated:YES];
                return NO;
            }
            return YES;
        });
}
- (void)dgvOrbitTap:(UIButton *)sender {
    UIWindow *win = sender.window; if (!win) return;
    BOOL expanded = [win viewWithTag:kTagOrbit + 10] != nil;
    NSArray *symbols = @[@"heart", @"bubble.right", @"arrowshape.turn.up.right",
                         @"bookmark"];
    for (int i = 0; i < 4; i++) {
        UIButton *b = (UIButton *)[win viewWithTag:kTagOrbit + 10 + i];
        if (expanded) { [b removeFromSuperview]; continue; }
        b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.tag = kTagOrbit + 10 + i;
        [b setImage:[UIImage systemImageNamed:symbols[i]]
           forState:UIControlStateNormal];
        b.backgroundColor = [UIColor.systemBackgroundColor
                             colorWithAlphaComponent:.9];
        b.layer.cornerRadius = 22;
        CGFloat ang = M_PI * (0.65 + i * 0.28); // fan up-left arc
        CGPoint c = sender.center;
        b.frame = CGRectMake(c.x + cos(ang) * 92 - 22,
                             c.y - sin(ang) * 92 - 22, 44, 44);
        [win addSubview:b];
    }
}
- (void)dgvOrbitLong:(UILongPressGestureRecognizer *)g {
    if (!DGVOn(kOrbitDim)) return;
    UIWindow *win = g.view.window; if (!win) return;
    UIView *dim = [win viewWithTag:kTagDim];
    if (g.state == UIGestureRecognizerStateBegan && !dim) {
        dim = [[UIView alloc] initWithFrame:win.bounds];
        dim.tag = kTagDim; dim.userInteractionEnabled = NO;
        dim.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:.45];
        [win insertSubview:dim belowSubview:g.view];
    } else if (g.state == UIGestureRecognizerStateEnded ||
               g.state == UIGestureRecognizerStateCancelled) {
        [dim removeFromSuperview];
    }
}
@end

#pragma mark - Panel

@interface DYLiteGapVisualPanelVC : UITableViewController
@property (nonatomic, strong) NSArray<NSDictionary *> *rows;
@end
@implementation DYLiteGapVisualPanelVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"视觉皮肤补齐";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                             target:self action:@selector(close)];
    // kind: sw / seg0..n via double / text
    self.rows = @[
        @{@"t": @"分页面独立壁纸", @"k": kSepWall, @"kind": @"sw"},
        @{@"t": @"壁纸模糊度 (0-1)", @"k": kWallBlur, @"kind": @"num", @"d": @0.22},
        @{@"t": @"评论区壁纸", @"k": kCmtWall, @"kind": @"sw"},
        @{@"t": @"评论区壁纸模糊度 (0-1)", @"k": kCmtBlur, @"kind": @"num", @"d": @0},
        @{@"t": @"消息列表样式 0默认1卡片2紧凑", @"k": kMsgStyle, @"kind": @"num", @"d": @0},
        @{@"t": @"消息顶部卡片 0显示1紧凑2隐藏", @"k": kMsgHead, @"kind": @"num", @"d": @0},
        @{@"t": @"聊天气泡 0默认1大圆角2胶囊", @"k": kBubble, @"kind": @"num", @"d": @0},
        @{@"t": @"底栏图标预设 0-4", @"k": kDockPreset, @"kind": @"num", @"d": @0},
        @{@"t": @"底栏自定义图标 home=house,msg=message", @"k": kDockIcons, @"kind": @"text"},
        @{@"t": @"底栏缩放 0.7-1.25", @"k": kDockScale, @"kind": @"num", @"d": @1},
        @{@"t": @"底栏长度内缩 pt", @"k": kDockLen, @"kind": @"num", @"d": @0},
        @{@"t": @"底栏跑马灯", @"k": kMarquee, @"kind": @"sw"},
        @{@"t": @"底栏自动收起", @"k": kCollapse, @"kind": @"sw"},
        @{@"t": @"收起等待秒数", @"k": kCollapseS, @"kind": @"num", @"d": @8},
        @{@"t": @"底栏辉光", @"k": kDockGlow, @"kind": @"sw"},
        @{@"t": @"独立悬浮按钮", @"k": kFab, @"kind": @"sw"},
        @{@"t": @"悬浮按钮侧 0右1左", @"k": kFabSide, @"kind": @"num", @"d": @0},
        @{@"t": @"右侧环绕玻璃栏", @"k": kRail, @"kind": @"sw"},
        @{@"t": @"玻璃栏纵向偏移", @"k": kRailOffY, @"kind": @"num", @"d": @0},
        @{@"t": @"玻璃栏透明度 0-1", @"k": kRailAlpha, @"kind": @"num", @"d": @0.35},
        @{@"t": @"频道胶囊磨砂", @"k": kChanPill, @"kind": @"sw"},
        @{@"t": @"羽化渐隐雾边", @"k": kMist, @"kind": @"sw"},
        @{@"t": @"液态表面 0关1标准2清透", @"k": kLiquid, @"kind": @"num", @"d": @0},
        @{@"t": @"环绕收纳圆弧按钮", @"k": kOrbit, @"kind": @"sw"},
        @{@"t": @"环绕辉光色 #RRGGBB", @"k": kOrbitGlow, @"kind": @"text"},
        @{@"t": @"环绕待机浮动", @"k": kOrbitHover, @"kind": @"sw"},
        @{@"t": @"环绕长按压暗背景", @"k": kOrbitDim, @"kind": @"sw"},
        @{@"t": @"环绕联动压暗 bottomTab,topBar,progress,leftInfo", @"k": kOrbitLink, @"kind": @"text"},
        @{@"t": @"Ins 首页标题文字", @"k": kLogoText, @"kind": @"text"},
        @{@"t": @"Ins 频道标签色 #RRGGBB", @"k": kTagHex, @"kind": @"text"},
        @{@"t": @"播放页日期/城市小牌", @"k": kFeedChip, @"kind": @"sw"},
        @{@"t": @"小牌城市文字", @"k": kFeedCity, @"kind": @"text"},
        @{@"t": @"右侧栏透明度 (1关)", @"k": kRsAlpha, @"kind": @"num", @"d": @1},
        @{@"t": @"右侧栏横向偏移", @"k": kRsOffX, @"kind": @"num", @"d": @0},
        @{@"t": @"右侧栏纵向偏移", @"k": kRsOffY, @"kind": @"num", @"d": @0},
        @{@"t": @"右侧栏缩放 (1关)", @"k": kRsScale, @"kind": @"num", @"d": @1},
        @{@"t": @"互动图标透明度 (1关)", @"k": kIntAlpha, @"kind": @"num", @"d": @1},
        @{@"t": @"文案透明度 (1关)", @"k": kDescAlpha, @"kind": @"num", @"d": @1},
        @{@"t": @"昵称色 #RRGGBB", @"k": kNickHex, @"kind": @"text"},
        @{@"t": @"文案色 #RRGGBB", @"k": kCapHex, @"kind": @"text"},
        @{@"t": @"进度条 0默认1细2辉光3隐藏", @"k": kProgress, @"kind": @"num", @"d": @0},
        @{@"t": @"顶栏透明度 (1关)", @"k": kTopAlpha, @"kind": @"num", @"d": @1},
        @{@"t": @"底栏切换震动", @"k": kTabHaptic, @"kind": @"sw"},
        @{@"t": @"Toast 居中", @"k": kToastCtr, @"kind": @"sw"},
        @{@"t": @"数字单位 0默认1 w/k 2去单位", @"k": kNumUnit, @"kind": @"num", @"d": @0},
        @{@"t": @"启动页签 -1关 0-4", @"k": kStartTab, @"kind": @"num", @"d": @-1},
    ];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return self.rows.count;
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"r"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                               reuseIdentifier:@"r"];
    NSDictionary *row = self.rows[ip.row];
    c.textLabel.text = row[@"t"]; c.textLabel.font =
        [UIFont systemFontOfSize:14];
    NSString *kind = row[@"kind"], *key = row[@"k"];
    if ([kind isEqualToString:@"sw"]) {
        UISwitch *sw = [[UISwitch alloc] init];
        sw.on = DYLBool(key, NO); sw.tag = ip.row;
        [sw addTarget:self action:@selector(swChanged:)
     forControlEvents:UIControlEventValueChanged];
        c.accessoryView = sw; c.detailTextLabel.text = nil;
        c.selectionStyle = UITableViewCellSelectionStyleNone;
    } else {
        c.accessoryView = nil;
        c.selectionStyle = UITableViewCellSelectionStyleDefault;
        c.detailTextLabel.text = [kind isEqualToString:@"text"]
            ? (DYLString(key) ?: @"") 
            : [NSString stringWithFormat:@"%g",
               DYLDouble(key, [row[@"d"] doubleValue])];
    }
    return c;
}
- (void)swChanged:(UISwitch *)sw {
    NSString *key = self.rows[sw.tag][@"k"];
    DYLSetBool(key, sw.on); DYLPostSettingsChanged(key);
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *row = self.rows[ip.row];
    if ([row[@"kind"] isEqualToString:@"sw"]) return;
    NSString *key = row[@"k"]; BOOL isText =
        [row[@"kind"] isEqualToString:@"text"];
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:row[@"t"] message:nil
                  preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = isText ? (DYLString(key) ?: @"")
            : [NSString stringWithFormat:@"%g",
               DYLDouble(key, [row[@"d"] doubleValue])];
        if (!isText) tf.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"保存"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
            NSString *val = a.textFields.firstObject.text ?: @"";
            if (isText) DYLSetString(key, val.length ? val : nil);
            else DYLSetDouble(key, val.doubleValue);
            DYLPostSettingsChanged(key);
            [self.tableView reloadData];
        }]];
    [self presentViewController:a animated:YES completion:nil];
}
@end

void DYLiteGapVisualPresentPanel(void) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(),
                       ^{ DYLiteGapVisualPresentPanel(); });
        return;
    }
    UIViewController *top = DYLTopVC();
    if (!top) return;
    DYLiteGapVisualPanelVC *vc = [[DYLiteGapVisualPanelVC alloc]
        initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *nav = [[UINavigationController alloc]
        initWithRootViewController:vc];
    [top presentViewController:nav animated:YES completion:nil];
}
