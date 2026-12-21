// DYLiteXuuZEntry.m
// Module 1 (XuuZ entry gestures). See DYLiteXuuZEntry.h for the feature
// list. Clean-room, scan-based: no hooks, only marked long-press gestures
// attached to views found by walking the window tree.

#import "DYLiteXuuZEntry.h"
#import "DYLiteCore.h"
#import "DYLiteSettings.h"
#import <objc/runtime.h>

static NSString *const kXuuZEntryVideoKey   = @"xuuz.entry.longPressVideo";
static NSString *const kXuuZEntryChatKey    = @"xuuz.entry.chatPlus";
static NSString *const kXuuZEntryMessageKey = @"xuuz.entry.longPressMessageTab";
static NSString *const kXuuZEntryMeKey      = @"xuuz.entry.longPressMeTab";

static NSArray<NSString *> *XuuZEntryAllKeys(void) {
    return @[kXuuZEntryVideoKey, kXuuZEntryChatKey,
             kXuuZEntryMessageKey, kXuuZEntryMeKey];
}

static BOOL XuuZEntryAnyEnabled(void) {
    for (NSString *key in XuuZEntryAllKeys()) {
        if (DYLBool(key, NO)) return YES;
    }
    return NO;
}

#pragma mark - Small view helpers

static NSString *XuuZEntryClassName(id obj) {
    return NSStringFromClass([obj class]) ?: @"";
}

static BOOL XuuZEntryContainsAny(NSString *haystack, NSArray<NSString *> *needles) {
    if (!haystack.length) return NO;
    for (NSString *needle in needles) {
        if ([haystack containsString:needle]) return YES;
    }
    return NO;
}

/// Best-effort visible text of a view: accessibility label, button title,
/// label text, plus one level of subview labels (tab buttons keep their
/// title in a child UILabel).
static NSString *XuuZEntryViewText(UIView *view) {
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (view.accessibilityLabel.length) [parts addObject:view.accessibilityLabel];
    if ([view isKindOfClass:[UIButton class]]) {
        NSString *title = [(UIButton *)view currentTitle];
        if (title.length) [parts addObject:title];
    }
    if ([view isKindOfClass:[UILabel class]]) {
        NSString *text = [(UILabel *)view text];
        if (text.length) [parts addObject:text];
    }
    for (UIView *sub in view.subviews) {
        if ([sub isKindOfClass:[UILabel class]] && [(UILabel *)sub text].length) {
            [parts addObject:[(UILabel *)sub text]];
        } else if (sub.accessibilityLabel.length) {
            [parts addObject:sub.accessibilityLabel];
        }
    }
    return [parts componentsJoinedByString:@" "];
}

static CGRect XuuZEntryFrameInWindow(UIView *view) {
    UIWindow *window = view.window;
    if (!window) return CGRectZero;
    return [view convertRect:view.bounds toView:window];
}

static BOOL XuuZEntryViewVisible(UIView *view) {
    if (!view.window || view.hidden || view.alpha < 0.02) return NO;
    CGRect frame = XuuZEntryFrameInWindow(view);
    return frame.size.width > 1 && frame.size.height > 1 &&
           CGRectIntersectsRect(frame, view.window.bounds);
}

static NSArray<UIWindow *> *XuuZEntryWindows(void) {
    NSMutableArray<UIWindow *> *windows = [NSMutableArray array];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *window in [(UIWindowScene *)scene windows]) {
            // Normal level only: skips keyboard / alert / overlay windows.
            if (window.windowLevel == UIWindowLevelNormal && !window.hidden) {
                [windows addObject:window];
            }
        }
    }
    if (!windows.count) {
        for (UIWindow *window in UIApplication.sharedApplication.windows) {
            if (window.windowLevel == UIWindowLevelNormal && !window.hidden) {
                [windows addObject:window];
            }
        }
    }
    return windows;
}

#pragma mark - Controller

@interface DYLiteXuuZEntryController : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, strong) NSTimer *scanTimer;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSDate *> *lastFire;
- (void)refresh;
@end

@implementation DYLiteXuuZEntryController

+ (instancetype)shared {
    static DYLiteXuuZEntryController *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        instance = [DYLiteXuuZEntryController new];
        instance.lastFire = [NSMutableDictionary dictionary];
    });
    return instance;
}

#pragma mark Gesture attach / remove (marked by gesture.name == config key)

- (void)attachToView:(UIView *)view key:(NSString *)key duration:(NSTimeInterval)duration {
    if (!view) return;
    for (UIGestureRecognizer *existing in view.gestureRecognizers) {
        if ([existing.name isEqualToString:key]) return; // already marked
    }
    UILongPressGestureRecognizer *gesture =
        [[UILongPressGestureRecognizer alloc] initWithTarget:self
                                                      action:@selector(xuuzEntryLongPress:)];
    gesture.name = key;
    gesture.minimumPressDuration = duration;
    gesture.allowableMovement = 14;
    // Never swallow the host's own touches: taps and the host long-press
    // menu keep working alongside ours.
    gesture.cancelsTouchesInView = NO;
    gesture.delegate = self;
    [view addGestureRecognizer:gesture];
}

- (void)removeGesturesNamed:(NSSet<NSString *> *)names inView:(UIView *)view depth:(NSInteger)depth {
    if (!view || depth > 60) return;
    for (UIGestureRecognizer *gesture in [view.gestureRecognizers copy]) {
        if (gesture.name && [names containsObject:gesture.name]) {
            [view removeGestureRecognizer:gesture];
        }
    }
    for (UIView *sub in view.subviews) {
        [self removeGesturesNamed:names inView:sub depth:depth + 1];
    }
}

- (void)removeGesturesForDisabledKeys {
    NSMutableSet<NSString *> *disabled = [NSMutableSet set];
    for (NSString *key in XuuZEntryAllKeys()) {
        if (!DYLBool(key, NO)) [disabled addObject:key];
    }
    if (!disabled.count) return;
    for (UIWindow *window in XuuZEntryWindows()) {
        [self removeGesturesNamed:disabled inView:window depth:0];
    }
}

#pragma mark Window scan

/// One recursive walk collecting candidates for every enabled feature.
/// `inTabBar` tracks UITabBar ancestry so the publish "+" in the tab bar
/// is never mistaken for the chat "+" and video candidates under the tab
/// bar are skipped.
- (void)scanView:(UIView *)view
        inTabBar:(BOOL)inTabBar
           depth:(NSInteger)depth
          budget:(NSInteger *)budget
           video:(NSMutableArray<UIView *> *)video
      tabButtons:(NSMutableArray<UIView *> *)tabButtons
       plusViews:(NSMutableArray<UIView *> *)plusViews
      inputViews:(NSMutableArray<UIView *> *)inputViews {
    if (!view || depth > 60 || *budget <= 0) return;
    (*budget)--;
    BOOL nowInTabBar = inTabBar || [view isKindOfClass:[UITabBar class]];
    NSString *classLower = XuuZEntryClassName(view).lowercaseString;
    BOOL ours = [classLower containsString:@"dylite"];
    UIWindow *window = view.window;
    CGRect frame = window ? XuuZEntryFrameInWindow(view) : CGRectZero;
    CGSize winSize = window ? window.bounds.size : CGSizeZero;

    if (!ours && window && XuuZEntryViewVisible(view)) {
        // Video area: a large feed cell / player container. Attaching to
        // the cell (not just the player subview) matters because the
        // overlay controls are usually siblings covering the player.
        if (!nowInTabBar &&
            frame.size.width >= winSize.width * 0.85 &&
            frame.size.height >= winSize.height * 0.45 &&
            XuuZEntryContainsAny(classLower,
                @[@"video", @"player", @"feed", @"aweme", @"cell"])) {
            [video addObject:view];
        }
        // Bottom tab buttons: real UITabBar children, or (custom tab bar)
        // controls sitting in the bottom strip labelled 消息 / 我.
        BOOL isTabButtonClass = [classLower containsString:@"tabbarbutton"] ||
                                [classLower containsString:@"tabbaritem"];
        if (nowInTabBar && (isTabButtonClass ||
            ([view isKindOfClass:[UIControl class]] &&
             frame.size.width >= 30 && frame.size.width <= winSize.width * 0.4))) {
            [tabButtons addObject:view];
        } else if (!nowInTabBar && [view isKindOfClass:[UIControl class]] &&
                   CGRectGetMinY(frame) > winSize.height - 110 &&
                   frame.size.height >= 30 && frame.size.height <= 90) {
            NSString *text = XuuZEntryViewText(view);
            if ([text containsString:@"消息"] ||
                [text isEqualToString:@"我"] || [text hasPrefix:@"我，"] ||
                [text hasPrefix:@"我,"] || [text hasPrefix:@"我 "]) {
                [tabButtons addObject:view];
            }
        }
        // Chat "+" candidates: small control in the lower part of the
        // screen, labelled / classed like a more/plus button, or any
        // small control there (icon-only buttons get filtered later by
        // requiring a neighbouring text input in a chat context).
        if (!nowInTabBar && [view isKindOfClass:[UIControl class]] &&
            frame.size.width >= 20 && frame.size.width <= 64 &&
            frame.size.height >= 20 && frame.size.height <= 64 &&
            CGRectGetMinY(frame) > winSize.height * 0.6) {
            [plusViews addObject:view];
        }
        // Text inputs near the bottom mark a chat/comment composer.
        if (!nowInTabBar &&
            ([view isKindOfClass:[UITextView class]] ||
             [view isKindOfClass:[UITextField class]]) &&
            CGRectGetMinY(frame) > winSize.height * 0.55) {
            [inputViews addObject:view];
        }
    }

    for (UIView *sub in view.subviews) {
        [self scanView:sub inTabBar:nowInTabBar depth:depth + 1 budget:budget
                 video:video tabButtons:tabButtons plusViews:plusViews
            inputViews:inputViews];
        if (*budget <= 0) return;
    }
}

- (BOOL)isChatContextWithInputs:(NSArray<UIView *> *)inputs {
    NSString *vcName = XuuZEntryClassName(DYLTopVC()).lowercaseString;
    if (XuuZEntryContainsAny(vcName, @[@"chat", @"conversation"])) return YES;
    if (inputs.count &&
        XuuZEntryContainsAny(vcName, @[@"message", @"im", @"talk", @"private"])) {
        return YES;
    }
    // Unknown host class names: a bottom composer is enough on its own;
    // the "+" candidate still has to sit next to that composer.
    return inputs.count > 0;
}

- (void)scanAndAttach {
    NSMutableArray<UIView *> *video = [NSMutableArray array];
    NSMutableArray<UIView *> *tabButtons = [NSMutableArray array];
    NSMutableArray<UIView *> *plusViews = [NSMutableArray array];
    NSMutableArray<UIView *> *inputViews = [NSMutableArray array];
    for (UIWindow *window in XuuZEntryWindows()) {
        NSInteger budget = 8000;
        [self scanView:window inTabBar:NO depth:0 budget:&budget
                 video:video tabButtons:tabButtons plusViews:plusViews
            inputViews:inputViews];
    }

    if (DYLBool(kXuuZEntryVideoKey, NO)) {
        // Smallest first, capped: nested cell/container/player matches
        // would otherwise stack up; the handler debounces duplicates.
        [video sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
            CGFloat areaA = a.bounds.size.width * a.bounds.size.height;
            CGFloat areaB = b.bounds.size.width * b.bounds.size.height;
            return areaA < areaB ? NSOrderedAscending
                 : areaA > areaB ? NSOrderedDescending : NSOrderedSame;
        }];
        NSInteger attached = 0;
        for (UIView *view in video) {
            if (attached++ >= 10) break;
            [self attachToView:view key:kXuuZEntryVideoKey duration:0.8];
        }
    }

    if (DYLBool(kXuuZEntryMessageKey, NO) || DYLBool(kXuuZEntryMeKey, NO)) {
        UIView *messageTab = nil;
        UIView *meTab = nil;
        for (UIView *button in tabButtons) {
            NSString *text = XuuZEntryViewText(button);
            if (!messageTab && [text containsString:@"消息"]) messageTab = button;
            if (!meTab && ([text isEqualToString:@"我"] ||
                           [text hasPrefix:@"我，"] || [text hasPrefix:@"我,"] ||
                           [text hasPrefix:@"我 "])) {
                meTab = button;
            }
        }
        // Label-less fallback: the standard five-tab layout puts 消息
        // fourth and 我 fifth.
        if ((!messageTab || !meTab) && tabButtons.count == 5) {
            NSArray<UIView *> *sorted = [tabButtons sortedArrayUsingComparator:
                ^NSComparisonResult(UIView *a, UIView *b) {
                    CGFloat xA = CGRectGetMinX(XuuZEntryFrameInWindow(a));
                    CGFloat xB = CGRectGetMinX(XuuZEntryFrameInWindow(b));
                    return xA < xB ? NSOrderedAscending
                         : xA > xB ? NSOrderedDescending : NSOrderedSame;
                }];
            if (!messageTab) messageTab = sorted[3];
            if (!meTab) meTab = sorted[4];
        }
        if (messageTab && DYLBool(kXuuZEntryMessageKey, NO)) {
            messageTab.userInteractionEnabled = YES;
            [self attachToView:messageTab key:kXuuZEntryMessageKey duration:0.55];
        }
        if (meTab && DYLBool(kXuuZEntryMeKey, NO)) {
            meTab.userInteractionEnabled = YES;
            [self attachToView:meTab key:kXuuZEntryMeKey duration:0.55];
        }
    }

    if (DYLBool(kXuuZEntryChatKey, NO) &&
        [self isChatContextWithInputs:inputViews]) {
        for (UIView *plus in plusViews) {
            CGRect frame = XuuZEntryFrameInWindow(plus);
            NSString *text = XuuZEntryViewText(plus);
            NSString *classLower = XuuZEntryClassName(plus).lowercaseString;
            BOOL looksLikePlus =
                [text containsString:@"+"] || [text containsString:@"更多"] ||
                [text containsString:@"添加"] ||
                XuuZEntryContainsAny(classLower,
                    @[@"plus", @"more", @"expand", @"add"]);
            BOOL nextToInput = NO;
            for (UIView *input in inputViews) {
                CGRect inputFrame = XuuZEntryFrameInWindow(input);
                if (fabs(CGRectGetMidY(frame) - CGRectGetMidY(inputFrame)) < 60 &&
                    CGRectGetMinX(frame) > CGRectGetMinX(inputFrame)) {
                    nextToInput = YES;
                    break;
                }
            }
            if (looksLikePlus || nextToInput) {
                plus.userInteractionEnabled = YES;
                [self attachToView:plus key:kXuuZEntryChatKey duration:0.55];
            }
        }
    }
}

#pragma mark Refresh / timer

- (void)refresh {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; });
        return;
    }
    [self removeGesturesForDisabledKeys];
    if (!XuuZEntryAnyEnabled()) {
        [self.scanTimer invalidate];
        self.scanTimer = nil;
        return;
    }
    [self scanAndAttach];
    if (!self.scanTimer) {
        // Views are recycled as the user scrolls / navigates, so keep
        // re-scanning while any switch is on; the walk is capped.
        self.scanTimer = [NSTimer scheduledTimerWithTimeInterval:1.2
                                                            target:self
                                                          selector:@selector(xuuzEntryScanTick:)
                                                          userInfo:nil
                                                           repeats:YES];
        self.scanTimer.tolerance = 0.4;
    }
}

- (void)xuuzEntryScanTick:(NSTimer *)timer {
    if (!XuuZEntryAnyEnabled()) {
        [self refresh]; // removes gestures and stops the timer
        return;
    }
    [self removeGesturesForDisabledKeys];
    [self scanAndAttach];
}

#pragma mark Panels

- (void)presentPanelTitle:(NSString *)title
                  message:(NSString *)message
                  actions:(NSArray<UIAlertAction *> *)actions
               sourceView:(UIView *)sourceView {
    UIViewController *top = DYLTopVC();
    if (!top || [top isKindOfClass:[UIAlertController class]] ||
        [top isKindOfClass:[DYLiteSettingsViewController class]]) {
        return;
    }
    UIAlertController *sheet =
        [UIAlertController alertControllerWithTitle:title
                                            message:message
                                     preferredStyle:UIAlertControllerStyleActionSheet];
    for (UIAlertAction *action in actions) [sheet addAction:action];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消"
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    UIPopoverPresentationController *popover = sheet.popoverPresentationController;
    if (popover && sourceView) {
        popover.sourceView = sourceView;
        popover.sourceRect = sourceView.bounds;
    }
    [top presentViewController:sheet animated:YES completion:nil];
}

- (void)presentChatPanelFromView:(UIView *)sourceView {
    UIAlertAction *settings =
        [UIAlertAction actionWithTitle:@"打开设置"
                                 style:UIAlertActionStyleDefault
                               handler:^(__unused UIAlertAction *action) {
            [DYLiteSettingsViewController present];
        }];
    UIAlertAction *tts =
        [UIAlertAction actionWithTitle:@"文字转语音"
                                 style:UIAlertActionStyleDefault
                               handler:^(__unused UIAlertAction *action) {
            DYLToast(@"文字转语音入口（占位）：后续模块接入后从这里打开。");
        }];
    [self presentPanelTitle:@"聊天快捷面板" message:nil
                    actions:@[settings, tts] sourceView:sourceView];
}

- (void)presentKeywordPanelFromView:(UIView *)sourceView {
    UIAlertAction *settings =
        [UIAlertAction actionWithTitle:@"打开设置"
                                 style:UIAlertActionStyleDefault
                               handler:^(__unused UIAlertAction *action) {
            [DYLiteSettingsViewController present];
        }];
    UIAlertAction *about =
        [UIAlertAction actionWithTitle:@"配置说明"
                                 style:UIAlertActionStyleDefault
                               handler:^(__unused UIAlertAction *action) {
            DYLToast(@"关键词回复配置（占位）：规则编辑后续在设置页接入，这里先留入口。");
        }];
    [self presentPanelTitle:@"关键词回复配置"
                    message:@"长按「消息」调出的配置入口（占位）"
                    actions:@[settings, about] sourceView:sourceView];
}

#pragma mark Gesture handling

- (void)xuuzEntryLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    NSString *key = gesture.name;
    if (!key.length || !DYLBool(key, NO)) return; // switched off: no-op
    NSDate *last = self.lastFire[key];
    if (last && -[last timeIntervalSinceNow] < 0.9) return; // nested dupes
    self.lastFire[key] = [NSDate date];

    UIViewController *top = DYLTopVC();
    if (!top || [top isKindOfClass:[UIAlertController class]] ||
        [top isKindOfClass:[DYLiteSettingsViewController class]]) {
        return;
    }
    if ([key isEqualToString:kXuuZEntryVideoKey] ||
        [key isEqualToString:kXuuZEntryMeKey]) {
        [DYLiteSettingsViewController present];
    } else if ([key isEqualToString:kXuuZEntryChatKey]) {
        // The view may have been recycled out of the chat page since the
        // gesture was attached; re-check context before showing a panel.
        NSMutableArray<UIView *> *inputs = [NSMutableArray array];
        UIWindow *window = gesture.view.window;
        if (window) {
            NSInteger budget = 8000;
            NSMutableArray<UIView *> *unused = [NSMutableArray array];
            [self scanView:window inTabBar:NO depth:0 budget:&budget
                     video:unused tabButtons:unused plusViews:unused
                inputViews:inputs];
        }
        if ([self isChatContextWithInputs:inputs]) {
            [self presentChatPanelFromView:gesture.view];
        }
    } else if ([key isEqualToString:kXuuZEntryMessageKey]) {
        [self presentKeywordPanelFromView:gesture.view];
    }
}

#pragma mark UIGestureRecognizerDelegate

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:
        (UIGestureRecognizer *)otherGestureRecognizer {
    return YES; // never block the host's own gestures
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
       shouldReceiveTouch:(UITouch *)touch {
    if (![gestureRecognizer.name isEqualToString:kXuuZEntryVideoKey]) {
        return YES;
    }
    // Video area only: ignore touches on overlay controls (like/comment
    // buttons etc.) and on the bottom tab strip the cell extends under.
    UIView *view = touch.view;
    while (view && view != gestureRecognizer.view) {
        if ([view isKindOfClass:[UIControl class]]) return NO;
        view = view.superview;
    }
    UIWindow *window = gestureRecognizer.view.window;
    if (window) {
        CGPoint point = [touch locationInView:window];
        if (point.y > window.bounds.size.height - 90) return NO;
    }
    return YES;
}

@end

#pragma mark - Install

void DYLiteXuuZEntryInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        DYLiteXuuZEntryController *controller =
            [DYLiteXuuZEntryController shared];
        [[NSNotificationCenter defaultCenter]
            addObserverForName:DYLiteSettingsChangedNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
            NSString *key = note.userInfo[@"key"];
            // Ignore unrelated flips while everything here is off; the
            // removal scan would find nothing anyway.
            if (key.length && ![key hasPrefix:@"xuuz.entry."] &&
                !XuuZEntryAnyEnabled()) {
                return;
            }
            [controller refresh];
        }];
        [[NSNotificationCenter defaultCenter]
            addObserverForName:UIApplicationDidBecomeActiveNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(__unused NSNotification *note) {
            [controller refresh];
        }];
    });
    [[DYLiteXuuZEntryController shared] refresh];
}
