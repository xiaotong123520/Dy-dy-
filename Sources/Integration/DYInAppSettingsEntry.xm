#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "../Core/DYLicenseManager.h"
#import "../UI/DYNextDisclaimerController.h"

static const void *kDYNextEntryKey = &kDYNextEntryKey;
static const void *kDYNextOwnerKey = &kDYNextOwnerKey;
static const void *kDYNextTargetKey = &kDYNextTargetKey;
static NSMutableDictionary<NSString *, NSValue *> *gDYNextOriginalIMPs;

static NSValue *DYNextValueForIMP(IMP implementation) {
    return [NSValue value:&implementation withObjCType:@encode(IMP)];
}

static IMP DYNextIMPFromValue(NSValue *value) {
    IMP implementation = NULL;
    if (value) [value getValue:&implementation];
    return implementation;
}

@interface DYNextInAppSettingsController : UIViewController <UITableViewDataSource, UITableViewDelegate>
@end

@interface DYNextEntryTarget : NSObject
- (void)open:(id)sender;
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
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 82)];
    UILabel *heading = [[UILabel alloc] initWithFrame:CGRectMake(20, 12, header.bounds.size.width - 40, 30)];
    heading.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    heading.text = @"DYNext";
    heading.font = [UIFont boldSystemFontOfSize:25];
    [header addSubview:heading];
    UILabel *subtitle = [[UILabel alloc] initWithFrame:CGRectMake(20, 46, header.bounds.size.width - 40, 20)];
    subtitle.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    subtitle.text = @"抖音体验增强";
    subtitle.font = [UIFont systemFontOfSize:13];
    subtitle.textColor = UIColor.secondaryLabelColor;
    [header addSubview:subtitle];
    table.tableHeaderView = header;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return section == 0 ? 3 : 1; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"功能" : @"授权";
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
        toggle.on = [defaults boolForKey:@"com.luotong.dynext.disclaimer.accepted"] && [defaults boolForKey:@"com.luotong.dynext.enabled"];
        [toggle addTarget:self action:@selector(toggleChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
    } else if (indexPath.section == 0 && indexPath.row == 1) {
        cell.textLabel.text = @"版本信息";
        cell.detailTextLabel.text = @"DYNext 0.4.x";
    } else if (indexPath.section == 0) {
        cell.textLabel.text = @"功能使用须知";
        cell.detailTextLabel.text = @"查看功能范围与免责声明";
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    } else {
        cell.textLabel.text = @"关注作者授权";
        cell.detailTextLabel.text = @"关注状态验证模块待接入";
        cell.detailTextLabel.numberOfLines = 0;
    }
    return cell;
}
- (void)toggleChanged:(UISwitch *)sender {
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:@"com.luotong.dynext"];
    if (!sender.isOn) {
        [defaults setBool:NO forKey:@"com.luotong.dynext.enabled"];
        return;
    }
    if ([defaults boolForKey:@"com.luotong.dynext.disclaimer.accepted"]) {
        [defaults setBool:YES forKey:@"com.luotong.dynext.enabled"];
        return;
    }
    sender.on = NO;
    DYNextDisclaimerController *controller = [DYNextDisclaimerController new];
    __weak DYNextDisclaimerController *weakController = controller;
    controller.completion = ^(BOOL accepted) {
        [weakController dismissViewControllerAnimated:YES completion:^{
            if (!accepted) return;
            [defaults setBool:YES forKey:@"com.luotong.dynext.disclaimer.accepted"];
            [defaults setBool:YES forKey:@"com.luotong.dynext.enabled"];
            sender.on = YES;
        }];
    };
    controller.modalPresentationStyle = UIModalPresentationOverFullScreen;
    controller.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    [self presentViewController:controller animated:YES completion:nil];
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 0 || indexPath.row != 2) return;
    DYNextDisclaimerController *controller = [DYNextDisclaimerController new];
    __weak DYNextDisclaimerController *weakController = controller;
    __weak typeof(self) weakSelf = self;
    controller.completion = ^(BOOL accepted) {
        [weakController dismissViewControllerAnimated:YES completion:^{
            if (!accepted) return;
            NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:@"com.luotong.dynext"];
            [defaults setBool:YES forKey:@"com.luotong.dynext.disclaimer.accepted"];
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"已确认" message:@"已记录本机免责声明确认。" preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
            [weakSelf presentViewController:alert animated:YES completion:nil];
        }];
    };
    controller.modalPresentationStyle = UIModalPresentationOverFullScreen;
    controller.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    [self presentViewController:controller animated:YES completion:nil];
}
@end

@implementation DYNextEntryTarget
- (void)open:(id)sender {
    UIViewController *owner = objc_getAssociatedObject(sender, kDYNextOwnerKey);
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

static UITableView *DYNextFindTable(UIView *view) {
    if ([view isKindOfClass:UITableView.class]) return (UITableView *)view;
    for (UIView *child in view.subviews) {
        UITableView *found = DYNextFindTable(child);
        if (found) return found;
    }
    return nil;
}

static void DYNextInstallEntry(UIViewController *controller) {
    if (!controller.isViewLoaded || !controller.view.window) return;
    UIView *existing = objc_getAssociatedObject(controller, kDYNextEntryKey);
    if (existing && existing.superview) return;

    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.frame = CGRectMake(0, 0, 320, 56);
    button.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    button.layer.cornerRadius = 10;
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    button.contentEdgeInsets = UIEdgeInsetsMake(0, 16, 0, 16);
    [button setTitle:@"DYNext                                      ›" forState:UIControlStateNormal];
    [button setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightRegular];

    DYNextEntryTarget *target = [DYNextEntryTarget new];
    objc_setAssociatedObject(button, kDYNextTargetKey, target, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(button, kDYNextOwnerKey, controller, OBJC_ASSOCIATION_ASSIGN);
    [button addTarget:target action:@selector(open:) forControlEvents:UIControlEventTouchUpInside];

    UITableView *table = DYNextFindTable(controller.view);
    if (table) {
        CGFloat width = MAX(table.bounds.size.width - 32, 240);
        UIView *footer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, table.bounds.size.width, 72)];
        button.frame = CGRectMake(16, 8, width, 56);
        button.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [footer addSubview:button];
        table.tableFooterView = footer;
        objc_setAssociatedObject(controller, kDYNextEntryKey, footer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else {
        button.translatesAutoresizingMaskIntoConstraints = NO;
        [controller.view addSubview:button];
        [NSLayoutConstraint activateConstraints:@[
            [button.leadingAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.leadingAnchor constant:16],
            [button.trailingAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.trailingAnchor constant:-16],
            [button.bottomAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.bottomAnchor constant:-12],
            [button.heightAnchor constraintEqualToConstant:56]
        ]];
        [controller.view bringSubviewToFront:button];
        objc_setAssociatedObject(controller, kDYNextEntryKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static BOOL DYNextViewContainsPluginSettingsMarkers(UIView *view) {
    if (!view) return NO;
    if ([view isKindOfClass:UILabel.class]) {
        NSString *value = ((UILabel *)view).text ?: @"";
        if ([value localizedCaseInsensitiveContainsString:@"DY778"] ||
            [value localizedCaseInsensitiveContainsString:@"DYins"] ||
            [value localizedCaseInsensitiveContainsString:@"插件收纳"] ||
            [value localizedCaseInsensitiveContainsString:@"抖音助手"]) return YES;
    }
    if ([view isKindOfClass:UIButton.class]) {
        NSString *value = ((UIButton *)view).currentTitle ?: @"";
        if ([value localizedCaseInsensitiveContainsString:@"DY778"] ||
            [value localizedCaseInsensitiveContainsString:@"DYins"] ||
            [value localizedCaseInsensitiveContainsString:@"插件收纳"] ||
            [value localizedCaseInsensitiveContainsString:@"抖音助手"]) return YES;
    }
    for (UIView *child in view.subviews) {
        if (DYNextViewContainsPluginSettingsMarkers(child)) return YES;
    }
    return NO;
}

static void DYNextViewDidAppear(id self, SEL selector, BOOL animated) {
    Class cls = object_getClass(self);
    // A hooked superclass may be inherited by a runtime subclass. Resolve the
    // original IMP through the class hierarchy so the app's original lifecycle
    // implementation is never skipped.
    IMP original = NULL;
    for (Class current = cls; current && !original; current = class_getSuperclass(current)) {
        original = DYNextIMPFromValue(gDYNextOriginalIMPs[NSStringFromClass(current)]);
    }
    if (original) ((void (*)(id, SEL, BOOL))original)(self, selector, animated);
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *controller = (UIViewController *)self;
        BOOL isSettingsController = NO;
        for (Class current = object_getClass(controller);
             current && current != UIViewController.class;
             current = class_getSuperclass(current)) {
            NSString *className = NSStringFromClass(current);
            if ([className hasPrefix:@"AWESetting"] ||
                [className localizedCaseInsensitiveContainsString:@"Setting"]) {
                isSettingsController = YES;
                break;
            }
        }
        // Do not depend on third-party plugin labels being present: on some
        // Douyin versions the settings screen contains no known marker text.
        if (controller.isViewLoaded &&
            (isSettingsController || DYNextViewContainsPluginSettingsMarkers(controller.view))) {
            DYNextInstallEntry(controller);
        }
    });
}

static BOOL DYNextIsViewControllerClass(Class cls) {
    for (Class current = cls; current; current = class_getSuperclass(current)) {
        if (current == UIViewController.class) return YES;
    }
    return NO;
}

static void DYNextHookSettingsControllers(void) {
    int count = objc_getClassList(NULL, 0);
    if (count <= 0) return;
    Class *classes = (__unsafe_unretained Class *)calloc((size_t)count, sizeof(Class));
    count = objc_getClassList(classes, count);
    SEL selector = @selector(viewDidAppear:);
    for (int i = 0; i < count; i++) {
        Class cls = classes[i];
        if (!DYNextIsViewControllerClass(cls)) continue;
        Method method = class_getInstanceMethod(cls, selector);
        if (!method) continue;
        IMP current = method_getImplementation(method);
        if (current == (IMP)DYNextViewDidAppear) continue;
        unsigned int ownCount = 0;
        Method *ownMethods = class_copyMethodList(cls, &ownCount);
        BOOL owns = NO;
        for (unsigned int j = 0; j < ownCount; j++) {
            if (method_getName(ownMethods[j]) == selector) { owns = YES; break; }
        }
        free(ownMethods);
        // Only hook classes that implement viewDidAppear themselves. Inherited
        // implementations already pass through the hooked superclass; adding
        // another override here could chain the replacement IMP into itself.
        if (!owns) continue;
        method_setImplementation(method, (IMP)DYNextViewDidAppear);
        if (current) gDYNextOriginalIMPs[NSStringFromClass(cls)] = DYNextValueForIMP(current);
    }
    free(classes);
}

%ctor {
    @autoreleasepool {
        if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.ss.iphone.ugc.Aweme"]) return;
        gDYNextOriginalIMPs = [NSMutableDictionary new];
        dispatch_async(dispatch_get_main_queue(), ^{
            DYNextHookSettingsControllers();
            Class base = NSClassFromString(@"AWESettingBaseViewController");
            if (base && DYNextIsViewControllerClass(base)) {
                Method method = class_getInstanceMethod(base, @selector(viewDidAppear:));
                if (method && method_getImplementation(method) != (IMP)DYNextViewDidAppear) {
                    IMP original = method_getImplementation(method);
                    gDYNextOriginalIMPs[NSStringFromClass(base)] = DYNextValueForIMP(original);
                    method_setImplementation(method, (IMP)DYNextViewDidAppear);
                }
            }
        });
    }
}