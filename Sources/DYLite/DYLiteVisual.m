// DYLiteVisual.m — DySkin / liquid glass / Ins / X / orbit / bubble wall.
// ARC, no Substrate: all swizzling goes through DYLHook from DYLiteCore.
#import "DYLiteVisual.h"
#import "DYLiteCore.h"
#import <PhotosUI/PhotosUI.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static NSString *const kSkin = @"visual.skin";
static NSString *const kGlass = @"visual.glass";
static NSString *const kIns = @"visual.ins";
static NSString *const kX = @"visual.x";
static NSString *const kOrbit = @"visual.orbit";
static NSString *const kBubbleWall = @"visual.bubbleWall";
static NSString *const kAppearance = @"visual.appearance";   // 0 system 1 light 2 dark
static NSString *const kGlassLevel = @"visual.glassLevel";   // 0 light 1 regular 2 strong
static NSString *const kGradient = @"visual.skin.gradient";
static NSString *const kBlur = @"visual.skin.blur";
static NSString *const kStars = @"visual.skin.stars";
static NSString *const kGradientTop = @"visual.skin.gradientTop";     // #RRGGBB
static NSString *const kGradientBottom = @"visual.skin.gradientBottom";

static const NSInteger kTagSkinBG = 0x44594C01;
static const NSInteger kTagGlass = 0x44594C02;
static const NSInteger kTagCapsule = 0x44594C03;
static const NSInteger kTagBubble = 0x44594C04;
static const NSInteger kTagDataBar = 0x44594C05;
static NSString *const kRingLayerName = @"DYLiteAvatarRing";
static NSString *const kRefreshNote = @"DYLiteVisualRefresh";

#pragma mark - Helpers

static UIColor *DYLColorFromHex(NSString *hex, UIColor *fallback) {
    if (![hex isKindOfClass:[NSString class]] || hex.length != 7 ||
        ![hex hasPrefix:@"#"]) return fallback;
    unsigned v = 0;
    if (![[NSScanner scannerWithString:[hex substringFromIndex:1]]
            scanHexInt:&v]) return fallback;
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0 alpha:1.0];
}

static NSString *DYLWallpaperPath(void) {
    NSString *lib = NSSearchPathForDirectoriesInDomains(
        NSLibraryDirectory, NSUserDomainMask, YES).firstObject;
    return [[lib stringByAppendingPathComponent:@"DYLiteSkin"]
        stringByAppendingPathComponent:@"wallpaper.jpg"];
}

static UIImage *DYLWallpaperImage(void) {
    static UIImage *cached = nil;
    static NSDate *cachedMtime = nil;
    NSString *path = DYLWallpaperPath();
    NSDate *mtime = [[NSFileManager defaultManager]
        attributesOfItemAtPath:path error:nil][NSFileModificationDate];
    if (mtime && [mtime isEqualToDate:cachedMtime]) return cached;
    cached = [UIImage imageWithContentsOfFile:path];
    cachedMtime = mtime;
    return cached;
}

static NSInteger DYLGlassLevel(void) {
    NSInteger lv = (NSInteger)DYLDouble(kGlassLevel, 1);
    return MIN(MAX(lv, 0), 2);
}

/// Liquid-glass effect view: UIGlassEffect on iOS 26+ (runtime probe only,
/// never linked), UIBlurEffect elsewhere. `tintAlpha` scales with glass level.
static UIVisualEffectView *DYLMakeGlassView(CGFloat cornerRadius) {
    UIVisualEffect *effect = nil;
    Class glassCls = NSClassFromString(@"UIGlassEffect");
    SEL factory = NSSelectorFromString(@"effectWithStyle:");
    if (glassCls && [glassCls respondsToSelector:factory]) {
        // UIGlassEffectStyleRegular == 0; strong level asks for clear (1)
        // when available, guarded so unknown styles fall back safely.
        NSInteger style = (DYLGlassLevel() == 2) ? 1 : 0;
        NSMethodSignature *sig = [glassCls methodSignatureForSelector:factory];
        NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
        inv.target = glassCls;
        inv.selector = factory;
        [inv setArgument:&style atIndex:2];
        @try {
            [inv invoke];
            __unsafe_unretained id result = nil;
            [inv getReturnValue:&result];
            if ([result isKindOfClass:[UIVisualEffect class]]) effect = result;
        } @catch (__unused NSException *e) { effect = nil; }
    }
    if (!effect) {
        UIBlurEffectStyle style = UIBlurEffectStyleSystemMaterial;
        if (DYLGlassLevel() == 0) style = UIBlurEffectStyleSystemUltraThinMaterial;
        if (DYLGlassLevel() == 2) style = UIBlurEffectStyleSystemThickMaterial;
        effect = [UIBlurEffect effectWithStyle:style];
    }
    UIVisualEffectView *view = [[UIVisualEffectView alloc] initWithEffect:effect];
    view.layer.cornerRadius = cornerRadius;
    view.layer.cornerCurve = kCACornerCurveContinuous;
    view.clipsToBounds = YES;
    view.userInteractionEnabled = NO;
    // Hairline highlight sells the glass edge on both system generations.
    view.layer.borderWidth = 0.5;
    view.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
    return view;
}

static void DYLApplyAppearance(void) {
    NSInteger mode = (NSInteger)DYLDouble(kAppearance, 0);
    UIUserInterfaceStyle style = UIUserInterfaceStyleUnspecified;
    if (mode == 1) style = UIUserInterfaceStyleLight;
    if (mode == 2) style = UIUserInterfaceStyleDark;
    for (UIWindow *w in UIApplication.sharedApplication.windows) {
        w.overrideUserInterfaceStyle = style;
    }
}

#pragma mark - Skin background view

@interface DYLSkinBackgroundView : UIView
- (void)rebuild;
@end

@implementation DYLSkinBackgroundView {
    UIImageView *_imageView;
    CAGradientLayer *_gradient;
    UIVisualEffectView *_blur;
    CAEmitterLayer *_stars;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.autoresizingMask =
            UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _gradient = [CAGradientLayer layer];
        [self.layer addSublayer:_gradient];
        _imageView = [[UIImageView alloc] initWithFrame:self.bounds];
        _imageView.contentMode = UIViewContentModeScaleAspectFill;
        _imageView.clipsToBounds = YES;
        _imageView.autoresizingMask = self.autoresizingMask;
        [self addSubview:_imageView];
        [self rebuild];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _gradient.frame = self.bounds;
    _blur.frame = self.bounds;
    _stars.frame = self.bounds;
    _stars.emitterPosition = CGPointMake(CGRectGetMidX(self.bounds), -10);
    _stars.emitterSize = CGSizeMake(self.bounds.size.width, 1);
}
- (void)rebuild {
    UIImage *wall = DYLWallpaperImage();
    _imageView.image = wall;
    _imageView.hidden = (wall == nil);

    BOOL gradientOn = DYLBool(kGradient, YES);
    _gradient.hidden = !gradientOn;
    UIColor *top = DYLColorFromHex(DYLString(kGradientTop),
                                   [UIColor colorWithRed:0.10 green:0.12 blue:0.28 alpha:1]);
    UIColor *bottom = DYLColorFromHex(DYLString(kGradientBottom),
                                      [UIColor colorWithRed:0.35 green:0.10 blue:0.35 alpha:1]);
    // Over a wallpaper the gradient becomes a soft tint; alone it is opaque.
    CGFloat alpha = wall ? 0.35 : 1.0;
    _gradient.colors = @[(id)[top colorWithAlphaComponent:alpha].CGColor,
                         (id)[bottom colorWithAlphaComponent:alpha].CGColor];
    _gradient.startPoint = CGPointMake(0.5, 0);
    _gradient.endPoint = CGPointMake(0.5, 1);

    [_blur removeFromSuperview]; _blur = nil;
    if (DYLBool(kBlur, YES) && wall) {
        _blur = [[UIVisualEffectView alloc] initWithEffect:
            [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial]];
        _blur.frame = self.bounds;
        _blur.autoresizingMask = self.autoresizingMask;
        _blur.userInteractionEnabled = NO;
        [self addSubview:_blur];
    }

    [_stars removeFromSuperlayer]; _stars = nil;
    if (DYLBool(kStars, YES)) {
        _stars = [CAEmitterLayer layer];
        _stars.renderMode = kCAEmitterLayerAdditive;
        CAEmitterCell *cell = [CAEmitterCell emitterCell];
        cell.birthRate = 6;
        cell.lifetime = 14;
        cell.velocity = 14;
        cell.velocityRange = 10;
        cell.emissionLongitude = M_PI_2;          // drift downward
        cell.emissionRange = 0.35;
        cell.scale = 0.035;
        cell.scaleRange = 0.025;
        cell.alphaSpeed = -0.06;
        cell.color = [UIColor colorWithWhite:1 alpha:0.9].CGColor;
        // Tiny radial dot rendered once, no asset needed.
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(24, 24), NO, 0);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[] = {1, 1, 1, 1, 1, 1, 1, 0};
        CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
        CGContextDrawRadialGradient(ctx, grad, CGPointMake(12, 12), 0,
                                    CGPointMake(12, 12), 12, 0);
        cell.contents = (id)UIGraphicsGetImageFromCurrentImageContext().CGImage;
        UIGraphicsEndImageContext();
        CGGradientRelease(grad);
        CGColorSpaceRelease(cs);
        _stars.emitterCells = @[cell];
        [self.layer addSublayer:_stars];
    }
    [self setNeedsLayout];
}
@end

static void DYLApplySkinToView(UIView *host) {
    if (!host) return;
    DYLSkinBackgroundView *bg = (DYLSkinBackgroundView *)[host viewWithTag:kTagSkinBG];
    if (!DYLBool(kSkin, NO)) { [bg removeFromSuperview]; return; }
    if (!bg) {
        bg = [[DYLSkinBackgroundView alloc] initWithFrame:host.bounds];
        bg.tag = kTagSkinBG;
        [host insertSubview:bg atIndex:0];
    } else {
        [bg rebuild];
        [host sendSubviewToBack:bg];
    }
    bg.frame = host.bounds;
}

#pragma mark - Bubble wall (message pages)

static void DYLApplyBubbleWall(UIView *host) {
    UIView *old = [host viewWithTag:kTagBubble];
    if (!DYLBool(kBubbleWall, NO)) { [old removeFromSuperview]; return; }
    if (old) { old.frame = host.bounds; return; }
    UIView *wrap = [[UIView alloc] initWithFrame:host.bounds];
    wrap.tag = kTagBubble;
    wrap.userInteractionEnabled = NO;
    wrap.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    CAEmitterLayer *emitter = [CAEmitterLayer layer];
    emitter.frame = host.bounds;
    emitter.emitterPosition = CGPointMake(CGRectGetMidX(host.bounds),
                                          host.bounds.size.height + 20);
    emitter.emitterSize = CGSizeMake(host.bounds.size.width, 1);
    emitter.emitterShape = kCAEmitterLayerLine;
    NSArray<UIColor *> *palette = @[
        [UIColor colorWithRed:0.98 green:0.55 blue:0.65 alpha:0.35],
        [UIColor colorWithRed:0.45 green:0.75 blue:0.98 alpha:0.35],
        [UIColor colorWithRed:0.65 green:0.90 blue:0.60 alpha:0.35],
        [UIColor colorWithRed:0.85 green:0.65 blue:0.98 alpha:0.35],
    ];
    NSMutableArray *cells = [NSMutableArray array];
    for (UIColor *color in palette) {
        CAEmitterCell *cell = [CAEmitterCell emitterCell];
        cell.birthRate = 1.6;
        cell.lifetime = 16;
        cell.velocity = 42;
        cell.velocityRange = 22;
        cell.emissionLongitude = -M_PI_2;         // float upward
        cell.emissionRange = 0.25;
        cell.scale = 0.55;
        cell.scaleRange = 0.4;
        cell.alphaSpeed = -0.02;
        cell.color = color.CGColor;
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(48, 48), NO, 0);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGContextSetStrokeColorWithColor(ctx,
            [UIColor colorWithWhite:1 alpha:0.8].CGColor);
        CGContextSetLineWidth(ctx, 2);
        CGContextStrokeEllipseInRect(ctx, CGRectInset(CGRectMake(0, 0, 48, 48), 3, 3));
        CGContextSetFillColorWithColor(ctx,
            [UIColor colorWithWhite:1 alpha:0.25].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectInset(CGRectMake(0, 0, 48, 48), 3, 3));
        cell.contents = (id)UIGraphicsGetImageFromCurrentImageContext().CGImage;
        UIGraphicsEndImageContext();
        [cells addObject:cell];
    }
    emitter.emitterCells = cells;
    [wrap.layer addSublayer:emitter];
    [host insertSubview:wrap atIndex:0];
}

static BOOL DYLIsMessagePage(UIViewController *vc) {
    NSString *cls = NSStringFromClass(vc.class).lowercaseString;
    NSString *title = vc.title ?: @"";
    return [cls containsString:@"message"] || [cls containsString:@"chat"] ||
           [cls containsString:@"conversation"] ||
           [title containsString:@"消息"] || [title containsString:@"私信"];
}

#pragma mark - Ins style: data-bar glass + avatar gradient ring

static void DYLCollectLabels(UIView *view, NSMutableArray<UILabel *> *out) {
    for (UIView *sub in view.subviews) {
        if ([sub isKindOfClass:[UILabel class]]) [out addObject:(UILabel *)sub];
        if (sub.subviews.count) DYLCollectLabels(sub, out);
    }
}

static void DYLApplyInsDataBar(UIViewController *vc) {
    NSString *cls = NSStringFromClass(vc.class).lowercaseString;
    NSString *title = vc.title ?: @"";
    BOOL profileLike = [cls containsString:@"profile"] ||
                       [cls containsString:@"user"] ||
                       [cls containsString:@"mine"] ||
                       [title containsString:@"主页"] || [title isEqualToString:@"我"];
    if (!profileLike) return;
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    DYLCollectLabels(vc.view, labels);
    // Find the superview that holds the 关注/粉丝/获赞 trio.
    NSMutableDictionary<NSValue *, NSNumber *> *hits = [NSMutableDictionary dictionary];
    for (UILabel *label in labels) {
        NSString *t = label.text ?: @"";
        if ([t containsString:@"关注"] || [t containsString:@"粉丝"] ||
            [t containsString:@"获赞"] || [t containsString:@"喜欢"]) {
            UIView *parent = label.superview;
            if (!parent || parent == vc.view) continue;
            NSValue *key = [NSValue valueWithNonretainedObject:parent];
            hits[key] = @(hits[key].integerValue + 1);
        }
    }
    UIView *bar = nil;
    for (NSValue *key in hits) {
        if (hits[key].integerValue >= 2) { bar = key.nonretainedObjectValue; break; }
    }
    if (!bar || [bar viewWithTag:kTagDataBar]) return;
    UIVisualEffectView *glass = DYLMakeGlassView(16);
    glass.tag = kTagDataBar;
    glass.frame = CGRectInset(bar.bounds, -6, -4);
    glass.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [bar insertSubview:glass atIndex:0];
}

static void DYLApplyAvatarRing(UIImageView *iv) {
    CGFloat w = CGRectGetWidth(iv.bounds), h = CGRectGetHeight(iv.bounds);
    BOOL roundish = iv.layer.cornerRadius >= MIN(w, h) * 0.42;
    BOOL sized = w >= 36 && w <= 140 && fabs(w - h) < 2;
    CALayer *existing = nil;
    for (CALayer *l in iv.layer.sublayers) {
        if ([l.name isEqualToString:kRingLayerName]) { existing = l; break; }
    }
    if (!DYLBool(kIns, NO) || !roundish || !sized || !iv.image) {
        [existing removeFromSuperlayer];
        return;
    }
    CAGradientLayer *ring = (CAGradientLayer *)existing;
    if (!ring) {
        ring = [CAGradientLayer layer];
        ring.name = kRingLayerName;
        ring.colors = @[(id)[UIColor colorWithRed:0.98 green:0.35 blue:0.55 alpha:1].CGColor,
                        (id)[UIColor colorWithRed:0.98 green:0.65 blue:0.25 alpha:1].CGColor,
                        (id)[UIColor colorWithRed:0.60 green:0.30 blue:0.95 alpha:1].CGColor];
        ring.startPoint = CGPointMake(0, 1);
        ring.endPoint = CGPointMake(1, 0);
        CAShapeLayer *mask = [CAShapeLayer layer];
        mask.fillColor = UIColor.clearColor.CGColor;
        mask.strokeColor = UIColor.blackColor.CGColor;
        mask.lineWidth = 3;
        ring.mask = mask;
        [iv.layer addSublayer:ring];
    }
    ring.frame = iv.bounds;
    CAShapeLayer *mask = (CAShapeLayer *)ring.mask;
    mask.frame = ring.bounds;
    mask.path = [UIBezierPath bezierPathWithOvalInRect:
                 CGRectInset(ring.bounds, 1.5, 1.5)].CGPath;
}

#pragma mark - Glass bars + X capsule

static void DYLStyleTabBar(UITabBar *bar) {
    BOOL glassOn = DYLBool(kGlass, NO);
    BOOL xOn = DYLBool(kX, NO);
    UIVisualEffectView *glass = (UIVisualEffectView *)[bar viewWithTag:kTagGlass];
    UIVisualEffectView *capsule = (UIVisualEffectView *)[bar viewWithTag:kTagCapsule];
    if (!glassOn && !xOn) {
        [glass removeFromSuperview];
        [capsule removeFromSuperview];
        return;
    }
    bar.backgroundImage = [UIImage new];
    bar.shadowImage = [UIImage new];
    bar.translucent = YES;
    if (xOn) {
        // X style: floating capsule inset from the bar's edges, shadowed.
        [glass removeFromSuperview];
        if (!capsule) {
            capsule = DYLMakeGlassView(28);
            capsule.tag = kTagCapsule;
            [bar insertSubview:capsule atIndex:0];
        }
        capsule.frame = CGRectInset(bar.bounds, 14, 6);
        capsule.layer.cornerRadius = CGRectGetHeight(capsule.bounds) / 2;
    } else {
        [capsule removeFromSuperview];
        if (!glass) {
            glass = DYLMakeGlassView(0);
            glass.tag = kTagGlass;
            [bar insertSubview:glass atIndex:0];
        }
        glass.frame = bar.bounds;
    }
}

static void DYLStyleNavBar(UINavigationBar *bar) {
    UIVisualEffectView *glass = (UIVisualEffectView *)[bar viewWithTag:kTagGlass];
    if (!DYLBool(kGlass, NO)) { [glass removeFromSuperview]; return; }
    if (!glass) {
        glass = DYLMakeGlassView(0);
        glass.tag = kTagGlass;
        [bar setBackgroundImage:[UIImage new]
                  forBarMetrics:UIBarMetricsDefault];
        bar.shadowImage = [UIImage new];
        bar.translucent = YES;
        [bar insertSubview:glass atIndex:0];
    }
    // Extend under the status bar area the nav bar visually covers.
    CGRect f = bar.bounds;
    f.origin.y -= bar.window.safeAreaInsets.top;
    f.size.height += bar.window.safeAreaInsets.top;
    glass.frame = f;
}

#pragma mark - Orbit dock

@interface DYLOrbitView : UIView
@end

@implementation DYLOrbitView {
    UIButton *_main;
    NSMutableArray<UIButton *> *_items;
    BOOL _expanded;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _items = [NSMutableArray array];
        _main = [self makeButtonWithTitle:@"◎" action:@selector(toggle)];
        _main.frame = CGRectMake(154, 84, 52, 52);   // center (180,110)
        _main.accessibilityLabel = @"环绕收纳";
        [self addSubview:_main];
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc]
            initWithTarget:self action:@selector(longPressed:)];
        lp.minimumPressDuration = 0.35;
        [_main addGestureRecognizer:lp];
        NSArray<NSString *> *titles = @[@"皮肤", @"明暗", @"顶部", @"收起"];
        for (NSString *t in titles) {
            UIButton *b = [self makeButtonWithTitle:t action:@selector(itemTapped:)];
            b.frame = CGRectMake(156, 86, 48, 48);   // centered on main
            b.alpha = 0;
            b.transform = CGAffineTransformMakeScale(0.4, 0.4);
            [self addSubview:b];
            [_items addObject:b];
        }
        [self sendSubviewToBack:_main];
    }
    return self;
}
- (UIButton *)makeButtonWithTitle:(NSString *)title action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [b setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
    UIVisualEffectView *glass = DYLMakeGlassView(26);
    glass.frame = CGRectMake(0, 0, 52, 52);
    glass.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [b insertSubview:glass atIndex:0];
    b.layer.shadowColor = UIColor.blackColor.CGColor;
    b.layer.shadowOpacity = 0.15;
    b.layer.shadowRadius = 8;
    b.layer.shadowOffset = CGSizeMake(0, 3);
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return hit == self ? nil : hit;   // let touches fall through empty area
}
- (void)longPressed:(UILongPressGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateBegan && !_expanded) [self setExpanded:YES];
}
- (void)toggle { [self setExpanded:!_expanded]; }
- (void)setExpanded:(BOOL)expanded {
    _expanded = expanded;
    // Fan items along an arc opening to the left of the main button.
    CGFloat radius = 92;
    CGFloat start = M_PI * 0.62, end = M_PI * 1.38;
    [UIView animateWithDuration:0.38 delay:0
         usingSpringWithDamping:0.72 initialSpringVelocity:0.4
                        options:UIViewAnimationOptionCurveEaseOut animations:^{
        for (NSUInteger i = 0; i < self->_items.count; i++) {
            UIButton *b = self->_items[i];
            if (expanded) {
                CGFloat t = self->_items.count > 1
                    ? (CGFloat)i / (self->_items.count - 1) : 0.5;
                CGFloat angle = start + (end - start) * t;
                CGPoint center = CGPointMake(180 + radius * cos(angle),
                                             110 + radius * sin(angle));
                b.center = center;
                b.alpha = 1;
                b.transform = CGAffineTransformIdentity;
            } else {
                b.center = CGPointMake(180, 110);
                b.alpha = 0;
                b.transform = CGAffineTransformMakeScale(0.4, 0.4);
            }
        }
        self->_main.transform = expanded
            ? CGAffineTransformMakeRotation(M_PI_4) : CGAffineTransformIdentity;
    } completion:nil];
}
- (void)itemTapped:(UIButton *)sender {
    NSString *title = [sender titleForState:UIControlStateNormal];
    if ([title isEqualToString:@"皮肤"]) {
        [self setExpanded:NO];
        DYLiteVisualPresentSkinSettings();
    } else if ([title isEqualToString:@"明暗"]) {
        NSInteger mode = ((NSInteger)DYLDouble(kAppearance, 0) + 1) % 3;
        DYLSetString(kAppearance, [NSString stringWithFormat:@"%ld", (long)mode]);
        DYLApplyAppearance();
    } else if ([title isEqualToString:@"顶部"]) {
        UIView *root = DYLTopVC().view;
        UIScrollView *scroll = nil;
        NSMutableArray<UIView *> *stack = [NSMutableArray array];
        if (root) [stack addObject:root];
        while (stack.count && !scroll) {
            UIView *v = stack.lastObject;
            [stack removeLastObject];
            if ([v isKindOfClass:[UIScrollView class]] &&
                ((UIScrollView *)v).contentSize.height > v.bounds.size.height) {
                scroll = (UIScrollView *)v;
            } else {
                [stack addObjectsFromArray:v.subviews];
            }
        }
        [scroll setContentOffset:CGPointMake(-scroll.adjustedContentInset.left,
                                             -scroll.adjustedContentInset.top)
                        animated:YES];
        [self setExpanded:NO];
    } else {
        [self setExpanded:NO];
    }
}
@end

static void DYLInstallOrbit(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        UIWindow *window = nil;
        for (UIWindow *w in UIApplication.sharedApplication.windows) {
            if (w.isKeyWindow) { window = w; break; }
        }
        window = window ?: UIApplication.sharedApplication.windows.firstObject;
        if (!window) return;
        for (UIView *sub in window.subviews) {
            if ([sub isKindOfClass:[DYLOrbitView class]]) {
                sub.hidden = !DYLBool(kOrbit, NO);
                return;
            }
        }
        if (!DYLBool(kOrbit, NO)) return;
        // 220x220 hit area so arc items (outside the main button) stay
        // tappable; empty area falls through via hitTest.
        DYLOrbitView *orbit = [[DYLOrbitView alloc] initWithFrame:CGRectMake(
            window.bounds.size.width - 220,
            window.bounds.size.height * 0.62 - 84, 220, 220)];
        orbit.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin |
                                 UIViewAutoresizingFlexibleTopMargin;
        [window addSubview:orbit];
    });
}

#pragma mark - Hooks

static IMP origVCWillAppear = NULL;
static void hookVCWillAppear(UIViewController *self, SEL _cmd, BOOL animated) {
    if (origVCWillAppear) {
        ((void (*)(id, SEL, BOOL))origVCWillAppear)(self, _cmd, animated);
    }
    // Skip our own settings pages and system pickers.
    NSString *cls = NSStringFromClass(self.class);
    if ([cls hasPrefix:@"DYL"] || [cls hasPrefix:@"PHPicker"] ||
        [cls hasPrefix:@"UIActivity"] || [cls hasPrefix:@"UIAlert"]) return;
    DYLApplyAppearance();
    if (DYLBool(kSkin, NO) && self.parentViewController == nil) {
        DYLApplySkinToView(self.view);
    }
    if (DYLIsMessagePage(self)) DYLApplyBubbleWall(self.view);
    if (DYLBool(kIns, NO)) {
        __weak UIViewController *weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (weakSelf) DYLApplyInsDataBar(weakSelf);
        });
    }
}

static IMP origTabLayout = NULL;
static void hookTabLayout(UITabBar *self, SEL _cmd) {
    if (origTabLayout) ((void (*)(id, SEL))origTabLayout)(self, _cmd);
    DYLStyleTabBar(self);
}

static IMP origNavLayout = NULL;
static void hookNavLayout(UINavigationBar *self, SEL _cmd) {
    if (origNavLayout) ((void (*)(id, SEL))origNavLayout)(self, _cmd);
    DYLStyleNavBar(self);
}

static IMP origImageLayout = NULL;
static void hookImageLayout(UIImageView *self, SEL _cmd) {
    if (origImageLayout) ((void (*)(id, SEL))origImageLayout)(self, _cmd);
    if (DYLBool(kIns, NO)) DYLApplyAvatarRing(self);
}

void DYLiteVisualRefresh(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        DYLApplyAppearance();
        UIViewController *top = DYLTopVC();
        if (top) {
            DYLApplySkinToView(top.view);
            if (DYLIsMessagePage(top)) DYLApplyBubbleWall(top.view);
        }
        for (UIWindow *w in UIApplication.sharedApplication.windows) {
            for (UIView *sub in w.subviews) {
                if ([sub isKindOfClass:[DYLOrbitView class]]) {
                    sub.hidden = !DYLBool(kOrbit, NO);
                }
            }
        }
        [[NSNotificationCenter defaultCenter]
            postNotificationName:kRefreshNote object:nil];
    });
}

void DYLiteVisualInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        BOOL anyOn = DYLBool(kSkin, NO) || DYLBool(kGlass, NO) ||
                     DYLBool(kIns, NO) || DYLBool(kX, NO) ||
                     DYLBool(kOrbit, NO) || DYLBool(kBubbleWall, NO);
        if (!anyOn) return;   // fully default-off: zero hooks
        DYLHook([UIViewController class], @selector(viewWillAppear:),
                (IMP)hookVCWillAppear, &origVCWillAppear);
        if (DYLBool(kGlass, NO) || DYLBool(kX, NO)) {
            DYLHook([UITabBar class], @selector(layoutSubviews),
                    (IMP)hookTabLayout, &origTabLayout);
            DYLHook([UINavigationBar class], @selector(layoutSubviews),
                    (IMP)hookNavLayout, &origNavLayout);
        }
        if (DYLBool(kIns, NO)) {
            DYLHook([UIImageView class], @selector(layoutSubviews),
                    (IMP)hookImageLayout, &origImageLayout);
        }
        DYLApplyAppearance();
        if (DYLBool(kOrbit, NO)) DYLInstallOrbit();
    });
}

#pragma mark - Share code

NSString *DYLiteVisualExportShareCode(void) {
    NSDictionary *payload = @{
        @"v": @1,
        @"appearance": @((NSInteger)DYLDouble(kAppearance, 0)),
        @"glassLevel": @(DYLGlassLevel()),
        @"gradient": @(DYLBool(kGradient, YES)),
        @"blur": @(DYLBool(kBlur, YES)),
        @"stars": @(DYLBool(kStars, YES)),
        @"gradientTop": DYLString(kGradientTop) ?: @"#1A1F47",
        @"gradientBottom": DYLString(kGradientBottom) ?: @"#591A59",
        @"hasWallpaper": @(DYLWallpaperImage() != nil),
    };
    NSData *json = [NSJSONSerialization dataWithJSONObject:payload
                                                   options:0 error:nil];
    return [@"DYLiteSkin1:" stringByAppendingString:
            [json base64EncodedStringWithOptions:0] ?: @""];
}

BOOL DYLiteVisualImportShareCode(NSString *code, NSError **error) {
    NSString *trimmed = [code stringByTrimmingCharactersInSet:
                         NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (![trimmed hasPrefix:@"DYLiteSkin1:"]) {
        if (error) *error = [NSError errorWithDomain:@"DYLiteVisual" code:1
            userInfo:@{NSLocalizedDescriptionKey: @"不是 DYLiteSkin1 分享码"}];
        return NO;
    }
    NSData *json = [[NSData alloc] initWithBase64EncodedString:
                    [trimmed substringFromIndex:@"DYLiteSkin1:".length]
                                                       options:0];
    id obj = json ? [NSJSONSerialization JSONObjectWithData:json
                                                    options:0 error:error] : nil;
    if (![obj isKindOfClass:[NSDictionary class]]) {
        if (error && !*error) {
            *error = [NSError errorWithDomain:@"DYLiteVisual" code:2
                userInfo:@{NSLocalizedDescriptionKey: @"分享码内容损坏"}];
        }
        return NO;
    }
    NSDictionary *d = obj;
    DYLSetString(kAppearance, [NSString stringWithFormat:@"%ld",
                 (long)MIN(MAX([d[@"appearance"] integerValue], 0), 2)]);
    DYLSetString(kGlassLevel, [NSString stringWithFormat:@"%ld",
                 (long)MIN(MAX([d[@"glassLevel"] integerValue], 0), 2)]);
    DYLSetString(kGradient, [d[@"gradient"] boolValue] ? @"1" : @"0");
    DYLSetString(kBlur, [d[@"blur"] boolValue] ? @"1" : @"0");
    DYLSetString(kStars, [d[@"stars"] boolValue] ? @"1" : @"0");
    if ([d[@"gradientTop"] isKindOfClass:[NSString class]]) {
        DYLSetString(kGradientTop, d[@"gradientTop"]);
    }
    if ([d[@"gradientBottom"] isKindOfClass:[NSString class]]) {
        DYLSetString(kGradientBottom, d[@"gradientBottom"]);
    }
    DYLiteVisualRefresh();
    return YES;
}

#pragma mark - Skin settings page

@interface DYLSkinSettingsVC : UITableViewController <PHPickerViewControllerDelegate>
@end

@implementation DYLSkinSettingsVC {
    NSArray<NSArray<NSString *> *> *_rows;
}
- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        self.title = @"DySkin 皮肤";
        _rows = @[
            @[@"选择壁纸图片", @"清除壁纸"],
            @[@"渐变层", @"壁纸模糊", @"星光粒子"],
            @[@"明暗模式", @"玻璃强度"],
            @[@"复制分享码", @"从剪贴板导入分享码"],
        ];
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                             target:self action:@selector(close)];
    // Live preview strip as the table header.
    DYLSkinBackgroundView *preview = [[DYLSkinBackgroundView alloc]
        initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 150)];
    preview.layer.cornerRadius = 16;
    preview.clipsToBounds = YES;
    UIView *header = [[UIView alloc] initWithFrame:
                      CGRectMake(0, 0, self.view.bounds.size.width, 166)];
    preview.frame = CGRectInset(header.bounds, 16, 8);
    preview.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [header addSubview:preview];
    self.tableView.tableHeaderView = header;
    [[NSNotificationCenter defaultCenter] addObserver:self
        selector:@selector(refreshPreview) name:kRefreshNote object:nil];
    objc_setAssociatedObject(self, (const void *)sel_getUid("refreshPreview"), preview,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
- (void)refreshPreview {
    DYLSkinBackgroundView *preview =
        objc_getAssociatedObject(self, (const void *)sel_getUid("refreshPreview"));
    [preview rebuild];
    [self.tableView reloadData];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return _rows.count; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return _rows[s].count;
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return @[@"壁纸", @"效果", @"外观", @"分享码"][s];
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"c"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                               reuseIdentifier:@"c"];
    cell.textLabel.text = _rows[ip.section][ip.row];
    cell.detailTextLabel.text = nil;
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    if (ip.section == 1) {
        NSString *key = @[kGradient, kBlur, kStars][ip.row];
        UISwitch *sw = [[UISwitch alloc] init];
        sw.on = DYLBool(key, YES);
        sw.tag = ip.row;
        [sw addTarget:self action:@selector(toggleEffect:)
     forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if (ip.section == 2) {
        UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:
            ip.row == 0 ? @[@"系统", @"浅色", @"深色"] : @[@"轻", @"标准", @"强"]];
        seg.selectedSegmentIndex = ip.row == 0
            ? MIN(MAX((NSInteger)DYLDouble(kAppearance, 0), 0), 2)
            : DYLGlassLevel();
        seg.tag = ip.row;
        [seg addTarget:self action:@selector(segmentChanged:)
      forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = seg;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if (ip.section == 0 && ip.row == 0) {
        cell.detailTextLabel.text = DYLWallpaperImage() ? @"已设置" : @"未设置";
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}
- (void)toggleEffect:(UISwitch *)sw {
    NSString *key = @[kGradient, kBlur, kStars][sw.tag];
    DYLSetString(key, sw.on ? @"1" : @"0");
    DYLiteVisualRefresh();
}
- (void)segmentChanged:(UISegmentedControl *)seg {
    NSString *key = seg.tag == 0 ? kAppearance : kGlassLevel;
    DYLSetString(key, [NSString stringWithFormat:@"%ld",
                       (long)seg.selectedSegmentIndex]);
    DYLiteVisualRefresh();
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == 0 && ip.row == 0) {
        PHPickerConfiguration *config = [[PHPickerConfiguration alloc] init];
        config.filter = [PHPickerFilter imagesFilter];
        config.selectionLimit = 1;
        PHPickerViewController *picker =
            [[PHPickerViewController alloc] initWithConfiguration:config];
        picker.delegate = self;
        [self presentViewController:picker animated:YES completion:nil];
    } else if (ip.section == 0 && ip.row == 1) {
        [[NSFileManager defaultManager] removeItemAtPath:DYLWallpaperPath()
                                                   error:nil];
        DYLiteVisualRefresh();
    } else if (ip.section == 3 && ip.row == 0) {
        UIPasteboard.generalPasteboard.string = DYLiteVisualExportShareCode();
        [self toast:@"分享码已复制到剪贴板"];
    } else if (ip.section == 3 && ip.row == 1) {
        NSError *error = nil;
        if (DYLiteVisualImportShareCode(
                UIPasteboard.generalPasteboard.string ?: @"", &error)) {
            [self toast:@"分享码导入成功"];
        } else {
            [self toast:error.localizedDescription ?: @"导入失败"];
        }
    }
}
- (void)toast:(NSString *)message {
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:nil message:message
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好"
                                              style:UIAlertActionStyleDefault
                                            handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)picker:(PHPickerViewController *)picker
    didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    NSItemProvider *provider = results.firstObject.itemProvider;
    if (![provider canLoadObjectOfClass:[UIImage class]]) return;
    __weak typeof(self) weakSelf = self;
    [provider loadObjectOfClass:[UIImage class]
              completionHandler:^(__kindof id<NSItemProviderReading> object,
                                  NSError *error) {
        if (![object isKindOfClass:[UIImage class]]) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            UIImage *image = object;
            NSString *path = DYLWallpaperPath();
            [[NSFileManager defaultManager]
                createDirectoryAtPath:path.stringByDeletingLastPathComponent
          withIntermediateDirectories:YES attributes:nil error:nil];
            NSData *jpeg = UIImageJPEGRepresentation(image, 0.92);
            [jpeg writeToFile:path atomically:YES];
            DYLiteVisualRefresh();
            [weakSelf.tableView reloadData];
        });
    }];
}
@end

void DYLiteVisualPresentSkinSettings(void) {
    UIViewController *top = DYLTopVC();
    if (!top) return;
    DYLSkinSettingsVC *vc = [[DYLSkinSettingsVC alloc] init];
    UINavigationController *nav =
        [[UINavigationController alloc] initWithRootViewController:vc];
    [top presentViewController:nav animated:YES completion:nil];
}
