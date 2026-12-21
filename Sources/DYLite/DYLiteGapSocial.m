// DYLiteGapSocial.m — see DYLiteGapSocial.h. Original implementation:
// visible-view-tree scanning + KVC model reads + chained runtime hooks
// (DYLHook is a no-op for an already-hooked selector, so sendAction: /
// viewDidAppear: are chained manually onto the current IMP instead).
// All features default OFF; nothing here fakes a host result.

#import "DYLiteGapSocial.h"
#import "DYLiteCore.h"
#import <objc/runtime.h>
#import <objc/message.h>

#pragma mark - Keys

#define K(name) (@"gap.social." name)
static NSString *const kSortModes   = K("comment.sortModes");
static NSString *const kBluePresets = K("comment.bluePresets");
static NSString *const kBlueMark    = K("comment.blueMark");
static NSString *const kSymbolPairs = K("comment.symbolPairs");
static NSString *const kToolbar     = K("comment.toolbar");
static NSString *const kToolbarHide = K("comment.toolbarHide");
static NSString *const kToolbarOrder= K("comment.toolbarOrder");
static NSString *const kVisCheck    = K("comment.visibilityCheck");
static NSString *const kVisLog      = K("comment.visibilityLog");
static NSString *const kAIKeyEntry  = K("comment.aiKeyEntry");
static NSString *const kAIModels    = K("comment.aiModels");
static NSString *const kRetScope    = K("chat.retentionScope");
static NSString *const kRetList     = K("chat.retentionList");
static NSString *const kRetData     = K("chat.retentionData");
static NSString *const kArchiveUI   = K("chat.archiveSearch");
static NSString *const kEditNotify  = K("chat.editNotify");
static NSString *const kEditData    = K("chat.editData");
static NSString *const kSparkCustom = K("chat.sparkCustom");
static NSString *const kSparkDays   = K("chat.sparkDays");
static NSString *const kSparkState  = K("chat.sparkState");
static NSString *const kTimeStyle   = K("chat.timeStyle");
static NSString *const kTimeFormat  = K("chat.timeFormat");
static NSString *const kTimePos     = K("chat.timePosition");
static NSString *const kTimeColor   = K("chat.timeColor");
static NSString *const kFoldedOwner = K("chat.foldedOwner");
static NSString *const kSpecialWatch= K("social.specialWatch");
static NSString *const kSpecialList = K("social.specialList");
static NSString *const kSnapshots   = K("social.profileSnapshots");
static NSString *const kTimeline    = K("social.profileTimeline");
static NSString *const kConfirm     = K("social.confirmCollect");
static NSString *const kLog         = K("log");

// Existing keys owned by DYLiteExtraSocial / DYLiteSocial (read/write
// only where this module is the missing entry point).
static NSString *const kHostAIKey      = @"extra.social.comment.aiKey";
static NSString *const kHostAIModel    = @"extra.social.comment.aiModel";
static NSString *const kHostAIEndpoint = @"extra.social.comment.aiEndpoint";
static NSString *const kHostRecall     = @"chat.recallArchive";

static const NSInteger kTagButton = 773001;
static const NSInteger kTagTime   = 773002;
static const NSInteger kTagToast  = 773003;
static char kAssocOrigText;
static char kAssocHidden;
static char kAssocBtnKind;

#pragma mark - Config helpers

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
static NSArray<NSString *> *CfgList(NSString *key) {
    NSString *raw = Cfg(key);
    if (raw.length == 0) return @[];
    NSCharacterSet *sep = [NSCharacterSet
        characterSetWithCharactersInString:@",，;；\n\r\t"];
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    for (NSString *p in [raw componentsSeparatedByCharactersInSet:sep]) {
        NSString *t = [p stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (t.length) [out addObject:t];
    }
    return [out copy];
}
static void LogLine(NSString *msg) {
    if (!msg.length) return;
    @synchronized ([NSObject class]) {
        NSDateFormatter *f = [[NSDateFormatter alloc] init];
        f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        f.dateFormat = @"yyyy-MM-dd HH:mm:ss";
        NSString *line = [NSString stringWithFormat:@"[%@] %@",
            [f stringFromDate:[NSDate date]], msg];
        NSString *old = Cfg(kLog) ?: @"";
        NSString *joined = old.length
            ? [old stringByAppendingFormat:@"\n%@", line] : line;
        if (joined.length > 6000) {
            joined = [joined substringFromIndex:joined.length - 6000];
            NSRange nl = [joined rangeOfString:@"\n"];
            if (nl.location != NSNotFound)
                joined = [joined substringFromIndex:nl.location + 1];
        }
        SetCfg(kLog, joined);
    }
}
static NSMutableArray *LoadJSONArray(NSString *key) {
    NSString *raw = Cfg(key);
    if (!raw.length) return [NSMutableArray array];
    id obj = [NSJSONSerialization JSONObjectWithData:
        [raw dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    return [obj isKindOfClass:[NSArray class]]
        ? [obj mutableCopy] : [NSMutableArray array];
}
static void SaveJSONArray(NSString *key, NSArray *arr, NSUInteger cap) {
    NSArray *trimmed = arr.count > cap
        ? [arr subarrayWithRange:NSMakeRange(0, cap)] : arr;
    NSData *d = [NSJSONSerialization dataWithJSONObject:trimmed
                                                options:0 error:nil];
    if (d) SetCfg(key, [[NSString alloc] initWithData:d
                                             encoding:NSUTF8StringEncoding]);
}
static NSMutableDictionary *LoadJSONDict(NSString *key) {
    NSString *raw = Cfg(key);
    if (!raw.length) return [NSMutableDictionary dictionary];
    id obj = [NSJSONSerialization JSONObjectWithData:
        [raw dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    return [obj isKindOfClass:[NSDictionary class]]
        ? [obj mutableCopy] : [NSMutableDictionary dictionary];
}
static void SaveJSONDict(NSString *key, NSDictionary *dict) {
    NSData *d = [NSJSONSerialization dataWithJSONObject:dict
                                                options:0 error:nil];
    if (d) SetCfg(key, [[NSString alloc] initWithData:d
                                             encoding:NSUTF8StringEncoding]);
}
static UIColor *ColorFromHex(NSString *hex, UIColor *fallback) {
    NSString *s = [hex stringByTrimmingCharactersInSet:
        [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([s hasPrefix:@"#"]) s = [s substringFromIndex:1];
    if (s.length != 6) return fallback;
    unsigned int rgb = 0;
    if (![[NSScanner scannerWithString:s] scanHexInt:&rgb]) return fallback;
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0 alpha:1.0];
}
static NSString *Trim(NSString *s) {
    return [s stringByTrimmingCharactersInSet:
        [NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
}

#pragma mark - View tree helpers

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
    if (w) Collect(w, out, 2500);
    return out;
}
static NSString *TextOf(UIView *v) {
    if ([v isKindOfClass:[UILabel class]]) return ((UILabel *)v).text;
    if ([v isKindOfClass:[UIButton class]]) {
        NSString *t = ((UIButton *)v).currentTitle;
        return t.length ? t : v.accessibilityLabel;
    }
    return v.accessibilityLabel;
}
static UIView *CellOf(UIView *v) {
    UIView *cur = v;
    while (cur) {
        if ([cur isKindOfClass:[UITableViewCell class]] ||
            [cur isKindOfClass:[UICollectionViewCell class]]) return cur;
        cur = cur.superview;
    }
    return nil;
}
static NSArray<NSString *> *CellLabels(UIView *cell) {
    NSMutableArray<UIView *> *subs = [NSMutableArray array];
    Collect(cell, subs, 160);
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    for (UIView *s in subs) {
        if (s.tag == kTagTime || s.tag == kTagButton) continue;
        NSString *t = Trim(TextOf(s) ?: @"");
        if (t.length && ![texts containsObject:t]) [texts addObject:t];
    }
    return texts;
}
static id ModelOfCell(UIView *cell) {
    for (NSString *key in @[@"model", @"cellModel", @"commentModel",
                            @"messageModel", @"dataModel", @"item",
                            @"viewModel", @"contentModel"]) {
        id v = DYLGet(cell, key);
        if (v && ![v isKindOfClass:[UIView class]] &&
            ![v isKindOfClass:[NSString class]] &&
            ![v isKindOfClass:[NSNumber class]]) return v;
    }
    return nil;
}
static NSString *ModelString(id model, NSArray<NSString *> *keys) {
    for (NSString *key in keys) {
        id v = DYLGet(model, key);
        if ([v isKindOfClass:[NSString class]] && [(NSString *)v length])
            return v;
        if ([v isKindOfClass:[NSNumber class]])
            return [(NSNumber *)v stringValue];
    }
    return nil;
}
static NSDate *ModelDate(id model) {
    for (NSString *key in @[@"createTime", @"create_time", @"createdAt",
                            @"timestamp", @"time", @"sendTime",
                            @"serverTime", @"date"]) {
        id v = DYLGet(model, key);
        double ts = 0;
        if ([v isKindOfClass:[NSNumber class]]) ts = [v doubleValue];
        else if ([v isKindOfClass:[NSString class]]) ts = [v doubleValue];
        else if ([v isKindOfClass:[NSDate class]]) return v;
        if (ts > 1e12) ts /= 1000.0;          // milliseconds
        if (ts > 1e9 && ts < 4e9)
            return [NSDate dateWithTimeIntervalSince1970:ts];
    }
    return nil;
}
static UIView *FirstResponderInput(void) {
    for (UIView *v in AllViews()) {
        if (([v isKindOfClass:[UITextField class]] ||
             [v isKindOfClass:[UITextView class]]) && v.isFirstResponder)
            return v;
    }
    return nil;
}
static NSString *InputText(UIView *input) {
    if ([input isKindOfClass:[UITextField class]])
        return ((UITextField *)input).text ?: @"";
    if ([input isKindOfClass:[UITextView class]])
        return ((UITextView *)input).text ?: @"";
    return @"";
}
static void SetInputText(UIView *input, NSString *text) {
    if ([input isKindOfClass:[UITextField class]])
        ((UITextField *)input).text = text;
    else if ([input isKindOfClass:[UITextView class]])
        ((UITextView *)input).text = text;
    [(UIControl *)input sendActionsForControlEvents:UIControlEventEditingChanged];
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
                             CGRectGetHeight(w.bounds) - fit.height - 110,
                             width, fit.height + 18);
        [w addSubview:l];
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
static void PresentAlert(NSString *title, NSString *message) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top || top.presentedViewController) { Toast(message); return; }
        UIAlertController *a = [UIAlertController
            alertControllerWithTitle:title message:message
                      preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"好"
            style:UIAlertActionStyleDefault handler:nil]];
        [top presentViewController:a animated:YES completion:nil];
    });
}

#pragma mark - Manager

@interface DYLiteGapSocialManager : NSObject
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, strong) NSMutableSet<NSString *> *seen;
@property (nonatomic, assign) BOOL wasActive;
+ (instancetype)shared;
- (void)install;
- (void)scan;
- (void)notePostedText:(NSString *)text;
// Declared up front so no call site relies on a later definition in
// the same @implementation (selector visibility / return types).
- (BOOL)anyOn;
- (NSString *)context;
- (void)ensureButtons:(NSArray<NSString *> *)kinds;
- (void)buttonTapped:(UIButton *)sender;
- (void)restoreMarks;
- (void)restoreHidden:(NSArray<UIView *> *)views;
- (void)restoreSpark:(NSArray<UIView *> *)views;
- (double)numberIn:(NSString *)text near:(NSArray<NSString *> *)marks;
- (double)ageScore:(NSArray<NSString *> *)labels model:(id)model;
- (void)showSortMenu;
- (void)showSorted:(NSInteger)mode title:(NSString *)title;
- (NSArray<NSArray<NSString *> *> *)symbolPairs;
- (NSString *)validatePairs:(NSArray<NSArray<NSString *> *> *)pairs;
- (NSString *)applyBlue:(NSString *)text
                   pair:(NSArray<NSString *> *)pair
                pattern:(NSInteger)pattern;
- (void)showBlueMenu;
- (void)scanToolbar:(NSArray<UIView *> *)views;
- (void)showAIKeyMenu;
- (void)promptAIKey;
- (void)fetchModels;
- (NSString *)conversationTitle;
- (void)scanChat:(NSArray<UIView *> *)cells;
- (void)showEditCompare;
- (NSArray<NSDictionary *> *)archiveEntries;
- (void)showArchiveSearch;
- (void)showArchiveHits:(NSArray<NSDictionary *> *)hits;
- (void)locateText:(NSString *)text;
- (void)scanSpark:(NSArray<UIView *> *)views;
- (void)scanFoldedOwner:(NSArray<UIView *> *)views;
- (void)scanProfile:(NSArray<UIView *> *)views;
@end

@implementation DYLiteGapSocialManager

+ (instancetype)shared {
    static DYLiteGapSocialManager *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[self alloc] init]; });
    return shared;
}
- (instancetype)init {
    self = [super init];
    if (self) _seen = [NSMutableSet set];
    return self;
}
- (void)install {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.timer) return;
        self.timer = [NSTimer scheduledTimerWithTimeInterval:2.5
            target:self selector:@selector(scan) userInfo:nil repeats:YES];
    });
}
- (BOOL)anyOn {
    return On(kSortModes) || On(kBluePresets) || On(kToolbar) ||
           On(kVisCheck) || On(kAIKeyEntry) || On(kAIModels) ||
           On(kRetScope) || On(kArchiveUI) || On(kEditNotify) ||
           On(kSparkCustom) || On(kTimeStyle) || On(kFoldedOwner) ||
           On(kSpecialWatch) || On(kConfirm);
}
- (NSString *)context {
    NSString *cls = [NSStringFromClass([DYLTopVC() class]) lowercaseString];
    if ([cls containsString:@"comment"]) return @"comment";
    if ([cls containsString:@"chat"] || [cls containsString:@"message"] ||
        [cls containsString:@"conversation"] || [cls containsString:@"im"])
        return @"chat";
    if ([cls containsString:@"profile"] || [cls containsString:@"user"])
        return @"profile";
    return @"other";
}

#pragma mark Corner buttons

- (void)ensureButtons:(NSArray<NSString *> *)kinds {
    UIWindow *w = KeyWindow();
    if (!w) return;
    NSMutableDictionary<NSString *, UIButton *> *existing =
        [NSMutableDictionary dictionary];
    for (UIView *v in w.subviews) {
        if (v.tag != kTagButton) continue;
        NSString *kind = objc_getAssociatedObject(v, &kAssocBtnKind);
        if (kind) existing[kind] = (UIButton *)v;
    }
    for (NSString *kind in existing.allKeys)
        if (![kinds containsObject:kind])
            [existing[kind] removeFromSuperview];
    CGFloat y = 120;
    if (@available(iOS 11.0, *)) y = w.safeAreaInsets.top + 64;
    for (NSString *kind in kinds) {
        UIButton *b = existing[kind];
        if (!b) {
            b = [UIButton buttonWithType:UIButtonTypeSystem];
            b.tag = kTagButton;
            objc_setAssociatedObject(b, &kAssocBtnKind, kind,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [b setTitle:kind forState:UIControlStateNormal];
            b.titleLabel.font = [UIFont systemFontOfSize:12
                                                  weight:UIFontWeightMedium];
            [b setTitleColor:[UIColor whiteColor]
                    forState:UIControlStateNormal];
            b.backgroundColor = [[UIColor blackColor]
                colorWithAlphaComponent:0.55];
            b.layer.cornerRadius = 13;
            [b addTarget:self action:@selector(buttonTapped:)
                forControlEvents:UIControlEventTouchUpInside];
            [w addSubview:b];
        }
        [b sizeToFit];
        CGFloat width = MAX(b.bounds.size.width + 18, 52);
        b.frame = CGRectMake(CGRectGetWidth(w.bounds) - width - 10, y,
                             width, 26);
        [w bringSubviewToFront:b];
        y += 32;
    }
}
- (void)buttonTapped:(UIButton *)sender {
    NSString *kind = objc_getAssociatedObject(sender, &kAssocBtnKind);
    if ([kind isEqualToString:@"排序▾"]) [self showSortMenu];
    else if ([kind isEqualToString:@"蓝字"]) [self showBlueMenu];
    else if ([kind isEqualToString:@"AI键"]) [self showAIKeyMenu];
    else if ([kind isEqualToString:@"存档"]) [self showArchiveSearch];
    else if ([kind isEqualToString:@"编辑"]) [self showEditCompare];
}

#pragma mark Scan

- (void)scan {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self scan]; });
        return;
    }
    if (![self anyOn]) {
        if (self.wasActive) {           // one restore pass, then idle
            self.wasActive = NO;
            [self ensureButtons:@[]];
            [self restoreMarks];
        }
        return;
    }
    self.wasActive = YES;
    NSString *ctx = [self context];
    NSArray<UIView *> *views = AllViews();
    NSMutableArray<UIView *> *cells = [NSMutableArray array];
    NSMutableSet<NSValue *> *seenCells = [NSMutableSet set];
    for (UIView *v in views) {
        UIView *cell = CellOf(v);
        if (!cell) continue;
        NSValue *ptr = [NSValue valueWithPointer:(__bridge void *)cell];
        if ([seenCells containsObject:ptr]) continue;
        [seenCells addObject:ptr];
        [cells addObject:cell];
    }
    BOOL hasInput = FirstResponderInput() != nil;

    NSMutableArray<NSString *> *buttons = [NSMutableArray array];
    if ([ctx isEqualToString:@"comment"] || hasInput) {
        if (On(kSortModes)) [buttons addObject:@"排序▾"];
        if (On(kBluePresets)) [buttons addObject:@"蓝字"];
        if (On(kAIKeyEntry) || On(kAIModels)) [buttons addObject:@"AI键"];
    }
    if ([ctx isEqualToString:@"chat"]) {
        if (On(kArchiveUI)) [buttons addObject:@"存档"];
        if (On(kEditNotify)) [buttons addObject:@"编辑"];
    }
    [self ensureButtons:buttons];

    if (On(kToolbar)) [self scanToolbar:views];
    else [self restoreHidden:views];
    if (On(kSparkCustom)) [self scanSpark:views];
    else [self restoreSpark:views];
    if (On(kFoldedOwner)) [self scanFoldedOwner:views];
    if ([ctx isEqualToString:@"chat"]) [self scanChat:cells];
    if ([ctx isEqualToString:@"profile"] && On(kSpecialWatch))
        [self scanProfile:views];
}
- (void)restoreMarks {
    NSArray<UIView *> *views = AllViews();
    [self restoreHidden:views];
    [self restoreSpark:views];
    for (UIView *v in views)
        if (v.tag == kTagTime) [v removeFromSuperview];
}
- (void)restoreHidden:(NSArray<UIView *> *)views {
    for (UIView *v in views) {
        if (objc_getAssociatedObject(v, &kAssocHidden)) {
            v.hidden = NO;
            objc_setAssociatedObject(v, &kAssocHidden, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
}
- (void)restoreSpark:(NSArray<UIView *> *)views {
    for (UIView *v in views) {
        if (![v isKindOfClass:[UILabel class]]) continue;
        NSString *orig = objc_getAssociatedObject(v, &kAssocOrigText);
        if (orig) {
            ((UILabel *)v).text = orig;
            objc_setAssociatedObject(v, &kAssocOrigText, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
}

#pragma mark Comment: multi-mode sort (read-only)

- (double)numberIn:(NSString *)text near:(NSArray<NSString *> *)marks {
    // First number in a label that also carries one of the marks, or
    // the largest bare number when marks is empty. 万/亿 scaled.
    NSRegularExpression *re = [NSRegularExpression
        regularExpressionWithPattern:@"([0-9]+(?:\\.[0-9]+)?)\\s*(万|亿)?"
                             options:0 error:nil];
    double best = -1;
    for (NSTextCheckingResult *m in
         [re matchesInString:text options:0
                       range:NSMakeRange(0, text.length)]) {
        if (marks.count) {
            BOOL hit = NO;
            for (NSString *mark in marks)
                if ([text containsString:mark]) { hit = YES; break; }
            if (!hit) return -1;
        }
        double v = [[text substringWithRange:[m rangeAtIndex:1]] doubleValue];
        NSString *unit = [m rangeAtIndex:2].location != NSNotFound
            ? [text substringWithRange:[m rangeAtIndex:2]] : @"";
        if ([unit isEqualToString:@"万"]) v *= 10000;
        else if ([unit isEqualToString:@"亿"]) v *= 100000000;
        if (v > best) best = v;
    }
    return best;
}
- (double)ageScore:(NSArray<NSString *> *)labels model:(id)model {
    NSDate *date = model ? ModelDate(model) : nil;
    if (date) return date.timeIntervalSince1970;
    for (NSString *t in labels) {       // relative time -> rough epoch
        double n = [self numberIn:t near:@[]];
        if (n < 0) continue;
        double now = [NSDate date].timeIntervalSince1970;
        if ([t containsString:@"分钟前"]) return now - n * 60;
        if ([t containsString:@"小时前"]) return now - n * 3600;
        if ([t containsString:@"天前"]) return now - n * 86400;
        if ([t containsString:@"刚刚"]) return now;
    }
    return 0;
}
- (void)showSortMenu {
    UIViewController *top = DYLTopVC();
    if (!top || top.presentedViewController) return;
    UIAlertController *sheet = [UIAlertController
        alertControllerWithTitle:@"评论排序（仅已加载，只读）"
                         message:nil
                  preferredStyle:UIAlertControllerStyleActionSheet];
    NSDictionary<NSString *, NSNumber *> *modes = @{
        @"点赞最多": @0, @"时间最近": @1, @"回复最多": @2, @"作者优先": @3};
    for (NSString *name in @[@"点赞最多", @"时间最近", @"回复最多", @"作者优先"]) {
        NSInteger mode = [modes[name] integerValue];
        [sheet addAction:[UIAlertAction actionWithTitle:name
            style:UIAlertActionStyleDefault
          handler:^(__unused UIAlertAction *a) {
            [self showSorted:mode title:name];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = top.view;
    sheet.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetWidth(top.view.bounds) - 60, 120, 1, 1);
    [top presentViewController:sheet animated:YES completion:nil];
}
- (void)showSorted:(NSInteger)mode title:(NSString *)title {
    NSMutableArray<NSDictionary *> *rows = [NSMutableArray array];
    NSMutableSet<NSValue *> *seenCells = [NSMutableSet set];
    for (UIView *v in AllViews()) {
        UIView *cell = CellOf(v);
        if (!cell) continue;
        NSValue *ptr = [NSValue valueWithPointer:(__bridge void *)cell];
        if ([seenCells containsObject:ptr]) continue;
        [seenCells addObject:ptr];
        NSArray<NSString *> *labels = CellLabels(cell);
        NSString *joined = [labels componentsJoinedByString:@" "];
        if (joined.length < 2) continue;
        id model = ModelOfCell(cell);
        double likes = -1, replies = -1;
        for (NSString *t in labels) {
            double l = [self numberIn:t near:@[@"赞"]];
            if (l > likes) likes = l;
            double r = [self numberIn:t near:@[@"回复"]];
            if (r > replies) replies = r;
        }
        if (likes < 0 && model) {
            NSString *s = ModelString(model,
                @[@"diggCount", @"digg_count", @"likeCount", @"likes"]);
            if (s) likes = [s doubleValue];
        }
        BOOL author = [joined containsString:@"作者"] &&
                      ![joined containsString:@"作者回复"];
        [rows addObject:@{
            @"text": joined,
            @"likes": @(likes), @"replies": @(replies),
            @"age": @([self ageScore:labels model:model]),
            @"author": @(author ? 1 : 0)}];
    }
    if (!rows.count) { Toast(@"当前没有已加载的评论可排序"); return; }
    NSString *key = @[@"likes", @"age", @"replies", @"author"][mode];
    [rows sortUsingComparator:^NSComparisonResult(NSDictionary *a,
                                                  NSDictionary *b) {
        double d = [b[key] doubleValue] - [a[key] doubleValue];
        if (d == 0) d = [b[@"likes"] doubleValue] - [a[@"likes"] doubleValue];
        return d > 0 ? NSOrderedDescending
             : d < 0 ? NSOrderedAscending : NSOrderedSame;
    }];
    NSMutableString *body = [NSMutableString string];
    NSUInteger shown = MIN(rows.count, (NSUInteger)30);
    for (NSUInteger i = 0; i < shown; i++) {
        NSString *t = rows[i][@"text"];
        if (t.length > 90) t = [[t substringToIndex:90]
            stringByAppendingString:@"…"];
        [body appendFormat:@"%lu. %@\n", (unsigned long)(i + 1), t];
    }
    PresentAlert([NSString stringWithFormat:@"%@（%lu 条已加载）",
                     title, (unsigned long)rows.count], body);
}

#pragma mark Comment: blue presets + symbol pairs

- (NSArray<NSArray<NSString *> *> *)symbolPairs {
    // Each pair: two characters (left, right). Config entries are
    // separated by ";" and each entry's first/last char is the pair.
    NSMutableArray<NSArray<NSString *> *> *pairs = [NSMutableArray array];
    NSString *raw = Cfg(kSymbolPairs);
    for (NSString *entry in [raw componentsSeparatedByString:@";"]) {
        NSString *t = Trim(entry);
        if (t.length < 2) continue;
        [pairs addObject:@[[t substringToIndex:1],
                           [t substringFromIndex:t.length - 1]]];
        if (pairs.count >= 8) break;
    }
    if (!pairs.count) {
        NSString *mark = Trim(Cfg(kBlueMark) ?: @"");
        if (mark.length >= 2)
            [pairs addObject:@[[mark substringToIndex:1],
                               [mark substringFromIndex:mark.length - 1]]];
    }
    return pairs;
}
- (NSString *)validatePairs:(NSArray<NSArray<NSString *> *> *)pairs {
    for (NSUInteger i = 0; i < pairs.count; i++)
        for (NSUInteger j = 0; j < pairs.count; j++) {
            if (i == j) continue;
            NSString *a = pairs[i][0], *b = pairs[j][0];
            if ([a isEqualToString:b] || [b hasPrefix:a])
                return @"符号组起始符号相同或互为前缀，请改 gap.social.comment.symbolPairs";
        }
    return nil;
}
- (NSString *)applyBlue:(NSString *)text
                   pair:(NSArray<NSString *> *)pair
                pattern:(NSInteger)pattern {
    // pattern: 0 all, 1 first, 2 last, 3 first+last, 4 alternate.
    // Wrapped segment = left + segment + right; capped at 32 segments.
    NSUInteger len = text.length;
    if (!len) return text;
    NSMutableString *out = [NSMutableString string];
    NSUInteger segments = 0;
    for (NSUInteger i = 0; i < len; i++) {
        NSString *ch = [text substringWithRange:NSMakeRange(i, 1)];
        BOOL wrap = NO;
        switch (pattern) {
            case 0: wrap = YES; break;
            case 1: wrap = (i == 0); break;
            case 2: wrap = (i == len - 1); break;
            case 3: wrap = (i == 0 || i == len - 1); break;
            case 4: wrap = (i % 2 == 0); break;
        }
        if (wrap && segments < 32 &&
            ![ch isEqualToString:@" "] && ![ch isEqualToString:@"\n"]) {
            [out appendFormat:@"%@%@%@", pair[0], ch, pair[1]];
            segments++;
        } else {
            [out appendString:ch];
        }
    }
    return out;
}
- (void)showBlueMenu {
    UIView *input = FirstResponderInput();
    if (!input) { Toast(@"先点开评论输入框再用蓝字预设"); return; }
    NSArray<NSArray<NSString *> *> *pairs = [self symbolPairs];
    if (!pairs.count) {
        Toast(@"未配置标记对：请设置 gap.social.comment.blueMark（如「」）");
        return;
    }
    NSString *problem = [self validatePairs:pairs];
    if (problem) { Toast(problem); return; }
    NSString *text = InputText(input);
    if (!Trim(text).length) { Toast(@"输入框是空的"); return; }
    UIViewController *top = DYLTopVC();
    if (!top || top.presentedViewController) return;
    UIAlertController *sheet = [UIAlertController
        alertControllerWithTitle:@"蓝字预设（手动应用，不自动发送）"
                         message:nil
                  preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray<NSString *> *names = @[@"全蓝", @"首字蓝", @"尾字蓝",
                                   @"首尾字蓝", @"蓝黑交替"];
    for (NSUInteger p = 0; p < names.count; p++) {
        [sheet addAction:[UIAlertAction actionWithTitle:names[p]
            style:UIAlertActionStyleDefault
          handler:^(__unused UIAlertAction *a) {
            SetInputText(input, [self applyBlue:text
                                           pair:pairs[0]
                                        pattern:(NSInteger)p]);
            Toast(@"已应用，发送前请检查原文");
        }]];
    }
    if (pairs.count > 1) {
        [sheet addAction:[UIAlertAction
            actionWithTitle:[NSString stringWithFormat:
                @"整段用第 2 组符号 %@…%@", pairs[1][0], pairs[1][1]]
            style:UIAlertActionStyleDefault
          handler:^(__unused UIAlertAction *a) {
            SetInputText(input, [NSString stringWithFormat:@"%@%@%@",
                pairs[1][0], text, pairs[1][1]]);
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = top.view;
    sheet.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetWidth(top.view.bounds) - 60, 160, 1, 1);
    [top presentViewController:sheet animated:YES completion:nil];
}

#pragma mark Comment: keyboard toolbar hide / order

- (void)scanToolbar:(NSArray<UIView *> *)views {
    NSSet<NSString *> *hide =
        [NSSet setWithArray:CfgList(kToolbarHide)];
    NSArray<NSString *> *order = CfgList(kToolbarOrder);
    if (!hide.count && !order.count) return;
    UIWindow *w = KeyWindow();
    CGFloat minY = CGRectGetHeight(w.bounds) * 0.45;
    NSMutableDictionary<NSValue *, NSMutableArray *> *byParent =
        [NSMutableDictionary dictionary];
    for (UIView *v in views) {
        if (v.tag == kTagButton || v.hidden) continue;
        if (![v isKindOfClass:[UIButton class]] &&
            ![v isKindOfClass:[UILabel class]]) continue;
        NSString *t = Trim(TextOf(v) ?: @"");
        if (!t.length || t.length > 12) continue;
        CGRect frame = [v convertRect:v.bounds toView:w];
        if (CGRectGetMinY(frame) < minY) continue;   // toolbar zone only
        if ([hide containsObject:t]) {
            UIView *target = v;
            if (!target.hidden) {
                target.hidden = YES;
                objc_setAssociatedObject(target, &kAssocHidden, @YES,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            continue;
        }
        if (order.count && [order containsObject:t] && v.superview &&
            v.constraints.count == 0) {
            NSValue *key = [NSValue valueWithPointer:
                (__bridge const void *)v.superview];
            NSMutableArray *group = byParent[key];
            if (!group) { group = [NSMutableArray array]; byParent[key] = group; }
            [group addObject:@{@"view": v, @"text": t}];
        }
    }
    for (NSMutableArray *group in byParent.allValues) {
        if (group.count < 2) continue;
        [group sortUsingComparator:^NSComparisonResult(NSDictionary *a,
                                                        NSDictionary *b) {
            NSUInteger ia = [order indexOfObject:a[@"text"]];
            NSUInteger ib = [order indexOfObject:b[@"text"]];
            return ia < ib ? NSOrderedAscending
                 : ia > ib ? NSOrderedDescending : NSOrderedSame;
        }];
        UIView *parent = [((UIView *)group.firstObject[@"view"]) superview];
        NSUInteger insertAt = NSUIntegerMax;
        for (NSDictionary *e in group)
            insertAt = MIN(insertAt,
                [parent.subviews indexOfObject:e[@"view"]]);
        if (insertAt == NSUIntegerMax) continue;
        BOOL already = YES;
        NSUInteger cursor = insertAt;
        for (NSDictionary *e in group) {
            if (cursor >= parent.subviews.count ||
                parent.subviews[cursor] != e[@"view"]) { already = NO; break; }
            cursor++;
        }
        if (already) continue;
        for (NSDictionary *e in group) [(UIView *)e[@"view"] removeFromSuperview];
        for (NSDictionary *e in group) {
            [parent insertSubview:e[@"view"]
                          atIndex:MIN(insertAt, parent.subviews.count)];
            insertAt++;
        }
    }
}

#pragma mark Comment: visibility check (loaded list only)

- (void)notePostedText:(NSString *)text {
    NSString *posted = Trim(text ?: @"");
    if (!posted.length || !On(kVisCheck)) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(8 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (!On(kVisCheck)) return;
        NSString *needle = posted.length > 24
            ? [posted substringToIndex:24] : posted;
        BOOL found = NO;
        for (UIView *v in AllViews()) {
            NSString *t = TextOf(v);
            if (t.length && [t containsString:needle]) { found = YES; break; }
        }
        NSString *verdict = found
            ? @"刚发的评论已在当前已加载列表中找到"
            : @"刚发的评论未在当前已加载列表中找到（可能未加载/需刷新，不等于被屏蔽）";
        Toast(verdict);
        LogLine([NSString stringWithFormat:@"可见性实检：%@「%@」",
            found ? @"已找到" : @"未在已加载列表", needle]);
        NSString *old = Cfg(kVisLog) ?: @"";
        NSString *line = [NSString stringWithFormat:@"%@ %@",
            found ? @"[found]" : @"[not-in-loaded]", needle];
        SetCfg(kVisLog, old.length
            ? [old stringByAppendingFormat:@"\n%@", line] : line);
    });
}

#pragma mark Comment: AI key entry + model list

- (void)showAIKeyMenu {
    UIViewController *top = DYLTopVC();
    if (!top || top.presentedViewController) return;
    BOOL hasKey = Cfg(kHostAIKey).length > 0;
    UIAlertController *sheet = [UIAlertController
        alertControllerWithTitle:@"评论 AI"
            message:hasKey ? @"API Key 已保存（不显示内容）"
                           : @"尚未保存 API Key，AI 草稿无法使用"
                  preferredStyle:UIAlertControllerStyleActionSheet];
    if (On(kAIKeyEntry)) {
        [sheet addAction:[UIAlertAction
            actionWithTitle:hasKey ? @"更换 API Key" : @"录入 API Key"
            style:UIAlertActionStyleDefault
          handler:^(__unused UIAlertAction *a) { [self promptAIKey]; }]];
        if (hasKey) {
            [sheet addAction:[UIAlertAction actionWithTitle:@"删除 API Key"
                style:UIAlertActionStyleDestructive
              handler:^(__unused UIAlertAction *a) {
                SetCfg(kHostAIKey, @"");
                Toast(@"API Key 已删除");
            }]];
        }
    }
    if (On(kAIModels)) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"拉取模型列表并选择"
            style:UIAlertActionStyleDefault
          handler:^(__unused UIAlertAction *a) { [self fetchModels]; }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = top.view;
    sheet.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetWidth(top.view.bounds) - 60, 200, 1, 1);
    [top presentViewController:sheet animated:YES completion:nil];
}
- (void)promptAIKey {
    UIViewController *top = DYLTopVC();
    if (!top || top.presentedViewController) return;
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:@"录入 API Key"
            message:@"只保存在本机 DYLite 配置中，不会写入日志"
                  preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.secureTextEntry = YES;
        field.placeholder = @"sk-…";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"保存"
        style:UIAlertActionStyleDefault
      handler:^(UIAlertAction *action) {
        NSString *key = Trim(a.textFields.firstObject.text ?: @"");
        if (!key.length) { Toast(@"Key 为空，未保存"); return; }
        SetCfg(kHostAIKey, key);
        Toast(@"API Key 已保存");
        LogLine(@"评论 AI Key 已更新（内容未记录）");
    }]];
    [top presentViewController:a animated:YES completion:nil];
}
- (void)fetchModels {
    NSString *endpoint = Trim(Cfg(kHostAIEndpoint) ?: @"");
    NSString *key = Cfg(kHostAIKey) ?: @"";
    if (!endpoint.length) {
        Toast(@"先在设置里填评论 AI 接口地址");
        return;
    }
    if (!key.length) { Toast(@"先录入 API Key"); return; }
    NSString *base = endpoint;
    if ([base hasSuffix:@"/chat/completions"])
        base = [base substringToIndex:
            base.length - @"/chat/completions".length];
    while ([base hasSuffix:@"/"])
        base = [base substringToIndex:base.length - 1];
    NSURL *url = [NSURL URLWithString:
        [base stringByAppendingString:@"/models"]];
    if (!url || ![url.scheme hasPrefix:@"http"]) {
        Toast(@"接口地址无效");
        return;
    }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.timeoutInterval = 20;
    [req setValue:[@"Bearer " stringByAppendingString:key]
        forHTTPHeaderField:@"Authorization"];
    Toast(@"正在拉取模型列表…");
    [[[NSURLSession sharedSession] dataTaskWithRequest:req
        completionHandler:^(NSData *data, NSURLResponse *resp,
                            NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error || !data.length) {
                Toast([NSString stringWithFormat:@"拉取失败：%@",
                    error.localizedDescription ?: @"无数据"]);
                return;
            }
            id json = [NSJSONSerialization JSONObjectWithData:data
                                                      options:0 error:nil];
            NSMutableArray<NSString *> *models = [NSMutableArray array];
            id list = [json isKindOfClass:[NSDictionary class]]
                ? json[@"data"] : nil;
            if ([list isKindOfClass:[NSArray class]]) {
                for (id item in (NSArray *)list) {
                    id mid = [item isKindOfClass:[NSDictionary class]]
                        ? item[@"id"] : item;
                    if ([mid isKindOfClass:[NSString class]] &&
                        [(NSString *)mid length])
                        [models addObject:mid];
                }
            }
            if (!models.count) {
                Toast(@"接口未返回模型列表（格式不符或无权限）");
                return;
            }
            [models sortUsingSelector:@selector(localizedCompare:)];
            UIViewController *top = DYLTopVC();
            if (!top || top.presentedViewController) return;
            UIAlertController *sheet = [UIAlertController
                alertControllerWithTitle:@"选择模型"
                    message:[NSString stringWithFormat:@"共 %lu 个",
                        (unsigned long)models.count]
                  preferredStyle:UIAlertControllerStyleActionSheet];
            for (NSString *model in
                 [models subarrayWithRange:
                     NSMakeRange(0, MIN(models.count, (NSUInteger)40))]) {
                [sheet addAction:[UIAlertAction actionWithTitle:model
                    style:UIAlertActionStyleDefault
                  handler:^(__unused UIAlertAction *act) {
                    SetCfg(kHostAIModel, model);
                    Toast([NSString stringWithFormat:@"模型已设为 %@", model]);
                }]];
            }
            [sheet addAction:[UIAlertAction actionWithTitle:@"取消"
                style:UIAlertActionStyleCancel handler:nil]];
            sheet.popoverPresentationController.sourceView = top.view;
            sheet.popoverPresentationController.sourceRect =
                CGRectMake(CGRectGetWidth(top.view.bounds) - 60, 200, 1, 1);
            [top presentViewController:sheet animated:YES completion:nil];
        });
    }] resume];
}

#pragma mark Chat: retention scope / edit notify / time style

- (NSString *)conversationTitle {
    UIViewController *top = DYLTopVC();
    NSString *title = Trim(top.title ?: top.navigationItem.title ?: @"");
    return title.length ? title : @"(未知会话)";
}
- (void)scanChat:(NSArray<UIView *> *)cells {
    BOOL retention = On(kRetScope), edit = On(kEditNotify),
         timeStyle = On(kTimeStyle);
    if (!retention && !edit && !timeStyle) return;
    NSString *conv = [self conversationTitle];
    if (retention) {
        NSArray<NSString *> *list = CfgList(kRetList);
        if (list.count && ![list containsObject:conv]) retention = NO;
    }
    NSMutableArray *retained = retention ? LoadJSONArray(kRetData) : nil;
    NSMutableDictionary *edits = edit ? LoadJSONDict(kEditData) : nil;
    BOOL retChanged = NO, editChanged = NO;

    for (UIView *cell in cells) {
        id model = ModelOfCell(cell);
        NSArray<NSString *> *labels = CellLabels(cell);
        NSString *joined = [labels componentsJoinedByString:@" "];
        if (joined.length < 1) continue;
        NSString *msgId = model ? ModelString(model,
            @[@"messageId", @"msgId", @"serverId", @"clientId", @"id"]) : nil;
        NSString *text = model ? ModelString(model,
            @[@"text", @"content", @"messageText", @"body", @"desc"]) : nil;
        if (!text.length) text = joined;

        if (timeStyle && model) {
            NSDate *date = ModelDate(model);
            UILabel *label = (UILabel *)[cell viewWithTag:kTagTime];
            if (date && !label) {
                NSDateFormatter *f = [[NSDateFormatter alloc] init];
                f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
                NSString *fmt = Trim(Cfg(kTimeFormat) ?: @"");
                f.dateFormat = fmt.length ? fmt : @"HH:mm:ss";
                label = [[UILabel alloc] init];
                label.tag = kTagTime;
                label.text = [f stringFromDate:date];
                label.font = [UIFont systemFontOfSize:10];
                label.textColor = ColorFromHex(Cfg(kTimeColor),
                    [UIColor colorWithWhite:0.54 alpha:1]);
                label.userInteractionEnabled = NO;
                [label sizeToFit];
                NSString *pos = Trim(Cfg(kTimePos) ?: @"right");
                CGFloat w = label.bounds.size.width;
                CGFloat h = label.bounds.size.height;
                CGFloat cw = cell.bounds.size.width;
                CGFloat ch = cell.bounds.size.height;
                if ([pos isEqualToString:@"left"])
                    label.frame = CGRectMake(8, ch - h - 2, w, h);
                else if ([pos isEqualToString:@"below"])
                    label.frame = CGRectMake((cw - w) / 2, ch - h - 1, w, h);
                else
                    label.frame = CGRectMake(cw - w - 8, ch - h - 2, w, h);
                label.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin |
                                         UIViewAutoresizingFlexibleTopMargin;
                [cell addSubview:label];
            }
        }

        if (retention && text.length) {
            NSString *kind = @"文字";
            for (NSString *t in labels) {
                if ([t containsString:@"图片"]) kind = @"图片";
                else if ([t containsString:@"视频"]) kind = @"视频";
                else if ([t containsString:@"语音"]) kind = @"语音";
                else if ([t containsString:@"分享"]) kind = @"分享";
            }
            NSString *sig = [NSString stringWithFormat:@"%@|%@|%@",
                conv, msgId ?: @"", text];
            if (![self.seen containsObject:sig]) {
                [self.seen addObject:sig];
                if (self.seen.count > 3000) [self.seen removeAllObjects];
                BOOL dup = NO;
                for (NSDictionary *e in retained)
                    if ([e[@"sig"] isEqualToString:sig]) { dup = YES; break; }
                if (!dup) {
                    [retained insertObject:@{
                        @"sig": sig, @"conv": conv, @"kind": kind,
                        @"text": text.length > 500
                            ? [text substringToIndex:500] : text,
                        @"time": [NSString stringWithFormat:@"%.0f",
                            [NSDate date].timeIntervalSince1970]}
                        atIndex:0];
                    retChanged = YES;
                }
            }
        }

        if (edit && msgId.length && text.length) {
            NSArray *versions = edits[msgId];
            if (![versions isKindOfClass:[NSArray class]]) {
                edits[msgId] = @[text];
                editChanged = YES;
            } else if (![versions.firstObject isEqualToString:text]) {
                NSMutableArray *next = [versions mutableCopy];
                [next insertObject:text atIndex:0];
                if (next.count > 10)
                    [next removeObjectsInRange:
                        NSMakeRange(10, next.count - 10)];
                edits[msgId] = next;
                editChanged = YES;
                Toast(@"对方编辑了一条消息，旧版本已留存（点「编辑」对比）");
                LogLine([NSString stringWithFormat:
                    @"编辑提醒：%@ 的消息 %@ 出现新版本", conv, msgId]);
            }
        }
    }
    if (retChanged) SaveJSONArray(kRetData, retained, 500);
    if (editChanged) {
        if (edits.count > 300) {        // keep the newest-inserted keys
            NSArray<NSString *> *keys = edits.allKeys;
            for (NSUInteger i = 0; i + 300 < keys.count; i++)
                [edits removeObjectForKey:keys[i]];
        }
        SaveJSONDict(kEditData, edits);
    }
}
- (void)showEditCompare {
    NSDictionary *edits = LoadJSONDict(kEditData);
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (NSString *msgId in edits.allKeys) {
        NSArray *versions = edits[msgId];
        if (![versions isKindOfClass:[NSArray class]] ||
            versions.count < 2) continue;
        [lines addObject:[NSString stringWithFormat:
            @"原文：%@\n最新：%@（共 %lu 版）",
            versions.lastObject, versions.firstObject,
            (unsigned long)versions.count]];
        if (lines.count >= 20) break;
    }
    PresentAlert(@"消息编辑历史（本机留存）",
        lines.count ? [lines componentsJoinedByString:@"\n\n"]
                    : @"暂无已留存的编辑版本");
}

#pragma mark Chat: archive search + locate

- (NSArray<NSDictionary *> *)archiveEntries {
    NSMutableArray<NSDictionary *> *out = [NSMutableArray array];
    for (NSDictionary *e in LoadJSONArray(kHostRecall)) {
        if (![e isKindOfClass:[NSDictionary class]]) continue;
        NSString *text = e[@"text"] ?: e[@"content"] ?: @"";
        if (![text isKindOfClass:[NSString class]] || !text.length) continue;
        [out addObject:@{@"src": @"撤回", @"conv": e[@"sender"] ?: @"",
                         @"text": text}];
    }
    for (NSDictionary *e in LoadJSONArray(kRetData)) {
        if (![e isKindOfClass:[NSDictionary class]]) continue;
        [out addObject:@{@"src": e[@"kind"] ?: @"留存",
                         @"conv": e[@"conv"] ?: @"",
                         @"text": e[@"text"] ?: @""}];
    }
    return out;
}
- (void)showArchiveSearch {
    UIViewController *top = DYLTopVC();
    if (!top || top.presentedViewController) return;
    NSArray<NSDictionary *> *entries = [self archiveEntries];
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:@"搜索本机存档"
            message:[NSString stringWithFormat:
                @"撤回存档 + 按会话留存共 %lu 条；留空显示最近 20 条",
                (unsigned long)entries.count]
                  preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"关键词";
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"搜索"
        style:UIAlertActionStyleDefault
      handler:^(UIAlertAction *action) {
        NSString *kw = Trim(a.textFields.firstObject.text ?: @"");
        NSMutableArray<NSDictionary *> *hits = [NSMutableArray array];
        for (NSDictionary *e in entries) {
            if (!kw.length ||
                [e[@"text"] containsString:kw] ||
                [e[@"conv"] containsString:kw])
                [hits addObject:e];
            if (hits.count >= 20) break;
        }
        [self showArchiveHits:hits];
    }]];
    [top presentViewController:a animated:YES completion:nil];
}
- (void)showArchiveHits:(NSArray<NSDictionary *> *)hits {
    UIViewController *top = DYLTopVC();
    if (!top || top.presentedViewController) return;
    if (!hits.count) { Toast(@"存档里没有匹配记录"); return; }
    UIAlertController *sheet = [UIAlertController
        alertControllerWithTitle:@"点一条定位原消息"
                         message:nil
                  preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSDictionary *e in hits) {
        NSString *text = e[@"text"];
        NSString *shortText = text.length > 36
            ? [[text substringToIndex:36] stringByAppendingString:@"…"]
            : text;
        [sheet addAction:[UIAlertAction
            actionWithTitle:[NSString stringWithFormat:@"[%@] %@ %@",
                e[@"src"], e[@"conv"], shortText]
            style:UIAlertActionStyleDefault
          handler:^(__unused UIAlertAction *act) {
            [self locateText:text];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = top.view;
    sheet.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetWidth(top.view.bounds) - 60, 120, 1, 1);
    [top presentViewController:sheet animated:YES completion:nil];
}
- (void)locateText:(NSString *)text {
    NSString *needle = Trim(text ?: @"");
    if (needle.length > 24) needle = [needle substringToIndex:24];
    if (!needle.length) return;
    for (UIView *v in AllViews()) {
        NSString *t = TextOf(v);
        if (!t.length || ![t containsString:needle]) continue;
        UIView *cell = CellOf(v) ?: v;
        UIView *cur = cell.superview;
        while (cur) {
            if ([cur isKindOfClass:[UITableView class]]) {
                NSIndexPath *ip = [(UITableView *)cur
                    indexPathForCell:(UITableViewCell *)cell];
                if (ip) [(UITableView *)cur
                    scrollToRowAtIndexPath:ip
                          atScrollPosition:UITableViewScrollPositionMiddle
                                  animated:YES];
                break;
            }
            if ([cur isKindOfClass:[UICollectionView class]]) {
                NSIndexPath *ip = [(UICollectionView *)cur
                    indexPathForCell:(UICollectionViewCell *)cell];
                if (ip) [(UICollectionView *)cur
                    scrollToItemAtIndexPath:ip
                           atScrollPosition:
                               UICollectionViewScrollPositionCenteredVertically
                                   animated:YES];
                break;
            }
            cur = cur.superview;
        }
        UIColor *old = cell.backgroundColor;
        cell.backgroundColor = [[UIColor yellowColor]
            colorWithAlphaComponent:0.35];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(1.6 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            cell.backgroundColor = old;
        });
        Toast(@"已定位到原消息并高亮");
        return;
    }
    Toast(@"原消息不在当前已加载列表中，无法定位（记录仍保留）");
}

#pragma mark Chat: spark custom display / folded owner

- (void)scanSpark:(NSArray<UIView *> *)views {
    double days = DYLDouble(kSparkDays, 0);
    NSString *state = Trim(Cfg(kSparkState) ?: @"");
    if (days < 1 && !state.length) return;
    if (days > 99999) days = 99999;
    NSRegularExpression *re = [NSRegularExpression
        regularExpressionWithPattern:@"火花\\s*[0-9]+\\s*天|火花|已熄灭|点亮"
                             options:0 error:nil];
    for (UIView *v in views) {
        if (![v isKindOfClass:[UILabel class]] || v.hidden) continue;
        UILabel *l = (UILabel *)v;
        NSString *t = l.text ?: @"";
        if (t.length > 16) continue;
        if (![re firstMatchInString:t options:0
                              range:NSMakeRange(0, t.length)]) continue;
        if (!objc_getAssociatedObject(l, &kAssocOrigText))
            objc_setAssociatedObject(l, &kAssocOrigText, t,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        NSMutableString *next = [NSMutableString stringWithString:@"火花"];
        if (days >= 1)
            [next appendFormat:@" %ld天", (long)days];
        if ([state isEqualToString:@"unlit"]) [next appendString:@" 已熄灭"];
        else if ([state isEqualToString:@"lit"]) [next appendString:@" 点亮"];
        if (![l.text isEqualToString:next]) l.text = next;
    }
}
- (void)scanFoldedOwner:(NSArray<UIView *> *)views {
    for (UIView *v in views) {
        NSString *t = TextOf(v);
        if (!t.length || t.length > 80) continue;
        if (![t containsString:@"群主"]) continue;
        if (!([t containsString:@"折叠"] || [t containsString:@"@"] ||
              [t containsString:@"发言"] || [t containsString:@"消息"]))
            continue;
        NSString *sig = [@"owner|" stringByAppendingString:t];
        if ([self.seen containsObject:sig]) continue;
        [self.seen addObject:sig];
        if (self.seen.count > 3000) [self.seen removeAllObjects];
        Toast([NSString stringWithFormat:@"折叠群聊群主消息：%@", t]);
        LogLine([NSString stringWithFormat:@"折叠群主提醒：%@", t]);
    }
}

#pragma mark Social: special-follow profile watch

- (void)scanProfile:(NSArray<UIView *> *)views {
    NSArray<NSString *> *watch = CfgList(kSpecialList);
    if (!watch.count) return;
    NSMutableArray<NSString *> *labels = [NSMutableArray array];
    for (UIView *v in views) {
        if (![v isKindOfClass:[UILabel class]] || v.hidden) continue;
        NSString *t = Trim(((UILabel *)v).text ?: @"");
        if (t.length && t.length <= 120 && ![labels containsObject:t])
            [labels addObject:t];
    }
    NSString *name = nil;
    for (NSString *candidate in watch)
        if ([labels containsObject:candidate]) { name = candidate; break; }
    if (!name) return;
    // Snapshot: count/signature-like labels only, sorted for stability.
    NSMutableArray<NSString *> *fields = [NSMutableArray array];
    for (NSString *t in labels) {
        if ([t containsString:@"关注"] || [t containsString:@"粉丝"] ||
            [t containsString:@"获赞"] || [t containsString:@"作品"] ||
            [t containsString:@"抖音号"] || t.length >= 12)
            [fields addObject:t];
    }
    [fields sortUsingSelector:@selector(localizedCompare:)];
    if (fields.count > 24)
        fields = [[fields subarrayWithRange:NSMakeRange(0, 24)] mutableCopy];
    NSString *snapshot = [fields componentsJoinedByString:@" | "];
    NSMutableDictionary *store = LoadJSONDict(kSnapshots);
    NSString *old = store[name];
    if ([old isEqualToString:snapshot]) return;
    store[name] = snapshot;
    SaveJSONDict(kSnapshots, store);
    if (!old.length) {
        LogLine([NSString stringWithFormat:
            @"特别关注资料已建档：%@", name]);
        return;
    }
    NSString *line = [NSString stringWithFormat:
        @"%@ 资料变化\n旧：%@\n新：%@", name, old, snapshot];
    NSMutableArray *timeline = LoadJSONArray(kTimeline);
    [timeline insertObject:@{
        @"name": name, @"old": old, @"new": snapshot,
        @"time": [NSString stringWithFormat:@"%.0f",
            [NSDate date].timeIntervalSince1970]} atIndex:0];
    SaveJSONArray(kTimeline, timeline, 200);
    Toast([NSString stringWithFormat:@"特别关注 %@ 的主页资料有变化", name]);
    LogLine(line);
}

@end

#pragma mark - Chained hooks

// DYLHook refuses to re-hook a selector another module already took
// (UIControl sendAction:, UIViewController viewDidAppear:), so chain
// manually onto whatever IMP is current at install time. If this
// module installs first, the other module's DYLHook captures our IMP
// as its original and calls through — either order keeps both alive.
static IMP ChainHook(Class cls, SEL sel, IMP replacement) {
    Method method = class_getInstanceMethod(cls, sel);
    if (!method) return NULL;
    IMP current = method_getImplementation(method);
    if (current == replacement) return current;
    const char *types = method_getTypeEncoding(method);
    if (!class_addMethod(cls, sel, replacement, types ?: "v@:")) {
        // Defined directly on cls: swap in place. (For an inherited
        // method class_addMethod succeeds and the superclass is left
        // untouched, with `current` still the inherited IMP.)
        method_setImplementation(method, replacement);
    }
    return current;
}

static IMP gPrevSendAction = NULL;
static BOOL gBypassConfirm = NO;

static void GapSendAction(id self_, SEL _cmd, SEL action, id target,
                          UIEvent *event) {
    NSString *label = nil;
    if ([self_ isKindOfClass:[UIButton class]])
        label = ((UIButton *)self_).currentTitle ?:
                ((UIButton *)self_).accessibilityLabel;
    else if ([self_ isKindOfClass:[UIView class]])
        label = ((UIView *)self_).accessibilityLabel;

    if (label.length && !gBypassConfirm) {
        // Visibility check: capture the draft before the host sends it.
        if (On(kVisCheck) &&
            ([label isEqualToString:@"发布"] ||
             [label isEqualToString:@"发送"] ||
             [label isEqualToString:@"回复"])) {
            UIView *input = FirstResponderInput();
            if (input)
                [[DYLiteGapSocialManager shared]
                    notePostedText:InputText(input)];
        }
        if (On(kConfirm)) {
            BOOL hit = ([label containsString:@"收藏"] ||
                        [label containsString:@"取消关注"] ||
                        [label containsString:@"取消点赞"]) &&
                       ![label containsString:@"数"] &&
                       ![label containsString:@"列表"] &&
                       ![label containsString:@"已收藏"];
            // "已收藏" is the uncollect affordance in some layouts;
            // treat an exact match as a hit, longer labels as status.
            if ([label isEqualToString:@"已收藏"]) hit = YES;
            if (hit) {
                UIViewController *top = DYLTopVC();
                if (top && !top.presentedViewController) {
                    UIAlertController *alert = [UIAlertController
                        alertControllerWithTitle:@"确认操作"
                            message:[NSString stringWithFormat:
                                @"确定要%@吗？", label]
                          preferredStyle:UIAlertControllerStyleAlert];
                    UIControl *control = self_;
                    [alert addAction:[UIAlertAction actionWithTitle:@"取消"
                        style:UIAlertActionStyleCancel handler:nil]];
                    [alert addAction:[UIAlertAction actionWithTitle:@"确定"
                        style:UIAlertActionStyleDefault
                      handler:^(__unused UIAlertAction *a) {
                        gBypassConfirm = YES;
                        [control sendActionsForControlEvents:
                            UIControlEventTouchUpInside];
                        gBypassConfirm = NO;
                    }]];
                    [top presentViewController:alert animated:YES
                                    completion:nil];
                    return;     // swallow the original tap
                }
            }
        }
    }
    if (gPrevSendAction)
        ((void (*)(id, SEL, SEL, id, UIEvent *))(void *)gPrevSendAction)
            (self_, _cmd, action, target, event);
}

static IMP gPrevViewDidAppear = NULL;
static void GapViewDidAppear(id self_, SEL _cmd, BOOL animated) {
    if (gPrevViewDidAppear)
        ((void (*)(id, SEL, BOOL))(void *)gPrevViewDidAppear)
            (self_, _cmd, animated);
    dispatch_async(dispatch_get_main_queue(), ^{
        [[DYLiteGapSocialManager shared] scan];
    });
}

void DYLiteGapSocialInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gPrevSendAction = ChainHook([UIControl class],
            @selector(sendAction:to:forEvent:),
            (IMP)(void *)GapSendAction);
        gPrevViewDidAppear = ChainHook([UIViewController class],
            @selector(viewDidAppear:), (IMP)(void *)GapViewDidAppear);
        [[DYLiteGapSocialManager shared] install];
    });
}
