// DYLiteFixCopyDesc.m — see header. ARC required.
// Only DYLiteCore API is used (DYLBool / DYLToast /
// DYLiteSettingsChangedNotification); no DYLHook, no host selectors.
#import "DYLiteFixCopyDesc.h"
#import "DYLiteCore.h"
#import <objc/runtime.h>

static NSString * const kDYLCDKey = @"extra.dyyy.gesture.copyDesc";

static BOOL DYLCDEnabled(void) { return DYLBool(kDYLCDKey, NO); }

// Associated-object keys (addresses only). Distinct from any other
// module's markers, so copyBio's recognizer is never mistaken for ours.
static char kDYLCDGestureKey;
static char kDYLCDOrigInteractionKey;

#pragma mark - Label classification

static BOOL DYLCDContainsAny(NSString *haystack, NSArray<NSString *> *needles) {
    for (NSString *needle in needles) {
        if ([haystack containsString:needle]) return YES;
    }
    return NO;
}

/// Class names of the label plus up to `levels` ancestors, lowercased
/// and joined, for keyword matching. Ancestors matter because the
/// description container often carries the telling name (e.g. an
/// AwemeDesc container holding a plain UILabel).
static NSString *DYLCDClassChain(UILabel *label, NSUInteger levels) {
    NSMutableString *chain = [NSMutableString string];
    UIView *view = label;
    for (NSUInteger i = 0; view && i <= levels; i++, view = view.superview) {
        [chain appendFormat:@"%@|", NSStringFromClass(view.class).lowercaseString];
    }
    return chain;
}

static NSString *DYLCDLabelText(UILabel *label) {
    NSString *text = label.text ?: label.attributedText.string;
    return [text stringByTrimmingCharactersInSet:
                NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
}

/// Pure numbers / counts / timestamps ("12.3万", "00:15", "2024-01-01")
/// are never a video description.
static BOOL DYLCDLooksLikeCount(NSString *text) {
    static NSCharacterSet *countChars;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        countChars = [NSCharacterSet characterSetWithCharactersInString:
                          @"0123456789.,:：/万亿wWkK%+- "];
    });
    return [text rangeOfCharacterFromSet:countChars.invertedSet].location ==
           NSNotFound;
}

/// Multi-line as actually rendered: explicit newline, or the text
/// wraps past one line at the label's current width, or the label is
/// allowed multiple lines and is taller than a single line.
static BOOL DYLCDIsMultiline(UILabel *label, NSString *text) {
    if ([text containsString:@"\n"]) return YES;
    if (!label.font) return NO;
    CGFloat lineHeight = label.font.lineHeight;
    if (lineHeight <= 0) return NO;
    if (label.numberOfLines != 1 &&
        CGRectGetHeight(label.bounds) > lineHeight * 1.5) return YES;
    CGFloat width = CGRectGetWidth(label.bounds);
    if (width <= 0) return NO;
    CGRect fitted = [text boundingRectWithSize:CGSizeMake(width, CGFLOAT_MAX)
                                       options:NSStringDrawingUsesLineFragmentOrigin
                                    attributes:@{NSFontAttributeName: label.font}
                                       context:nil];
    return CGRectGetHeight(fitted) > lineHeight * 1.4;
}

/// Whether this label currently looks like a video description.
/// `windowRect` is the label's frame in window coordinates (pass
/// CGRectNull at press time to skip the geometry tiers and only
/// re-validate class/text, since the label may have scrolled).
static BOOL DYLCDIsDescLabel(UILabel *label, CGRect windowRect,
                             CGSize windowSize) {
    NSString *text = DYLCDLabelText(label);
    if (text.length < 2 || DYLCDLooksLikeCount(text)) return NO;

    NSString *ownClass = NSStringFromClass(label.class).lowercaseString;
    NSString *chain = DYLCDClassChain(label, 5);

    // Never ours: DYLite's own UI and system alerts.
    if (DYLCDContainsAny(chain, @[@"dylite", @"alert"])) return NO;
    // Bio / introduction / signature belong to gesture.copyBio.
    // Checked on the whole chain: a "UserDesc"/"ProfileDesc" label is
    // a bio even though it also contains "Desc".
    if (DYLCDContainsAny(chain, @[@"bio", @"introduction", @"signature",
                                  @"profiledesc", @"userdesc", @"简介"]))
        return NO;
    // Comment text has its own copy path; don't double-attach.
    if (DYLCDContainsAny(chain, @[@"comment"])) return NO;
    // Nickname / music / counters / chrome, judged on the label's own
    // class (an author-info ancestor may legitimately wrap the desc).
    if (DYLCDContainsAny(ownClass, @[@"nickname", @"username", @"authorname",
                                     @"music", @"song", @"count", @"like",
                                     @"follow", @"tabbar", @"navigation",
                                     @"badge", @"button", @"timestamp",
                                     @"datetime", @"location"]))
        return NO;
    // Labels inside controls are not descriptions.
    for (UIView *v = label.superview; v; v = v.superview) {
        if ([v isKindOfClass:UIButton.class] ||
            [v isKindOfClass:UITextField.class] ||
            [v isKindOfClass:UITextView.class] ||
            [v isKindOfClass:UINavigationBar.class] ||
            [v isKindOfClass:UITabBar.class]) return NO;
    }

    BOOL hasGeometry = !CGRectIsNull(windowRect) && windowSize.height > 0;
    // Press-time re-validation (no geometry): the label already passed
    // a scan tier when the recognizer was attached, so only the
    // exclusion checks above are re-applied — that is what stops a
    // cell-reused label now showing a bio/comment from copying here,
    // without re-litigating which tier originally matched.
    if (!hasGeometry) return YES;

    BOOL lowerHalf = CGRectGetMidY(windowRect) > windowSize.height * 0.5;
    // Right-hand action column (like/comment/share counts) is narrow
    // and hugs the trailing edge; descriptions span most of the width.
    BOOL wideEnough = windowSize.width <= 0 ||
        CGRectGetWidth(windowRect) > windowSize.width * 0.4;

    // Desc/Caption anywhere in the near chain is a strong signal.
    // Aweme is not: half the feed hierarchy is Aweme-named, so it
    // only counts on the label itself or its immediate container.
    if (DYLCDContainsAny(chain, @[@"desc", @"caption"])) return YES;
    if (DYLCDContainsAny(DYLCDClassChain(label, 1), @[@"aweme"])) return YES;
    // Title/Content are generic names (nav titles, comment bodies…),
    // so they only count in the lower half where feed captions live.
    if (DYLCDContainsAny(chain, @[@"title", @"content"]) &&
        lowerHalf && wideEnough) return YES;
    // Geometry tier: multi-line text in the lower half.
    if (lowerHalf && wideEnough && text.length >= 8 &&
        DYLCDIsMultiline(label, text)) return YES;
    return NO;
}

#pragma mark - Manager

@interface DYLiteFixCopyDescManager : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, assign) BOOL installed;
@property (nonatomic, strong, nullable) NSTimer *scanTimer;
@property (nonatomic, assign) BOOL scanning;
/// Labels we attached to (weak: reused/dead labels drop out alone),
/// so switching off can remove exactly our recognizers.
@property (nonatomic, strong) NSHashTable<UILabel *> *touchedLabels;
- (void)install;
- (void)refresh;
@end

@implementation DYLiteFixCopyDescManager

+ (instancetype)shared {
    static DYLiteFixCopyDescManager *manager;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        manager = [[DYLiteFixCopyDescManager alloc] init];
    });
    return manager;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _touchedLabels = [NSHashTable weakObjectsHashTable];
    }
    return self;
}

- (void)install {
    @synchronized (self) {
        if (self.installed) return;
        self.installed = YES;
    }
    [[NSNotificationCenter defaultCenter]
        addObserver:self
           selector:@selector(settingsChanged:)
               name:DYLiteSettingsChangedNotification
             object:nil];
    dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; });
}

- (void)settingsChanged:(NSNotification *)note {
    NSString *key = note.userInfo[@"key"];
    if (key.length && ![key isEqualToString:kDYLCDKey]) return;
    dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; });
}

/// Start/stop the 1s scan to match the switch. Main thread only.
- (void)refresh {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; });
        return;
    }
    if (DYLCDEnabled()) {
        if (!self.scanTimer) {
            NSTimer *timer = [NSTimer timerWithTimeInterval:1.0
                                                     target:self
                                                   selector:@selector(scanTick)
                                                   userInfo:nil
                                                    repeats:YES];
            timer.tolerance = 0.2;
            // Common modes so scanning continues while the feed scrolls.
            [[NSRunLoop mainRunLoop] addTimer:timer
                                      forMode:NSRunLoopCommonModes];
            self.scanTimer = timer;
        }
        [self scanTick]; // don't wait a second for the first attach
    } else {
        [self.scanTimer invalidate];
        self.scanTimer = nil;
        [self detachAll];
    }
}

- (void)scanTick {
    if (!DYLCDEnabled() || self.scanning) return;
    self.scanning = YES;
    @try {
        for (UIWindow *window in [self visibleWindows]) {
            [self scanWindow:window];
        }
    } @catch (__unused NSException *e) {
        // Host view tree changed mid-scan; next tick retries.
    }
    self.scanning = NO;
}

- (NSArray<UIWindow *> *)visibleWindows {
    NSMutableArray<UIWindow *> *windows = [NSMutableArray array];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (!window.hidden && window.alpha > 0.05) [windows addObject:window];
        }
    }
    if (!windows.count) {
        for (UIWindow *window in UIApplication.sharedApplication.windows) {
            if (!window.hidden && window.alpha > 0.05) [windows addObject:window];
        }
    }
    return windows;
}

- (void)scanWindow:(UIWindow *)window {
    // Iterative DFS with a hard budget: a feed hierarchy is deep and
    // this runs every second, so never walk it unbounded.
    const NSUInteger kMaxViews = 4000;
    const NSUInteger kMaxAttachPerScan = 64;
    NSUInteger visited = 0, attached = 0;
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:window];
    while (stack.count && visited < kMaxViews) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        visited++;
        if (view.hidden || view.alpha < 0.05) continue; // prune subtree
        if ([view isKindOfClass:UILabel.class] &&
            attached < kMaxAttachPerScan) {
            UILabel *label = (UILabel *)view;
            if (!objc_getAssociatedObject(label, &kDYLCDGestureKey)) {
                CGRect rect = [label convertRect:label.bounds toView:window];
                BOOL onScreen = CGRectIntersectsRect(rect, window.bounds) &&
                                CGRectGetWidth(rect) > 0 &&
                                CGRectGetHeight(rect) > 0;
                if (onScreen &&
                    DYLCDIsDescLabel(label, rect, window.bounds.size)) {
                    [self attachToLabel:label];
                    attached++;
                }
            }
        }
        [stack addObjectsFromArray:view.subviews];
    }
}

- (void)attachToLabel:(UILabel *)label {
    if (objc_getAssociatedObject(label, &kDYLCDGestureKey)) return;
    if (!objc_getAssociatedObject(label, &kDYLCDOrigInteractionKey)) {
        objc_setAssociatedObject(label, &kDYLCDOrigInteractionKey,
                                 @(label.userInteractionEnabled),
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    label.userInteractionEnabled = YES;
    UILongPressGestureRecognizer *gesture =
        [[UILongPressGestureRecognizer alloc]
            initWithTarget:self action:@selector(handleLongPress:)];
    gesture.minimumPressDuration = 0.5;
    gesture.numberOfTouchesRequired = 1;
    gesture.cancelsTouchesInView = NO;  // don't steal the host's touches
    gesture.delaysTouchesBegan = NO;
    gesture.delegate = self;
    [label addGestureRecognizer:gesture];
    // The label retains the recognizer through this association; the
    // recognizer's view/target references are weak, so no cycle.
    objc_setAssociatedObject(label, &kDYLCDGestureKey, gesture,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [self.touchedLabels addObject:label];
}

- (void)detachAll {
    for (UILabel *label in self.touchedLabels.allObjects) {
        UILongPressGestureRecognizer *gesture =
            objc_getAssociatedObject(label, &kDYLCDGestureKey);
        if (gesture) [label removeGestureRecognizer:gesture];
        NSNumber *orig =
            objc_getAssociatedObject(label, &kDYLCDOrigInteractionKey);
        if (orig) label.userInteractionEnabled = orig.boolValue;
        objc_setAssociatedObject(label, &kDYLCDGestureKey, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(label, &kDYLCDOrigInteractionKey, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [self.touchedLabels removeAllObjects];
}

#pragma mark Gesture

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:
        (UIGestureRecognizer *)otherGestureRecognizer {
    return YES; // never block the host's own gestures
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    if (!DYLCDEnabled()) return; // switch re-checked at press time
    if (![gesture.view isKindOfClass:UILabel.class]) return;
    UILabel *label = (UILabel *)gesture.view;
    // Cells get reused: re-validate so a label recycled into a bio /
    // comment / nickname doesn't copy under this switch.
    if (!DYLCDIsDescLabel(label, CGRectNull, CGSizeZero)) return;
    NSString *text = DYLCDLabelText(label);
    if (!text.length) return;
    [UIPasteboard generalPasteboard].string = text;
    DYLToast(@"已复制文案");
}

@end

void DYLiteFixCopyDescInstall(void) {
    [[DYLiteFixCopyDescManager shared] install];
}
