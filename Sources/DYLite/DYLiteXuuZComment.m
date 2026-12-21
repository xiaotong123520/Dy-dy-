// DYLiteXuuZComment.m — see DYLiteXuuZComment.h. Original
// implementation: visible-view-tree scanning for the comment input +
// a chained UIControl sendAction: hook for the confirm reminder.
// No host private class is linked or named; unidentifiable elements
// are skipped and every failure path ends in a toast, never a guess.
// All features default OFF.

#import "DYLiteXuuZComment.h"
#import "DYLiteCore.h"
#import <objc/runtime.h>
#import <objc/message.h>

#pragma mark - Keys

#define K(name) (@"xuuz.comment." name)
static NSString *const kEnabled     = K("enabled");
static NSString *const kBluePresets = K("bluePresets");
static NSString *const kMarkLink    = K("blueMarkLink");
static NSString *const kMarkNormal  = K("blueMarkNormal");
static NSString *const kMarkAI      = K("blueMarkAI");
static NSString *const kColorPreview= K("colorPreview");
static NSString *const kColorHex    = K("colorHex");
static NSString *const kConfirmSend = K("confirmBeforeSend");

static const NSInteger kTagFloating = 774601;
static const NSInteger kTagToast    = 774602;
static char kAssocOrigColor;

static BOOL On(NSString *key) {
    @try { return DYLBool(key, NO); } @catch (__unused NSException *e) { return NO; }
}
static NSString *Cfg(NSString *key) {
    @try {
        NSString *v = DYLString(key);
        return [v isKindOfClass:[NSString class]] ? v : nil;
    } @catch (__unused NSException *e) { return nil; }
}
static void SetCfg(NSString *key, NSString *value) {
    @try { DYLSetString(key, value ?: @""); } @catch (__unused NSException *e) {}
}
static void SetOn(NSString *key, BOOL value) {
    @try {
        DYLSetBool(key, value);
        DYLPostSettingsChanged(key);
    } @catch (__unused NSException *e) {}
}
static NSString *Trim(NSString *s) {
    return [s stringByTrimmingCharactersInSet:
        [NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
}

#pragma mark - Colour helpers

static UIColor *ColorFromHex(NSString *hex) {
    NSString *s = Trim(hex ?: @"");
    if ([s hasPrefix:@"#"]) s = [s substringFromIndex:1];
    if (s.length != 6) return nil;
    NSCharacterSet *hexSet = [NSCharacterSet
        characterSetWithCharactersInString:@"0123456789abcdefABCDEF"];
    if ([s rangeOfCharacterFromSet:[hexSet invertedSet]].location
            != NSNotFound) return nil;
    unsigned int rgb = 0;
    if (![[NSScanner scannerWithString:s] scanHexInt:&rgb]) return nil;
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0 alpha:1.0];
}
static NSString *HexFromColor(UIColor *color) {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return @"#007AFF";
    return [NSString stringWithFormat:@"#%02X%02X%02X",
        (unsigned int)lround(MAX(0, MIN(1, r)) * 255),
        (unsigned int)lround(MAX(0, MIN(1, g)) * 255),
        (unsigned int)lround(MAX(0, MIN(1, b)) * 255)];
}
static UIColor *CurrentColor(void) {
    return ColorFromHex(Cfg(kColorHex))
        ?: [UIColor colorWithRed:0 green:122.0 / 255.0 blue:1 alpha:1];
}

#pragma mark - Window / view tree

static UIWindow *KeyWindow(void) {
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows)
                if (w.isKeyWindow) return w;
            UIWindow *first = ((UIWindowScene *)scene).windows.firstObject;
            if (first) return first;
        }
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return [UIApplication sharedApplication].keyWindow;
#pragma clang diagnostic pop
}
static void Collect(UIView *v, NSMutableArray<UIView *> *out, NSUInteger cap) {
    if (!v || out.count >= cap) return;
    [out addObject:v];
    for (UIView *s in v.subviews) {
        if (out.count >= cap) return;
        Collect(s, out, cap);
    }
}
static NSArray<UIView *> *AllViews(void) {
    NSMutableArray<UIView *> *out = [NSMutableArray array];
    UIWindow *w = KeyWindow();
    if (w) Collect(w, out, 3000);
    return out;
}
static void Toast(NSString *msg) {
    if (!msg.length) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *w = KeyWindow();
        if (!w) return;
        [[w viewWithTag:kTagToast] removeFromSuperview];
        UILabel *l = [[UILabel alloc] init];
        l.tag = kTagToast;
        l.text = msg;
        l.numberOfLines = 0;
        l.textAlignment = NSTextAlignmentCenter;
        l.font = [UIFont systemFontOfSize:13];
        l.textColor = [UIColor whiteColor];
        l.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.78];
        l.layer.cornerRadius = 10;
        l.layer.masksToBounds = YES;
        CGFloat width = MIN(CGRectGetWidth(w.bounds) - 48, 340);
        CGSize fit = [l sizeThatFits:CGSizeMake(width - 24, 200)];
        l.frame = CGRectMake((CGRectGetWidth(w.bounds) - width) / 2,
                             CGRectGetHeight(w.bounds) - fit.height - 120,
                             width, fit.height + 18);
        [w addSubview:l];
        [w bringSubviewToFront:l];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(2.6 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [UIView animateWithDuration:0.25 animations:^{
                l.alpha = 0;
            } completion:^(__unused BOOL done) {
                [l removeFromSuperview];
            }];
        });
    });
}

#pragma mark - Input scanning

static BOOL IsOurView(UIView *v) {
    for (UIView *cur = v; cur; cur = cur.superview) {
        if ([NSStringFromClass([cur class])
                hasPrefix:@"DYLiteXuuZComment"]) return YES;
    }
    return NO;
}
static BOOL IsInput(UIView *v) {
    return [v isKindOfClass:[UITextView class]] ||
           [v isKindOfClass:[UITextField class]];
}
static NSString *InputText(UIView *input) {
    if ([input isKindOfClass:[UITextField class]])
        return ((UITextField *)input).text ?: @"";
    if ([input isKindOfClass:[UITextView class]])
        return ((UITextView *)input).text ?: @"";
    return @"";
}
static UIView *FirstResponderInput(void) {
    for (UIView *v in AllViews())
        if (IsInput(v) && v.isFirstResponder && !IsOurView(v)) return v;
    return nil;
}
// Best visible input: first responder wins; otherwise prefer a
// non-empty input nearest the bottom of the window (the comment bar
// lives there), skipping search fields and our own panel fields.
// Returns an empty input too, so callers can tell "empty" apart from
// "not found".
static UIView *ScanInput(void) {
    UIView *first = FirstResponderInput();
    if (first) return first;
    UIWindow *w = KeyWindow();
    UIView *best = nil;
    double bestScore = -1;
    for (UIView *v in AllViews()) {
        if (!IsInput(v) || IsOurView(v)) continue;
        if (v.hidden || v.alpha < 0.05 || !v.window) continue;
        if (CGRectGetWidth(v.bounds) < 40 ||
            CGRectGetHeight(v.bounds) < 20) continue;
        NSString *placeholder = nil;
        if ([v isKindOfClass:[UITextField class]])
            placeholder = ((UITextField *)v).placeholder;
        if ([placeholder containsString:@"搜索"] ||
            [placeholder containsString:@"查找"]) continue;
        CGRect frame = [v convertRect:v.bounds toView:w];
        if (CGRectGetMaxY(frame) <= 0 ||
            CGRectGetMinY(frame) >= CGRectGetHeight(w.bounds)) continue;
        double score = CGRectGetMaxY(frame);
        if (Trim(InputText(v)).length) score += 100000;
        if (score > bestScore) { bestScore = score; best = v; }
    }
    return best;
}
static NSRange InputSelection(UIView *input, NSUInteger textLength) {
    NSRange range = NSMakeRange(NSNotFound, 0);
    if ([input isKindOfClass:[UITextView class]]) {
        range = ((UITextView *)input).selectedRange;
    } else if ([input isKindOfClass:[UITextField class]]) {
        UITextField *field = (UITextField *)input;
        UITextRange *sel = field.selectedTextRange;
        if (sel) {
            NSInteger start = [field offsetFromPosition:field.beginningOfDocument
                                             toPosition:sel.start];
            NSInteger end = [field offsetFromPosition:field.beginningOfDocument
                                           toPosition:sel.end];
            if (start >= 0 && end >= start)
                range = NSMakeRange((NSUInteger)start,
                                    (NSUInteger)(end - start));
        }
    }
    if (range.location == NSNotFound || range.location > textLength)
        return NSMakeRange(0, textLength);      // whole text
    range.length = MIN(range.length, textLength - range.location);
    if (range.length == 0) return NSMakeRange(0, textLength);
    return range;
}
static void SetInputSelection(UIView *input, NSRange range) {
    @try {
        if ([input isKindOfClass:[UITextView class]]) {
            ((UITextView *)input).selectedRange = range;
        } else if ([input isKindOfClass:[UITextField class]]) {
            UITextField *field = (UITextField *)input;
            UITextPosition *start = [field positionFromPosition:field.beginningOfDocument
                                                         offset:(NSInteger)range.location];
            UITextPosition *end = [field positionFromPosition:field.beginningOfDocument
                                                       offset:(NSInteger)(range.location + range.length)];
            if (start && end)
                field.selectedTextRange =
                    [field textRangeFromPosition:start toPosition:end];
        }
    } @catch (__unused NSException *e) {}
}
static void NotifyInputChanged(UIView *input) {
    @try {
        if ([input isKindOfClass:[UITextField class]]) {
            [(UITextField *)input
                sendActionsForControlEvents:UIControlEventEditingChanged];
        } else if ([input isKindOfClass:[UITextView class]]) {
            UITextView *view = (UITextView *)input;
            [[NSNotificationCenter defaultCenter]
                postNotificationName:UITextViewTextDidChangeNotification
                              object:view];
            id delegate = view.delegate;
            if ([delegate respondsToSelector:@selector(textViewDidChange:)])
                [delegate textViewDidChange:view];
        }
    } @catch (__unused NSException *e) {}
}

#pragma mark - Manager

@interface DYLiteXuuZCommentManager : NSObject
@property (nonatomic, weak) UIView *capturedInput;
@property (nonatomic, assign) BOOL capturedFromKeyboard;
@property (nonatomic, assign) BOOL keyboardVisible;
@property (nonatomic, assign) CGFloat keyboardTop;
@property (nonatomic, assign) BOOL bypassConfirm;
+ (instancetype)shared;
- (void)install;
- (UIView *)findInput;
- (BOOL)wrapWithMarkKey:(NSString *)key title:(NSString *)title;
- (void)applyColorToInput:(UIColor *)color;
- (void)restoreInputTint;
- (void)refreshFloatingButton;
@end

@implementation DYLiteXuuZCommentManager

+ (instancetype)shared {
    static DYLiteXuuZCommentManager *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[self alloc] init]; });
    return shared;
}
- (void)install {
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(keyboardWillShow:)
               name:UIKeyboardWillShowNotification object:nil];
    [nc addObserver:self selector:@selector(keyboardWillHide:)
               name:UIKeyboardWillHideNotification object:nil];
    [nc addObserver:self selector:@selector(settingsChanged:)
               name:DYLiteSettingsChangedNotification object:nil];
}
- (void)settingsChanged:(NSNotification *)note {
    NSString *key = note.userInfo[@"key"];
    if (![key hasPrefix:@"xuuz.comment."]) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!On(kEnabled) || !On(kColorPreview)) [self restoreInputTint];
        [self refreshFloatingButton];
    });
}
- (void)keyboardWillShow:(NSNotification *)note {
    NSValue *frame = note.userInfo[UIKeyboardFrameEndUserInfoKey];
    UIWindow *w = KeyWindow();
    self.keyboardTop = frame ? frame.CGRectValue.origin.y
                             : CGRectGetHeight(w.bounds) - 300;
    self.keyboardVisible = YES;
    // First responder may settle a beat after the notification.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(0.05 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        UIView *input = FirstResponderInput();
        if (input) {
            self.capturedInput = input;
            self.capturedFromKeyboard = YES;
        }
        [self refreshFloatingButton];
    });
}
- (void)keyboardWillHide:(__unused NSNotification *)note {
    self.keyboardVisible = NO;
    [self refreshFloatingButton];
}
- (UIView *)findInput {
    UIView *captured = self.capturedInput;
    if (captured && captured.window && !captured.hidden &&
        !IsOurView(captured)) return captured;
    return ScanInput();
}

#pragma mark Floating entry

- (void)refreshFloatingButton {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self refreshFloatingButton];
        });
        return;
    }
    UIWindow *w = KeyWindow();
    if (!w) return;
    UIButton *button = (UIButton *)[w viewWithTag:kTagFloating];
    BOOL show = On(kEnabled) && (On(kBluePresets) || On(kColorPreview)) &&
                self.keyboardVisible && FirstResponderInput() != nil;
    if (!show) {
        [button removeFromSuperview];
        return;
    }
    if (!button) {
        button = [UIButton buttonWithType:UIButtonTypeSystem];
        button.tag = kTagFloating;
        [button setTitle:@"评论色" forState:UIControlStateNormal];
        button.titleLabel.font = [UIFont systemFontOfSize:12
                                                   weight:UIFontWeightMedium];
        [button setTitleColor:[UIColor whiteColor]
                     forState:UIControlStateNormal];
        button.backgroundColor = [[UIColor blackColor]
            colorWithAlphaComponent:0.55];
        button.layer.cornerRadius = 13;
        [button addTarget:self action:@selector(floatingTapped)
         forControlEvents:UIControlEventTouchUpInside];
        [w addSubview:button];
    }
    CGFloat width = 64;
    CGFloat y = MAX(60, self.keyboardTop - 38);
    button.frame = CGRectMake(CGRectGetWidth(w.bounds) - width - 10,
                              y, width, 26);
    [w bringSubviewToFront:button];
}
- (void)floatingTapped {
    DYLiteXuuZCommentPresentPanel();
}

#pragma mark Blue wrap

static BOOL ParseMarkPair(NSString *raw, NSString **openOut,
                          NSString **closeOut) {
    NSString *s = Trim(raw ?: @"");
    if (!s.length) return NO;
    NSRange bar = [s rangeOfString:@"|"];
    if (bar.location != NSNotFound) {
        NSString *open = Trim([s substringToIndex:bar.location]);
        NSString *close = Trim([s substringFromIndex:bar.location + 1]);
        if (!open.length || !close.length) return NO;
        *openOut = open;
        *closeOut = close;
        return YES;
    }
    // Two grapheme clusters minimum: first opens, last closes, so
    // emoji / composed marks survive intact.
    NSMutableArray<NSString *> *clusters = [NSMutableArray array];
    [s enumerateSubstringsInRange:NSMakeRange(0, s.length)
                          options:NSStringEnumerationByComposedCharacterSequences
                       usingBlock:^(NSString *sub, NSRange r,
                                    NSRange er, BOOL *stop) {
        [clusters addObject:sub];
    }];
    if (clusters.count < 2) return NO;
    *openOut = clusters.firstObject;
    *closeOut = clusters.lastObject;
    return YES;
}
- (BOOL)wrapWithMarkKey:(NSString *)key title:(NSString *)title {
    if (!On(kEnabled) || !On(kBluePresets)) {
        Toast(@"先打开总开关和「多类型蓝字预设」再包裹");
        return NO;
    }
    UIView *input = [self findInput];
    if (!input) {
        Toast(@"未找到评论输入框，先点开评论框再用蓝字预设");
        return NO;
    }
    NSString *text = InputText(input);
    if (!Trim(text).length) {
        Toast(@"输入框是空的，先输入评论内容");
        return NO;
    }
    NSString *open = nil, *close = nil;
    if (!ParseMarkPair(Cfg(key), &open, &close)) {
        Toast([NSString stringWithFormat:
            @"「%@」标记对未填写：填两个字符（如「」）或 前|后", title]);
        return NO;
    }
    self.capturedInput = input;
    NSRange range = InputSelection(input, text.length);
    if (!Trim([text substringWithRange:range]).length)
        range = NSMakeRange(0, text.length);
    NSString *target = [text substringWithRange:range];
    if ([target hasPrefix:open] && [target hasSuffix:close] &&
        target.length >= open.length + close.length) {
        Toast([NSString stringWithFormat:@"已经是「%@」标记了", title]);
        return NO;
    }
    // Preserve existing attributes (mentions etc.) when the input
    // carries an attributed string of the same length.
    NSAttributedString *attributed = nil;
    if ([input isKindOfClass:[UITextView class]])
        attributed = ((UITextView *)input).attributedText;
    else if ([input isKindOfClass:[UITextField class]])
        attributed = ((UITextField *)input).attributedText;
    if (attributed.length == text.length && text.length) {
        NSMutableAttributedString *mut = [attributed mutableCopy];
        NSDictionary *attrs = range.length
            ? [attributed attributesAtIndex:range.location
                             effectiveRange:NULL] : @{};
        [mut insertAttributedString:
            [[NSAttributedString alloc] initWithString:close
                                            attributes:attrs]
                            atIndex:range.location + range.length];
        [mut insertAttributedString:
            [[NSAttributedString alloc] initWithString:open
                                            attributes:attrs]
                            atIndex:range.location];
        if ([input isKindOfClass:[UITextView class]])
            ((UITextView *)input).attributedText = mut;
        else
            ((UITextField *)input).attributedText = mut;
    } else {
        NSString *wrapped = [NSString stringWithFormat:@"%@%@%@",
            [text substringToIndex:range.location],
            [NSString stringWithFormat:@"%@%@%@", open, target, close],
            [text substringFromIndex:range.location + range.length]];
        if ([input isKindOfClass:[UITextView class]])
            ((UITextView *)input).text = wrapped;
        else
            ((UITextField *)input).text = wrapped;
    }
    SetInputSelection(input, NSMakeRange(range.location,
        range.length + open.length + close.length));
    NotifyInputChanged(input);
    Toast([NSString stringWithFormat:
        @"已按「%@」包裹，未发送，请检查后手动发送", title]);
    return YES;
}

#pragma mark Colour preview tint

- (void)applyColorToInput:(UIColor *)color {
    if (!On(kEnabled) || !On(kColorPreview)) return;
    UIView *input = [self findInput];
    if (!input) return;
    self.capturedInput = input;
    if (!objc_getAssociatedObject(input, &kAssocOrigColor)) {
        UIColor *original = nil;
        if ([input isKindOfClass:[UITextView class]])
            original = ((UITextView *)input).textColor;
        else if ([input isKindOfClass:[UITextField class]])
            original = ((UITextField *)input).textColor;
        objc_setAssociatedObject(input, &kAssocOrigColor,
            original ?: [NSNull null], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if ([input isKindOfClass:[UITextView class]])
        ((UITextView *)input).textColor = color;
    else if ([input isKindOfClass:[UITextField class]])
        ((UITextField *)input).textColor = color;
}
- (void)restoreInputTint {
    UIView *input = self.capturedInput;
    if (!input) return;
    id original = objc_getAssociatedObject(input, &kAssocOrigColor);
    if (!original) return;
    UIColor *color = [original isKindOfClass:[UIColor class]]
        ? original : nil;
    if ([input isKindOfClass:[UITextView class]])
        ((UITextView *)input).textColor = color;
    else if ([input isKindOfClass:[UITextField class]])
        ((UITextField *)input).textColor = color;
    objc_setAssociatedObject(input, &kAssocOrigColor, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
@end

#pragma mark - Panel

@interface DYLiteXuuZCommentPanelVC : UIViewController <UITextFieldDelegate>
@property (nonatomic, strong) UILabel *previewLabel;
@property (nonatomic, strong) UILabel *hexLabel;
@property (nonatomic, strong) UITextField *hexField;
@property (nonatomic, strong) NSMutableArray<UISlider *> *sliders;
@property (nonatomic, strong) NSMutableDictionary<NSString *, UITextField *> *markFields;
@property (nonatomic, strong) NSArray<NSString *> *swatchHexes;
@end

@implementation DYLiteXuuZCommentPanelVC

- (UILabel *)label:(NSString *)text size:(CGFloat)size
            weight:(UIFontWeight)weight color:(UIColor *)color {
    UILabel *l = [[UILabel alloc] init];
    l.text = text;
    l.font = [UIFont systemFontOfSize:size weight:weight];
    l.textColor = color;
    l.numberOfLines = 0;
    return l;
}
- (UIView *)switchRowKey:(NSString *)key title:(NSString *)title
                subtitle:(NSString *)subtitle {
    UIView *row = [[UIView alloc] init];
    UILabel *t = [self label:title size:15 weight:UIFontWeightMedium
                       color:[UIColor labelColor]];
    UILabel *s = [self label:subtitle size:12 weight:UIFontWeightRegular
                       color:[UIColor secondaryLabelColor]];
    UISwitch *sw = [[UISwitch alloc] init];
    sw.on = On(key);
    sw.accessibilityIdentifier = key;
    [sw addTarget:self action:@selector(switchChanged:)
        forControlEvents:UIControlEventValueChanged];
    for (UIView *v in @[t, s, sw]) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [row addSubview:v];
    }
    [NSLayoutConstraint activateConstraints:@[
        [row.heightAnchor constraintGreaterThanOrEqualToConstant:54],
        [t.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
        [t.topAnchor constraintEqualToAnchor:row.topAnchor constant:4],
        [t.trailingAnchor constraintLessThanOrEqualToAnchor:sw.leadingAnchor constant:-8],
        [s.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
        [s.topAnchor constraintEqualToAnchor:t.bottomAnchor constant:2],
        [s.bottomAnchor constraintEqualToAnchor:row.bottomAnchor constant:-4],
        [s.trailingAnchor constraintLessThanOrEqualToAnchor:sw.leadingAnchor constant:-8],
        [sw.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
        [sw.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
    ]];
    return row;
}
- (UIView *)markRowKey:(NSString *)key title:(NSString *)title {
    UILabel *t = [self label:title size:14 weight:UIFontWeightMedium
                       color:[UIColor labelColor]];
    [t.widthAnchor constraintEqualToConstant:76].active = YES;
    UITextField *field = [[UITextField alloc] init];
    field.text = Cfg(key) ?: @"";
    field.placeholder = @"标记对 如「」或 前|后";
    field.borderStyle = UITextBorderStyleRoundedRect;
    field.font = [UIFont systemFontOfSize:14];
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.delegate = self;
    field.accessibilityIdentifier = key;
    [field addTarget:self action:@selector(markFieldChanged:)
        forControlEvents:UIControlEventEditingChanged];
    self.markFields[key] = field;
    UIButton *wrap = [UIButton buttonWithType:UIButtonTypeSystem];
    [wrap setTitle:@"包裹" forState:UIControlStateNormal];
    wrap.titleLabel.font = [UIFont systemFontOfSize:14
                                             weight:UIFontWeightMedium];
    wrap.accessibilityIdentifier = key;
    wrap.accessibilityLabel = title;
    [wrap.widthAnchor constraintEqualToConstant:56].active = YES;
    [wrap addTarget:self action:@selector(wrapTapped:)
        forControlEvents:UIControlEventTouchUpInside];
    UIStackView *row = [[UIStackView alloc]
        initWithArrangedSubviews:@[t, field, wrap]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 8;
    row.alignment = UIStackViewAlignmentCenter;
    [row.heightAnchor constraintEqualToConstant:44].active = YES;
    return row;
}
- (UIView *)sliderRow:(NSString *)name index:(NSInteger)index {
    UILabel *t = [self label:name size:13 weight:UIFontWeightMedium
                       color:[UIColor secondaryLabelColor]];
    [t.widthAnchor constraintEqualToConstant:20].active = YES;
    UISlider *slider = [[UISlider alloc] init];
    slider.minimumValue = 0;
    slider.maximumValue = 255;
    slider.tag = index;
    [slider addTarget:self action:@selector(sliderChanged:)
        forControlEvents:UIControlEventValueChanged];
    [self.sliders addObject:slider];
    UIStackView *row = [[UIStackView alloc]
        initWithArrangedSubviews:@[t, slider]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 8;
    row.alignment = UIStackViewAlignmentCenter;
    return row;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.sliders = [NSMutableArray array];
    self.markFields = [NSMutableDictionary dictionary];
    self.swatchHexes = @[@"#007AFF", @"#34C759", @"#FF9500", @"#FF3B30",
                         @"#AF52DE", @"#FF2D55", @"#5856D6", @"#111111"];

    UILabel *title = [self label:@"评论颜色" size:20
                          weight:UIFontWeightSemibold
                           color:[UIColor labelColor]];
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setTitle:@"关闭" forState:UIControlStateNormal];
    [close addTarget:self action:@selector(closeTapped)
        forControlEvents:UIControlEventTouchUpInside];
    for (UIView *v in @[title, close]) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:v];
    }
    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:scroll];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [title.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [title.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12],
        [close.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [close.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [scroll.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:8],
        [scroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
    ]];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 10;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.trailingAnchor constant:-16],
        [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:8],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-24],
    ]];

    [stack addArrangedSubview:[self switchRowKey:kEnabled
        title:@"总开关" subtitle:@"关时本模块完全不生效（默认关）"]];
    [stack addArrangedSubview:[self switchRowKey:kBluePresets
        title:@"多类型蓝字预设"
        subtitle:@"键盘上方出现「评论色」入口；手动包裹，不自动发送"]];
    [stack addArrangedSubview:[self label:@"蓝字标记对（三种类型各存一份）"
        size:15 weight:UIFontWeightSemibold color:[UIColor labelColor]]];
    [stack addArrangedSubview:[self label:
        @"填两个字符（首尾即开合，如「」），或多字符用 前|后。"
        @"有选区时只包选区，没选区包整段。标记是否真的变蓝取决于宿主，"
        @"请发送前自己确认效果。"
        size:12 weight:UIFontWeightRegular
        color:[UIColor secondaryLabelColor]]];
    [stack addArrangedSubview:[self markRowKey:kMarkLink title:@"链接样式"]];
    [stack addArrangedSubview:[self markRowKey:kMarkNormal title:@"普通蓝"]];
    [stack addArrangedSubview:[self markRowKey:kMarkAI title:@"AI 样式"]];

    [stack addArrangedSubview:[self switchRowKey:kColorPreview
        title:@"评论字体颜色实时预览"
        subtitle:@"选色即存 xuuz.comment.colorHex，并实时预览"]];

    UIView *previewBox = [[UIView alloc] init];
    previewBox.backgroundColor = [UIColor secondarySystemBackgroundColor];
    previewBox.layer.cornerRadius = 12;
    self.previewLabel = [self label:@"" size:17
                             weight:UIFontWeightMedium
                              color:CurrentColor()];
    self.hexLabel = [self label:@"" size:12 weight:UIFontWeightRegular
                          color:[UIColor secondaryLabelColor]];
    for (UIView *v in @[self.previewLabel, self.hexLabel]) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [previewBox addSubview:v];
    }
    [NSLayoutConstraint activateConstraints:@[
        [previewBox.heightAnchor constraintGreaterThanOrEqualToConstant:76],
        [self.previewLabel.leadingAnchor constraintEqualToAnchor:previewBox.leadingAnchor constant:14],
        [self.previewLabel.trailingAnchor constraintEqualToAnchor:previewBox.trailingAnchor constant:-14],
        [self.previewLabel.topAnchor constraintEqualToAnchor:previewBox.topAnchor constant:12],
        [self.hexLabel.leadingAnchor constraintEqualToAnchor:previewBox.leadingAnchor constant:14],
        [self.hexLabel.topAnchor constraintEqualToAnchor:self.previewLabel.bottomAnchor constant:6],
        [self.hexLabel.bottomAnchor constraintEqualToAnchor:previewBox.bottomAnchor constant:-12],
    ]];
    [stack addArrangedSubview:previewBox];

    UIStackView *swatches = [[UIStackView alloc] init];
    swatches.axis = UILayoutConstraintAxisHorizontal;
    swatches.spacing = 8;
    swatches.distribution = UIStackViewDistributionFillEqually;
    [swatches.heightAnchor constraintEqualToConstant:36].active = YES;
    for (NSUInteger i = 0; i < self.swatchHexes.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.backgroundColor = ColorFromHex(self.swatchHexes[i]);
        b.layer.cornerRadius = 8;
        b.tag = (NSInteger)i;
        b.accessibilityLabel = self.swatchHexes[i];
        [b addTarget:self action:@selector(swatchTapped:)
            forControlEvents:UIControlEventTouchUpInside];
        [swatches addArrangedSubview:b];
    }
    [stack addArrangedSubview:swatches];
    [stack addArrangedSubview:[self sliderRow:@"R" index:0]];
    [stack addArrangedSubview:[self sliderRow:@"G" index:1]];
    [stack addArrangedSubview:[self sliderRow:@"B" index:2]];

    self.hexField = [[UITextField alloc] init];
    self.hexField.placeholder = @"#RRGGBB";
    self.hexField.borderStyle = UITextBorderStyleRoundedRect;
    self.hexField.font = [UIFont monospacedSystemFontOfSize:14
                                                      weight:UIFontWeightRegular];
    self.hexField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.hexField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.hexField.delegate = self;
    UIButton *apply = [UIButton buttonWithType:UIButtonTypeSystem];
    [apply setTitle:@"应用颜色" forState:UIControlStateNormal];
    [apply.widthAnchor constraintEqualToConstant:76].active = YES;
    [apply addTarget:self action:@selector(hexApplyTapped)
        forControlEvents:UIControlEventTouchUpInside];
    UIStackView *hexRow = [[UIStackView alloc]
        initWithArrangedSubviews:@[self.hexField, apply]];
    hexRow.axis = UILayoutConstraintAxisHorizontal;
    hexRow.spacing = 8;
    hexRow.alignment = UIStackViewAlignmentCenter;
    [hexRow.heightAnchor constraintEqualToConstant:44].active = YES;
    [stack addArrangedSubview:hexRow];
    [stack addArrangedSubview:[self label:
        @"颜色只是本地实时预览（开预览时输入框文字也会跟着变色），"
        @"不改变发送内容，不保证对方看到这个颜色。"
        size:12 weight:UIFontWeightRegular
        color:[UIColor secondaryLabelColor]]];

    [stack addArrangedSubview:[self switchRowKey:kConfirmSend
        title:@"发送前确认提醒"
        subtitle:@"点发布/发送且输入框有内容时先弹确认，取消就不发"]];

    [self refreshPreviewWithColor:CurrentColor() save:NO];
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    for (NSString *key in self.markFields)
        SetCfg(key, self.markFields[key].text ?: @"");
}

#pragma mark Panel actions

- (void)closeTapped {
    DYLiteXuuZCommentManager *manager = [DYLiteXuuZCommentManager shared];
    [self dismissViewControllerAnimated:YES completion:^{
        // Back to the comment box the panel was opened from.
        UIView *input = manager.capturedInput;
        if (manager.capturedFromKeyboard && input && input.window &&
            !IsOurView(input)) [input becomeFirstResponder];
    }];
}
- (void)switchChanged:(UISwitch *)sender {
    NSString *key = sender.accessibilityIdentifier;
    if (!key.length) return;
    SetOn(key, sender.isOn);
    DYLiteXuuZCommentManager *manager = [DYLiteXuuZCommentManager shared];
    if ([key isEqualToString:kColorPreview] ||
        [key isEqualToString:kEnabled]) {
        if (On(kEnabled) && On(kColorPreview))
            [manager applyColorToInput:CurrentColor()];
        else
            [manager restoreInputTint];
    }
    [manager refreshFloatingButton];
}
- (void)markFieldChanged:(UITextField *)sender {
    NSString *key = sender.accessibilityIdentifier;
    if (key.length) SetCfg(key, sender.text ?: @"");
}
- (void)wrapTapped:(UIButton *)sender {
    NSString *key = sender.accessibilityIdentifier;
    UITextField *field = self.markFields[key];
    if (field) SetCfg(key, field.text ?: @"");
    BOOL done = [[DYLiteXuuZCommentManager shared]
        wrapWithMarkKey:key title:sender.accessibilityLabel ?: @"蓝字"];
    if (done) [self closeTapped];
}
- (void)refreshPreviewWithColor:(UIColor *)color save:(BOOL)save {
    NSString *hex = HexFromColor(color);
    if (save) {
        SetCfg(kColorHex, hex);
        DYLPostSettingsChanged(kColorHex);
    }
    UIView *input = [[DYLiteXuuZCommentManager shared] findInput];
    NSString *sample = Trim(InputText(input));
    if (sample.length > 60)
        sample = [[sample substringToIndex:60]
            stringByAppendingString:@"…"];
    self.previewLabel.text = sample.length ? sample
        : @"评论字体颜色预览 Aa 123";
    self.previewLabel.textColor = color;
    self.hexLabel.text = [NSString stringWithFormat:
        @"当前颜色 %@（已存 xuuz.comment.colorHex）", hex];
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [color getRed:&r green:&g blue:&b alpha:&a];
    if (self.sliders.count == 3) {
        self.sliders[0].value = r * 255;
        self.sliders[1].value = g * 255;
        self.sliders[2].value = b * 255;
    }
    if (!self.hexField.isFirstResponder) self.hexField.text = hex;
    [[DYLiteXuuZCommentManager shared] applyColorToInput:color];
}
- (void)swatchTapped:(UIButton *)sender {
    if (sender.tag < 0 || (NSUInteger)sender.tag >= self.swatchHexes.count)
        return;
    UIColor *color = ColorFromHex(self.swatchHexes[(NSUInteger)sender.tag]);
    if (color) [self refreshPreviewWithColor:color save:YES];
}
- (void)sliderChanged:(__unused UISlider *)sender {
    if (self.sliders.count != 3) return;
    UIColor *color = [UIColor colorWithRed:self.sliders[0].value / 255.0
                                     green:self.sliders[1].value / 255.0
                                      blue:self.sliders[2].value / 255.0
                                     alpha:1];
    [self refreshPreviewWithColor:color save:YES];
}
- (void)hexApplyTapped {
    UIColor *color = ColorFromHex(self.hexField.text);
    if (!color) {
        Toast(@"颜色格式不对，填 #RRGGBB 如 #007AFF");
        return;
    }
    [self.hexField resignFirstResponder];
    [self refreshPreviewWithColor:color save:YES];
}
- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    if (textField == self.hexField) [self hexApplyTapped];
    else [textField resignFirstResponder];
    return YES;
}
@end

#pragma mark - Confirm-before-send hook

// DYLHook is a no-op for a selector another module already took, so
// chain manually onto whatever IMP is current at install time (same
// approach as DYLiteGapSocial). Either install order keeps both
// modules' hooks alive.
static IMP ChainHook(Class cls, SEL sel, IMP replacement) {
    Method method = class_getInstanceMethod(cls, sel);
    if (!method) return NULL;
    IMP current = method_getImplementation(method);
    if (current == replacement) return current;
    const char *types = method_getTypeEncoding(method);
    if (!class_addMethod(cls, sel, replacement, types ?: "v@:")) {
        method_setImplementation(method, replacement);
    }
    return current;
}
static IMP gPrevSendAction = NULL;
static BOOL IsSendLabel(NSString *label) {
    if (!label.length) return NO;
    NSSet<NSString *> *exact = [NSSet setWithArray:
        @[@"发布", @"发送", @"回复", @"发表评论", @"发送评论", @"发表"]];
    if ([exact containsObject:label]) return YES;
    if (label.length > 6) return NO;
    if ([label containsString:@"数"] || [label containsString:@"列表"] ||
        [label containsString:@"成功"] || [label containsString:@"失败"] ||
        [label containsString:@"中"]) return NO;
    return [label containsString:@"发送"] || [label containsString:@"发布"];
}
static void XuuZCommentSendAction(id self_, SEL _cmd, SEL action,
                                  id target, UIEvent *event) {
    DYLiteXuuZCommentManager *manager = [DYLiteXuuZCommentManager shared];
    if (On(kEnabled) && On(kConfirmSend) && !manager.bypassConfirm &&
        [self_ isKindOfClass:[UIView class]] && !IsOurView((UIView *)self_)) {
        NSString *label = nil;
        if ([self_ isKindOfClass:[UIButton class]])
            label = ((UIButton *)self_).currentTitle ?:
                    ((UIButton *)self_).accessibilityLabel;
        else
            label = ((UIView *)self_).accessibilityLabel;
        label = Trim(label ?: @"");
        if (IsSendLabel(label)) {
            UIView *input = [manager findInput];
            NSString *text = Trim(InputText(input));
            UIViewController *top = DYLTopVC();
            // No recognisable draft or nowhere to present: never
            // block the tap silently, pass it straight through.
            if (text.length && top && !top.presentedViewController) {
                NSString *preview = text.length > 120
                    ? [[text substringToIndex:120]
                        stringByAppendingString:@"…"] : text;
                UIAlertController *alert = [UIAlertController
                    alertControllerWithTitle:@"发送前确认"
                        message:[NSString stringWithFormat:
                            @"确定要%@这条评论吗？\n\n%@", label, preview]
                      preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:@"取消"
                    style:UIAlertActionStyleCancel handler:nil]];
                [alert addAction:[UIAlertAction actionWithTitle:@"确认发送"
                    style:UIAlertActionStyleDefault
                  handler:^(__unused UIAlertAction *a) {
                    manager.bypassConfirm = YES;
                    if (gPrevSendAction)
                        ((void (*)(id, SEL, SEL, id, UIEvent *))
                            (void *)gPrevSendAction)
                            (self_, _cmd, action, target, event);
                    manager.bypassConfirm = NO;
                  }]];
                [top presentViewController:alert animated:YES
                                completion:nil];
                return;         // swallow until confirmed
            }
        }
    }
    if (gPrevSendAction)
        ((void (*)(id, SEL, SEL, id, UIEvent *))(void *)gPrevSendAction)
            (self_, _cmd, action, target, event);
}

#pragma mark - Entry points

void DYLiteXuuZCommentInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gPrevSendAction = ChainHook([UIControl class],
            @selector(sendAction:to:forEvent:),
            (IMP)(void *)XuuZCommentSendAction);
        [[DYLiteXuuZCommentManager shared] install];
    });
}
void DYLiteXuuZCommentPresentPanel(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        DYLiteXuuZCommentInstall();
        UIViewController *top = DYLTopVC();
        if (!top) {
            Toast(@"当前页面打不开评论颜色面板");
            return;
        }
        if ([top isKindOfClass:[DYLiteXuuZCommentPanelVC class]]) return;
        if ([top isKindOfClass:[UIAlertController class]]) {
            Toast(@"先关掉当前弹窗再打开评论颜色面板");
            return;
        }
        DYLiteXuuZCommentManager *manager =
            [DYLiteXuuZCommentManager shared];
        UIView *input = FirstResponderInput() ?: ScanInput();
        if (input) {
            manager.capturedInput = input;
            if (!manager.keyboardVisible)
                manager.capturedFromKeyboard = NO;
        }
        DYLiteXuuZCommentPanelVC *panel =
            [[DYLiteXuuZCommentPanelVC alloc] init];
        if (@available(iOS 13.0, *))
            panel.modalPresentationStyle = UIModalPresentationPageSheet;
        [top presentViewController:panel animated:YES completion:nil];
    });
}
