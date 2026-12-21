// DYLiteFixCopyBio.m — extra.dyyy.gesture.copyBio 长按简介复制简介.
// Written from scratch. Only DYLiteCore API used: DYLBool / DYLToast /
// DYLTopVC / DYLiteSettingsChangedNotification. No method hooks at all
// (UIView/UILabel etc. selectors are owned by other modules and DYLHook
// is first-wins), so identification is a bounded 1s scan that runs only
// while the switch is on.
#import "DYLiteFixCopyBio.h"
#import "DYLiteCore.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static NSString * const kDYLCopyBioKey = @"extra.dyyy.gesture.copyBio";

// Associated-object keys: our recognizer (also the de-dupe marker) and
// the view's original userInteractionEnabled, restored on removal.
static char kDYLCopyBioRecognizerKey;
static char kDYLCopyBioOriginalInteractionKey;

#pragma mark - Text helpers

static NSString *DYLCopyBioTrimmed(NSString *text) {
    if (![text isKindOfClass:[NSString class]]) return @"";
    return [text stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

/// Current text of a candidate view, trimmed; @"" for anything else.
static NSString *DYLCopyBioTextOfView(UIView *view) {
    NSString *raw = nil;
    if ([view isKindOfClass:[UILabel class]]) {
        UILabel *label = (UILabel *)view;
        raw = label.text;
        if (raw.length == 0) raw = label.attributedText.string;
    } else if ([view isKindOfClass:[UITextView class]]) {
        UITextView *textView = (UITextView *)view;
        raw = textView.text;
        if (raw.length == 0) raw = textView.attributedText.string;
    }
    return DYLCopyBioTrimmed(raw);
}

static BOOL DYLCopyBioContainsAny(NSString *haystack, NSArray<NSString *> *needles) {
    for (NSString *needle in needles) {
        if ([haystack rangeOfString:needle
                            options:NSCaseInsensitiveSearch].location != NSNotFound) {
            return YES;
        }
    }
    return NO;
}

/// Button/tab/count/nickname-ish texts that are never a bio, however the
/// view is classed. Short exact matches + a few metadata prefixes.
static BOOL DYLCopyBioIsExcludedText(NSString *text) {
    if (text.length == 0) return YES;
    static NSSet<NSString *> *exact = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        exact = [NSSet setWithObjects:
                 @"关注", @"已关注", @"互相关注", @"关注中", @"私信", @"分享",
                 @"编辑资料", @"编辑主页", @"设置", @"作品", @"喜欢", @"收藏",
                 @"粉丝", @"获赞", @"推荐", @"同城", @"直播", @"商城", @"消息",
                 @"我", @"首页", @"朋友", @"搜索", @"更多", @"展开", @"收起",
                 @"查看更多", @"暂无简介", @"这个人很懒，什么都没留下",
                 @"这个人很懒,什么都没留下", nil];
    });
    if ([exact containsObject:text]) return YES;
    // Profile metadata lines sitting next to the bio, not the bio itself.
    for (NSString *prefix in @[@"抖音号", @"IP属地", @"ip属地"]) {
        if ([text hasPrefix:prefix]) return YES;
    }
    // Pure counts ("1.2万", "345", "98.6w") are follower/like numbers.
    if (text.length <= 10) {
        NSCharacterSet *countChars =
            [NSCharacterSet characterSetWithCharactersInString:@"0123456789.,万千wWkK+-"];
        if ([text rangeOfCharacterFromSet:[countChars invertedSet]].location == NSNotFound) {
            return YES;
        }
    }
    return NO;
}

#pragma mark - Candidate identification

/// YES when `view` (UILabel / non-editable UITextView) looks like a
/// profile bio. Three routes, strongest first:
///  1. own class name contains Bio/Signature/Intro (len >= 2), or
///     Desc/Profile (len >= 4 — those names are broader);
///  2. an ancestor (<= 6 levels) class name contains Bio/Signature/Intro;
///  3. text features inside a profile-ish top VC: multi-line or long
///     wrapped text in a non-bold, body-sized font.
/// Nickname/button lookalikes (inside a control/nav/tab bar, big bold
/// single line, excluded text) are rejected on every route.
static BOOL DYLCopyBioIsCandidate(UIView *view, NSString *text, BOOL profileContext) {
    BOOL isLabel = [view isKindOfClass:[UILabel class]];
    BOOL isTextView = [view isKindOfClass:[UITextView class]];
    if (!isLabel && !isTextView) return NO;
    if (isTextView && ((UITextView *)view).isEditable) return NO; // an input, not a bio
    if (DYLCopyBioIsExcludedText(text)) return NO;
    if (view.bounds.size.width <= 0 || view.bounds.size.height <= 0) return NO;

    // Ancestor walk: reject controls/bars, remember bio-ish containers.
    BOOL ancestorBio = NO;
    UIView *ancestor = view.superview;
    for (NSUInteger depth = 0; ancestor != nil && depth < 8; depth++) {
        if ([ancestor isKindOfClass:[UIControl class]] ||
            [ancestor isKindOfClass:[UINavigationBar class]] ||
            [ancestor isKindOfClass:[UITabBar class]]) {
            return NO;
        }
        if (depth < 6 && !ancestorBio) {
            NSString *ancestorClass = NSStringFromClass([ancestor class]);
            ancestorBio = DYLCopyBioContainsAny(ancestorClass,
                                                @[@"Bio", @"Signature", @"Intro"]);
        }
        ancestor = ancestor.superview;
    }

    NSString *ownClass = NSStringFromClass([view class]);
    if (DYLCopyBioContainsAny(ownClass, @[@"Bio", @"Signature", @"Intro"])) {
        return text.length >= 2;
    }
    if (ancestorBio) return text.length >= 2;
    if (DYLCopyBioContainsAny(ownClass, @[@"Desc", @"Profile"])) {
        return text.length >= 4;
    }

    // Text-feature route: only on a profile-ish page, otherwise long
    // labels everywhere (comments, video captions) would qualify.
    if (!profileContext) return NO;
    BOOL multiline = [text containsString:@"\n"];
    if (!multiline && text.length < 16) return NO; // short single line: nickname/tag
    if (isLabel) {
        UILabel *label = (UILabel *)view;
        if (!multiline && label.numberOfLines == 1) return NO;
        UIFont *font = label.font;
        if (font != nil) {
            if (font.pointSize >= 18.0) return NO; // nickname-sized
            BOOL bold = (font.fontDescriptor.symbolicTraits &
                         UIFontDescriptorTraitBold) != 0;
            if (bold && !multiline && text.length < 24) return NO;
        }
    }
    return YES;
}

/// Heuristic: is the top view controller a profile page?
static BOOL DYLCopyBioProfileContext(void) {
    UIViewController *top = DYLTopVC();
    if (top == nil) return NO;
    NSString *cls = NSStringFromClass([top class]);
    return DYLCopyBioContainsAny(cls, @[@"Profile", @"UserCenter", @"HomePage",
                                        @"Personal", @"OthersHome", @"MinePage",
                                        @"AccountHome"]);
}

#pragma mark - Handler

@interface DYLiteFixCopyBioHandler : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, strong, nullable) NSTimer *timer;
/// Views we tagged, weakly held, so switching off can untag them all.
@property (nonatomic, strong) NSHashTable<UIView *> *taggedViews;
+ (instancetype)sharedHandler;
- (void)refresh; // start/stop timer + untag, per current switch value
@end

@implementation DYLiteFixCopyBioHandler

+ (instancetype)sharedHandler {
    static DYLiteFixCopyBioHandler *handler = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        handler = [[DYLiteFixCopyBioHandler alloc] init];
    });
    return handler;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _taggedViews = [NSHashTable weakObjectsHashTable];
    }
    return self;
}

- (BOOL)enabled {
    return DYLBool(kDYLCopyBioKey, NO);
}

- (void)settingsChanged:(NSNotification *)note {
    // Only our key (or an unknown key) can change our state.
    NSDictionary *info = note.userInfo;
    id changed = info != nil ? info[@"key"] : nil;
    if ([changed isKindOfClass:[NSString class]] &&
        ![(NSString *)changed isEqualToString:kDYLCopyBioKey]) {
        return;
    }
    [self refresh];
}

- (void)refresh {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; });
        return;
    }
    if ([self enabled]) {
        if (self.timer == nil) {
            NSTimer *timer = [NSTimer timerWithTimeInterval:1.0
                                                     target:self
                                                   selector:@selector(scanTick)
                                                   userInfo:nil
                                                    repeats:YES];
            [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
            self.timer = timer;
        }
        [self scanTick]; // tag what's already on screen, don't wait 1s
    } else {
        [self.timer invalidate];
        self.timer = nil;
        [self untagAll];
    }
}

#pragma mark Tagging

- (void)tagView:(UIView *)view {
    if (objc_getAssociatedObject(view, &kDYLCopyBioRecognizerKey) != nil) return;
    UILongPressGestureRecognizer *press =
        [[UILongPressGestureRecognizer alloc] initWithTarget:self
                                                      action:@selector(longPressed:)];
    press.minimumPressDuration = 0.5;
    press.cancelsTouchesInView = NO; // host tap/expand on the bio still works
    press.delegate = self;
    objc_setAssociatedObject(view, &kDYLCopyBioOriginalInteractionKey,
                             @(view.userInteractionEnabled),
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    view.userInteractionEnabled = YES; // UILabel defaults to NO
    [view addGestureRecognizer:press];
    objc_setAssociatedObject(view, &kDYLCopyBioRecognizerKey, press,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [self.taggedViews addObject:view];
}

- (void)untagView:(UIView *)view {
    id stored = objc_getAssociatedObject(view, &kDYLCopyBioRecognizerKey);
    if ([stored isKindOfClass:[UIGestureRecognizer class]]) {
        [view removeGestureRecognizer:(UIGestureRecognizer *)stored];
    }
    objc_setAssociatedObject(view, &kDYLCopyBioRecognizerKey, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    id original = objc_getAssociatedObject(view, &kDYLCopyBioOriginalInteractionKey);
    if ([original isKindOfClass:[NSNumber class]]) {
        view.userInteractionEnabled = [(NSNumber *)original boolValue];
    }
    objc_setAssociatedObject(view, &kDYLCopyBioOriginalInteractionKey, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [self.taggedViews removeObject:view];
}

- (void)untagAll {
    // Copy first: untagView mutates the set.
    for (UIView *view in [self.taggedViews allObjects]) {
        [self untagView:view];
    }
}

#pragma mark Scanning

- (void)scanTick {
    if (![self enabled]) { // belt and braces; timer only runs while on
        [self refresh];
        return;
    }
    BOOL profileContext = DYLCopyBioProfileContext();
    __block NSUInteger budget = 4000; // bounded walk per tick
    for (UIWindow *window in [self visibleWindows]) {
        [self scanView:window profileContext:profileContext budget:&budget depth:0];
        if (budget == 0) break;
    }
}

- (NSArray<UIWindow *> *)visibleWindows {
    NSMutableArray<UIWindow *> *windows = [NSMutableArray array];
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (!window.hidden && window.alpha > 0.01 &&
                window.windowLevel == UIWindowLevelNormal) {
                [windows addObject:window];
            }
        }
    }
    if (windows.count == 0) {
        UIWindow *key = [UIApplication sharedApplication].keyWindow;
        if (key != nil) [windows addObject:key];
    }
    return windows;
}

- (void)scanView:(UIView *)view
  profileContext:(BOOL)profileContext
          budget:(NSUInteger *)budget
           depth:(NSUInteger)depth {
    if (*budget == 0 || depth > 40) return;
    (*budget)--;
    if (view.hidden || view.alpha < 0.05) return; // invisible subtree

    if ([view isKindOfClass:[UILabel class]] ||
        [view isKindOfClass:[UITextView class]]) {
        NSString *text = DYLCopyBioTextOfView(view);
        BOOL candidate = DYLCopyBioIsCandidate(view, text, profileContext);
        BOOL tagged =
            objc_getAssociatedObject(view, &kDYLCopyBioRecognizerKey) != nil;
        if (candidate && !tagged) {
            // Only tag what is actually on screen in its window.
            CGRect inWindow = [view convertRect:view.bounds toView:nil];
            if (view.window != nil &&
                CGRectIntersectsRect(inWindow, view.window.bounds)) {
                [self tagView:view];
            }
        } else if (!candidate && tagged) {
            [self untagView:view]; // reused cell / text changed under us
        }
    }

    // Copy: tagging doesn't mutate subviews, but host layout might.
    for (UIView *subview in [view.subviews copy]) {
        [self scanView:subview profileContext:profileContext
                budget:budget depth:depth + 1];
        if (*budget == 0) return;
    }
}

#pragma mark Gesture

// Coexist with host recognizers (e.g. selectable UITextView's own menu).
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:
        (UIGestureRecognizer *)otherGestureRecognizer {
    return YES;
}

- (void)longPressed:(UILongPressGestureRecognizer *)press {
    if (press.state != UIGestureRecognizerStateBegan) return;
    if (![self enabled]) return; // switch flipped off after tagging
    UIView *view = press.view;
    if (view == nil) return;
    // Re-read + re-validate: the view may have been reused since tagging.
    NSString *text = DYLCopyBioTextOfView(view);
    if (!DYLCopyBioIsCandidate(view, text, DYLCopyBioProfileContext())) return;
    [UIPasteboard generalPasteboard].string = text;
    DYLToast(@"已复制简介");
}

@end

#pragma mark - Installer

void DYLiteFixCopyBioInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        DYLiteFixCopyBioHandler *handler = [DYLiteFixCopyBioHandler sharedHandler];
        [[NSNotificationCenter defaultCenter]
            addObserver:handler
               selector:@selector(settingsChanged:)
                   name:DYLiteSettingsChangedNotification
                 object:nil];
    });
    // refresh hops to the main queue itself when needed.
    [[DYLiteFixCopyBioHandler sharedHandler] refresh];
}
