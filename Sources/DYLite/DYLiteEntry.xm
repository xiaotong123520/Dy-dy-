// DYLiteEntry.xm
// DYLite entry points. Build with the Logos *internal* generator; there is
// no Substrate dependency — every hook below is installed through
// DYLHook (pure Objective-C runtime replacement).
//
// Entries, in order of preference:
//   1. A "DYLite" row inserted into the host settings list by hooking
//      AWESettingsViewModel -sectionDataArray (identifier
//      DYLite.Settings, cellType 26). The row model is cloned from an
//      existing host row (its class is taken from the data itself) and
//      adjusted through KVC, so no private class is linked or assumed.
//      Any failure leaves the host data untouched.
//   2. Three-finger long press on any window.
//   3. A draggable floating button as fallback (long-press hides it for
//      the session; the gesture keeps working).
//
// The settings page opens regardless of authorization; feature hooks are
// installed only after DYLiteAuth succeeds.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import "DYLiteCore.h"
#import "DYLiteAuth.h"
#import "DYLiteSettings.h"
#import "DYLitePlayback.h"
#import "DYLiteSocial.h"
#import "DYLiteVisual.h"
#import "DYLiteMusic.h"
#import "DYLiteServices.h"
#import "DYLiteLive.h"
#import "DYLiteDownload.h"
#import "DYLiteExtraKiller.h"
#import "DYLiteExtraIns.h"
#import "DYLiteExtraDYYY.h"
#import "DYLiteExtraTools.h"
#import "DYLiteExtraVisual.h"
#import "DYLiteExtraMedia.h"
#import "DYLiteExtraLive.h"
#import "DYLiteExtraSocial.h"
#import "DYLiteExtraPlayback.h"
#import "DYLiteGapWtrwx.h"
#import "DYLiteGapVisual.h"
#import "DYLiteGapVexCove.h"
#import "DYLiteGapSocial.h"
#import "DYLiteGapPlayback.h"
#import "DYLiteGapMedia.h"
#import "DYLiteGapLive.h"
#import "DYLiteGapKiller.h"
#import "DYLiteGapDylix.h"
#import "DYLiteGapDYYYHide.h"
#import "DYLiteGapDYYYAction.h"
#import "DYLiteGapCards.h"
#import "DYLiteFixCopyBio.h"
#import "DYLiteFixCopyDesc.h"
#import "DYLiteFixCopyMusic.h"
#import "DYLiteXuuZEntry.h"
#import "DYLiteXuuZSecret.h"
#import "DYLiteXuuZVoice.h"
#import "DYLiteXuuZReply.h"
#import "DYLiteXuuZDisplay.h"
#import "DYLiteXuuZComment.h"
#import "DYLiteXuuZPlayback.h"
#import "DYLiteXuuZChat.h"
#import "DYLiteXuuZMedia.h"
#import "DYLiteXuuZConfig.h"
#import "DY778MergedEntry.h"

static NSString * const kDYLSettingsIdentifier = @"DYLite.Settings";
static const NSInteger kDYLSettingsCellType = 26;

static void DYLiteInstallEntry(void);
static void DYLiteInstallUIEntries(void);
static void DYLiteCheckAuthAndInstallFeatures(void);

#pragma mark - KVC helpers (all fail-soft)

static id _Nullable DYLValueForKey(id object, NSString *key) {
    if (!object || key.length == 0) return nil;
    @try {
        return [object valueForKey:key];
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static BOOL DYLSetValueForKey(id object, id _Nullable value, NSString *key) {
    if (!object || key.length == 0) return NO;
    @try {
        [object setValue:value forKey:key];
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

/// First key (in order) whose value is non-nil, plus that value.
static NSString * _Nullable DYLFirstKeyWithValue(id object, NSArray<NSString *> *keys, id _Nullable *valueOut) {
    for (NSString *key in keys) {
        id value = DYLValueForKey(object, key);
        if (value && value != [NSNull null]) {
            if (valueOut) *valueOut = value;
            return key;
        }
    }
    return nil;
}

#pragma mark - Settings row model

static const void *kDYLRowMarkKey = &kDYLRowMarkKey;

static BOOL DYLIsDYLiteRow(id row) {
    if (!row || ![row isKindOfClass:[NSObject class]]) return NO;
    if (objc_getAssociatedObject(row, kDYLRowMarkKey)) return YES;
    for (NSString *key in @[@"identifier", @"itemIdentifier", @"itemID", @"itemId"]) {
        id value = DYLValueForKey(row, key);
        if ([value isKindOfClass:[NSString class]] &&
            [value isEqualToString:kDYLSettingsIdentifier]) {
            return YES;
        }
    }
    return NO;
}

static BOOL DYLArrayContainsDYLiteRow(NSArray *array, NSUInteger depth) {
    if (![array isKindOfClass:[NSArray class]] || depth > 3) return NO;
    for (id element in array) {
        if (DYLIsDYLiteRow(element)) return YES;
        if ([element isKindOfClass:[NSArray class]] &&
            DYLArrayContainsDYLiteRow(element, depth + 1)) {
            return YES;
        }
        for (NSString *key in @[@"items", @"rows", @"cellModels", @"models", @"dataArray", @"sectionItems"]) {
            id nested = DYLValueForKey(element, key);
            if ([nested isKindOfClass:[NSArray class]] &&
                DYLArrayContainsDYLiteRow(nested, depth + 1)) {
                return YES;
            }
        }
    }
    return NO;
}

/// Builds a DYLite row by cloning the shape of an existing host row: same
/// class, same KVC fields, then identifier/title/cellType overridden.
/// Falls back to guessing common model class names when no template row
/// exists. Returns nil on any failure.
static id _Nullable DYLMakeSettingsRow(id _Nullable templateRow) {
    @try {
        Class modelClass = templateRow ? [templateRow class] : Nil;
        if (!modelClass) {
            for (NSString *name in @[@"AWESettingsCellModel", @"AWESettingsItemModel",
                                     @"AWESettingsRowModel", @"AWESettingsModel"]) {
                modelClass = NSClassFromString(name);
                if (modelClass) break;
            }
        }
        if (!modelClass) return nil;

        id row = [[modelClass alloc] init];
        if (!row) return nil;

        if (templateRow) {
            NSArray<NSString *> *copyKeys = @[
                @"title", @"subtitle", @"detailText", @"detail", @"name", @"text",
                @"icon", @"iconName", @"image", @"imageName",
                @"cellType", @"type", @"accessoryType", @"height", @"rowHeight",
                @"identifier", @"itemIdentifier", @"itemID", @"itemId",
            ];
            for (NSString *key in copyKeys) {
                id value = DYLValueForKey(templateRow, key);
                if (value && value != [NSNull null]) {
                    DYLSetValueForKey(row, value, key);
                }
            }
        }

        // Identifier: write through whichever key the host model uses.
        NSString *identifierKey =
            DYLFirstKeyWithValue(templateRow,
                                 @[@"identifier", @"itemIdentifier", @"itemID", @"itemId"], NULL)
            ?: @"identifier";
        DYLSetValueForKey(row, kDYLSettingsIdentifier, identifierKey);
        if (![identifierKey isEqualToString:@"identifier"]) {
            DYLSetValueForKey(row, kDYLSettingsIdentifier, @"identifier");
        }

        // Title / subtitle through the host's own keys when discoverable.
        NSString *titleKey =
            DYLFirstKeyWithValue(templateRow, @[@"title", @"name", @"text"], NULL) ?: @"title";
        DYLSetValueForKey(row, @"DYLite", titleKey);
        NSString *subtitleKey =
            DYLFirstKeyWithValue(templateRow, @[@"subtitle", @"detailText", @"detail"], NULL);
        if (subtitleKey) {
            DYLSetValueForKey(row, @"插件设置", subtitleKey);
        }

        // cellType 26 (a plain disclosure-style row in the host list).
        DYLSetValueForKey(row, @(kDYLSettingsCellType), @"cellType");

        // If the host row carries a tap block, point it at our page.
        for (NSString *key in @[@"actionBlock", @"clickBlock", @"tapBlock", @"handler", @"action"]) {
            id existing = DYLValueForKey(templateRow, key);
            if (existing &&
                [NSStringFromClass([existing class]) containsString:@"Block"]) {
                void (^openSettings)(void) = ^{
                    [DYLiteSettingsViewController present];
                };
                DYLSetValueForKey(row, openSettings, key);
                break;
            }
        }

        objc_setAssociatedObject(row, kDYLRowMarkKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return row;
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

/// Inserts the DYLite row into whatever shape sectionDataArray returns:
/// array-of-arrays, array of section models, or a flat row array.
/// Returns the original object unchanged on any doubt.
static id _Nullable DYLInsertSettingsRow(id _Nullable original) {
    if (![original isKindOfClass:[NSArray class]]) return original;
    NSArray *sections = original;
    if (sections.count == 0) return original;
    if (DYLArrayContainsDYLiteRow(sections, 0)) return original;

    @try {
        id first = sections.firstObject;

        // Shape A: array of row arrays.
        if ([first isKindOfClass:[NSArray class]]) {
            id templateRow = nil;
            for (id section in sections) {
                if ([section isKindOfClass:[NSArray class]] &&
                    [(NSArray *)section count] > 0) {
                    templateRow = [(NSArray *)section firstObject];
                    break;
                }
            }
            id row = DYLMakeSettingsRow(templateRow);
            if (!row) return original;
            NSMutableArray *result = [sections mutableCopy];
            NSUInteger index = result.count > 1 ? 1 : 0;
            [result insertObject:@[row] atIndex:index];
            return [original isKindOfClass:[NSMutableArray class]]
                ? result : [result copy];
        }

        // Shape B: array of section models holding a row array.
        NSString *itemsKey = nil;
        NSArray *items = nil;
        for (NSString *key in @[@"items", @"rows", @"cellModels", @"models", @"dataArray", @"sectionItems"]) {
            id value = DYLValueForKey(first, key);
            if ([value isKindOfClass:[NSArray class]]) {
                itemsKey = key;
                items = value;
                break;
            }
        }
        if (itemsKey) {
            id row = DYLMakeSettingsRow(items.firstObject);
            if (!row) return original;
            NSMutableArray *newItems = [items mutableCopy];
            [newItems addObject:row];
            id stored = [items isKindOfClass:[NSMutableArray class]]
                ? newItems : [newItems copy];
            if (!DYLSetValueForKey(first, stored, itemsKey)) return original;
            return original;
        }

        // Shape C: flat array of row models.
        id row = DYLMakeSettingsRow(first);
        if (!row) return original;
        NSMutableArray *result = [sections mutableCopy];
        [result insertObject:row atIndex:MIN((NSUInteger)1, result.count)];
        return [original isKindOfClass:[NSMutableArray class]]
            ? result : [result copy];
    } @catch (__unused NSException *exception) {
        return original;
    }
}

#pragma mark - sectionDataArray hook

static IMP DYLOriginalSectionDataArray = NULL;

static id DYLSectionDataArray(id self, SEL _cmd) {
    id result = nil;
    if (DYLOriginalSectionDataArray) {
        result = ((id (*)(id, SEL))DYLOriginalSectionDataArray)(self, _cmd);
    }
    return DYLInsertSettingsRow(result);
}

#pragma mark - Tap interception on the host settings page

static NSMutableDictionary<NSString *, NSValue *> *DYLTableOriginals = nil;
static NSMutableDictionary<NSString *, NSValue *> *DYLCollectionOriginals = nil;

static IMP _Nullable DYLOriginalForObject(id object, NSDictionary<NSString *, NSValue *> *originals) {
    Class cls = [object class];
    while (cls) {
        NSValue *value = originals[NSStringFromClass(cls)];
        if (value) return (IMP)[value pointerValue];
        cls = [cls superclass];
    }
    return NULL;
}

/// Resolves the row model for an index path by reading the settings data
/// back from the view controller / its view model through KVC.
static id _Nullable DYLRowModelForIndexPath(id viewController, NSIndexPath *indexPath) {
    @try {
        id data = nil;
        for (NSString *key in @[@"sectionDataArray", @"dataArray", @"sections", @"items"]) {
            id value = DYLValueForKey(viewController, key);
            if ([value isKindOfClass:[NSArray class]]) { data = value; break; }
        }
        if (!data) {
            for (NSString *key in @[@"viewModel", @"settingsViewModel", @"model"]) {
                id viewModel = DYLValueForKey(viewController, key);
                if (!viewModel) continue;
                SEL sel = NSSelectorFromString(@"sectionDataArray");
                if ([viewModel respondsToSelector:sel]) {
                    data = ((id (*)(id, SEL))objc_msgSend)(viewModel, sel);
                }
                if (![data isKindOfClass:[NSArray class]]) {
                    data = DYLValueForKey(viewModel, @"sectionDataArray");
                }
                if ([data isKindOfClass:[NSArray class]]) break;
                data = nil;
            }
        }
        if (![data isKindOfClass:[NSArray class]]) return nil;

        NSArray *sections = data;
        if (indexPath.section < 0 || (NSUInteger)indexPath.section >= sections.count) {
            // Flat list presented as a single section.
            if (indexPath.row >= 0 && (NSUInteger)indexPath.row < sections.count &&
                ![sections.firstObject isKindOfClass:[NSArray class]]) {
                return sections[(NSUInteger)indexPath.row];
            }
            return nil;
        }
        id section = sections[(NSUInteger)indexPath.section];
        NSArray *rows = nil;
        if ([section isKindOfClass:[NSArray class]]) {
            rows = section;
        } else {
            for (NSString *key in @[@"items", @"rows", @"cellModels", @"models", @"dataArray", @"sectionItems"]) {
                id value = DYLValueForKey(section, key);
                if ([value isKindOfClass:[NSArray class]]) { rows = value; break; }
            }
            if (!rows) return section; // Flat list: section index is the row.
        }
        if (indexPath.row < 0 || (NSUInteger)indexPath.row >= rows.count) return nil;
        return rows[(NSUInteger)indexPath.row];
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static void DYLTableDidSelect(id self, SEL _cmd, UITableView *tableView, NSIndexPath *indexPath) {
    id row = DYLRowModelForIndexPath(self, indexPath);
    if (DYLIsDYLiteRow(row)) {
        [tableView deselectRowAtIndexPath:indexPath animated:YES];
        UIViewController *presenter =
            [self isKindOfClass:[UIViewController class]] ? self : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            [DYLiteSettingsViewController presentFromViewController:presenter];
        });
        return;
    }
    IMP original = DYLOriginalForObject(self, DYLTableOriginals);
    if (original) {
        ((void (*)(id, SEL, UITableView *, NSIndexPath *))original)(self, _cmd, tableView, indexPath);
    }
}

static void DYLCollectionDidSelect(id self, SEL _cmd, UICollectionView *collectionView, NSIndexPath *indexPath) {
    id row = DYLRowModelForIndexPath(self, indexPath);
    if (DYLIsDYLiteRow(row)) {
        [collectionView deselectItemAtIndexPath:indexPath animated:YES];
        UIViewController *presenter =
            [self isKindOfClass:[UIViewController class]] ? self : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            [DYLiteSettingsViewController presentFromViewController:presenter];
        });
        return;
    }
    IMP original = DYLOriginalForObject(self, DYLCollectionOriginals);
    if (original) {
        ((void (*)(id, SEL, UICollectionView *, NSIndexPath *))original)(self, _cmd, collectionView, indexPath);
    }
}

static void DYLiteInstallSettingsHooks(void) {
    // Settings row injection.
    Class viewModelClass = NSClassFromString(@"AWESettingsViewModel");
    if (viewModelClass) {
        DYLHook(viewModelClass,
                NSSelectorFromString(@"sectionDataArray"),
                (IMP)DYLSectionDataArray,
                &DYLOriginalSectionDataArray);
    }

    // Tap interception on whichever settings controller the host uses.
    if (!DYLTableOriginals) DYLTableOriginals = [NSMutableDictionary dictionary];
    if (!DYLCollectionOriginals) DYLCollectionOriginals = [NSMutableDictionary dictionary];

    NSArray<NSString *> *controllerNames = @[
        @"AWESettingsViewController",
        @"AWESettingsTableViewController",
        @"AWEUserSettingsViewController",
        @"AWESettingViewController",
    ];
    SEL tableSel = @selector(tableView:didSelectRowAtIndexPath:);
    SEL collectionSel = @selector(collectionView:didSelectItemAtIndexPath:);
    for (NSString *name in controllerNames) {
        Class cls = NSClassFromString(name);
        if (!cls) continue;
        if ([cls instancesRespondToSelector:tableSel] &&
            !DYLTableOriginals[name]) {
            IMP original = NULL;
            if (DYLHook(cls, tableSel, (IMP)DYLTableDidSelect, &original) && original) {
                DYLTableOriginals[name] = [NSValue valueWithPointer:(void *)original];
            }
        }
        if ([cls instancesRespondToSelector:collectionSel] &&
            !DYLCollectionOriginals[name]) {
            IMP original = NULL;
            if (DYLHook(cls, collectionSel, (IMP)DYLCollectionDidSelect, &original) && original) {
                DYLCollectionOriginals[name] = [NSValue valueWithPointer:(void *)original];
            }
        }
    }
}

#pragma mark - Gesture + floating button target

@interface DYLiteEntryTarget : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIButton *floatingButton;
@property (nonatomic, assign) BOOL floatingButtonHiddenByUser;
+ (instancetype)shared;
- (void)attachGestureToWindow:(UIWindow *)window;
- (void)showFloatingButtonInWindow:(UIWindow *)window;
@end

@implementation DYLiteEntryTarget

+ (instancetype)shared {
    static DYLiteEntryTarget *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ shared = [[self alloc] init]; });
    return shared;
}

#pragma mark Three-finger long press

- (void)attachGestureToWindow:(UIWindow *)window {
    if (!window) return;
    static const void *kGestureKey = &kGestureKey;
    if (objc_getAssociatedObject(window, kGestureKey)) return;

    UILongPressGestureRecognizer *gesture =
        [[UILongPressGestureRecognizer alloc] initWithTarget:self
                                                      action:@selector(threeFingerLongPress:)];
    gesture.numberOfTouchesRequired = 3;
    gesture.minimumPressDuration = 0.55;
    gesture.cancelsTouchesInView = NO;
    gesture.delaysTouchesEnded = NO;
    gesture.delegate = self;
    [window addGestureRecognizer:gesture];
    objc_setAssociatedObject(window, kGestureKey, gesture,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void)threeFingerLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [DYLiteSettingsViewController present];
    }
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    return YES;
}

#pragma mark Floating button

- (void)showFloatingButtonInWindow:(UIWindow *)window {
    if (!window || window.windowLevel != UIWindowLevelNormal) return;
    if (self.floatingButtonHiddenByUser) return;

    if (!self.floatingButton) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.frame = CGRectMake(0.0, 0.0, 46.0, 46.0);
        button.backgroundColor = [UIColor colorWithWhite:0.10 alpha:0.45];
        button.layer.cornerRadius = 23.0;
        button.layer.borderWidth = 1.0;
        button.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.45].CGColor;
        button.layer.shadowColor = [UIColor blackColor].CGColor;
        button.layer.shadowOpacity = 0.30;
        button.layer.shadowRadius = 6.0;
        button.layer.shadowOffset = CGSizeMake(0.0, 2.0);
        [button setTitle:@"DY" forState:UIControlStateNormal];
        [button setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        button.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightBold];
        button.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin |
                                  UIViewAutoresizingFlexibleTopMargin;
        [button addTarget:self action:@selector(floatingButtonTapped)
         forControlEvents:UIControlEventTouchUpInside];

        UIPanGestureRecognizer *pan =
            [[UIPanGestureRecognizer alloc] initWithTarget:self
                                                    action:@selector(floatingButtonPanned:)];
        [button addGestureRecognizer:pan];

        UILongPressGestureRecognizer *hide =
            [[UILongPressGestureRecognizer alloc] initWithTarget:self
                                                          action:@selector(floatingButtonLongPressed:)];
        hide.minimumPressDuration = 0.8;
        [button addGestureRecognizer:hide];

        self.floatingButton = button;
    }

    if (self.floatingButton.superview != window) {
        [self.floatingButton removeFromSuperview];
        CGRect bounds = window.bounds;
        self.floatingButton.center =
            CGPointMake(CGRectGetWidth(bounds) - 38.0, CGRectGetHeight(bounds) - 150.0);
        [window addSubview:self.floatingButton];
    }
    [window bringSubviewToFront:self.floatingButton];
}

- (void)floatingButtonTapped {
    [DYLiteSettingsViewController present];
}

- (void)floatingButtonPanned:(UIPanGestureRecognizer *)pan {
    UIView *button = pan.view;
    UIView *container = button.superview;
    if (!container) return;
    CGPoint translation = [pan translationInView:container];
    CGPoint center = CGPointMake(button.center.x + translation.x,
                                 button.center.y + translation.y);
    CGRect bounds = container.bounds;
    center.x = MIN(MAX(center.x, 28.0), CGRectGetWidth(bounds) - 28.0);
    center.y = MIN(MAX(center.y, 60.0), CGRectGetHeight(bounds) - 40.0);
    button.center = center;
    [pan setTranslation:CGPointZero inView:container];
}

- (void)floatingButtonLongPressed:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        // Hide for this session only; three-finger long press still works.
        self.floatingButtonHiddenByUser = YES;
        self.floatingButton.hidden = YES;
    }
}

#pragma mark Notifications

- (void)windowDidBecomeKey:(NSNotification *)notification {
    UIWindow *window = notification.object;
    if (![window isKindOfClass:[UIWindow class]]) return;
    [self attachGestureToWindow:window];
    [self showFloatingButtonInWindow:window];
}

- (void)windowDidBecomeVisible:(NSNotification *)notification {
    UIWindow *window = notification.object;
    if (![window isKindOfClass:[UIWindow class]]) return;
    [self attachGestureToWindow:window];
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    DYLiteInstallSettingsHooks(); // Host classes may load late; retry here.
    DYLiteInstallUIEntries();
    DYLiteCheckAuthAndInstallFeatures();
}

@end

#pragma mark - Install

static NSArray<UIWindow *> *DYLiteAllWindows(void) {
    NSMutableArray<UIWindow *> *windows = [NSMutableArray array];
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                [windows addObjectsFromArray:((UIWindowScene *)scene).windows];
            }
        }
    }
    if (windows.count == 0) {
        [windows addObjectsFromArray:[UIApplication sharedApplication].windows];
    }
    return windows;
}

static void DYLiteInstallUIEntries(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        DYLiteEntryTarget *target = [DYLiteEntryTarget shared];
        UIWindow *keyWindow = nil;
        for (UIWindow *window in DYLiteAllWindows()) {
            [target attachGestureToWindow:window];
            if (window.isKeyWindow && window.windowLevel == UIWindowLevelNormal) {
                keyWindow = window;
            }
        }
        if (!keyWindow) {
            for (UIWindow *window in DYLiteAllWindows()) {
                if (window.windowLevel == UIWindowLevelNormal && !window.hidden) {
                    keyWindow = window;
                    break;
                }
            }
        }
        if (keyWindow) {
            [target showFloatingButtonInWindow:keyWindow];
        }
    });
}

static void DYLiteCheckAuthAndInstallFeatures(void) {
    [DYLiteAuth checkWithCompletion:^(BOOL authorized) {
        if (authorized) {
            DYLInstallFeatures();
        }
        // Unauthorized: features stay uninstalled; settings still opens so
        // the user can follow the author from the auth row.
    }];
}

static BOOL DYLiteIsHostApp(void) {
    NSString *bundleID = [NSBundle mainBundle].bundleIdentifier ?: @"";
    if ([bundleID hasPrefix:@"com.ss.iphone.ugc.Aweme"]) return YES;

    NSString *executable = [NSBundle mainBundle].infoDictionary[@"CFBundleExecutable"];
    if ([executable isEqualToString:@"Aweme"] ||
        [executable isEqualToString:@"AwemeHM"]) {
        return YES;
    }
    NSString *processName = [NSProcessInfo processInfo].processName;
    return [processName isEqualToString:@"Aweme"] ||
           [processName isEqualToString:@"AwemeHM"];
}

static void DYLiteInstallEntry(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        DYLiteInstallSettingsHooks();

        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        DYLiteEntryTarget *target = [DYLiteEntryTarget shared];
        [center addObserver:target
                   selector:@selector(applicationDidFinishLaunching:)
                       name:UIApplicationDidFinishLaunchingNotification
                     object:nil];
        [center addObserver:target
                   selector:@selector(windowDidBecomeKey:)
                       name:UIWindowDidBecomeKeyNotification
                     object:nil];
        [center addObserver:target
                   selector:@selector(windowDidBecomeVisible:)
                       name:UIWindowDidBecomeVisibleNotification
                     object:nil];

        DYLiteInstallUIEntries();
        DYLiteCheckAuthAndInstallFeatures();
    });
}

%ctor {
    DYLRegisterFeatureInstaller(@"playback", ^{ DYLitePlaybackInstall(); });
    DYLRegisterFeatureInstaller(@"social", ^{ DYLiteSocialInstall(); });
    DYLRegisterFeatureInstaller(@"visual", ^{ DYLiteVisualInstall(); });
    DYLRegisterFeatureInstaller(@"music", ^{ DYLiteMusicInstall(); });
    DYLRegisterFeatureInstaller(@"services", ^{ DYLiteServicesInstall(); });
    DYLRegisterFeatureInstaller(@"live", ^{ DYLiteLiveInstall(); });
    DYLRegisterFeatureInstaller(@"download", ^{ [DYLiteDownload install]; });
    DYLRegisterFeatureInstaller(@"extraKiller", ^{ DYLiteExtraKillerInstall(); });
    DYLRegisterFeatureInstaller(@"extraIns", ^{ DYLiteExtraInsInstall(); });
    DYLRegisterFeatureInstaller(@"extraDYYY", ^{ DYLiteExtraDYYYInstall(); });
    DYLRegisterFeatureInstaller(@"extraTools", ^{ DYLiteExtraToolsInstall(); });
    DYLRegisterFeatureInstaller(@"extraVisual", ^{ DYLiteExtraVisualInstall(); });
    DYLRegisterFeatureInstaller(@"extraMedia", ^{ DYLiteExtraMediaInstall(); });
    DYLRegisterFeatureInstaller(@"extraLive", ^{ DYLiteExtraLiveInstall(); });
    DYLRegisterFeatureInstaller(@"extraSocial", ^{ DYLiteExtraSocialInstall(); });
    DYLRegisterFeatureInstaller(@"extraPlayback", ^{ DYLiteExtraPlaybackInstall(); });
    DYLRegisterFeatureInstaller(@"gapWtrwx", ^{ DYLiteGapWtrwxInstall(); });
    DYLRegisterFeatureInstaller(@"gapVisual", ^{ DYLiteGapVisualInstall(); });
    DYLRegisterFeatureInstaller(@"gapVexCove", ^{ DYLiteGapVexCoveInstall(); });
    DYLRegisterFeatureInstaller(@"gapSocial", ^{ DYLiteGapSocialInstall(); });
    DYLRegisterFeatureInstaller(@"gapPlayback", ^{ DYLiteGapPlaybackInstall(); });
    DYLRegisterFeatureInstaller(@"gapMedia", ^{ DYLiteGapMediaInstall(); });
    DYLRegisterFeatureInstaller(@"gapLive", ^{ DYLiteGapLiveInstall(); });
    DYLRegisterFeatureInstaller(@"gapKiller", ^{ DYLiteGapKillerInstall(); });
    DYLRegisterFeatureInstaller(@"gapDylix", ^{ DYLiteGapDylixInstall(); });
    DYLRegisterFeatureInstaller(@"gapDYYYHide", ^{ DYLiteGapDYYYHideInstall(); });
    DYLRegisterFeatureInstaller(@"gapDYYYAction", ^{ DYLiteGapDYYYActionInstall(); });
    DYLRegisterFeatureInstaller(@"gapCards", ^{ DYLiteGapCardsInstall(); });
    DYLRegisterFeatureInstaller(@"fixCopyBio", ^{ DYLiteFixCopyBioInstall(); });
    DYLRegisterFeatureInstaller(@"fixCopyDesc", ^{ DYLiteFixCopyDescInstall(); });
    DYLRegisterFeatureInstaller(@"fixCopyMusic", ^{ DYLiteFixCopyMusicInstall(); });
    DYLRegisterFeatureInstaller(@"xuuzEntry", ^{ DYLiteXuuZEntryInstall(); });
    DYLRegisterFeatureInstaller(@"xuuzSecret", ^{ DYLiteXuuZSecretInstall(); });
    DYLRegisterFeatureInstaller(@"xuuzVoice", ^{ DYLiteXuuZVoiceInstall(); });
    DYLRegisterFeatureInstaller(@"xuuzReply", ^{ DYLiteXuuZReplyInstall(); });
    DYLRegisterFeatureInstaller(@"xuuzDisplay", ^{ DYLiteXuuZDisplayInstall(); });
    DYLRegisterFeatureInstaller(@"xuuzComment", ^{ DYLiteXuuZCommentInstall(); });
    DYLRegisterFeatureInstaller(@"xuuzPlayback", ^{ DYLiteXuuZPlaybackInstall(); });
    DYLRegisterFeatureInstaller(@"xuuzChat", ^{ DYLiteXuuZChatInstall(); });
    DYLRegisterFeatureInstaller(@"xuuzMedia", ^{ DYLiteXuuZMediaInstall(); });
    DYLRegisterFeatureInstaller(@"xuuzConfig", ^{ DYLiteXuuZConfigInstall(); });
    DYLRegisterFeatureInstaller(@"dy778Merged", ^{ DY778MergedStart(); });
    @autoreleasepool {
        if (DYLiteIsHostApp()) {
            DYLiteInstallEntry();
        }
    }
}
