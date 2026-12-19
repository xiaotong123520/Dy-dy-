#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "Core/DYLicenseManager.h"

static const void *kDYNextEntryButtonKey = &kDYNextEntryButtonKey;

@interface DYNextInAppSettingsController : UIViewController
@end

@implementation DYNextInAppSettingsController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"DYNext";
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];

    UITableView *table = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:table];

    // Build a compact, native settings screen without relying on Douyin's private cell models.
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 92)];
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(20, 18, header.bounds.size.width - 40, 28)];
    title.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    title.text = @"DYNext";
    title.font = [UIFont boldSystemFontOfSize:24];
    [header addSubview:title];
    UILabel *subtitle = [[UILabel alloc] initWithFrame:CGRectMake(20, 50, header.bounds.size.width - 40, 22)];
    subtitle.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    subtitle.text = @"抖音体验增强 · 本地设置";
    subtitle.font = [UIFont systemFontOfSize:13];
    subtitle.textColor = UIColor.secondaryLabelColor;
    [header addSubview:subtitle];
    table.tableHeaderView = header;

    // Use a dedicated table data source retained by the controller.
    objc_setAssociatedObject(self, @selector(tableView:numberOfRowsInSection:), table, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    table.dataSource = (id<UITableViewDataSource>)self;
    table.delegate = (id<UITableViewDelegate>)self;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return section == 0 ? 2 : 1; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"功能" : @"设备授权";
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *reuse = @"DYNextSettingCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuse];
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    if (indexPath.section == 0 && indexPath.row == 0) {
        cell.textLabel.text = @"启用 DYNext";
        UISwitch *toggle = [UISwitch new];
        NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:@"com.luotong.dynext"];
        toggle.on = [defaults objectForKey:@"com.luotong.dynext.enabled"] ? [defaults boolForKey:@"com.luotong.dynext.enabled"] : YES;
        [toggle addTarget:self action:@selector(toggleChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
    } else if (indexPath.section == 0) {
        cell.textLabel.text = @"版本信息";
        cell.detailTextLabel.text = @"DYNext 0.4.x";
        cell.accessoryType = UITableViewCellAccessoryNone;
    } else {
        cell.textLabel.text = @"授权状态";
        cell.detailTextLabel.text = [[DYLicenseManager shared] statusText] ?: @"暂不可用";
        cell.detailTextLabel.numberOfLines = 0;
    }
    return cell;
}
- (void)toggleChanged:(UISwitch *)sender {
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:@"com.luotong.dynext"];
    [defaults setBool:sender.isOn forKey:@"com.luotong.dynext.enabled"];
}
@end

static UIViewController *DYNextTopController(UIViewController *controller) {
    UIViewController *top = controller;
    while (top.presentedViewController) top = top.presentedViewController;
    if ([top isKindOfClass:UINavigationController.class]) {
        return DYNextTopController(((UINavigationController *)top).topViewController);
    }
    return top;
}

static void DYNextOpenSettings(UIButton *sender) {
    UIViewController *owner = objc_getAssociatedObject(sender, kDYNextEntryButtonKey);
    if (!owner || !owner.view.window) return;
    UIViewController *top = DYNextTopController(owner);
    if ([top isKindOfClass:DYNextInAppSettingsController.class]) return;
    DYNextInAppSettingsController *settings = [DYNextInAppSettingsController new];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:settings];
    navigation.modalPresentationStyle = UIModalPresentationPageSheet;
    [top presentViewController:navigation animated:YES completion:nil];
}

static void DYNextInstallEntry(UIViewController *controller) {
    if (!controller.isViewLoaded || !controller.view.window) return;
    UIButton *button = objc_getAssociatedObject(controller, kDYNextEntryButtonKey);
    if (button && button.superview == controller.view) return;

    button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    button.layer.cornerRadius = 12.0;
    button.layer.borderWidth = 0.5;
    button.layer.borderColor = [UIColor.separatorColor CGColor];
    [button setTitle:@"DYNext 设置  ›" forState:UIControlStateNormal];
    [button setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    [button addTarget:nil action:nil forControlEvents:UIControlEventTouchUpInside];
    objc_setAssociatedObject(button, kDYNextEntryButtonKey, controller, OBJC_ASSOCIATION_ASSIGN);
    [button addTarget:nil action:@selector(DYNextUnused:) forControlEvents:UIControlEventTouchUpInside];
    [controller.view addSubview:button];
    [NSLayoutConstraint activateConstraints:@[
        [button.leadingAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.leadingAnchor constant:20],
        [button.trailingAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.trailingAnchor constant:-20],
        [button.bottomAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.bottomAnchor constant:-12],
        [button.heightAnchor constraintEqualToConstant:48]
    ]];
    [button addTarget:controller action:@selector(DYNextUnused:) forControlEvents:UIControlEventTouchUpInside];
    // A retained target object avoids depending on a private app action.
    [button removeTarget:controller action:@selector(DYNextUnused:) forControlEvents:UIControlEventTouchUpInside];
    [button addTarget:NSObject.new action:@selector(DYNextUnused:) forControlEvents:UIControlEventTouchUpInside];
    // Use a block-backed UIControl target with a strong association.
    id target = [DYNextButtonTarget new];
    objc_setAssociatedObject(button, "DYNextButtonTarget", target, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [button addTarget:target action:@selector(open:) forControlEvents:UIControlEventTouchUpInside];
    objc_setAssociatedObject(controller, kDYNextEntryButtonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@interface DYNextButtonTarget : NSObject
- (void)open:(UIButton *)sender;
@end
@implementation DYNextButtonTarget
- (void)open:(UIButton *)sender { DYNextOpenSettings(sender); }
@end

static void (*DYNextOriginalViewDidAppear)(id, SEL, BOOL);
static void DYNextViewDidAppear(id self, SEL selector, BOOL animated) {
    if (DYNextOriginalViewDidAppear) DYNextOriginalViewDidAppear(self, selector, animated);
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([NSStringFromClass([self class]) containsString:@"AWESettingBaseViewController"]) {
            DYNextInstallEntry((UIViewController *)self);
        }
    });
}

%ctor {
    @autoreleasepool {
        if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.ss.iphone.ugc.Aweme"]) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            Class cls = NSClassFromString(@"AWESettingBaseViewController");
            if (!cls) return;
            SEL selector = @selector(viewDidAppear:);
            Method method = class_getInstanceMethod(cls, selector);
            if (!method) return;
            DYNextOriginalViewDidAppear = (void (*)(id, SEL, BOOL))method_getImplementation(method);
            method_setImplementation(method, (IMP)DYNextViewDidAppear);
        });
    }
}
