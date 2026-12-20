#import <UIKit/UIKit.h>
#import "DYFollowAuth.h"
#import "DYExtraTools.h"
#import <objc/runtime.h>
#import <string.h>
#import "../Core/DYLicenseManager.h"
#import "../UI/DYNextDisclaimerController.h"

static const void *kDYNextEntryKey = &kDYNextEntryKey;
static const void *kDYNextOwnerKey = &kDYNextOwnerKey;
static const void *kDYNextTargetKey = &kDYNextTargetKey;
static NSMutableDictionary<NSString *, NSValue *> *gDYNextOriginalIMPs;

@interface DYNextInAppSettingsController : UIViewController <UITableViewDataSource, UITableViewDelegate>
@end

@interface DYNextEntryTarget : NSObject
- (void)open:(id)sender;
@end

static void DYNextPresentSettings(UIViewController *source);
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

// Feature settings UI comes from the ported DY778 modules
// (DY778SettingsController); fall back to the DYNext skeleton page if the
// symbol is unavailable.
extern "C" UIViewController *DY778SettingsController(void) __attribute__((weak_import));
static UIViewController *DYNextFeatureSettingsController(void) {
    [DYFollowAuth verifyWithCompletion:nil];
    if (![DYFollowAuth isAuthorized]) return [DYFollowAuth authViewController];
    return [DYExtraTools homeViewController];
    return [DYNextInAppSettingsController new];
}

@implementation DYNextEntryTarget
- (void)open:(id)sender {
    UIViewController *owner = objc_getAssociatedObject(sender, kDYNextOwnerKey);
    if (!owner || !owner.view.window) { DYNextPresentSettings(nil); return; }
    UIViewController *top = owner;
    while (top.presentedViewController) top = top.presentedViewController;
    if ([top isKindOfClass:UINavigationController.class]) top = ((UINavigationController *)top).topViewController;
    UIViewController *settings = DYNextFeatureSettingsController();
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:settings];
    navigation.modalPresentationStyle = UIModalPresentationPageSheet;
    [top presentViewController:navigation animated:YES completion:nil];
}
@end

static id DYNextRead(id object, NSString *key) {
    @try { return [object valueForKey:key]; }
    @catch (__unused NSException *exception) { return nil; }
}

static BOOL DYNextWrite(id object, NSString *key, id value) {
    if (!object || !key.length) return NO;
    @try { [object setValue:value forKey:key]; return YES; }
    @catch (__unused NSException *exception) { return NO; }
}

static IMP gDYNextOriginalSections = NULL;
static void DYNextPresentSettings(UIViewController *source);

static void DYNextPresentSettings(UIViewController *source) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ DYNextPresentSettings(source); });
        return;
    }
    UIViewController *top = source;
    if (!top || !top.viewIfLoaded.window) {
        for (UIWindowScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class] ||
                scene.activationState != UISceneActivationStateForegroundActive) continue;
            for (UIWindow *window in scene.windows) {
                if (window.isKeyWindow) { top = window.rootViewController; break; }
            }
            if (top) break;
        }
    }
    while (top.presentedViewController) top = top.presentedViewController;
    if ([top isKindOfClass:UINavigationController.class])
        top = ((UINavigationController *)top).topViewController;
    if (!top || [top isKindOfClass:DYNextInAppSettingsController.class]) return;

    UINavigationController *navigation =
        [[UINavigationController alloc] initWithRootViewController:DYNextFeatureSettingsController()];
    navigation.modalPresentationStyle = UIModalPresentationPageSheet;
    [top presentViewController:navigation animated:YES completion:nil];
}

// Preserve DYNext's row when DPOHarvester (used by plugin settings aggregators)
// collects the host settings list. This mirrors the guarded integration used by
// DY778 and is a no-op when DPOHarvester or its expected selectors are absent.
static char DYNextStorageType(const char *type) {
    while (type && *type && strchr("rnNoORV", *type)) type++;
    return type ? *type : 0;
}

static IMP DYNextStorageMethod(Class cls, SEL selector, char result, const char *arguments) {
    Method method = class_getClassMethod(cls, selector);
    if (!method) return NULL;
    NSMethodSignature *signature = [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    char actual = DYNextStorageType(signature.methodReturnType);
    if (result == 'B' ? (actual != 'B' && actual != 'c') : actual != result) return NULL;
    if (signature.numberOfArguments != strlen(arguments) + 2) return NULL;
    for (NSUInteger i = 0; arguments[i]; i++) {
        actual = DYNextStorageType([signature getArgumentTypeAtIndex:i + 2]);
        if (arguments[i] == 'B' ? (actual != 'B' && actual != 'c') : actual != arguments[i]) return NULL;
    }
    return method_getImplementation(method);
}

static BOOL DYNextStorageContains(NSArray *sections, NSString *identifier) {
    for (id section in sections) {
        id items = DYNextRead(section, @"itemArray");
        if (![items isKindOfClass:NSArray.class]) continue;
        for (id item in items) {
            if ([DYNextRead(item, @"identifier") isEqual:identifier]) return YES;
        }
    }
    return NO;
}

static NSArray *DYNextStorageSections(id viewModel, NSArray *sections) {
    if (!NSThread.isMainThread || !viewModel || ![sections isKindOfClass:NSArray.class]) return sections;
    Class harvester = NSClassFromString(@"DPOHarvester");
    if (!harvester || !DYNextStorageContains(sections, @"DYNext.Settings")) return sections;

    IMP process = DYNextStorageMethod(harvester, NSSelectorFromString(@"handleMainViewModel:sections:"), '@', "@@");
    IMP known = DYNextStorageMethod(harvester, NSSelectorFromString(@"isCollectedIdentifier:"), 'B', "@");
    IMP request = DYNextStorageMethod(harvester, NSSelectorFromString(@"setForceNextHarvest:"), 'v', "B");
    if (!process || !known || !request) return sections;

    static BOOL processing = NO;
    if (processing) return sections;
    processing = YES;

    id ownSection = nil;
    NSArray *ownItems = nil;
    for (id section in sections) {
        if (DYNextStorageContains(@[section], @"DYNext.Settings")) {
            ownSection = section;
            ownItems = [DYNextRead(section, @"itemArray") copy];
            break;
        }
    }

    BOOL forced = NO;
    @try {
        if (!((BOOL (*)(id, SEL, id))known)(harvester, NSSelectorFromString(@"isCollectedIdentifier:"), @"DYNext.Settings")) {
            forced = YES;
            ((void (*)(id, SEL, BOOL))request)(harvester, NSSelectorFromString(@"setForceNextHarvest:"), YES);
        }
        id result = ((id (*)(id, SEL, id, id))process)(harvester, NSSelectorFromString(@"handleMainViewModel:sections:"), viewModel, sections);
        if ([result isKindOfClass:NSArray.class] &&
            DYNextStorageContains(result, @"com.dpo.pluginnest.entry") &&
            !DYNextStorageContains(result, @"DYNext.Settings") &&
            ((BOOL (*)(id, SEL, id))known)(harvester, NSSelectorFromString(@"isCollectedIdentifier:"), @"DYNext.Settings")) {
            return result;
        }
    } @catch (__unused NSException *exception) {
    } @finally {
        if (forced) {
            @try {
                ((void (*)(id, SEL, BOOL))request)(harvester, NSSelectorFromString(@"setForceNextHarvest:"), NO);
            } @catch (__unused NSException *exception) {
            }
        }
        processing = NO;
    }

    if (ownSection && ownItems) {
        @try { [ownSection setValue:ownItems forKey:@"itemArray"]; }
        @catch (__unused NSException *exception) {}
    }
    return sections;
}

static BOOL gDYNextSettingsInsertLogged = NO;
static BOOL gDYNextSettingsSkipLogged = NO;
static BOOL gDYNextSettingsModelClassMissingLogged = NO;
static BOOL gDYNextSettingsModelMethodMissingLogged = NO;
static BOOL gDYNextSettingsModelSignatureLogged = NO;
static BOOL gDYNextSettingsCellClassMissingLogged = NO;
static BOOL gDYNextSettingsCellMethodMissingLogged = NO;
static BOOL gDYNextSettingsCellSignatureLogged = NO;
static BOOL gDYNextSettingsModelClassesMissingLogged = NO;
static BOOL gDYNextSettingsWriteFailedLogged = NO;
static UIImage *DYNextSettingsEntryIcon(void);

static id DYNextSettingsSections(id owner, SEL selector) {
    id value = ((id (*)(id, SEL))gDYNextOriginalSections)(owner, selector);
    if (![value isKindOfClass:NSArray.class]) {
        if (!gDYNextSettingsSkipLogged) {
            NSLog(@"[DYNext][SettingsEntry] sectionDataArray returned non-array: %@",
                  value ? NSStringFromClass([value class]) : @"(nil)");
            gDYNextSettingsSkipLogged = YES;
        }
        return value;
    }

    BOOL hasAccountSection = NO;
    for (id section in value) {
        if ([DYNextRead(section, @"sectionHeaderTitle") isEqual:@"账号"])
            hasAccountSection = YES;
        id items = DYNextRead(section, @"itemArray");
        if (![items isKindOfClass:NSArray.class]) continue;
        for (id item in items) {
            if ([DYNextRead(item, @"identifier") isEqual:@"DYNext.Settings"])
                return DYNextStorageSections(owner, value);
        }
    }

    Class settingsClass = NSClassFromString(@"AWESettingsTableViewController");
    id controller = DYNextRead(owner, @"controllerDelegate");
    BOOL isMainController = settingsClass && [controller isKindOfClass:settingsClass];
    BOOL isSearching = [DYNextRead(controller, @"onSearchStatus") boolValue];
    // The account section is a reliable marker for the main settings list.
    if (!(!isSearching && [value count] > 0)) {
        if (!gDYNextSettingsSkipLogged) {
            NSLog(@"[DYNext][SettingsEntry] main-list gate rejected: accountSection=%d controller=%@ isMain=%d searching=%d",
                  hasAccountSection, controller ? NSStringFromClass([controller class]) : @"(nil)",
                  isMainController, isSearching);
            gDYNextSettingsSkipLogged = YES;
        }
        return value;
    }

    Class itemClass = NSClassFromString(@"AWESettingItemModel");
    Class sectionClass = NSClassFromString(@"AWESettingSectionModel");
    if (!itemClass || !sectionClass) {
        if (!gDYNextSettingsModelClassesMissingLogged) {
            NSLog(@"[DYNext][SettingsEntry] model classes missing: item=%@ section=%@",
                  itemClass ? @"yes" : @"no", sectionClass ? @"yes" : @"no");
            gDYNextSettingsModelClassesMissingLogged = YES;
        }
        return value;
    }

    id item = [itemClass new];
    __weak id weakOwner = owner;
    BOOL valid = DYNextWrite(item, @"identifier", @"DYNext.Settings");
    valid &= DYNextWrite(item, @"title", @"DYNext");
    DYNextWrite(item, @"detail", @"抖音体验增强");
    valid &= DYNextWrite(item, @"cellType", @26);
    valid &= DYNextWrite(item, @"isEnable", @YES);
    valid &= DYNextWrite(item, @"cellTappedBlock", ^{
        id delegate = DYNextRead(weakOwner, @"controllerDelegate");
        UIViewController *source = [delegate isKindOfClass:UIViewController.class] ? delegate : nil;
        if (!source.isViewLoaded || !source.view.window) source = nil;
        DYNextPresentSettings(source);
    });
    DYNextWrite(item, @"type", @0);
    DYNextWrite(item, @"colorStyle", @2);
    UIImage *entryIcon = DYNextSettingsEntryIcon();
    if (entryIcon) {
        DYNextWrite(item, @"specificIconImage", entryIcon);
        DYNextWrite(item, @"svgIconImageName", nil);
    }

    id section = [sectionClass new];
    valid &= DYNextWrite(section, @"itemArray", @[item]);
    DYNextWrite(section, @"sectionHeaderHeight", @16);
    DYNextWrite(section, @"type", @0);
    if (!valid) {
        if (!gDYNextSettingsWriteFailedLogged) {
            NSLog(@"[DYNext][SettingsEntry] KVC model initialization failed; item=%@ section=%@",
                  NSStringFromClass([item class]), NSStringFromClass([section class]));
            gDYNextSettingsWriteFailedLogged = YES;
        }
        return value;
    }

    NSMutableArray *result = [value mutableCopy];
    [result insertObject:section atIndex:0];
    if (!gDYNextSettingsInsertLogged) {
        NSLog(@"[DYNext][SettingsEntry] injected DYNext section; accountSection=%d controller=%@ searching=%d",
              hasAccountSection, controller ? NSStringFromClass([controller class]) : @"(nil)", isSearching);
        gDYNextSettingsInsertLogged = YES;
    }
    return DYNextStorageSections(owner, result);
}

static UIImage *DYNextSettingsEntryIcon(void) {
    static UIImage *icon;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        UIGraphicsImageRenderer *renderer =
            [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(24, 24)];
        icon = [[renderer imageWithActions:^(__unused UIGraphicsImageRendererContext *context) {
            [UIColor.blackColor setStroke];
            UIBezierPath *outline =
                [UIBezierPath bezierPathWithRoundedRect:CGRectMake(2, 2, 20, 20) cornerRadius:5];
            outline.lineWidth = 1.6;
            [outline stroke];
            for (NSUInteger i = 0; i < 3; i++) {
                CGFloat y = 7 + i * 5;
                CGFloat x = i == 1 ? 15 : 9;
                UIBezierPath *line = [UIBezierPath bezierPath];
                line.lineWidth = 1.5;
                line.lineCapStyle = kCGLineCapRound;
                [line moveToPoint:CGPointMake(6, y)];
                [line addLineToPoint:CGPointMake(x - 2, y)];
                [line moveToPoint:CGPointMake(x + 2, y)];
                [line addLineToPoint:CGPointMake(18, y)];
                [line stroke];
                UIBezierPath *knob =
                    [UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - 2, y - 2, 4, 4)];
                knob.lineWidth = 1.5;
                [knob stroke];
            }
        }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    });
    return icon;
}

static BOOL gDYNextSettingsHookInstalled = NO;
static BOOL gDYNextSettingsCellHookInstalled = NO;
static BOOL gDYNextSettingsHookLogged = NO;
static BOOL gDYNextSettingsCellHookLogged = NO;
static void (*gDYNextOriginalCellUpdate)(id, SEL);

static void DYNextSettingsCellUpdate(id cell, SEL selector) {
    if (gDYNextOriginalCellUpdate) gDYNextOriginalCellUpdate(cell, selector);
    id item = DYNextRead(cell, @"itemModel");
    if (![DYNextRead(item, @"identifier") isEqual:@"DYNext.Settings"]) return;

    UIImageView *imageView = DYNextRead(cell, @"iconImageView");
    if (![imageView isKindOfClass:UIImageView.class]) return;
    imageView.image = DYNextSettingsEntryIcon();
    imageView.hidden = NO;
    imageView.alpha = 1.0;
    imageView.contentMode = UIViewContentModeScaleAspectFit;

    UILabel *title = DYNextRead(cell, @"titleLabel");
    UIColor *textColor = [title isKindOfClass:UILabel.class] ? title.textColor : UIColor.labelColor;
    UIColor *resolved = [textColor resolvedColorWithTraitCollection:[cell traitCollection]];
    CGFloat red = 0, green = 0, blue = 0, alpha = 1;
    [resolved getRed:&red green:&green blue:&blue alpha:&alpha];
    imageView.tintColor = red * 0.2126 + green * 0.7152 + blue * 0.0722 > 0.5
        ? UIColor.whiteColor : UIColor.blackColor;
}

static BOOL DYNextInstallSettingsCellHook(void) {
    if (gDYNextSettingsCellHookInstalled) return YES;
    Class cellClass = NSClassFromString(@"AWESettingsTableViewCell");
    if (!cellClass) {
        if (!gDYNextSettingsCellClassMissingLogged) {
            NSLog(@"[DYNext][SettingsEntry] cell class AWESettingsTableViewCell not loaded yet");
            gDYNextSettingsCellClassMissingLogged = YES;
        }
        return NO;
    }

    SEL selector = NSSelectorFromString(@"updateSubviews");
    Method method = class_getInstanceMethod(cellClass, selector);
    if (!method) {
        if (!gDYNextSettingsCellMethodMissingLogged) {
            NSLog(@"[DYNext][SettingsEntry] cell selector updateSubviews missing on %@",
                  NSStringFromClass(cellClass));
            gDYNextSettingsCellMethodMissingLogged = YES;
        }
        return NO;
    }

    NSMethodSignature *signature =
        [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    if (signature.numberOfArguments != 2 || signature.methodReturnType[0] != 'v') {
        if (!gDYNextSettingsCellSignatureLogged) {
            NSLog(@"[DYNext][SettingsEntry] cell selector signature mismatch: %s",
                  method_getTypeEncoding(method));
            gDYNextSettingsCellSignatureLogged = YES;
        }
        return NO;
    }

    @synchronized (cellClass) {
        IMP current = method_getImplementation(method);
        if (current == (IMP)DYNextSettingsCellUpdate) {
            gDYNextSettingsCellHookInstalled = YES;
            return YES;
        }
        gDYNextOriginalCellUpdate = (void (*)(id, SEL))current;
        // If updateSubviews is inherited, add an override on this class instead
        // of replacing the superclass implementation for every settings cell.
        if (!class_addMethod(cellClass, selector, (IMP)DYNextSettingsCellUpdate,
                             method_getTypeEncoding(method))) {
            Method localMethod = class_getInstanceMethod(cellClass, selector);
            method_setImplementation(localMethod, (IMP)DYNextSettingsCellUpdate);
        }
        gDYNextSettingsCellHookInstalled = YES;
    }
    if (!gDYNextSettingsCellHookLogged) {
        NSLog(@"[DYNext][SettingsEntry] cell hook installed: %@ -updateSubviews",
              NSStringFromClass(cellClass));
        gDYNextSettingsCellHookLogged = YES;
    }
    return YES;
}

static BOOL DYNextInstallSettingsHook(void) {
    if (gDYNextSettingsHookInstalled) return YES;

    Class cls = NSClassFromString(@"AWESettingsViewModel");
    if (!cls) {
        if (!gDYNextSettingsModelClassMissingLogged) {
            NSLog(@"[DYNext][SettingsEntry] model class AWESettingsViewModel not loaded yet");
            gDYNextSettingsModelClassMissingLogged = YES;
        }
        return NO;
    }

    SEL selector = NSSelectorFromString(@"sectionDataArray");
    Method method = class_getInstanceMethod(cls, selector);
    if (!method) {
        if (!gDYNextSettingsModelMethodMissingLogged) {
            NSLog(@"[DYNext][SettingsEntry] selector sectionDataArray missing on %@",
                  NSStringFromClass(cls));
            gDYNextSettingsModelMethodMissingLogged = YES;
        }
        return NO;
    }

    NSMethodSignature *signature =
        [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    if (signature.numberOfArguments != 2 || signature.methodReturnType[0] != '@') {
        if (!gDYNextSettingsModelSignatureLogged) {
            NSLog(@"[DYNext][SettingsEntry] model selector signature mismatch: %s",
                  method_getTypeEncoding(method));
            gDYNextSettingsModelSignatureLogged = YES;
        }
        return NO;
    }

    @synchronized (cls) {
        IMP current = method_getImplementation(method);
        if (current == (IMP)DYNextSettingsSections) {
            gDYNextSettingsHookInstalled = YES;
            return YES;
        }

        gDYNextOriginalSections = current;
        // Match DY778's safe hook installation: class_addMethod first prevents
        // an inherited selector from being replaced on its superclass.
        if (!class_addMethod(cls, selector, (IMP)DYNextSettingsSections,
                             method_getTypeEncoding(method))) {
            Method localMethod = class_getInstanceMethod(cls, selector);
            method_setImplementation(localMethod, (IMP)DYNextSettingsSections);
        }
        gDYNextSettingsHookInstalled = YES;
    }
    if (!gDYNextSettingsHookLogged) {
        NSLog(@"[DYNext][SettingsEntry] model hook installed: %@ -sectionDataArray (%s)",
              NSStringFromClass(cls), method_getTypeEncoding(method));
        gDYNextSettingsHookLogged = YES;
    }
    return YES;
}

// Install runtime hooks as soon as the host classes become available. Hook
// installation does not present UI and does not require a foreground key window;
// requiring one here can permanently block installation during app startup.
static BOOL gDYNextLoadDiagnosticShown = NO;
static void DYNextShowLoadDiagnostic(void) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ DYNextShowLoadDiagnostic(); });
        return;
    }
    if (gDYNextLoadDiagnosticShown) return;
    UIWindow *window = nil;
    for (UIWindowScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            scene.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *candidate in scene.windows) {
            if (candidate.isKeyWindow) { window = candidate; break; }
        }
        if (window) break;
    }
    if (!window) return;
    gDYNextLoadDiagnosticShown = YES;
    CGFloat bannerWidth = MIN(window.bounds.size.width - 32, 360);
    UILabel *banner = [[UILabel alloc] initWithFrame:CGRectMake(
        (window.bounds.size.width - bannerWidth) / 2, 54, bannerWidth, 36)];
    banner.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin |
                              UIViewAutoresizingFlexibleRightMargin;
    banner.text = gDYNextSettingsHookInstalled ? @"DYNext 已加载 · 设置入口已注入" : @"DYNext 已加载 · Hook 安装中";
    banner.textColor = UIColor.whiteColor;
    banner.backgroundColor = [UIColor colorWithRed:0.12 green:0.42 blue:0.24 alpha:0.96];
    banner.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    banner.textAlignment = NSTextAlignmentCenter;
    banner.layer.cornerRadius = 10;
    banner.clipsToBounds = YES;
    banner.alpha = 0;
    [window addSubview:banner];
    [UIView animateWithDuration:0.2 animations:^{ banner.alpha = 1; }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [UIView animateWithDuration:0.25 animations:^{ banner.alpha = 0; }
                         completion:^(BOOL finished) { (void)finished; [banner removeFromSuperview]; }];
    });
}

static BOOL gDYNextRetryScheduled = NO;
static void DYNextScheduleSettingsHookRetry(void) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ DYNextScheduleSettingsHookRetry(); });
        return;
    }
    if (gDYNextSettingsHookInstalled && gDYNextSettingsCellHookInstalled) {
        gDYNextRetryScheduled = NO;
        return;
    }

    BOOL modelReady = DYNextInstallSettingsHook();
    BOOL cellReady = DYNextInstallSettingsCellHook();
    if (modelReady && cellReady) {
        NSLog(@"[DYNext][SettingsEntry] all native settings hooks installed");
        gDYNextRetryScheduled = NO;
        return;
    }
    if (gDYNextRetryScheduled) return;
    gDYNextRetryScheduled = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(500 * NSEC_PER_MSEC)),
                   dispatch_get_main_queue(), ^{
        gDYNextRetryScheduled = NO;
        DYNextScheduleSettingsHookRetry();
    });
}


static void DYNextInstallFloatingEntry(void) {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ DYNextInstallFloatingEntry(); }); return; }
    UIWindow *window = nil;
    for (UIWindowScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *c in scene.windows) if (c.isKeyWindow) { window = c; break; }
        if (window) break;
    }
    if (!window || [window viewWithTag:0x44594E58]) return;
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.tag = 0x44594E58;
    btn.frame = CGRectMake(window.bounds.size.width - 76, window.bounds.size.height * 0.62, 60, 36);
    btn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin;
    [btn setTitle:@"DYNext" forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    btn.backgroundColor = [UIColor colorWithRed:0.12 green:0.42 blue:0.24 alpha:0.92];
    [btn setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    btn.layer.cornerRadius = 18;
    [btn addTarget:[DYNextEntryTarget new] action:@selector(open:) forControlEvents:UIControlEventTouchUpInside];
    objc_setAssociatedObject(btn, @selector(open:), btn.allTargets.anyObject, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [window addSubview:btn];
}

%ctor {
    @autoreleasepool {
        NSString *bundleID = NSBundle.mainBundle.bundleIdentifier ?: @"";
        NSString *executable = NSBundle.mainBundle.executablePath.lastPathComponent ?: @"";
        // LCSign-signed copies may carry a modified bundle ID suffix;
        // match by prefix or executable name like DY778 does.
        if (![bundleID hasPrefix:@"com.ss.iphone.ugc.Aweme"] &&
            ![bundleID isEqualToString:@"com.ss.iphone.ugc.aweme.lite"] &&
            ![executable isEqualToString:@"Aweme"] &&
            ![executable isEqualToString:@"AwemeHM"]) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter]
                addObserverForName:UIApplicationDidBecomeActiveNotification
                            object:nil
                             queue:[NSOperationQueue mainQueue]
                        usingBlock:^(__unused NSNotification *notification) {
                DYNextScheduleSettingsHookRetry();
                DYNextShowLoadDiagnostic();
                DYNextInstallFloatingEntry();
            }];
            // Initial delay mirrors DY778's foreground-ready startup window.
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(850 * NSEC_PER_MSEC)),
                           dispatch_get_main_queue(), ^{
                DYNextShowLoadDiagnostic();
                DYNextScheduleSettingsHookRetry();
                DYNextInstallFloatingEntry();
            });
        });
    }
}
