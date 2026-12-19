#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "../Core/DYLicenseManager.h"

static const void *kDYNextEntryButtonKey = &kDYNextEntryButtonKey;
static const void *kDYNextEntryOwnerKey = &kDYNextEntryOwnerKey;

@interface DYNextInAppSettingsController : UIViewController <UITableViewDataSource, UITableViewDelegate>
@end

@interface DYNextButtonTarget : NSObject
- (void)open:(UIButton *)sender;
@end

@implementation DYNextInAppSettingsController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"DYNext";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;

    UITableView *table = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    table.dataSource = self;
    table.delegate = self;
    [self.view addSubview:table];

    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 84)];
    UILabel *heading = [[UILabel alloc] initWithFrame:CGRectMake(20, 14, header.bounds.size.width - 40, 30)];
    heading.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    heading.text = @"DYNext";
    heading.font = [UIFont boldSystemFontOfSize:25];
    [header addSubview:heading];
    UILabel *subtitle = [[UILabel alloc] initWithFrame:CGRectMake(20, 48, header.bounds.size.width - 40, 20)];
    subtitle.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    subtitle.text = @"抖音体验增强 · 本地设置";
    subtitle.font = [UIFont systemFontOfSize:13];
    subtitle.textColor = UIColor.secondaryLabelColor;
    [header addSubview:subtitle];
    table.tableHeaderView = header;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return section == 0 ? 2 : 1; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"功能" : @"设备授权";
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"DYNextSettingCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:identifier];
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

@implementation DYNextButtonTarget
- (void)open:(UIButton *)sender {
    UIViewController *owner = objc_getAssociatedObject(sender, kDYNextEntryOwnerKey);
    if (!owner || !owner.view.window) return;
    UIViewController *top = owner;
    while (top.presentedViewController) top = top.presentedViewController;
    if ([top isKindOfClass:UINavigationController.class]) top = ((UINavigationController *)top).topViewController;
    DYNextInAppSettingsController *settings = [DYNextInAppSettingsController new];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:settings];
    navigation.modalPresentationStyle = UIModalPresentationPageSheet;
    [top presentViewController:navigation animated:YES completion:nil];
}
@end

static void DYNextInstallEntry(UIViewController *controller) {
    if (!controller.isViewLoaded || !controller.view.window) return;
    UIButton *button = objc_getAssociatedObject(controller, kDYNextEntryButtonKey);
    if (button && button.superview == controller.view) return;

    button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    button.layer.cornerRadius = 12.0;
    button.layer.borderWidth = 0.5;
    button.layer.borderColor = UIColor.separatorColor.CGColor;
    [button setTitle:@"DYNext 设置  ›" forState:UIControlStateNormal];
    [button setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];

    DYNextButtonTarget *target = [DYNextButtonTarget new];
    objc_setAssociatedObject(button, "DYNextButtonTarget", target, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(button, kDYNextEntryOwnerKey, controller, OBJC_ASSOCIATION_ASSIGN);
    [button addTarget:target action:@selector(open:) forControlEvents:UIControlEventTouchUpInside];
    [controller.view addSubview:button];
    [NSLayoutConstraint activateConstraints:@[
        [button.leadingAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.leadingAnchor constant:20],
        [button.trailingAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.trailingAnchor constant:-20],
        [button.bottomAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.bottomAnchor constant:-12],
        [button.heightAnchor constraintEqualToConstant:48]
    ]];
    objc_setAssociatedObject(controller, kDYNextEntryButtonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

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
            IMP original = method_getImplementation(method);
            const char *types = method_getTypeEncoding(method);
            unsigned int count = 0;
            Method *ownMethods = class_copyMethodList(cls, &count);
            BOOL ownsSelector = NO;
            for (unsigned int i = 0; i < count; i++) {
                if (method_getName(ownMethods[i]) == selector) { ownsSelector = YES; break; }
            }
            free(ownMethods);
            DYNextOriginalViewDidAppear = (void (*)(id, SEL, BOOL))original;
            if (ownsSelector) {
                method_setImplementation(method, (IMP)DYNextViewDidAppear);
            } else {
                class_addMethod(cls, selector, (IMP)DYNextViewDidAppear, types);
            }
        });
    }
}
