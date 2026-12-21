// DYLiteFixCopyMusic.m
// extra.dyyy.gesture.copyMusic — 评论音乐点击复制.
//
// Scan-based, no method hooks at all (so nothing here can collide with a
// selector another module owns): while the switch is on, a 1s timer walks
// the visible view tree and attaches one tap gesture to each UILabel /
// UIButton that looks like a music name. The gesture never blocks the
// host's own handling (cancelsTouchesInView = NO, no touch delays, and
// the delegate allows simultaneous recognition), so tapping still opens
// the music page exactly as before — it additionally copies the name.
//
// Only DYLiteCore API is used: DYLBool / DYLToast /
// DYLiteSettingsChangedNotification. ARC required.
#import "DYLiteFixCopyMusic.h"
#import "DYLiteCore.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static NSString * const kDYLCMKey = @"extra.dyyy.gesture.copyMusic";

static BOOL DYLCMEnabled(void) { return DYLBool(kDYLCMKey, NO); }

#pragma mark - Text extraction / recognition / cleaning

/// Visible text of a candidate view (label text or button title).
static NSString * _Nullable DYLCMText(UIView *view) {
    if ([view isKindOfClass:[UILabel class]]) return ((UILabel *)view).text;
    if ([view isKindOfClass:[UIButton class]]) {
        UIButton *button = (UIButton *)view;
        return button.currentTitle ?: [button titleForState:UIControlStateNormal];
    }
    return nil;
}

/// YES when the view (or a near ancestor, e.g. a music cell/container)
/// has a music-ish class name, or its text carries a music marker.
static BOOL DYLCMIsMusicView(UIView *view, NSString *text) {
    if (text.length == 0 || text.length > 200) return NO;

    for (NSString *marker in @[@"♪", @"♫", @"原声", @"音乐", @"的原声", @"BGM", @"bgm"]) {
        if ([text containsString:marker]) return YES;
    }

    UIView *probe = view;
    for (NSInteger level = 0; probe && level < 3; level++, probe = probe.superview) {
        NSString *cls = NSStringFromClass([probe class]);
        for (NSString *keyword in @[@"Music", @"Song", @"Audio"]) {
            if ([cls rangeOfString:keyword
                           options:NSCaseInsensitiveSearch].location != NSNotFound) {
                return YES;
            }
        }
        // Don't let a generic container above a control claim the match.
        if ([probe isKindOfClass:[UIControl class]] && probe != view) break;
    }
    return NO;
}

/// Strip decorative / label prefixes ("♪ ", "原声：", "BGM - ", …) and
/// surrounding whitespace, leaving just the music name. Returns nil when
/// nothing but a generic marker remains.
static NSString * _Nullable DYLCMCleanedName(NSString *raw) {
    NSString *name = [raw stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceAndNewlineCharacterSet]];

    // Decorative symbols are always stripped. Word labels （原声/音乐/BGM)
    // only when followed by a separator, so a real title that merely
    // starts with those words (e.g. 《音乐之声》) survives intact.
    static NSArray<NSString *> *symbols;
    static NSArray<NSString *> *labels;
    static NSCharacterSet *separators;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        symbols = @[@"♪", @"♫", @"♬", @"🎵", @"🎶", @"•", @"·", @"-",
                    @"：", @":", @"|"];
        labels = @[@"原声", @"音乐", @"BGM", @"bgm"];
        separators = [NSCharacterSet characterSetWithCharactersInString:
                      @" ：:-|·•"];
    });

    BOOL stripped = YES;
    while (stripped && name.length > 0) {
        stripped = NO;
        name = [name stringByTrimmingCharactersInSet:
                [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        for (NSString *prefix in symbols) {
            if ([name hasPrefix:prefix]) {
                name = [name substringFromIndex:prefix.length];
                stripped = YES;
                break;
            }
        }
        if (stripped) continue;
        for (NSString *label in labels) {
            if (![name hasPrefix:label]) continue;
            NSUInteger rest = label.length;
            if (rest == name.length ||
                [separators characterIsMember:[name characterAtIndex:rest]]) {
                name = [name substringFromIndex:rest];
                stripped = YES;
            }
            break;
        }
    }
    name = [name stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    // A bare "xxx的原声" is a real (original-sound) name and is kept;
    // only an empty remainder is useless.
    return name.length ? name : nil;
}

#pragma mark - Gesture handler

@interface DYLiteFixCopyMusicHandler : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)handleTap:(UITapGestureRecognizer *)recognizer;
- (void)scan;
- (void)settingsChanged:(NSNotification *)note;
@end

static char kDYLCMAttachedKey;

@implementation DYLiteFixCopyMusicHandler {
    NSTimer *_timer;
}

+ (instancetype)shared {
    static DYLiteFixCopyMusicHandler *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [[self alloc] init]; });
    return instance;
}

#pragma mark Gesture

- (void)handleTap:(UITapGestureRecognizer *)recognizer {
    if (recognizer.state != UIGestureRecognizerStateRecognized) return;
    if (!DYLCMEnabled()) return; // switch checked again at tap time
    UIView *view = recognizer.view;
    if (!view) return;

    // Re-validate: the view may have been reused for non-music content
    // since the gesture was attached.
    NSString *text = DYLCMText(view);
    if (!text || !DYLCMIsMusicView(view, text)) return;

    NSString *name = DYLCMCleanedName(text);
    if (!name) {
        DYLToast(@"未识别到音乐名");
        return;
    }
    [UIPasteboard generalPasteboard].string = name;
    DYLToast([NSString stringWithFormat:@"已复制音乐名：%@", name]);
}

// Never compete with the host's own gestures / button handling.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:
        (UIGestureRecognizer *)otherGestureRecognizer {
    return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
       shouldReceiveTouch:(UITouch *)touch {
    return DYLCMEnabled();
}

#pragma mark Scanning

- (void)attachToView:(UIView *)view {
    if (objc_getAssociatedObject(view, &kDYLCMAttachedKey)) return;

    UITapGestureRecognizer *tap =
        [[UITapGestureRecognizer alloc] initWithTarget:self
                                                action:@selector(handleTap:)];
    tap.delegate = self;
    tap.cancelsTouchesInView = NO;   // host tap still delivered
    tap.delaysTouchesBegan = NO;
    tap.delaysTouchesEnded = NO;
    [view addGestureRecognizer:tap];
    objc_setAssociatedObject(view, &kDYLCMAttachedKey, @YES,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // Labels default to interaction-disabled; the gesture needs touches.
    // (Labels inside a UIControl are skipped by the scanner, so this
    // cannot steal a button's own tap.)
    view.userInteractionEnabled = YES;
}

- (BOOL)isVisible:(UIView *)view inWindow:(UIWindow *)window {
    if (view.hidden || view.alpha < 0.01) return NO;
    if (CGRectIsEmpty(view.bounds)) return NO;
    CGRect frame = [view convertRect:view.bounds toView:window];
    return CGRectIntersectsRect(frame, window.bounds);
}

/// A label nested in a button/control: the control itself is the tap
/// target and will be considered on its own title/class.
- (BOOL)hasControlAncestor:(UIView *)view {
    UIView *probe = view.superview;
    for (NSInteger level = 0; probe && level < 3; level++, probe = probe.superview) {
        if ([probe isKindOfClass:[UIControl class]]) return YES;
    }
    return NO;
}

- (void)scanView:(UIView *)view
        inWindow:(UIWindow *)window
           depth:(NSInteger)depth
          budget:(NSInteger *)budget {
    if (depth > 40 || *budget <= 0) return;
    (*budget)--;

    if (([view isKindOfClass:[UILabel class]] ||
         [view isKindOfClass:[UIButton class]]) &&
        ![self hasControlAncestor:view] &&
        [self isVisible:view inWindow:window]) {
        NSString *text = DYLCMText(view);
        if (text && DYLCMIsMusicView(view, text)) [self attachToView:view];
    }

    for (UIView *subview in view.subviews) {
        if (subview.hidden || subview.alpha < 0.01) continue;
        [self scanView:subview inWindow:window depth:depth + 1 budget:budget];
        if (*budget <= 0) return;
    }
}

- (void)scan {
    if (!DYLCMEnabled()) return;
    NSInteger budget = 8000; // bound the walk on pathological hierarchies
    for (UIWindow *window in [self allWindows]) {
        if (window.hidden || window.alpha < 0.01) continue;
        [self scanView:window inWindow:window depth:0 budget:&budget];
        if (budget <= 0) break;
    }
}

- (NSArray<UIWindow *> *)allWindows {
    NSMutableArray<UIWindow *> *windows = [NSMutableArray array];
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            [windows addObjectsFromArray:((UIWindowScene *)scene).windows];
        }
    }
    if (windows.count == 0) {
        [windows addObjectsFromArray:[UIApplication sharedApplication].windows];
    }
    return windows;
}

#pragma mark Timer lifecycle

- (void)updateTimer {
    if (DYLCMEnabled()) {
        if (!_timer) {
            _timer = [NSTimer timerWithTimeInterval:1.0
                                             target:self
                                           selector:@selector(scan)
                                           userInfo:nil
                                            repeats:YES];
            [[NSRunLoop mainRunLoop] addTimer:_timer
                                      forMode:NSRunLoopCommonModes];
        }
        [self scan]; // attach immediately, don't wait for the first tick
    } else {
        [_timer invalidate];
        _timer = nil;
    }
}

- (void)settingsChanged:(NSNotification *)note {
    id key = note.userInfo[@"key"];
    if (key && ![key isEqual:kDYLCMKey]) return;
    dispatch_async(dispatch_get_main_queue(), ^{ [self updateTimer]; });
}

- (void)start {
    [[NSNotificationCenter defaultCenter]
        addObserver:self
           selector:@selector(settingsChanged:)
               name:DYLiteSettingsChangedNotification
             object:nil];
    [self updateTimer];
}

@end

#pragma mark - Installer

void DYLiteFixCopyMusicInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            [[DYLiteFixCopyMusicHandler shared] start];
        });
    });
}
