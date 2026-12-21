// DYLiteExtraIns.m — module 9 gap-fill: Ins zone + X playback details.
// Clean-room, scan-based (see header). ARC, DYLiteCore API only, no hooks,
// no network, no credential access.
#import "DYLiteExtraIns.h"
#import "DYLiteCore.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static NSString *const kHomeTop    = @"extra.ins.homeTop";
static NSString *const kPlayTop    = @"extra.ins.playbackTop";
static NSString *const kLikeFX     = @"extra.ins.likeFX";
static NSString *const kRepostFX   = @"extra.ins.repostFX";
static NSString *const kRepostCnt  = @"extra.ins.repostCount";
static NSString *const kRing       = @"extra.ins.avatarRing";
static NSString *const kRingStyle  = @"extra.ins.ringStyle";
static NSString *const kRingWidth  = @"extra.ins.ringWidth";
static NSString *const kComment    = @"extra.ins.commentStyle";
static NSString *const kProfSelf   = @"extra.ins.profileSelf";
static NSString *const kProfOther  = @"extra.ins.profileOther";
static NSString *const kLiqComment = @"extra.ins.liquidComment";
static NSString *const kLiqPage    = @"extra.ins.liquidPage";
static NSString *const kXBottom    = @"extra.ins.xBottomLiquid";
static NSString *const kXIconStyle = @"extra.ins.xIconStyle";
static NSString *const kXIcons     = @"extra.ins.xCustomIcons";
static NSString *const kXOrder     = @"extra.ins.xActionOrder";
static NSString *const kXHide      = @"extra.ins.xActionHide";
static NSString *const kXAuthor    = @"extra.ins.xAuthorHide";
static NSString *const kXAudio     = @"extra.ins.xAudioPos";
static NSString *const kXVerified  = @"extra.ins.xVerified";
static NSString *const kXVerSymbol = @"extra.ins.xVerifiedSymbol";
static NSString *const kXRing      = @"extra.ins.xAvatarRing";
static NSString *const kXInset     = @"extra.ins.xCapsuleInset";
static NSString *const kXScale     = @"extra.ins.xIconScale";
static NSString *const kXOffset    = @"extra.ins.xBottomOffset";
static NSString *const kHeroName   = @"extra.ins.heroNickname";
static NSString *const kHeroID     = @"extra.ins.heroDouyinID";
static NSString *const kHeroBio    = @"extra.ins.heroBio";

static const NSInteger kTagTopStrip  = 0x44594901;
static const NSInteger kTagHomePill  = 0x44594902;
static const NSInteger kTagXCapsule  = 0x44594903;
static const NSInteger kTagBadge     = 0x44594904;
static const NSInteger kTagHeader    = 0x44594905;
static const NSInteger kTagFrost     = 0x44594906;
static NSString *const kRingLayer    = @"DYLiteExtraInsRing";
static char kAssocAlpha, kAssocHidden, kAssocTint, kAssocImage;
static char kAssocBG, kAssocCorner, kAssocCenter, kAssocGesture;

#pragma mark - Config helpers

static NSInteger DYLEIMode(NSString *key) {
    return MIN(MAX((NSInteger)DYLDouble(key, 0), 0), 3);
}
static BOOL DYLEIAnyOn(void) {
    return DYLBool(kHomeTop, NO) || DYLBool(kPlayTop, NO) ||
           DYLBool(kLikeFX, NO) || DYLBool(kRepostFX, NO) ||
           DYLBool(kRepostCnt, NO) || DYLBool(kRing, NO) ||
           DYLBool(kComment, NO) || DYLBool(kProfSelf, NO) ||
           DYLBool(kProfOther, NO) || DYLEIMode(kLiqComment) != 0 ||
           DYLEIMode(kLiqPage) != 0 || DYLEIMode(kXBottom) != 0 ||
           DYLEIMode(kXIconStyle) != 0 || DYLString(kXIcons).length > 0 ||
           DYLString(kXOrder).length > 0 || DYLString(kXHide).length > 0 ||
           DYLEIMode(kXAuthor) != 0 || DYLEIMode(kXAudio) != 0 ||
           DYLEIMode(kXVerified) != 0 || DYLString(kXVerSymbol).length > 0 ||
           DYLBool(kXRing, NO);
}
static NSSet<NSString *> *DYLEIList(NSString *key) {
    NSMutableSet *set = [NSMutableSet set];
    for (NSString *part in [DYLString(key) componentsSeparatedByCharactersInSet:
             [NSCharacterSet characterSetWithCharactersInString:@",，;；\n"]]) {
        NSString *s = [part stringByTrimmingCharactersInSet:
                       NSCharacterSet.whitespaceCharacterSet].lowercaseString;
        if (s.length) [set addObject:s];
    }
    return set;
}
static NSDictionary<NSString *, NSString *> *DYLEIMap(NSString *key) {
    NSMutableDictionary *map = [NSMutableDictionary dictionary];
    for (NSString *pair in [DYLString(key) componentsSeparatedByString:@","]) {
        NSArray<NSString *> *kv = [pair componentsSeparatedByString:@"="];
        if (kv.count != 2) continue;
        NSString *a = [kv[0] stringByTrimmingCharactersInSet:
                       NSCharacterSet.whitespaceCharacterSet].lowercaseString;
        NSString *b = [kv[1] stringByTrimmingCharactersInSet:
                       NSCharacterSet.whitespaceCharacterSet];
        if (a.length && b.length) map[a] = b;
    }
    return map;
}

#pragma mark - Bounded traversal / identification

static void DYLEIWalk(UIView *root, NSInteger maxDepth, NSInteger cap,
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
        for (UIView *sub in view.subviews) [stack addObject:@[sub, @(depth + 1)]];
    }
}
static BOOL DYLEIClassHas(UIView *view, NSString *needle) {
    return [NSStringFromClass(view.class).lowercaseString
            containsString:needle.lowercaseString];
}
static CGRect DYLEIFrameInWindow(UIView *view) {
    return view.window ? [view convertRect:view.bounds toView:view.window]
                       : view.frame;
}
static NSString *DYLEITextOf(UIView *view) {
    if ([view isKindOfClass:[UILabel class]]) return ((UILabel *)view).text ?: @"";
    if ([view isKindOfClass:[UIButton class]]) {
        UIButton *b = (UIButton *)view;
        return [b titleForState:UIControlStateNormal] ?:
               b.accessibilityLabel ?: @"";
    }
    return view.accessibilityLabel ?: @"";
}
/// Action kind from visible text / accessibility / class name, else nil.
static NSString *DYLEIActionKind(UIView *view) {
    NSString *t = DYLEITextOf(view);
    NSString *cls = NSStringFromClass(view.class).lowercaseString;
    if ([t containsString:@"点赞"] || [t containsString:@"喜欢"] ||
        [cls containsString:@"digg"] || [cls containsString:@"likebutton"])
        return @"like";
    if ([t containsString:@"评论"] || [cls containsString:@"commentbutton"])
        return @"comment";
    if ([t containsString:@"收藏"] || [cls containsString:@"collect"] ||
        [cls containsString:@"favoritebutton"]) return @"collect";
    if ([t containsString:@"分享"] || [t containsString:@"转发"] ||
        [cls containsString:@"sharebutton"] || [cls containsString:@"repost"])
        return @"share";
    if ([t containsString:@"音乐"] || [cls containsString:@"musiccover"] ||
        [cls containsString:@"musicdisc"]) return @"music";
    if ([t containsString:@"关注"] || [cls containsString:@"followprompt"])
        return @"follow";
    return nil;
}
static BOOL DYLEIIsOwnView(UIView *view) {
    return view.tag >= 0x44594901 && view.tag <= 0x44594906;
}

#pragma mark - Restore helpers (originals in associated objects)

static void DYLEISetAlpha(UIView *view, BOOL hide) {
    NSNumber *orig = objc_getAssociatedObject(view, &kAssocAlpha);
    if (hide) {
        if (!orig) objc_setAssociatedObject(view, &kAssocAlpha, @(view.alpha),
                                            OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.alpha = 0;
    } else if (orig) {
        view.alpha = orig.doubleValue;
        objc_setAssociatedObject(view, &kAssocAlpha, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static void DYLEISetHidden(UIView *view, BOOL hide) {
    NSNumber *orig = objc_getAssociatedObject(view, &kAssocHidden);
    if (hide) {
        if (!orig) objc_setAssociatedObject(view, &kAssocHidden, @(view.hidden),
                                            OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.hidden = YES;
    } else if (orig) {
        view.hidden = orig.boolValue;
        objc_setAssociatedObject(view, &kAssocHidden, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static void DYLEISetTint(UIView *view, UIColor *tint) {
    id orig = objc_getAssociatedObject(view, &kAssocTint);
    if (tint) {
        if (!orig) objc_setAssociatedObject(view, &kAssocTint,
                                            view.tintColor ?: [NSNull null],
                                            OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.tintColor = tint;
    } else if (orig) {
        view.tintColor = [orig isKindOfClass:[UIColor class]] ? orig : nil;
        objc_setAssociatedObject(view, &kAssocTint, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static void DYLEISetButtonImage(UIButton *button, UIImage *image) {
    id orig = objc_getAssociatedObject(button, &kAssocImage);
    if (image) {
        if (!orig) {
            UIImage *cur = [button imageForState:UIControlStateNormal];
            objc_setAssociatedObject(button, &kAssocImage, cur ?: [NSNull null],
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        [button setImage:image forState:UIControlStateNormal];
    } else if (orig) {
        [button setImage:[orig isKindOfClass:[UIImage class]] ? orig : nil
                forState:UIControlStateNormal];
        objc_setAssociatedObject(button, &kAssocImage, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

#pragma mark - Glass / gradient overlays

static UIVisualEffectView *DYLEIGlass(NSInteger mode, CGFloat radius) {
    UIBlurEffectStyle style = mode == 2
        ? UIBlurEffectStyleSystemUltraThinMaterial
        : UIBlurEffectStyleSystemMaterial;
    UIVisualEffectView *v = [[UIVisualEffectView alloc]
        initWithEffect:[UIBlurEffect effectWithStyle:style]];
    v.userInteractionEnabled = NO;
    v.layer.cornerRadius = radius;
    v.layer.masksToBounds = YES;
    v.layer.borderWidth = 0.5;
    v.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor;
    return v;
}
/// Ensure/remove a tagged overlay inside host; returns it when present.
static UIView *DYLEIOverlay(UIView *host, NSInteger tag, BOOL on,
                            UIView *(^make)(void)) {
    UIView *existing = [host viewWithTag:tag];
    if (!on) { [existing removeFromSuperview]; return nil; }
    if (!existing) {
        existing = make();
        existing.tag = tag;
        existing.userInteractionEnabled = NO;
        [host insertSubview:existing atIndex:MIN((NSUInteger)1, host.subviews.count)];
    }
    return existing;
}

#pragma mark - Avatar ring

static void DYLEIApplyRing(UIImageView *iv, BOOL on) {
    CALayer *existing = nil;
    for (CALayer *l in iv.layer.sublayers)
        if ([l.name isEqualToString:kRingLayer]) { existing = l; break; }
    CGFloat w = CGRectGetWidth(iv.bounds), h = CGRectGetHeight(iv.bounds);
    BOOL roundish = iv.layer.cornerRadius >= MIN(w, h) * 0.42;
    BOOL sized = w >= 30 && w <= 140 && fabs(w - h) < 2;
    // visual.ins already draws its own ring; never stack a second one.
    if (!on || !roundish || !sized || !iv.image || DYLBool(@"visual.ins", NO)) {
        [existing removeFromSuperlayer];
        return;
    }
    double width = DYLDouble(kRingWidth, 3);
    width = MIN(MAX(width <= 0 ? 3 : width, 1), 6);
    NSInteger style = DYLEIMode(kRingStyle);
    NSArray *colors;
    if (style == 1) {
        UIColor *pink = [UIColor colorWithRed:0.91 green:0.11 blue:0.37 alpha:1];
        colors = @[(id)pink.CGColor, (id)pink.CGColor];
    } else if (style == 2) {
        colors = @[(id)UIColor.whiteColor.CGColor,
                   (id)[UIColor colorWithWhite:0.75 alpha:1].CGColor];
    } else {
        colors = @[(id)[UIColor colorWithRed:0.98 green:0.35 blue:0.55 alpha:1].CGColor,
                   (id)[UIColor colorWithRed:0.98 green:0.65 blue:0.25 alpha:1].CGColor,
                   (id)[UIColor colorWithRed:0.60 green:0.30 blue:0.95 alpha:1].CGColor];
    }
    CAGradientLayer *ring = (CAGradientLayer *)existing;
    if (!ring) {
        ring = [CAGradientLayer layer];
        ring.name = kRingLayer;
        ring.startPoint = CGPointMake(0, 1);
        ring.endPoint = CGPointMake(1, 0);
        ring.mask = [CAShapeLayer layer];
        [iv.layer addSublayer:ring];
    }
    ring.colors = colors;
    ring.frame = iv.bounds;
    CAShapeLayer *mask = (CAShapeLayer *)ring.mask;
    mask.frame = ring.bounds;
    mask.fillColor = UIColor.clearColor.CGColor;
    mask.strokeColor = UIColor.blackColor.CGColor;
    mask.lineWidth = width;
    mask.path = [UIBezierPath bezierPathWithOvalInRect:
                 CGRectInset(ring.bounds, width / 2, width / 2)].CGPath;
}

#pragma mark - Burst effects (like / repost)

@interface DYLEIFXTarget : NSObject <UIGestureRecognizerDelegate>
@end
@implementation DYLEIFXTarget
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o {
    return YES; // never steal the host's own gestures
}
- (void)burstAt:(CGPoint)point inView:(UIView *)host symbol:(NSString *)symbol
          color:(UIColor *)color spin:(BOOL)spin {
    UIImage *img = [UIImage systemImageNamed:symbol];
    if (!img || !host) return;
    UIImageView *iv = [[UIImageView alloc] initWithImage:img];
    iv.tintColor = color;
    iv.contentMode = UIViewContentModeScaleAspectFit;
    iv.frame = CGRectMake(point.x - 36, point.y - 36, 72, 72);
    iv.userInteractionEnabled = NO;
    iv.transform = CGAffineTransformMakeScale(0.3, 0.3);
    [host addSubview:iv];
    [UIView animateWithDuration:0.22 delay:0
                        options:UIViewAnimationOptionCurveEaseOut animations:^{
        iv.transform = spin ? CGAffineTransformMakeRotation(M_PI)
                            : CGAffineTransformMakeScale(1.15, 1.15);
    } completion:^(__unused BOOL f) {
        [UIView animateWithDuration:0.35 animations:^{
            iv.alpha = 0;
            iv.center = CGPointMake(iv.center.x, iv.center.y - 46);
            iv.transform = CGAffineTransformScale(iv.transform, 0.85, 0.85);
        } completion:^(__unused BOOL f2) { [iv removeFromSuperview]; }];
    }];
}
- (void)doubleTapped:(UITapGestureRecognizer *)g {
    if (!DYLBool(kLikeFX, NO)) return;
    [self burstAt:[g locationInView:g.view] inView:g.view symbol:@"heart.fill"
            color:[UIColor colorWithRed:0.91 green:0.11 blue:0.37 alpha:1]
             spin:NO];
}
- (void)repostTapped:(UITapGestureRecognizer *)g {
    if (!DYLBool(kRepostFX, NO) || !g.view.superview) return;
    CGPoint p = [g.view.superview convertPoint:g.view.center
                                        toView:g.view.window ?: g.view.superview];
    UIView *host = g.view.window ?: g.view.superview;
    [self burstAt:p inView:host symbol:@"arrow.2.squarepath"
            color:UIColor.systemGreenColor spin:YES];
}
@end
static DYLEIFXTarget *DYLEIFX(void) {
    static DYLEIFXTarget *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [DYLEIFXTarget new]; });
    return t;
}
static void DYLEIAttachFX(UIView *view, NSInteger taps, SEL action, BOOL on) {
    NSNumber *attached = objc_getAssociatedObject(view, &kAssocGesture);
    if (on && !attached) {
        UITapGestureRecognizer *g = [[UITapGestureRecognizer alloc]
            initWithTarget:DYLEIFX() action:action];
        g.numberOfTapsRequired = taps;
        g.cancelsTouchesInView = NO;
        g.delegate = DYLEIFX();
        [view addGestureRecognizer:g];
        objc_setAssociatedObject(view, &kAssocGesture, @YES,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // Gestures stay attached but check their switch at fire time, so
    // turning a switch off is enough; nothing is ever intercepted.
}

#pragma mark - Page classification

static BOOL DYLEIIsProfileVC(UIViewController *vc, BOOL *isSelf) {
    NSString *cls = NSStringFromClass(vc.class).lowercaseString;
    NSString *title = vc.title ?: @"";
    BOOL profile = [cls containsString:@"profile"] ||
                   [cls containsString:@"userhome"] ||
                   [cls containsString:@"mine"] ||
                   [title containsString:@"主页"] || [title isEqualToString:@"我"];
    if (!profile) return NO;
    __block BOOL selfMark = NO, otherMark = NO;
    DYLEIWalk(vc.view, 7, 900, ^BOOL(UIView *view, NSInteger d) {
        NSString *t = DYLEITextOf(view);
        if ([t containsString:@"编辑资料"] || [t containsString:@"我的订单"] ||
            [t containsString:@"设置"]) selfMark = YES;
        if ([t isEqualToString:@"私信"] || [t isEqualToString:@"关注"])
            otherMark = YES;
        return YES;
    });
    if (isSelf) *isSelf = selfMark || !otherMark;
    return YES;
}
static BOOL DYLEIIsCommentContext(UIViewController *vc) {
    NSString *cls = NSStringFromClass(vc.class).lowercaseString;
    return [cls containsString:@"comment"] ||
           [(vc.title ?: @"") containsString:@"评论"];
}

#pragma mark - Scan passes

static void DYLEIApplyTopBars(UIViewController *vc, UIWindow *window) {
    CGSize win = window.bounds.size;
    // Ins playback top: soft gradient strip under the status bar.
    UIView *strip = DYLEIOverlay(vc.view, kTagTopStrip, DYLBool(kPlayTop, NO),
        ^UIView *{
            UIView *v = [UIView new];
            CAGradientLayer *g = [CAGradientLayer layer];
            g.colors = @[(id)[UIColor colorWithWhite:0 alpha:0.45].CGColor,
                         (id)UIColor.clearColor.CGColor];
            [v.layer addSublayer:g];
            return v;
        });
    if (strip) {
        strip.frame = CGRectMake(0, 0, win.width, window.safeAreaInsets.top + 72);
        strip.layer.sublayers.firstObject.frame = strip.bounds;
    }
    // Ins home top: glass pill behind the channel-label container.
    __block UIView *channelBar = nil;
    if (DYLBool(kHomeTop, NO)) {
        NSMutableDictionary<NSValue *, NSNumber *> *hits =
            [NSMutableDictionary dictionary];
        DYLEIWalk(vc.view, 7, 1200, ^BOOL(UIView *view, NSInteger d) {
            if (![view isKindOfClass:[UILabel class]]) return YES;
            CGRect f = DYLEIFrameInWindow(view);
            NSString *t = ((UILabel *)view).text ?: @"";
            BOOL channel = [@[@"关注", @"推荐", @"朋友", @"直播", @"同城",
                              @"精选"] containsObject:t];
            if (channel && CGRectGetMinY(f) < 130 && view.superview &&
                view.superview != vc.view) {
                NSValue *key = [NSValue valueWithNonretainedObject:view.superview];
                hits[key] = @([hits[key] integerValue] + 1);
            }
            return NO;
        });
        for (NSValue *key in hits)
            if ([hits[key] integerValue] >= 2) {
                channelBar = key.nonretainedObjectValue; break;
            }
    }
    if (channelBar) {
        UIView *pill = [channelBar viewWithTag:kTagHomePill];
        if (!pill) {
            pill = DYLEIGlass(1, 18);
            pill.tag = kTagHomePill;
            [channelBar insertSubview:pill atIndex:0];
        }
        pill.frame = CGRectInset(channelBar.bounds, -8, -4);
    } else {
        // Switch off (or bar gone): strip pills from wherever they are.
        DYLEIWalk(vc.view, 7, 1200, ^BOOL(UIView *view, NSInteger d) {
            if (view.tag == kTagHomePill && !DYLBool(kHomeTop, NO))
                [view removeFromSuperview];
            return YES;
        });
    }
}

static void DYLEIApplyCommentAndLiquid(UIViewController *vc, UIWindow *window) {
    BOOL commentCtx = DYLEIIsCommentContext(vc);
    BOOL style = DYLBool(kComment, NO) && commentCtx;
    NSInteger liqComment = commentCtx ? DYLEIMode(kLiqComment) : 0;
    NSInteger liqPage = vc.presentingViewController ? DYLEIMode(kLiqPage) : 0;
    NSInteger frostMode = liqComment ?: liqPage;
    UIView *frost = DYLEIOverlay(vc.view, kTagFrost, frostMode != 0, ^UIView *{
        return DYLEIGlass(frostMode, 20);
    });
    if (frost) {
        // Rebuild when the level changes between standard/clear.
        static char kFrostMode;
        NSNumber *cur = objc_getAssociatedObject(frost, &kFrostMode);
        if (cur.integerValue != frostMode) {
            [frost removeFromSuperview];
            frost = DYLEIGlass(frostMode, 20);
            frost.tag = kTagFrost;
            [vc.view insertSubview:frost atIndex:MIN((NSUInteger)1, vc.view.subviews.count)];
            objc_setAssociatedObject(frost, &kFrostMode, @(frostMode),
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        frost.frame = CGRectInset(vc.view.bounds, 6, 6);
    }
    if (!commentCtx) return;
    CGFloat width = window.bounds.size.width;
    DYLEIWalk(vc.view, 8, 1800, ^BOOL(UIView *view, NSInteger d) {
        if (DYLEIIsOwnView(view)) return NO;
        BOOL cellLike = DYLEIClassHas(view, @"cell") &&
                        view.bounds.size.width > width * 0.6 &&
                        view.bounds.size.height >= 40 &&
                        view.bounds.size.height <= 260;
        if (!cellLike) return YES;
        id origBG = objc_getAssociatedObject(view, &kAssocBG);
        NSNumber *origCorner = objc_getAssociatedObject(view, &kAssocCorner);
        if (style) {
            if (!origBG) objc_setAssociatedObject(view, &kAssocBG,
                view.backgroundColor ?: [NSNull null],
                OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (!origCorner) objc_setAssociatedObject(view, &kAssocCorner,
                @(view.layer.cornerRadius), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            view.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.10];
            view.layer.cornerRadius = 14;
            view.layer.masksToBounds = YES;
        } else if (origBG) {
            view.backgroundColor =
                [origBG isKindOfClass:[UIColor class]] ? origBG : nil;
            view.layer.cornerRadius = origCorner.doubleValue;
            objc_setAssociatedObject(view, &kAssocBG, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(view, &kAssocCorner, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return NO; // don't restyle nested cells twice
    });
}

static void DYLEIApplyProfile(UIViewController *vc, UIWindow *window) {
    BOOL isSelf = NO;
    BOOL profile = DYLEIIsProfileVC(vc, &isSelf);
    BOOL on = profile && (isSelf ? DYLBool(kProfSelf, NO)
                                 : DYLBool(kProfOther, NO));
    UIView *header = DYLEIOverlay(vc.view, kTagHeader, on, ^UIView *{
        UIView *v = [UIView new];
        CAGradientLayer *g = [CAGradientLayer layer];
        g.colors = @[(id)[UIColor colorWithRed:0.98 green:0.35 blue:0.55 alpha:0.35].CGColor,
                     (id)[UIColor colorWithRed:0.60 green:0.30 blue:0.95 alpha:0.18].CGColor,
                     (id)UIColor.clearColor.CGColor];
        g.startPoint = CGPointMake(0, 0);
        g.endPoint = CGPointMake(1, 1);
        [v.layer addSublayer:g];
        return v;
    });
    if (header) {
        header.frame = CGRectMake(0, 0, window.bounds.size.width, 220);
        header.layer.sublayers.firstObject.frame = header.bounds;
    }
    if (!profile) return;
    // Grid thumbnails: near-square image views below the header.
    DYLEIWalk(vc.view, 8, 1800, ^BOOL(UIView *view, NSInteger d) {
        if (![view isKindOfClass:[UIImageView class]] || DYLEIIsOwnView(view))
            return YES;
        CGFloat w = view.bounds.size.width, h = view.bounds.size.height;
        if (w < 70 || h < 70 || fabs(w - h) > w * 0.45) return NO;
        NSNumber *orig = objc_getAssociatedObject(view, &kAssocCorner);
        if (on) {
            if (!orig) objc_setAssociatedObject(view, &kAssocCorner,
                @(view.layer.cornerRadius), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            view.layer.cornerRadius = 8;
            view.layer.masksToBounds = YES;
        } else if (orig) {
            view.layer.cornerRadius = orig.doubleValue;
            objc_setAssociatedObject(view, &kAssocCorner, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return NO;
    });
}

#pragma mark - X playback actions / author / audio / verified

static void DYLEIApplyX(UIViewController *vc, UIWindow *window) {
    CGSize win = window.bounds.size;
    NSSet<NSString *> *hide = DYLEIList(kXHide);
    NSDictionary<NSString *, NSString *> *icons = DYLEIMap(kXIcons);
    NSArray<NSString *> *order = nil;
    if (DYLString(kXOrder).length) {
        NSMutableArray *parts = [NSMutableArray array];
        for (NSString *p in [DYLString(kXOrder) componentsSeparatedByString:@","]) {
            NSString *s = [p stringByTrimmingCharactersInSet:
                           NSCharacterSet.whitespaceCharacterSet].lowercaseString;
            if (s.length) [parts addObject:s];
        }
        order = parts;
    }
    NSInteger iconStyle = DYLEIMode(kXIconStyle);
    NSInteger authorMode = DYLEIMode(kXAuthor);
    NSInteger audioMode = DYLEIMode(kXAudio);
    NSInteger verifiedMode = DYLEIMode(kXVerified);
    NSString *verifiedSymbol = DYLString(kXVerSymbol);
    double scale = DYLDouble(kXScale, 1);
    scale = MIN(MAX(scale <= 0 ? 1 : scale, 0.7), 1.4);

    NSMutableArray<UIView *> *bottomRow = [NSMutableArray array];
    __block UIView *shareView = nil;
    __block NSString *shareCount = nil;

    DYLEIWalk(vc.view, 9, 2400, ^BOOL(UIView *view, NSInteger d) {
        if (view == vc.view || DYLEIIsOwnView(view)) return view == vc.view;
        CGRect f = DYLEIFrameInWindow(view);
        NSString *kind = DYLEIActionKind(view);
        BOOL controlLike = [view isKindOfClass:[UIControl class]] ||
                           kind != nil;
        BOOL actionSized = f.size.width >= 28 && f.size.width <= 110 &&
                           f.size.height >= 28 && f.size.height <= 110;
        if (kind && controlLike && actionSized &&
            CGRectGetMidY(f) > win.height * 0.35) {
            // Hide list / icon style / custom icon / scale.
            DYLEISetAlpha(view, [hide containsObject:kind]);
            UIColor *tint = iconStyle == 1 ? UIColor.whiteColor
                          : iconStyle == 2
                              ? [UIColor colorWithRed:0.11 green:0.62 blue:0.95 alpha:1]
                              : nil;
            DYLEISetTint(view, tint);
            if ([view isKindOfClass:[UIButton class]]) {
                NSString *symbol = icons[kind];
                UIImage *img = symbol.length
                    ? [UIImage systemImageNamed:symbol] : nil;
                DYLEISetButtonImage((UIButton *)view, img);
            }
            if (fabs(scale - 1) > 0.001 && ![kind isEqualToString:@"music"]) {
                view.transform = CGAffineTransformMakeScale(scale, scale);
            } else if (![kind isEqualToString:@"music"] &&
                       !order.count) {
                view.transform = CGAffineTransformIdentity;
            }
            if (CGRectGetMidY(f) > win.height * 0.78 &&
                ![kind isEqualToString:@"music"] &&
                ![kind isEqualToString:@"follow"])
                [bottomRow addObject:view];
            if ([kind isEqualToString:@"share"]) {
                shareView = view;
                DYLEIAttachFX(view, 1, @selector(repostTapped:),
                              DYLBool(kRepostFX, NO));
                // Visible count text inside/near the share control.
                DYLEIWalk(view, 3, 60, ^BOOL(UIView *sub, NSInteger sd) {
                    NSString *t = DYLEITextOf(sub);
                    if (t.length && t.length <= 8 &&
                        [t rangeOfCharacterFromSet:
                            NSCharacterSet.decimalDigitCharacterSet].location
                            != NSNotFound &&
                        ![t containsString:@"分享"] && ![t containsString:@"转发"])
                        shareCount = t;
                    return YES;
                });
            }
            if ([kind isEqualToString:@"music"]) {
                if (audioMode == 3) {
                    DYLEISetAlpha(view, YES);
                    view.transform = CGAffineTransformIdentity;
                } else {
                    DYLEISetAlpha(view, [hide containsObject:@"music"]);
                    if (audioMode == 1) {
                        view.transform = CGAffineTransformMakeTranslation(-72, -44);
                    } else if (audioMode == 2) {
                        view.transform = CGAffineTransformMakeTranslation(
                            52 - CGRectGetMidX(f),
                            (win.height - 170) - CGRectGetMidY(f));
                    } else {
                        view.transform = CGAffineTransformIdentity;
                    }
                }
            }
            return NO; // action subtree handled as a unit
        }
        // Avatar ring candidates (Ins ring or X ring).
        if ([view isKindOfClass:[UIImageView class]]) {
            BOOL ringOn = DYLBool(kRing, NO) || DYLBool(kXRing, NO);
            DYLEIApplyRing((UIImageView *)view, ringOn);
            // Verified badge: tiny image near the author block, or a
            // class name that says so.
            BOOL badgeClass = DYLEIClassHas(view, @"verif") ||
                              DYLEIClassHas(view, @"certif") ||
                              DYLEIClassHas(view, @"badgeicon");
            BOOL badgeSized = f.size.width >= 10 && f.size.width <= 26 &&
                              fabs(f.size.width - f.size.height) < 3 &&
                              CGRectGetMinX(f) < win.width * 0.6 &&
                              CGRectGetMidY(f) > win.height * 0.55;
            if (badgeClass || badgeSized) {
                if (verifiedSymbol.length &&
                    [view isKindOfClass:[UIImageView class]]) {
                    UIImageView *iv = (UIImageView *)view;
                    id orig = objc_getAssociatedObject(iv, &kAssocImage);
                    UIImage *img = [UIImage systemImageNamed:verifiedSymbol];
                    if (img) {
                        if (!orig) objc_setAssociatedObject(iv, &kAssocImage,
                            iv.image ?: [NSNull null],
                            OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                        iv.image = img;
                        DYLEISetTint(iv, [UIColor colorWithRed:0.11 green:0.62
                                                          blue:0.95 alpha:1]);
                    }
                } else {
                    id orig = objc_getAssociatedObject(view, &kAssocImage);
                    if (orig && [view isKindOfClass:[UIImageView class]]) {
                        ((UIImageView *)view).image =
                            [orig isKindOfClass:[UIImage class]] ? orig : nil;
                        objc_setAssociatedObject(view, &kAssocImage, nil,
                                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    }
                    DYLEISetHidden(view, verifiedMode == 1);
                    DYLEISetTint(view, verifiedMode == 2
                        ? [UIColor colorWithRed:0.98 green:0.75 blue:0.14 alpha:1]
                        : nil);
                }
            }
            return NO;
        }
        // Author info hide levels (bottom-left text block).
        if ([view isKindOfClass:[UILabel class]]) {
            UILabel *label = (UILabel *)view;
            NSString *t = label.text ?: @"";
            BOOL bottomLeft = CGRectGetMinX(f) < win.width * 0.75 &&
                              CGRectGetMidY(f) > win.height * 0.6 &&
                              CGRectGetMidY(f) < win.height * 0.95;
            BOOL nickname = bottomLeft && ([t hasPrefix:@"@"] ||
                DYLEIClassHas(view, @"nickname") || DYLEIClassHas(view, @"author"));
            BOOL caption = bottomLeft && !nickname && t.length >= 4 &&
                           label.font.pointSize <= 17;
            BOOL hideLabel = (nickname && authorMode >= 1) ||
                             (caption && authorMode >= 2);
            if (nickname || caption) DYLEISetAlpha(view, hideLabel);
            return NO;
        }
        return YES;
    });

    // X bottom interaction liquid capsule behind the bottom row.
    NSInteger bottomMode = DYLEIMode(kXBottom);
    UIView *capsule = DYLEIOverlay(vc.view, kTagXCapsule, bottomMode != 0,
        ^UIView *{ return DYLEIGlass(bottomMode, 26); });
    if (capsule) {
        static char kCapsuleMode;
        NSNumber *cur = objc_getAssociatedObject(capsule, &kCapsuleMode);
        if (cur.integerValue != bottomMode) {
            [capsule removeFromSuperview];
            capsule = DYLEIGlass(bottomMode, 26);
            capsule.tag = kTagXCapsule;
            [vc.view insertSubview:capsule
                           atIndex:MIN((NSUInteger)1, vc.view.subviews.count)];
            objc_setAssociatedObject(capsule, &kCapsuleMode, @(bottomMode),
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        double inset = DYLDouble(kXInset, 14);
        inset = MIN(MAX(inset <= 0 ? 14 : inset, 0), 60);
        double offset = MIN(MAX(DYLDouble(kXOffset, 0), -60), 60);
        CGRect row = CGRectNull;
        for (UIView *v in bottomRow)
            row = CGRectUnion(row, DYLEIFrameInWindow(v));
        if (CGRectIsNull(row))
            row = CGRectMake(inset, win.height - 118,
                             win.width - inset * 2, 52);
        else
            row = CGRectInset(row, -10, -8);
        row.origin.x = MAX(row.origin.x, inset);
        row.size.width = MIN(row.size.width, win.width - inset * 2);
        row.origin.y += offset;
        capsule.frame = [vc.view convertRect:row fromView:window];
        capsule.layer.cornerRadius = CGRectGetHeight(capsule.bounds) / 2;
    }

    // Bottom-row action order: translate each control to its slot.
    if (order.count && bottomRow.count > 1) {
        NSMutableArray<UIView *> *sorted = [bottomRow mutableCopy];
        [sorted sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
            CGFloat ax = CGRectGetMidX(DYLEIFrameInWindow(a));
            CGFloat bx = CGRectGetMidX(DYLEIFrameInWindow(b));
            return ax < bx ? NSOrderedAscending : NSOrderedDescending;
        }];
        NSMutableArray<NSNumber *> *slots = [NSMutableArray array];
        for (UIView *v in sorted) {
            NSNumber *orig = objc_getAssociatedObject(v, &kAssocCenter);
            if (!orig) {
                orig = @(CGRectGetMidX(DYLEIFrameInWindow(v)));
                objc_setAssociatedObject(v, &kAssocCenter, orig,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            [slots addObject:orig];
        }
        [slots sortUsingSelector:@selector(compare:)];
        for (UIView *v in sorted) {
            NSString *kind = DYLEIActionKind(v);
            NSUInteger idx = kind ? [order indexOfObject:kind] : NSNotFound;
            NSNumber *orig = objc_getAssociatedObject(v, &kAssocCenter);
            if (idx == NSNotFound || idx >= slots.count || !orig) continue;
            CGFloat dx = [slots[idx] doubleValue] - orig.doubleValue;
            v.transform = CGAffineTransformConcat(
                CGAffineTransformMakeScale(scale, scale),
                CGAffineTransformMakeTranslation(dx, 0));
        }
    } else {
        for (UIView *v in bottomRow)
            if (objc_getAssociatedObject(v, &kAssocCenter)) {
                objc_setAssociatedObject(v, &kAssocCenter, nil,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                if (fabs(scale - 1) <= 0.001)
                    v.transform = CGAffineTransformIdentity;
            }
    }

    // Repost count badge mirroring the visible share count.
    BOOL badgeOn = DYLBool(kRepostCnt, NO) && shareView && shareCount.length;
    UILabel *badge = (UILabel *)[window viewWithTag:kTagBadge];
    if (!badgeOn) {
        [badge removeFromSuperview];
    } else {
        if (!badge) {
            badge = [UILabel new];
            badge.tag = kTagBadge;
            badge.font = [UIFont boldSystemFontOfSize:11];
            badge.textColor = UIColor.whiteColor;
            badge.textAlignment = NSTextAlignmentCenter;
            badge.backgroundColor =
                [UIColor colorWithRed:0.13 green:0.70 blue:0.35 alpha:0.92];
            badge.layer.cornerRadius = 9;
            badge.layer.masksToBounds = YES;
            badge.userInteractionEnabled = NO;
            [window addSubview:badge];
        }
        badge.text = shareCount;
        [badge sizeToFit];
        CGRect sf = DYLEIFrameInWindow(shareView);
        CGFloat w = MAX(badge.bounds.size.width + 12, 22);
        badge.frame = CGRectMake(CGRectGetMaxX(sf) - w + 6,
                                 CGRectGetMinY(sf) - 8, w, 18);
        [window bringSubviewToFront:badge];
    }
}

#pragma mark - Scan / install

static NSTimer *DYLEITimer = nil;
static BOOL DYLEIInstalled = NO;

static void DYLEIScan(void) {
    UIViewController *top = DYLTopVC();
    UIWindow *window = top.view.window;
    if (!window) {
        for (UIWindow *w in UIApplication.sharedApplication.windows)
            if (w.isKeyWindow) { window = w; break; }
        if (!window) window = UIApplication.sharedApplication.windows.firstObject;
    }
    if (!top || !window) return;
    if ([NSStringFromClass(top.class) hasPrefix:@"DYLiteExtraIns"]) return;
    DYLEIAttachFX(top.view, 2, @selector(doubleTapped:), DYLBool(kLikeFX, NO));
    DYLEIApplyTopBars(top, window);
    DYLEIApplyCommentAndLiquid(top, window);
    DYLEIApplyProfile(top, window);
    DYLEIApplyX(top, window);
}
static void DYLEIReconcile(void) {
    if (DYLEIAnyOn()) {
        if (!DYLEITimer) {
            DYLEITimer = [NSTimer scheduledTimerWithTimeInterval:1.2
                repeats:YES block:^(__unused NSTimer *t) { DYLEIScan(); }];
        }
        DYLEIScan();
    } else {
        DYLEIScan(); // one last pass restores originals, then stop
        [DYLEITimer invalidate];
        DYLEITimer = nil;
    }
}
void DYLiteExtraInsRefresh(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (DYLEIInstalled) DYLEIReconcile();
    });
}
void DYLiteExtraInsInstall(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!DYLEIInstalled) {
            DYLEIInstalled = YES;
            [[NSNotificationCenter defaultCenter]
                addObserverForName:DYLiteSettingsChangedNotification
                            object:nil queue:NSOperationQueue.mainQueue
                        usingBlock:^(__unused NSNotification *n) {
                            DYLEIReconcile();
                        }];
            [[NSNotificationCenter defaultCenter]
                addObserverForName:UIWindowDidBecomeKeyNotification
                            object:nil queue:NSOperationQueue.mainQueue
                        usingBlock:^(__unused NSNotification *n) {
                            if (DYLEIAnyOn()) DYLEIScan();
                        }];
        }
        DYLEIReconcile();
    });
}

#pragma mark - Settings panel

@interface DYLiteExtraInsPanelVC : UITableViewController
@end

@implementation DYLiteExtraInsPanelVC {
    NSArray<NSArray<NSDictionary *> *> *_sections;
    NSArray<NSString *> *_headers;
}
- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        self.title = @"Ins / X 样式";
        NSDictionary *(^sw)(NSString *, NSString *) =
            ^(NSString *title, NSString *key) {
                return @{@"title": title, @"kind": @"switch", @"key": key};
            };
        NSDictionary *(^seg)(NSString *, NSString *, NSArray *) =
            ^(NSString *title, NSString *key, NSArray *items) {
                return @{@"title": title, @"kind": @"seg", @"key": key,
                         @"items": items};
            };
        NSDictionary *(^txt)(NSString *, NSString *, NSString *) =
            ^(NSString *title, NSString *key, NSString *hint) {
                return @{@"title": title, @"kind": @"text", @"key": key,
                         @"hint": hint};
            };
        _headers = @[@"Ins 首页与播放", @"Ins 互动与评论", @"Ins 主页与液态",
                     @"X 底部互动", @"X 作者与音频", @"X 实时调节",
                     @"设置页英雄卡"];
        _sections = @[
            @[sw(@"Ins 首页顶栏胶囊", kHomeTop),
              sw(@"Ins 播放页顶栏渐变", kPlayTop),
              sw(@"Ins 头像光圈", kRing),
              seg(@"光圈样式", kRingStyle, @[@"渐变", @"粉色", @"黑白"]),
              seg(@"光圈粗细", kRingWidth, @[@"2", @"3", @"4.5"])],
            @[sw(@"Ins 双击点赞动效", kLikeFX),
              sw(@"Ins 转发触发动效", kRepostFX),
              sw(@"显示 Ins 转发数量", kRepostCnt),
              sw(@"Ins 风格评论区", kComment)],
            @[sw(@"个人主页 Ins 风格", kProfSelf),
              sw(@"他人主页 Ins 风格", kProfOther),
              seg(@"评论液态", kLiqComment, @[@"关", @"标准", @"清透"]),
              seg(@"页面/弹窗液态", kLiqPage, @[@"关", @"标准", @"清透"])],
            @[seg(@"X 底部互动液态", kXBottom, @[@"关", @"标准", @"清透"]),
              seg(@"X 底部互动图标", kXIconStyle, @[@"默认", @"极简", @"蓝色"]),
              txt(@"自定义底部互动图标", kXIcons, @"like=heart,share=arrowshape.turn.up.right"),
              txt(@"X 底部互动排序", kXOrder, @"like,comment,collect,share"),
              txt(@"X 底部互动隐藏", kXHide, @"like,comment,collect,share,music")],
            @[seg(@"X 作者信息隐藏", kXAuthor, @[@"全显", @"昵称", @"昵称+文案", @"全隐"]),
              seg(@"X 视频音频位置", kXAudio, @[@"默认", @"关注旁", @"左下", @"隐藏"]),
              sw(@"X 使用 Ins 头像光圈", kXRing),
              seg(@"认证图标", kXVerified, @[@"默认", @"隐藏", @"金色"]),
              txt(@"自定义认证图标", kXVerSymbol, @"checkmark.seal.fill")],
            @[seg(@"胶囊边距", kXInset, @[@"8", @"14", @"24"]),
              seg(@"图标缩放", kXScale, @[@"85%", @"100%", @"115%"]),
              seg(@"底部偏移", kXOffset, @[@"-16", @"0", @"16"])],
            @[txt(@"英雄卡昵称", kHeroName, @"昵称"),
              txt(@"英雄卡抖音号", kHeroID, @"抖音号"),
              txt(@"英雄卡简介", kHeroBio, @"简介"),
              @{@"title": @"预览英雄卡", @"kind": @"hero"}],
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
    return _headers[s];
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if (s == 0) return @"全部默认关。光圈在 visual.ins 开启时由原模块绘制，不叠加。";
    if (s == 3) return @"排序/隐藏按 like/comment/collect/share/music 填写；自定义图标填 SF Symbol 名，清空恢复。";
    if (s == 6) return @"英雄卡文字保存在本机；设置主页接入后显示，此处可预览。";
    return nil;
}
- (double)valueForSegKey:(NSString *)key index:(NSInteger)i {
    if ([key isEqualToString:kRingWidth]) return [@[@2, @3, @4.5][i] doubleValue];
    if ([key isEqualToString:kXInset]) return [@[@8, @14, @24][i] doubleValue];
    if ([key isEqualToString:kXScale]) return [@[@0.85, @1, @1.15][i] doubleValue];
    if ([key isEqualToString:kXOffset]) return [@[@-16, @0, @16][i] doubleValue];
    return i;
}
- (NSInteger)indexForSegKey:(NSString *)key {
    double v = DYLDouble(key, 0);
    if ([key isEqualToString:kRingWidth]) return v <= 2.5 ? 0 : (v <= 3.75 ? 1 : 2);
    if ([key isEqualToString:kXInset]) return v <= 11 ? 0 : (v <= 19 ? 1 : 2);
    if ([key isEqualToString:kXScale]) return v < 0.95 ? 0 : (v > 1.05 ? 2 : 1);
    if ([key isEqualToString:kXOffset]) return v < -8 ? 0 : (v > 8 ? 2 : 1);
    return MIN(MAX((NSInteger)v, 0), 3);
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
    } else if ([kind isEqualToString:@"seg"]) {
        UISegmentedControl *seg =
            [[UISegmentedControl alloc] initWithItems:row[@"items"]];
        seg.selectedSegmentIndex = MIN([self indexForSegKey:row[@"key"]],
                                       (NSInteger)[row[@"items"] count] - 1);
        seg.accessibilityLabel = row[@"key"];
        [seg addTarget:self action:@selector(segChanged:)
      forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = seg;
    } else {
        if ([kind isEqualToString:@"text"])
            cell.detailTextLabel.text = DYLString(row[@"key"]) ?: row[@"hint"];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    }
    return cell;
}
- (void)changed:(NSString *)key {
    DYLPostSettingsChanged(key);
    DYLiteExtraInsRefresh();
}
- (void)toggle:(UISwitch *)sw {
    DYLSetBool(sw.accessibilityLabel, sw.on);
    [self changed:sw.accessibilityLabel];
}
- (void)segChanged:(UISegmentedControl *)seg {
    NSString *key = seg.accessibilityLabel;
    DYLSetDouble(key, [self valueForSegKey:key index:seg.selectedSegmentIndex]);
    [self changed:key];
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *row = _sections[ip.section][ip.row];
    if ([row[@"kind"] isEqualToString:@"hero"]) {
        NSString *msg = [NSString stringWithFormat:@"%@\n抖音号：%@\n%@",
            DYLString(kHeroName) ?: @"（未填昵称）",
            DYLString(kHeroID) ?: @"（未填）",
            DYLString(kHeroBio) ?: @"（未填简介）"];
        UIAlertController *alert = [UIAlertController
            alertControllerWithTitle:@"英雄卡预览" message:msg
                      preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"好"
            style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    if (![row[@"kind"] isEqualToString:@"text"]) return;
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:row[@"title"] message:row[@"hint"]
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = DYLString(row[@"key"]);
        tf.placeholder = row[@"hint"];
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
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

void DYLiteExtraInsPresentPanel(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top) return;
        DYLiteExtraInsPanelVC *vc = [[DYLiteExtraInsPanelVC alloc] init];
        UINavigationController *nav =
            [[UINavigationController alloc] initWithRootViewController:vc];
        [top presentViewController:nav animated:YES completion:nil];
    });
}
