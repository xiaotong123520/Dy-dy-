#import "DYNZoneDoubleTap.h"
#import <objc/runtime.h>
static const void *kAttached = &kAttached;
@implementation DYNZoneDoubleTap
+ (instancetype)shared { static DYNZoneDoubleTap *s; static dispatch_once_t t;
    dispatch_once(&t, ^{ s = [self new]; }); return s; }
+ (NSString *)keyForZone:(DYNZone)z {
    return @[@"DYNext.Zone.Top", @"DYNext.Zone.Bottom", @"DYNext.Zone.Left",
             @"DYNext.Zone.Right", @"DYNext.Zone.Center"][z]; }
+ (DYNZoneAction)actionForZone:(DYNZone)z {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    NSString *k = [self keyForZone:z];
    if (![d objectForKey:k]) return z == DYNZoneCenter ? DYNZoneActionComment
                                                       : DYNZoneActionNone;
    return (DYNZoneAction)[d integerForKey:k];
}
- (void)attachToView:(UIView *)view {
    if (!view || objc_getAssociatedObject(view, kAttached)) return;
    objc_setAssociatedObject(view, kAttached, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
        initWithTarget:self action:@selector(handle:)];
    tap.numberOfTapsRequired = 2;
    tap.cancelsTouchesInView = NO;
    [view addGestureRecognizer:tap];
}
- (void)handle:(UITapGestureRecognizer *)g {
    UIView *v = g.view; if (!v) return;
    CGPoint p = [g locationInView:v];
    CGFloat w = CGRectGetWidth(v.bounds), h = CGRectGetHeight(v.bounds);
    DYNZone zone = DYNZoneCenter;
    if (p.y < h * 0.25) zone = DYNZoneTop;
    else if (p.y > h * 0.75) zone = DYNZoneBottom;
    else if (p.x < w * 0.25) zone = DYNZoneLeft;
    else if (p.x > w * 0.75) zone = DYNZoneRight;
    DYNZoneAction action = [DYNZoneDoubleTap actionForZone:zone];
    if (action != DYNZoneActionNone && self.onAction) self.onAction(action, zone);
}
@end

@implementation DYNDoubleTapPanelVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    NSArray<NSString *> *titles = @[@"打开评论", @"保存作品", @"复制链接", @"插件设置"];
    NSArray<NSNumber *> *actions = @[@(DYNZoneActionComment), @(DYNZoneActionSave),
                                     @(DYNZoneActionCopyLink), @(DYNZoneActionSettings)];
    UIStackView *stack = [UIStackView new];
    stack.axis = UILayoutConstraintAxisVertical; stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [stack.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:20],
    ]];
    for (NSUInteger i = 0; i < titles.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:titles[i] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:17];
        b.tag = actions[i].integerValue;
        b.backgroundColor = [UIColor secondarySystemBackgroundColor];
        b.layer.cornerRadius = 12;
        [b.heightAnchor constraintEqualToConstant:52].active = YES;
        [b addTarget:self action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
        [stack addArrangedSubview:b];
    }
}
- (void)tap:(UIButton *)b {
    DYNZoneAction a = (DYNZoneAction)b.tag;
    [self dismissViewControllerAnimated:YES completion:^{
        if (self.onAction) self.onAction(a);
    }];
}
@end
