// DYLiteSettings.m
// Self-drawn liquid-glass settings: gradient backdrop, translucent blurred
// hero card, four groups, each opening an inset-grouped page of switch /
// slider / text rows. Pure UIKit; values persist through DYLiteCore.

#import "DYLiteSettings.h"
#import "DYLiteCore.h"
#import "DYLiteAuth.h"

#pragma mark - Models

typedef NS_ENUM(NSInteger, DYLiteItemKind) {
    DYLiteItemKindSwitch,
    DYLiteItemKindSlider,
    DYLiteItemKindText,
};

@interface DYLiteItem : NSObject
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) DYLiteItemKind kind;
@property (nonatomic, assign) BOOL defaultBool;
@property (nonatomic, assign) double defaultDouble;
@property (nonatomic, assign) double minimumValue;
@property (nonatomic, assign) double maximumValue;
+ (instancetype)switchItemWithKey:(NSString *)key title:(NSString *)title;
+ (instancetype)switchItemWithKey:(NSString *)key title:(NSString *)title defaultValue:(BOOL)defaultValue;
+ (instancetype)sliderItemWithKey:(NSString *)key title:(NSString *)title
                              min:(double)min max:(double)max defaultValue:(double)defaultValue;
+ (instancetype)textItemWithKey:(NSString *)key title:(NSString *)title;
@end

@implementation DYLiteItem
+ (instancetype)switchItemWithKey:(NSString *)key title:(NSString *)title {
    return [self switchItemWithKey:key title:title defaultValue:NO];
}
+ (instancetype)switchItemWithKey:(NSString *)key title:(NSString *)title defaultValue:(BOOL)defaultValue {
    DYLiteItem *item = [[self alloc] init];
    item.key = key;
    item.title = title;
    item.kind = DYLiteItemKindSwitch;
    item.defaultBool = defaultValue;
    return item;
}
+ (instancetype)sliderItemWithKey:(NSString *)key title:(NSString *)title
                              min:(double)min max:(double)max defaultValue:(double)defaultValue {
    DYLiteItem *item = [[self alloc] init];
    item.key = key;
    item.title = title;
    item.kind = DYLiteItemKindSlider;
    item.minimumValue = min;
    item.maximumValue = max;
    item.defaultDouble = defaultValue;
    return item;
}
+ (instancetype)textItemWithKey:(NSString *)key title:(NSString *)title {
    DYLiteItem *item = [[self alloc] init];
    item.key = key;
    item.title = title;
    item.kind = DYLiteItemKindText;
    return item;
}
@end

@interface DYLiteGroup : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *symbolName;
@property (nonatomic, copy) NSArray<DYLiteItem *> *items;
+ (instancetype)groupWithTitle:(NSString *)title subtitle:(NSString *)subtitle
                    symbolName:(NSString *)symbolName items:(NSArray<DYLiteItem *> *)items;
@end

@implementation DYLiteGroup
+ (instancetype)groupWithTitle:(NSString *)title subtitle:(NSString *)subtitle
                    symbolName:(NSString *)symbolName items:(NSArray<DYLiteItem *> *)items {
    DYLiteGroup *group = [[self alloc] init];
    group.title = title;
    group.subtitle = subtitle;
    group.symbolName = symbolName;
    group.items = items;
    return group;
}
@end

static NSArray<DYLiteGroup *> *DYLiteAllGroups(void) {
    static NSArray<DYLiteGroup *> *groups = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        groups = @[
            [DYLiteGroup groupWithTitle:@"视觉与美化"
                               subtitle:@"装扮、样式与界面元素"
                             symbolName:@"paintpalette"
                                  items:@[
                [DYLiteItem switchItemWithKey:@"visual.skin" title:@"DySkin装扮"],
                [DYLiteItem switchItemWithKey:@"visual.glass" title:@"液态玻璃" defaultValue:YES],
                [DYLiteItem switchItemWithKey:@"visual.ins" title:@"Ins样式"],
                [DYLiteItem switchItemWithKey:@"visual.x" title:@"X样式"],
                [DYLiteItem switchItemWithKey:@"visual.orbit" title:@"环绕收纳"],
                [DYLiteItem switchItemWithKey:@"visual.hideLike" title:@"隐藏点赞"],
                [DYLiteItem switchItemWithKey:@"visual.hideComment" title:@"隐藏评论按钮"],
                [DYLiteItem switchItemWithKey:@"visual.hideShare" title:@"隐藏分享"],
                [DYLiteItem switchItemWithKey:@"visual.hideCollect" title:@"隐藏收藏"],
                [DYLiteItem switchItemWithKey:@"visual.hideMusic" title:@"隐藏音乐转盘"],
                [DYLiteItem switchItemWithKey:@"visual.hideAvatar" title:@"隐藏头像"],
                [DYLiteItem switchItemWithKey:@"visual.hideFollow" title:@"隐藏关注加号"],
                [DYLiteItem sliderItemWithKey:@"visual.alpha" title:@"界面透明度"
                                          min:0.2 max:1.0 defaultValue:1.0],
            ]],
            [DYLiteGroup groupWithTitle:@"工具与下载"
                               subtitle:@"下载、倍速与播放工具"
                             symbolName:@"wrench.and.screwdriver"
                                  items:@[
                [DYLiteItem switchItemWithKey:@"tool.download" title:@"下载视频"],
                [DYLiteItem sliderItemWithKey:@"tool.speed" title:@"倍速"
                                          min:0.5 max:3.0 defaultValue:1.0],
                [DYLiteItem switchItemWithKey:@"tool.progress" title:@"进度条常显"],
                [DYLiteItem switchItemWithKey:@"tool.clearscreen" title:@"两指双击清屏"],
                [DYLiteItem switchItemWithKey:@"tool.music" title:@"在线音乐"],
                [DYLiteItem switchItemWithKey:@"tool.liveRecord" title:@"直播录制"],
            ]],
            [DYLiteGroup groupWithTitle:@"净化与过滤"
                               subtitle:@"广告与内容过滤"
                             symbolName:@"shield"
                                  items:@[
                [DYLiteItem switchItemWithKey:@"filter.ad" title:@"过滤广告"],
                [DYLiteItem switchItemWithKey:@"filter.live" title:@"过滤直播"],
                [DYLiteItem switchItemWithKey:@"filter.image" title:@"过滤图文"],
                [DYLiteItem switchItemWithKey:@"filter.keywordOn" title:@"关键词过滤"],
                [DYLiteItem textItemWithKey:@"filter.keyword" title:@"关键词"],
            ]],
            [DYLiteGroup groupWithTitle:@"插件与服务"
                               subtitle:@"聊天、评论与直播增强"
                             symbolName:@"puzzlepiece.extension"
                                  items:@[
                [DYLiteItem switchItemWithKey:@"chat.antirecall" title:@"防撤回"],
                [DYLiteItem switchItemWithKey:@"chat.autospark" title:@"自动续火花"],
                [DYLiteItem switchItemWithKey:@"comment.copy" title:@"评论复制"],
                [DYLiteItem switchItemWithKey:@"comment.time" title:@"评论精确时间"],
                [DYLiteItem switchItemWithKey:@"live.bag" title:@"福袋提醒"],
                [DYLiteItem switchItemWithKey:@"service.backup" title:@"配置备份"],
                [DYLiteItem switchItemWithKey:@"service.feedback" title:@"反馈建议"],
            ]],
        ];
    });
    return groups;
}

#pragma mark - Glass styling helpers

static CAGradientLayer *DYLiteMakeGradientLayer(void) {
    CAGradientLayer *layer = [CAGradientLayer layer];
    layer.colors = @[
        (id)[UIColor colorWithRed:0.05 green:0.10 blue:0.28 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.10 green:0.25 blue:0.55 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.35 green:0.15 blue:0.55 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.02 green:0.35 blue:0.40 alpha:1.0].CGColor,
    ];
    layer.locations = @[@0.0, @0.38, @0.72, @1.0];
    layer.startPoint = CGPointMake(0.0, 0.0);
    layer.endPoint = CGPointMake(1.0, 1.0);
    return layer;
}

/// Translucent blurred "liquid glass" surface with a bright rim.
static UIVisualEffectView *DYLiteMakeGlassView(CGFloat cornerRadius) {
    UIBlurEffect *blur = nil;
    if (@available(iOS 13.0, *)) {
        blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
    } else {
        blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleDark];
    }
    UIVisualEffectView *view = [[UIVisualEffectView alloc] initWithEffect:blur];
    view.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    view.layer.cornerRadius = cornerRadius;
    view.layer.borderWidth = 1.0;
    view.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.28].CGColor;
    view.clipsToBounds = YES;
    return view;
}

static UITableViewStyle DYLiteTableStyle(void) {
    if (@available(iOS 13.0, *)) return UITableViewStyleInsetGrouped;
    return UITableViewStyleGrouped;
}

static void DYLiteStyleNavigationBar(UIViewController *viewController) {
    UINavigationBar *bar = viewController.navigationController.navigationBar;
    bar.tintColor = [UIColor whiteColor];
    if (@available(iOS 13.0, *)) {
        UINavigationBarAppearance *appearance = [[UINavigationBarAppearance alloc] init];
        [appearance configureWithTransparentBackground];
        appearance.titleTextAttributes = @{NSForegroundColorAttributeName: [UIColor whiteColor]};
        appearance.largeTitleTextAttributes = @{NSForegroundColorAttributeName: [UIColor whiteColor]};
        bar.standardAppearance = appearance;
        bar.scrollEdgeAppearance = appearance;
        bar.compactAppearance = appearance;
    } else {
        [bar setBackgroundImage:[[UIImage alloc] init] forBarMetrics:UIBarMetricsDefault];
        bar.shadowImage = [[UIImage alloc] init];
        bar.titleTextAttributes = @{NSForegroundColorAttributeName: [UIColor whiteColor]};
    }
}

#pragma mark - Glass cell

@interface DYLiteGlassCell : UITableViewCell
@end

@implementation DYLiteGlassCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    // Subtitle style so detailTextLabel exists for group/auth subtitles;
    // registerClass would otherwise create Default-style cells.
    self = [super initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        self.backgroundView = DYLiteMakeGlassView(16.0);
        UIView *selected = [[UIView alloc] init];
        selected.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.20];
        selected.layer.cornerRadius = 16.0;
        selected.layer.borderWidth = 1.0;
        selected.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
        self.selectedBackgroundView = selected;
        self.textLabel.textColor = [UIColor whiteColor];
        self.detailTextLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.65];
        self.tintColor = [UIColor whiteColor];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    // Inset the glass surface vertically so rows read as separate cards.
    CGRect cardFrame = CGRectInset(self.bounds, 0.0, 3.0);
    self.backgroundView.frame = cardFrame;
    self.selectedBackgroundView.frame = cardFrame;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.accessoryView = nil;
    self.accessoryType = UITableViewCellAccessoryNone;
    self.imageView.image = nil;
    self.textLabel.text = nil;
    self.detailTextLabel.text = nil;
    for (UIView *subview in [self.contentView.subviews copy]) {
        if (subview != self.textLabel && subview != self.detailTextLabel &&
            subview != self.imageView) {
            [subview removeFromSuperview];
        }
    }
}

@end

#pragma mark - Group page

@interface DYLiteGroupViewController : UIViewController <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate>
- (instancetype)initWithGroup:(DYLiteGroup *)group;
@end

@interface DYLiteGroupViewController ()
@property (nonatomic, strong) DYLiteGroup *group;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) CAGradientLayer *gradientLayer;
@end

@implementation DYLiteGroupViewController

- (instancetype)initWithGroup:(DYLiteGroup *)group {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _group = group;
        self.title = group.title;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.gradientLayer = DYLiteMakeGradientLayer();
    [self.view.layer insertSublayer:self.gradientLayer atIndex:0];

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:DYLiteTableStyle()];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.backgroundColor = [UIColor clearColor];
    self.tableView.separatorColor = [UIColor colorWithWhite:1.0 alpha:0.12];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.tableView registerClass:[DYLiteGlassCell class] forCellReuseIdentifier:@"DYLiteCell"];
    [self.view addSubview:self.tableView];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    DYLiteStyleNavigationBar(self);
    [self.tableView reloadData];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.gradientLayer.frame = self.view.bounds;
}

#pragma mark Data source

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.group.items.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    DYLiteItem *item = self.group.items[(NSUInteger)indexPath.row];
    switch (item.kind) {
        case DYLiteItemKindSlider: return 82.0;
        case DYLiteItemKindText: return 58.0;
        case DYLiteItemKindSwitch: return 54.0;
    }
    return 54.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    DYLiteItem *item = self.group.items[(NSUInteger)indexPath.row];
    DYLiteGlassCell *cell = [tableView dequeueReusableCellWithIdentifier:@"DYLiteCell"
                                                            forIndexPath:indexPath];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightMedium];

    switch (item.kind) {
        case DYLiteItemKindSwitch: {
            cell.textLabel.text = item.title;
            UISwitch *toggle = [[UISwitch alloc] init];
            toggle.on = DYLBool(item.key, item.defaultBool);
            toggle.onTintColor = [UIColor colorWithRed:0.10 green:0.75 blue:0.65 alpha:1.0];
            toggle.accessibilityIdentifier = item.key;
            [toggle addTarget:self action:@selector(switchChanged:)
             forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
            break;
        }
        case DYLiteItemKindSlider: {
            [self configureSliderCell:cell item:item];
            break;
        }
        case DYLiteItemKindText: {
            [self configureTextCell:cell item:item];
            break;
        }
    }
    return cell;
}

- (NSString *)valueTextForItem:(DYLiteItem *)item value:(double)value {
    if ([item.key isEqualToString:@"visual.alpha"]) {
        return [NSString stringWithFormat:@"%.0f%%", value * 100.0];
    }
    if ([item.key isEqualToString:@"tool.speed"]) {
        return [NSString stringWithFormat:@"%.2fx", value];
    }
    return [NSString stringWithFormat:@"%.2f", value];
}

- (void)configureSliderCell:(DYLiteGlassCell *)cell item:(DYLiteItem *)item {
    cell.textLabel.text = nil;
    double value = DYLDouble(item.key, item.defaultDouble);
    value = MIN(MAX(value, item.minimumValue), item.maximumValue);

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = item.title;
    titleLabel.textColor = [UIColor whiteColor];
    titleLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightMedium];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:titleLabel];

    UILabel *valueLabel = [[UILabel alloc] init];
    valueLabel.text = [self valueTextForItem:item value:value];
    valueLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.75];
    valueLabel.font = [UIFont monospacedDigitSystemFontOfSize:15.0 weight:UIFontWeightRegular];
    valueLabel.textAlignment = NSTextAlignmentRight;
    valueLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:valueLabel];

    UISlider *slider = [[UISlider alloc] init];
    slider.minimumValue = (float)item.minimumValue;
    slider.maximumValue = (float)item.maximumValue;
    slider.value = (float)value;
    slider.minimumTrackTintColor = [UIColor colorWithRed:0.10 green:0.75 blue:0.65 alpha:1.0];
    slider.maximumTrackTintColor = [UIColor colorWithWhite:1.0 alpha:0.30];
    slider.accessibilityIdentifier = item.key;
    slider.translatesAutoresizingMaskIntoConstraints = NO;
    [slider addTarget:self action:@selector(sliderChanged:)
     forControlEvents:UIControlEventValueChanged];
    [cell.contentView addSubview:slider];

    UILayoutGuide *guide = cell.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [titleLabel.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:12.0],
        [titleLabel.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor],
        [valueLabel.topAnchor constraintEqualToAnchor:titleLabel.topAnchor],
        [valueLabel.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor],
        [valueLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:titleLabel.trailingAnchor constant:12.0],
        [slider.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:8.0],
        [slider.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor],
        [slider.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor],
        [slider.bottomAnchor constraintLessThanOrEqualToAnchor:cell.contentView.bottomAnchor constant:-8.0],
    ]];
}

- (void)configureTextCell:(DYLiteGlassCell *)cell item:(DYLiteItem *)item {
    cell.textLabel.text = nil;

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = item.title;
    titleLabel.textColor = [UIColor whiteColor];
    titleLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightMedium];
    [titleLabel setContentHuggingPriority:UILayoutPriorityRequired
                                  forAxis:UILayoutConstraintAxisHorizontal];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:titleLabel];

    UITextField *textField = [[UITextField alloc] init];
    textField.text = DYLString(item.key) ?: @"";
    textField.placeholder = @"输入关键词";
    textField.textColor = [UIColor whiteColor];
    textField.tintColor = [UIColor whiteColor];
    textField.textAlignment = NSTextAlignmentRight;
    textField.font = [UIFont systemFontOfSize:15.0];
    textField.returnKeyType = UIReturnKeyDone;
    textField.autocorrectionType = UITextAutocorrectionTypeNo;
    textField.accessibilityIdentifier = item.key;
    textField.delegate = self;
    textField.translatesAutoresizingMaskIntoConstraints = NO;
    if (@available(iOS 13.0, *)) {
        textField.attributedPlaceholder =
            [[NSAttributedString alloc] initWithString:@"输入关键词"
                                            attributes:@{NSForegroundColorAttributeName:
                                                             [UIColor colorWithWhite:1.0 alpha:0.45]}];
    }
    [textField addTarget:self action:@selector(textFieldChanged:)
        forControlEvents:UIControlEventEditingChanged];
    [cell.contentView addSubview:textField];

    UILayoutGuide *guide = cell.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [titleLabel.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor],
        [titleLabel.centerYAnchor constraintEqualToAnchor:cell.contentView.centerYAnchor],
        [textField.leadingAnchor constraintEqualToAnchor:titleLabel.trailingAnchor constant:16.0],
        [textField.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor],
        [textField.centerYAnchor constraintEqualToAnchor:cell.contentView.centerYAnchor],
    ]];
}

#pragma mark Actions

- (void)switchChanged:(UISwitch *)sender {
    NSString *key = sender.accessibilityIdentifier;
    if (key.length == 0) return;
    DYLSetBool(key, sender.isOn);
    DYLPostSettingsChanged(key);
}

- (void)sliderChanged:(UISlider *)sender {
    NSString *key = sender.accessibilityIdentifier;
    if (key.length == 0) return;
    DYLSetDouble(key, sender.value);
    DYLPostSettingsChanged(key);
    // Refresh the value label in the same cell.
    UIView *view = sender;
    while (view && ![view isKindOfClass:[UITableViewCell class]]) {
        view = view.superview;
    }
    if ([view isKindOfClass:[UITableViewCell class]]) {
        NSIndexPath *indexPath = [self.tableView indexPathForCell:(UITableViewCell *)view];
        if (indexPath) {
            DYLiteItem *item = self.group.items[(NSUInteger)indexPath.row];
            for (UIView *subview in ((UITableViewCell *)view).contentView.subviews) {
                if ([subview isKindOfClass:[UILabel class]] &&
                    ((UILabel *)subview).textAlignment == NSTextAlignmentRight) {
                    ((UILabel *)subview).text = [self valueTextForItem:item value:sender.value];
                }
            }
        }
    }
}

- (void)textFieldChanged:(UITextField *)sender {
    NSString *key = sender.accessibilityIdentifier;
    if (key.length == 0) return;
    DYLSetString(key, sender.text ?: @"");
    DYLPostSettingsChanged(key);
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    DYLiteItem *item = self.group.items[(NSUInteger)indexPath.row];
    if (item.kind == DYLiteItemKindText) {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        for (UIView *subview in cell.contentView.subviews) {
            if ([subview isKindOfClass:[UITextField class]]) {
                [(UITextField *)subview becomeFirstResponder];
            }
        }
    }
}

@end

#pragma mark - Root settings page

@interface DYLiteSettingsViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) CAGradientLayer *gradientLayer;
@property (nonatomic, strong) UIView *heroView;
@property (nonatomic, strong) UILabel *authPillLabel;
@end

@implementation DYLiteSettingsViewController

#pragma mark Presentation

+ (UIViewController *)topmostViewController {
    UIWindow *keyWindow = nil;
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                if (window.isKeyWindow) keyWindow = window;
            }
        }
    }
    if (!keyWindow) {
        for (UIWindow *window in [UIApplication sharedApplication].windows) {
            if (window.windowLevel == UIWindowLevelNormal && !window.hidden) {
                keyWindow = window;
                break;
            }
        }
    }
    UIViewController *top = keyWindow.rootViewController;
    while (top.presentedViewController) {
        top = top.presentedViewController;
    }
    if ([top isKindOfClass:[UINavigationController class]]) {
        top = ((UINavigationController *)top).visibleViewController ?: top;
    } else if ([top isKindOfClass:[UITabBarController class]]) {
        top = ((UITabBarController *)top).selectedViewController ?: top;
        if ([top isKindOfClass:[UINavigationController class]]) {
            top = ((UINavigationController *)top).visibleViewController ?: top;
        }
    }
    return top;
}

+ (void)present {
    [self presentFromViewController:nil];
}

+ (void)presentFromViewController:(UIViewController *)presenter {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *host = presenter ?: [self topmostViewController];
        if (!host) return;
        if ([host isKindOfClass:[DYLiteSettingsViewController class]] ||
            [host isKindOfClass:[DYLiteGroupViewController class]]) {
            return; // Already on screen.
        }
        DYLiteSettingsViewController *root = [[DYLiteSettingsViewController alloc] init];
        UINavigationController *nav =
            [[UINavigationController alloc] initWithRootViewController:root];
        nav.modalPresentationStyle = UIModalPresentationFullScreen;
        [host presentViewController:nav animated:YES completion:nil];
    });
}

#pragma mark Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"DYLite";
    self.gradientLayer = DYLiteMakeGradientLayer();
    [self.view.layer insertSublayer:self.gradientLayer atIndex:0];

    UIBarButtonItem *closeItem = nil;
    if (@available(iOS 13.0, *)) {
        closeItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"xmark.circle.fill"]
                                                     style:UIBarButtonItemStylePlain
                                                    target:self
                                                    action:@selector(closeTapped)];
    } else {
        closeItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                                  target:self
                                                                  action:@selector(closeTapped)];
    }
    self.navigationItem.rightBarButtonItem = closeItem;

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:DYLiteTableStyle()];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.backgroundColor = [UIColor clearColor];
    self.tableView.separatorColor = [UIColor colorWithWhite:1.0 alpha:0.12];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.tableView registerClass:[DYLiteGlassCell class] forCellReuseIdentifier:@"DYLiteCell"];
    [self.view addSubview:self.tableView];

    self.heroView = [self makeHeroView];
    self.tableView.tableHeaderView = self.heroView;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    DYLiteStyleNavigationBar(self);
    [self refreshAuthUI];
    [self.tableView reloadData];
    // Throttled inside DYLiteAuth; installs features once authorized.
    __weak typeof(self) weakSelf = self;
    [DYLiteAuth checkWithCompletion:^(BOOL authorized) {
        if (authorized) DYLInstallFeatures();
        [weakSelf refreshAuthUI];
        [weakSelf.tableView reloadData];
    }];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.gradientLayer.frame = self.view.bounds;
    CGFloat width = CGRectGetWidth(self.tableView.bounds);
    if (width > 0 && fabs(CGRectGetWidth(self.heroView.frame) - width) > 0.5) {
        self.heroView.frame = CGRectMake(0.0, 0.0, width, 176.0);
        self.tableView.tableHeaderView = self.heroView;
    }
}

- (void)closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark Hero card

- (UIView *)makeHeroView {
    UIView *container = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 320.0, 176.0)];
    container.backgroundColor = [UIColor clearColor];

    UIVisualEffectView *card = DYLiteMakeGlassView(24.0);
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:card];
    [NSLayoutConstraint activateConstraints:@[
        [card.topAnchor constraintEqualToAnchor:container.topAnchor constant:12.0],
        [card.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:16.0],
        [card.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-16.0],
        [card.bottomAnchor constraintEqualToAnchor:container.bottomAnchor constant:-8.0],
    ]];

    UIView *content = card.contentView;

    UILabel *avatar = [[UILabel alloc] init];
    avatar.text = @"不";
    avatar.textAlignment = NSTextAlignmentCenter;
    avatar.textColor = [UIColor whiteColor];
    avatar.font = [UIFont systemFontOfSize:28.0 weight:UIFontWeightBold];
    avatar.backgroundColor = [UIColor colorWithRed:0.10 green:0.65 blue:0.60 alpha:0.85];
    avatar.layer.cornerRadius = 32.0;
    avatar.layer.borderWidth = 1.5;
    avatar.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.55].CGColor;
    avatar.clipsToBounds = YES;
    avatar.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:avatar];

    UILabel *nameLabel = [[UILabel alloc] init];
    nameLabel.text = @"不吃香菜";
    nameLabel.textColor = [UIColor whiteColor];
    nameLabel.font = [UIFont systemFontOfSize:22.0 weight:UIFontWeightBold];
    nameLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:nameLabel];

    UILabel *idLabel = [[UILabel alloc] init];
    idLabel.text = @"抖音号 SwoonLT";
    idLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.72];
    idLabel.font = [UIFont systemFontOfSize:14.0];
    idLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:idLabel];

    UILabel *pill = [[UILabel alloc] init];
    pill.textAlignment = NSTextAlignmentCenter;
    pill.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    pill.textColor = [UIColor whiteColor];
    pill.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.18];
    pill.layer.cornerRadius = 13.0;
    pill.layer.borderWidth = 1.0;
    pill.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
    pill.clipsToBounds = YES;
    pill.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:pill];
    self.authPillLabel = pill;

    [NSLayoutConstraint activateConstraints:@[
        [avatar.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:18.0],
        [avatar.topAnchor constraintEqualToAnchor:content.topAnchor constant:20.0],
        [avatar.widthAnchor constraintEqualToConstant:64.0],
        [avatar.heightAnchor constraintEqualToConstant:64.0],
        [nameLabel.leadingAnchor constraintEqualToAnchor:avatar.trailingAnchor constant:14.0],
        [nameLabel.topAnchor constraintEqualToAnchor:avatar.topAnchor constant:6.0],
        [nameLabel.trailingAnchor constraintLessThanOrEqualToAnchor:content.trailingAnchor constant:-16.0],
        [idLabel.leadingAnchor constraintEqualToAnchor:nameLabel.leadingAnchor],
        [idLabel.topAnchor constraintEqualToAnchor:nameLabel.bottomAnchor constant:4.0],
        [pill.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:18.0],
        [pill.topAnchor constraintEqualToAnchor:avatar.bottomAnchor constant:16.0],
        [pill.heightAnchor constraintEqualToConstant:26.0],
        [pill.widthAnchor constraintGreaterThanOrEqualToConstant:150.0],
        [pill.bottomAnchor constraintLessThanOrEqualToAnchor:content.bottomAnchor constant:-16.0],
    ]];

    [self refreshAuthUI];
    return container;
}

- (void)refreshAuthUI {
    BOOL authorized = [DYLiteAuth isAuthorized];
    self.authPillLabel.text = authorized ? @"  已授权 · 已关注作者  " : @"  未授权 · 关注作者解锁  ";
    self.authPillLabel.backgroundColor = authorized
        ? [UIColor colorWithRed:0.10 green:0.70 blue:0.45 alpha:0.55]
        : [UIColor colorWithRed:0.85 green:0.45 blue:0.15 alpha:0.55];
}

#pragma mark Data source

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2; // Groups, then authorization.
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return (NSInteger)DYLiteAllGroups().count;
    return 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"功能分组" : @"授权";
}

- (void)tableView:(UITableView *)tableView
    willDisplayHeaderView:(UIView *)view forSection:(NSInteger)section {
    if ([view isKindOfClass:[UITableViewHeaderFooterView class]]) {
        ((UITableViewHeaderFooterView *)view).textLabel.textColor =
            [UIColor colorWithWhite:1.0 alpha:0.75];
    }
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == 0 ? 62.0 : 58.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    DYLiteGlassCell *cell = [tableView dequeueReusableCellWithIdentifier:@"DYLiteCell"
                                                            forIndexPath:indexPath];
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.textLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightSemibold];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:13.0];

    if (indexPath.section == 0) {
        DYLiteGroup *group = DYLiteAllGroups()[(NSUInteger)indexPath.row];
        cell.textLabel.text = group.title;
        cell.detailTextLabel.text = group.subtitle;
        if (@available(iOS 13.0, *)) {
            cell.imageView.image = [UIImage systemImageNamed:group.symbolName];
            cell.imageView.tintColor = [UIColor whiteColor];
        }
    } else {
        BOOL authorized = [DYLiteAuth isAuthorized];
        cell.textLabel.text = [DYLiteAuth authRowTitle];
        cell.detailTextLabel.text = authorized
            ? @"全部功能已解锁 · 点击重新校验"
            : @"点击关注作者，解锁全部功能";
        if (@available(iOS 13.0, *)) {
            cell.imageView.image = [UIImage systemImageNamed:
                authorized ? @"checkmark.shield.fill" : @"person.badge.plus"];
            cell.imageView.tintColor = [UIColor whiteColor];
        }
    }
    return cell;
}

#pragma mark Delegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        DYLiteGroup *group = DYLiteAllGroups()[(NSUInteger)indexPath.row];
        DYLiteGroupViewController *page = [[DYLiteGroupViewController alloc] initWithGroup:group];
        [self.navigationController pushViewController:page animated:YES];
        return;
    }
    [self authRowTapped];
}

- (void)authRowTapped {
    __weak typeof(self) weakSelf = self;
    if ([DYLiteAuth isAuthorized]) {
        [DYLiteAuth checkWithCompletion:^(BOOL authorized) {
            if (authorized) DYLInstallFeatures();
            [weakSelf refreshAuthUI];
            [weakSelf.tableView reloadData];
        }];
        return;
    }
    // Explicit user tap: follow the author through the host service.
    [DYLiteAuth followAuthorWithCompletion:^(BOOL success, NSError *error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (success) DYLInstallFeatures();
        [strongSelf refreshAuthUI];
        [strongSelf.tableView reloadData];
        NSString *message = success
            ? @"已关注作者，全部功能已解锁。"
            : (error.localizedDescription ?: @"关注失败，请稍后重试。");
        UIAlertController *alert =
            [UIAlertController alertControllerWithTitle:success ? @"授权成功" : @"授权未完成"
                                                message:message
                                         preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"好"
                                                  style:UIAlertActionStyleDefault
                                                handler:nil]];
        [strongSelf presentViewController:alert animated:YES completion:nil];
    }];
}

@end
