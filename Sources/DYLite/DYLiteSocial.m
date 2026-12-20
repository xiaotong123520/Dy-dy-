// DYLiteSocial.m
// See DYLiteSocial.h for the feature list and config keys.
// ARC, no Substrate: hooks go through DYLHook (ObjC runtime), private
// host classes are found by name scan + KVC and skipped silently when
// absent. Nothing here forges a host result: when a host service cannot
// be found, the feature only records that fact in its local log key.

#import "DYLiteSocial.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <stdlib.h>
#import <string.h>

#if __has_include("DYLiteCore.h")
#import "DYLiteCore.h"
#elif __has_include("../core/DYLiteCore.h")

#else
// Fallback declarations matching the documented core interface, so this
// file still compiles before the core header is on the search path.
BOOL DYLBool(NSString *key, BOOL defaultValue);
double DYLDouble(NSString *key, double defaultValue);
NSString *DYLString(NSString *key);
void DYLSetString(NSString *key, NSString *value);
BOOL DYLHook(Class cls, SEL sel, IMP replacement, IMP *original);
id DYLGet(id object, NSString *key);
UIViewController *DYLTopVC(void);
#endif

@class DYLiteSocialManager;

#pragma mark - Config keys

static NSString *const kDYLSKeyCommentCopy   = @"comment.copy";
static NSString *const kDYLSKeyCommentTime   = @"comment.time";
static NSString *const kDYLSKeyCommentSort   = @"comment.sort";
static NSString *const kDYLSKeyCommentBlur   = @"comment.blur";
static NSString *const kDYLSKeyAntiRecall    = @"chat.antirecall";
static NSString *const kDYLSKeyAutoSpark     = @"chat.autospark";
static NSString *const kDYLSKeyLiveBag       = @"live.bag";
static NSString *const kDYLSKeyLiveSleep     = @"live.sleep";
static NSString *const kDYLSKeyFansSpecial   = @"fans.special";
static NSString *const kDYLSKeyBatchClear    = @"batch.clear";

static const NSInteger kDYLSTagTimeLabel = 771001;
static const NSInteger kDYLSTagBlurView  = 771002;
static const NSInteger kDYLSTagToast     = 771003;
static const NSUInteger kDYLSRecallArchiveCap = 500;

static BOOL DYLSEnabled(NSString *key) {
    @try { return DYLBool(key, NO); } @catch (__unused NSException *e) { return NO; }
}

static NSString *DYLSConfigString(NSString *key) {
    @try {
        NSString *value = DYLString(key);
        return [value isKindOfClass:[NSString class]] ? value : nil;
    } @catch (__unused NSException *e) { return nil; }
}

static void DYLSSetConfigString(NSString *key, NSString *value) {
    @try { DYLSetString(key, value ?: @""); } @catch (__unused NSException *e) {}
}

static double DYLSConfigDouble(NSString *key, double fallback) {
    @try { return DYLDouble(key, fallback); } @catch (__unused NSException *e) { return fallback; }
}

/// Split a config string on commas (half/full width), semicolons and
/// newlines; trims whitespace and drops empty entries.
static NSArray<NSString *> *DYLSStringList(NSString *key) {
    NSString *raw = DYLSConfigString(key);
    if (raw.length == 0) return @[];
    NSCharacterSet *separators =
        [NSCharacterSet characterSetWithCharactersInString:@",，;；\n\r\t"];
    NSMutableArray<NSString *> *items = [NSMutableArray array];
    for (NSString *part in [raw componentsSeparatedByCharactersInSet:separators]) {
        NSString *trimmed =
            [part stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (trimmed.length > 0) [items addObject:trimmed];
    }
    return [items copy];
}

static NSString *DYLSNowString(void) {
    static NSDateFormatter *formatter;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        formatter = [[NSDateFormatter alloc] init];
        formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        formatter.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    });
    @synchronized (formatter) {
        return [formatter stringFromDate:[NSDate date]];
    }
}

/// Append one timestamped line to a log config key, keeping the tail.
static void DYLSAppendLog(NSString *key, NSString *message) {
    if (key.length == 0 || message.length == 0) return;
    @synchronized (NSClassFromString(@"DYLiteSocialManager")) {
        NSString *line = [NSString stringWithFormat:@"[%@] %@",
                                                    DYLSNowString(), message];
        NSString *old = DYLSConfigString(key) ?: @"";
        NSString *joined = old.length > 0
            ? [NSString stringWithFormat:@"%@\n%@", old, line] : line;
        const NSUInteger cap = 6000;
        if (joined.length > cap) {
            joined = [joined substringFromIndex:joined.length - cap];
            NSRange newline = [joined rangeOfString:@"\n"];
            if (newline.location != NSNotFound) {
                joined = [joined substringFromIndex:newline.location + 1];
            }
        }
        DYLSSetConfigString(key, joined);
    }
}

#pragma mark - Manager (internal)

@interface DYLiteSocialManager : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)install;
- (void)refresh;
- (void)handleCommentLongPress:(UILongPressGestureRecognizer *)recognizer;
- (void)scanLiveBag;
- (void)scanSortHintFromView:(UIView *)rootView cleanupOnly:(BOOL)cleanupOnly;
- (void)sparkCheckNow;
- (void)fansCheckNow;
- (void)liveSleepRestart;
- (NSInteger)batchClearPreviewCount;
- (BOOL)batchClearStart;
- (void)batchClearCancel;
- (NSDictionary<NSString *, id> *)batchClearStatus;
@end

#pragma mark - Toast / alert

static UIWindow *DYLSKeyWindow(void) {
    UIViewController *top = nil;
    @try { top = DYLTopVC(); } @catch (__unused NSException *e) {}
    if (top.view.window) return top.view.window;
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                if (window.isKeyWindow) return window;
            }
        }
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return [UIApplication sharedApplication].keyWindow;
#pragma clang diagnostic pop
}

static void DYLSToast(NSString *message) {
    if (message.length == 0) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *window = DYLSKeyWindow();
        if (!window) return;
        [[window viewWithTag:kDYLSTagToast] removeFromSuperview];
        UILabel *label = [[UILabel alloc] init];
        label.tag = kDYLSTagToast;
        label.text = message;
        label.font = [UIFont systemFontOfSize:14];
        label.textColor = [UIColor whiteColor];
        label.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.78];
        label.textAlignment = NSTextAlignmentCenter;
        label.numberOfLines = 0;
        label.layer.cornerRadius = 8;
        label.layer.masksToBounds = YES;
        CGFloat maxWidth = MIN(window.bounds.size.width - 48, 320);
        CGSize size = [label sizeThatFits:CGSizeMake(maxWidth - 24, 200)];
        CGFloat width = MIN(maxWidth, size.width + 24);
        CGFloat height = size.height + 16;
        label.frame = CGRectMake((window.bounds.size.width - width) / 2,
                                 window.bounds.size.height - height - 90,
                                 width, height);
        label.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin |
                                 UIViewAutoresizingFlexibleRightMargin |
                                 UIViewAutoresizingFlexibleTopMargin;
        [window addSubview:label];
        [UIView animateWithDuration:0.35 delay:1.6
                            options:UIViewAnimationOptionCurveEaseInOut
                         animations:^{ label.alpha = 0; }
                         completion:^(__unused BOOL finished) {
                             [label removeFromSuperview];
                         }];
    });
}

static void DYLSAlert(NSString *title, NSString *message) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = nil;
        @try { top = DYLTopVC(); } @catch (__unused NSException *e) {}
        if (!top || !top.view.window || top.presentedViewController) {
            DYLSToast([NSString stringWithFormat:@"%@：%@", title, message]);
            return;
        }
        UIAlertController *alert =
            [UIAlertController alertControllerWithTitle:title
                                                message:message
                                         preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"知道了"
                                                  style:UIAlertActionStyleDefault
                                                handler:nil]];
        [top presentViewController:alert animated:YES completion:nil];
    });
}

#pragma mark - View traversal / text extraction

static void DYLSCollectSubviews(UIView *view, NSMutableArray<UIView *> *out,
                                NSUInteger limit) {
    if (!view || out.count >= limit) return;
    [out addObject:view];
    for (UIView *subview in view.subviews) {
        if (out.count >= limit) return;
        DYLSCollectSubviews(subview, out, limit);
    }
}

static NSArray<UIView *> *DYLSAllSubviews(UIView *root, NSUInteger limit) {
    NSMutableArray<UIView *> *out = [NSMutableArray array];
    DYLSCollectSubviews(root, out, limit);
    return out;
}

static NSString *DYLSTextOfView(UIView *view) {
    if ([view isKindOfClass:[UILabel class]]) {
        return ((UILabel *)view).text;
    }
    if ([view isKindOfClass:[UIButton class]]) {
        UIButton *button = (UIButton *)view;
        return button.currentTitle ?: button.titleLabel.text;
    }
    if ([view isKindOfClass:[UITextView class]]) {
        return ((UITextView *)view).text;
    }
    return nil;
}

/// Longest visible label/button text inside a view (our own time label
/// and toast are excluded). For a comment cell this is the comment body.
static NSString *DYLSLongestTextInView(UIView *root) {
    NSString *best = nil;
    for (UIView *view in DYLSAllSubviews(root, 200)) {
        if (view.tag == kDYLSTagTimeLabel || view.tag == kDYLSTagToast) continue;
        if (view.hidden || view.alpha < 0.05) continue;
        NSString *text = DYLSTextOfView(view);
        if (![text isKindOfClass:[NSString class]]) continue;
        NSString *trimmed =
            [text stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (trimmed.length < 2) continue;
        if (trimmed.length > best.length) best = trimmed;
    }
    return best;
}

#pragma mark - KVC helpers

static id DYLSSafeValue(id object, NSString *key) {
    if (!object || key.length == 0) return nil;
    @try {
        id value = DYLGet(object, key);
        if (value) return value;
    } @catch (__unused NSException *e) {}
    @try {
        return [object valueForKey:key];
    } @catch (__unused NSException *e) {
        return nil;
    }
}

static NSString *DYLSStringFromValue(id value) {
    if (!value || value == [NSNull null]) return nil;
    if ([value isKindOfClass:[NSString class]]) {
        NSString *trimmed =
            [(NSString *)value stringByTrimmingCharactersInSet:
                                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        return trimmed.length > 0 ? trimmed : nil;
    }
    if ([value isKindOfClass:[NSAttributedString class]]) {
        return DYLSStringFromValue([(NSAttributedString *)value string]);
    }
    if ([value isKindOfClass:[NSNumber class]]) {
        return [(NSNumber *)value stringValue];
    }
    if ([value isKindOfClass:[NSDate class]]) {
        static NSDateFormatter *formatter;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            formatter = [[NSDateFormatter alloc] init];
            formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
            formatter.dateFormat = @"yyyy-MM-dd HH:mm:ss";
        });
        @synchronized (formatter) {
            return [formatter stringFromDate:(NSDate *)value];
        }
    }
    if ([value isKindOfClass:[NSURL class]]) {
        return [(NSURL *)value absoluteString];
    }
    return nil;
}

/// First non-empty string among KVC keys; nested objects (e.g. a sender
/// model) are probed one level for name-like keys.
static NSString *DYLSFirstString(id object, NSArray<NSString *> *keys) {
    for (NSString *key in keys) {
        id value = DYLSSafeValue(object, key);
        NSString *text = DYLSStringFromValue(value);
        if (text.length > 0) return text;
        if (value && ![value isKindOfClass:[NSString class]] &&
            ![value isKindOfClass:[NSNumber class]] &&
            ![value isKindOfClass:[NSArray class]]) {
            for (NSString *nested in @[@"name", @"nickname", @"nickName",
                                       @"userName", @"title", @"id",
                                       @"userId", @"uid"]) {
                NSString *nestedText =
                    DYLSStringFromValue(DYLSSafeValue(value, nested));
                if (nestedText.length > 0) return nestedText;
            }
        }
    }
    return nil;
}

static NSDate *DYLSDateFromValue(id value) {
    if (!value || value == [NSNull null]) return nil;
    if ([value isKindOfClass:[NSDate class]]) return (NSDate *)value;
    double number = 0;
    if ([value isKindOfClass:[NSNumber class]]) {
        number = [(NSNumber *)value doubleValue];
    } else if ([value isKindOfClass:[NSString class]]) {
        NSString *text = [(NSString *)value
            stringByTrimmingCharactersInSet:
                [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (text.length == 0) return nil;
        NSScanner *scanner = [NSScanner scannerWithString:text];
        double scanned = 0;
        if ([scanner scanDouble:&scanned] && scanner.isAtEnd) {
            number = scanned;
        } else {
            static NSArray<NSString *> *formats;
            static dispatch_once_t once;
            dispatch_once(&once, ^{
                formats = @[@"yyyy-MM-dd HH:mm:ss", @"yyyy/MM/dd HH:mm:ss",
                            @"yyyy-MM-dd HH:mm", @"yyyy-MM-dd'T'HH:mm:ss",
                            @"yyyy-MM-dd"];
            });
            for (NSString *format in formats) {
                NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
                formatter.locale =
                    [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
                formatter.dateFormat = format;
                NSDate *date = [formatter dateFromString:text];
                if (date) return date;
            }
            return nil;
        }
    } else {
        return nil;
    }
    if (number <= 0) return nil;
    // Normalise seconds / milliseconds / microseconds since 1970.
    double seconds = number;
    if (seconds > 1e14) seconds /= 1e6;
    else if (seconds > 1e11) seconds /= 1e3;
    if (seconds < 946684800 || seconds > 4102444800) return nil; // 2000..2100
    return [NSDate dateWithTimeIntervalSince1970:seconds];
}

static NSDate *DYLSDateFromObject(id object, NSArray<NSString *> *keys) {
    for (NSString *key in keys) {
        NSDate *date = DYLSDateFromValue(DYLSSafeValue(object, key));
        if (date) return date;
    }
    return nil;
}

#pragma mark - Hook bookkeeping

static NSMutableDictionary<NSString *, NSValue *> *gDYLSOriginals;
static NSMutableSet<NSString *> *gDYLSHooked;

static void DYLSEnsureHookTables(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gDYLSOriginals = [NSMutableDictionary dictionary];
        gDYLSHooked = [NSMutableSet set];
    });
}

static NSString *DYLSHookKey(Class cls, SEL sel) {
    return [NSString stringWithFormat:@"%@|%@", NSStringFromClass(cls),
                                      NSStringFromSelector(sel)];
}

/// Hook once per class+selector; remembers the original IMP (falling
/// back to the superclass implementation when the core helper does not
/// hand one back). Returns YES when the hook is in place.
static BOOL DYLSHookOnce(Class cls, SEL sel, IMP replacement) {
    if (!cls || !sel || !replacement) return NO;
    DYLSEnsureHookTables();
    NSString *key = DYLSHookKey(cls, sel);
    @synchronized (gDYLSHooked) {
        if ([gDYLSHooked containsObject:key]) return YES;
    }
    IMP fallback = NULL;
    Class superclass = class_getSuperclass(cls);
    if (superclass && class_getInstanceMethod(superclass, sel)) {
        fallback = class_getMethodImplementation(superclass, sel);
    }
    IMP original = NULL;
    BOOL ok = NO;
    @try { ok = DYLHook(cls, sel, replacement, &original); }
    @catch (__unused NSException *e) { ok = NO; }
    if (!ok) return NO;
    IMP stored = original ?: fallback;
    @synchronized (gDYLSHooked) {
        [gDYLSHooked addObject:key];
        if (stored && stored != replacement) {
            gDYLSOriginals[key] = [NSValue valueWithPointer:(void *)stored];
        }
    }
    return YES;
}

static IMP DYLSOriginalFor(Class cls, SEL sel) {
    if (!cls || !sel) return NULL;
    DYLSEnsureHookTables();
    @synchronized (gDYLSHooked) {
        NSValue *value = gDYLSOriginals[DYLSHookKey(cls, sel)];
        return value ? (IMP)[value pointerValue] : NULL;
    }
}

/// Original IMP for an instance, walking up the class chain so a hook
/// installed on a base model class is found for subclass instances.
static IMP DYLSOriginalForObject(id object, SEL sel) {
    for (Class cls = object_getClass(object); cls;
         cls = class_getSuperclass(cls)) {
        IMP original = DYLSOriginalFor(cls, sel);
        if (original) return original;
    }
    return NULL;
}

/// YES when a superclass already carries our hook for this selector, so
/// a subclass inheriting the method needs no hook of its own (and must
/// not capture the already-hooked IMP as its "original").
static BOOL DYLSHookedInSuperclass(Class cls, SEL sel) {
    DYLSEnsureHookTables();
    @synchronized (gDYLSHooked) {
        for (Class walk = class_getSuperclass(cls); walk;
             walk = class_getSuperclass(walk)) {
            if ([gDYLSHooked containsObject:DYLSHookKey(walk, sel)]) {
                return YES;
            }
        }
    }
    return NO;
}

static BOOL DYLSClassDirectlyImplements(Class cls, SEL sel) {
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    BOOL found = NO;
    for (unsigned int i = 0; i < count; i++) {
        if (method_getName(methods[i]) == sel) { found = YES; break; }
    }
    if (methods) free(methods);
    return found;
}

/// First character of a method's return / argument type encoding.
static char DYLSMethodReturnType(Class cls, SEL sel) {
    Method method = class_getInstanceMethod(cls, sel);
    if (!method) return 0;
    char buffer[8] = {0};
    method_getReturnType(method, buffer, sizeof(buffer));
    return buffer[0];
}

static char DYLSMethodArgumentType(Class cls, SEL sel, unsigned int index) {
    Method method = class_getInstanceMethod(cls, sel);
    if (!method) return 0;
    char *type = method_copyArgumentType(method, index);
    char result = type ? type[0] : 0;
    if (type) free(type);
    return result;
}

static BOOL DYLSIsBoolLikeType(char type) {
    return type == 'B' || type == 'c' || type == 'C' || type == 'i' ||
           type == 'I' || type == 's' || type == 'S' || type == 'l' ||
           type == 'L' || type == 'q' || type == 'Q';
}

#pragma mark - Host class / service probing

/// All loaded classes whose name contains any keyword (case-insensitive),
/// minus exclusions and system prefixes, best service-like names first.
static NSArray<Class> *DYLSClassesMatching(NSArray<NSString *> *keywords,
                                           NSArray<NSString *> *exclusions) {
    int count = objc_getClassList(NULL, 0);
    if (count <= 0) return @[];
    Class *buffer = (Class *)malloc(sizeof(Class) * (size_t)count);
    if (!buffer) return @[];
    count = objc_getClassList(buffer, count);
    NSMutableArray<Class> *matches = [NSMutableArray array];
    for (int i = 0; i < count; i++) {
        Class cls = buffer[i];
        NSString *name = NSStringFromClass(cls);
        if (name.length == 0) continue;
        if ([name hasPrefix:@"NS"] || [name hasPrefix:@"UI"] ||
            [name hasPrefix:@"CA"] || [name hasPrefix:@"_"] ||
            [name hasPrefix:@"DYLite"] || [name hasPrefix:@"DYLS"]) {
            continue;
        }
        NSString *lower = name.lowercaseString;
        BOOL excluded = NO;
        for (NSString *word in exclusions) {
            if ([lower containsString:word.lowercaseString]) {
                excluded = YES; break;
            }
        }
        if (excluded) continue;
        for (NSString *word in keywords) {
            if ([lower containsString:word.lowercaseString]) {
                [matches addObject:cls];
                break;
            }
        }
    }
    free(buffer);
    NSArray<NSString *> *serviceHints =
        @[@"manager", @"service", @"helper", @"handler", @"api", @"client",
          @"center", @"centre", @"engine", @"store"];
    [matches sortUsingComparator:^NSComparisonResult(id a, id b) {
        NSString *nameA = NSStringFromClass((Class)a).lowercaseString;
        NSString *nameB = NSStringFromClass((Class)b).lowercaseString;
        NSInteger scoreA = 0, scoreB = 0;
        for (NSString *hint in serviceHints) {
            if ([nameA containsString:hint]) scoreA++;
            if ([nameB containsString:hint]) scoreB++;
        }
        if (scoreA != scoreB) return scoreA > scoreB ? NSOrderedAscending
                                                     : NSOrderedDescending;
        return [nameA compare:nameB];
    }];
    if (matches.count > 40) {
        return [matches subarrayWithRange:NSMakeRange(0, 40)];
    }
    return [matches copy];
}

/// Invoke a host method with object arguments only. Returns YES when the
/// method was actually invoked; out parameters describe its return value
/// (hasReturn is NO for void methods, so callers never claim a result
/// the host did not report).
static BOOL DYLSInvoke(id target, SEL sel, NSArray *args,
                       id *outObject, long long *outInteger,
                       BOOL *outHasReturn) {
    if (outObject) *outObject = nil;
    if (outInteger) *outInteger = 0;
    if (outHasReturn) *outHasReturn = NO;
    if (!target || !sel) return NO;
    @try {
        if (![target respondsToSelector:sel]) return NO;
        NSMethodSignature *signature = [target methodSignatureForSelector:sel];
        if (!signature) return NO;
        if (signature.numberOfArguments != args.count + 2) return NO;
        for (NSUInteger i = 0; i < args.count; i++) {
            const char *type = [signature getArgumentTypeAtIndex:i + 2];
            if (!type || (type[0] != '@' && type[0] != '#')) return NO;
        }
        NSInvocation *invocation =
            [NSInvocation invocationWithMethodSignature:signature];
        invocation.target = target;
        invocation.selector = sel;
        for (NSUInteger i = 0; i < args.count; i++) {
            id argument = args[i];
            [invocation setArgument:&argument atIndex:(NSInteger)i + 2];
        }
        [invocation retainArguments];
        [invocation invoke];
        const char *returnType = signature.methodReturnType;
        char type = returnType ? returnType[0] : 'v';
        if (type == 'v') return YES;
        if (outHasReturn) *outHasReturn = YES;
        if (type == '@' || type == '#') {
            __unsafe_unretained id result = nil;
            [invocation getReturnValue:&result];
            if (outObject) *outObject = result;
            if (outInteger && [result isKindOfClass:[NSNumber class]]) {
                *outInteger = [(NSNumber *)result longLongValue];
            }
        } else if (DYLSIsBoolLikeType(type)) {
            long long result = 0;
            [invocation getReturnValue:&result];
            if (outInteger) *outInteger = result;
            if (outObject) *outObject = @(result);
        } else if (type == 'f' || type == 'd') {
            double result = 0;
            [invocation getReturnValue:&result];
            if (outInteger) *outInteger = (long long)result;
            if (outObject) *outObject = @(result);
        } else {
            if (outHasReturn) *outHasReturn = NO;
        }
        return YES;
    } @catch (__unused NSException *e) {
        return NO;
    }
}

/// Candidate targets for a service class: its shared instance (when it
/// vends one) plus the class object itself for class methods.
static NSArray *DYLSTargetsForClass(Class cls) {
    NSMutableArray *targets = [NSMutableArray array];
    for (NSString *name in @[@"sharedInstance", @"sharedManager",
                             @"defaultManager", @"shared", @"instance",
                             @"currentManager", @"sharedClient"]) {
        SEL sel = NSSelectorFromString(name);
        if (![cls respondsToSelector:sel]) continue;
        id instance = nil;
        if (DYLSInvoke(cls, sel, @[], &instance, NULL, NULL) && instance &&
            instance != (id)cls) {
            [targets addObject:instance];
            break;
        }
    }
    [targets addObject:cls];
    return targets;
}

/// Find the first target (among classes matching keywords) responding
/// to one of the exact selectors with the given argument count.
static BOOL DYLSFindService(NSArray<NSString *> *keywords,
                            NSArray<NSString *> *selectorNames,
                            NSUInteger argumentCount,
                            id *outTarget, SEL *outSelector) {
    NSArray<Class> *classes = DYLSClassesMatching(
        keywords, @[@"view", @"cell", @"controller", @"layer", @"button",
                    @"label", @"test", @"mock"]);
    for (Class cls in classes) {
        for (id target in DYLSTargetsForClass(cls)) {
            for (NSString *name in selectorNames) {
                SEL sel = NSSelectorFromString(name);
                if (![target respondsToSelector:sel]) continue;
                NSMethodSignature *signature = nil;
                @try { signature = [target methodSignatureForSelector:sel]; }
                @catch (__unused NSException *e) {}
                if (signature &&
                    signature.numberOfArguments == argumentCount + 2) {
                    if (outTarget) *outTarget = target;
                    if (outSelector) *outSelector = sel;
                    return YES;
                }
            }
        }
    }
    return NO;
}

/// Find a target by scanning its method list (including superclasses)
/// with a predicate over the lowercased selector name and arg count.
static BOOL DYLSFindServiceByScan(
        NSArray<NSString *> *keywords,
        BOOL (^predicate)(NSString *lowerName, NSUInteger argumentCount),
        id *outTarget, SEL *outSelector) {
    NSArray<Class> *classes = DYLSClassesMatching(
        keywords, @[@"view", @"cell", @"controller", @"layer", @"button",
                    @"label", @"test", @"mock"]);
    for (Class cls in classes) {
        for (id target in DYLSTargetsForClass(cls)) {
            for (Class walk = object_getClass(target); walk &&
                 walk != [NSObject class] && walk != [NSProxy class];
                 walk = class_getSuperclass(walk)) {
                unsigned int count = 0;
                Method *methods = class_copyMethodList(walk, &count);
                SEL found = NULL;
                for (unsigned int i = 0; i < count && !found; i++) {
                    SEL sel = method_getName(methods[i]);
                    NSString *name = NSStringFromSelector(sel);
                    NSUInteger colons =
                        [[name componentsSeparatedByString:@":"] count] - 1;
                    if (predicate(name.lowercaseString, colons)) {
                        found = sel;
                    }
                }
                if (methods) free(methods);
                if (found) {
                    if (outTarget) *outTarget = target;
                    if (outSelector) *outSelector = found;
                    return YES;
                }
            }
        }
    }
    return NO;
}

#pragma mark - Anti-recall archive

static const void *kDYLSSnapshotTextKey = &kDYLSSnapshotTextKey;

static NSArray<NSDictionary *> *DYLSReadRecallArchive(void) {
    NSString *raw = DYLSConfigString(@"chat.recallArchive");
    if (raw.length == 0) return @[];
    @try {
        NSData *data = [raw dataUsingEncoding:NSUTF8StringEncoding];
        id parsed = [NSJSONSerialization JSONObjectWithData:data
                                                    options:0
                                                      error:nil];
        if (![parsed isKindOfClass:[NSArray class]]) return @[];
        NSMutableArray<NSDictionary *> *entries = [NSMutableArray array];
        for (id entry in (NSArray *)parsed) {
            if ([entry isKindOfClass:[NSDictionary class]]) {
                [entries addObject:entry];
            }
        }
        return [entries copy];
    } @catch (__unused NSException *e) {
        return @[];
    }
}

static NSString *DYLSExtractMessageText(id model, NSUInteger depth) {
    if (!model || depth > 2) return nil;
    NSString *text = DYLSFirstString(model, @[
        @"text", @"content", @"messageText", @"msgText", @"body",
        @"attributedText", @"richText", @"title", @"desc", @"caption"]);
    if (text.length > 0) return text;
    for (NSString *key in @[@"message", @"msg", @"contentModel",
                            @"messageContent", @"data"]) {
        id nested = DYLSSafeValue(model, key);
        if (nested && nested != model &&
            ![nested isKindOfClass:[NSString class]] &&
            ![nested isKindOfClass:[NSNumber class]] &&
            ![nested isKindOfClass:[NSArray class]]) {
            text = DYLSExtractMessageText(nested, depth + 1);
            if (text.length > 0) return text;
        }
    }
    return nil;
}

/// Archive one recalled message into chat.recallArchive (JSON string,
/// newest first, capped). Runs before the recall state is applied, so
/// the model still carries its text; a snapshot taken by the text-setter
/// hook covers hosts that clear the text first.
static void DYLSArchiveRecalledMessage(id model, NSString *via) {
    @try {
        NSString *text = DYLSExtractMessageText(model, 0);
        if (text.length == 0) {
            text = objc_getAssociatedObject(model, kDYLSSnapshotTextKey);
        }
        if (![text isKindOfClass:[NSString class]] || text.length == 0) {
            text = @"(未取到文本，可能是图片/语音等消息)";
        }
        NSString *sender = DYLSFirstString(model, @[
            @"senderName", @"fromUserName", @"userName", @"nickname",
            @"authorName", @"sender", @"fromUser", @"author",
            @"senderId", @"fromUserId", @"userId"]) ?: @"";
        NSString *messageId = DYLSFirstString(model, @[
            @"messageId", @"msgId", @"serverId", @"clientId", @"uuid",
            @"identifier", @"id"]) ?: @"";
        NSString *conversationId = DYLSFirstString(model, @[
            @"conversationId", @"chatId", @"sessionId", @"targetId",
            @"peerId"]) ?: @"";
        NSDate *created = DYLSDateFromObject(model, @[
            @"createTime", @"create_time", @"createdAt", @"timestamp",
            @"sendTime", @"time"]);
        NSString *createTime = created
            ? DYLSStringFromValue(created) ?: @"" : @"";

        @synchronized (NSClassFromString(@"DYLiteSocialManager")) {
            NSMutableArray<NSDictionary *> *entries =
                [DYLSReadRecallArchive() mutableCopy];
            if (messageId.length > 0) {
                for (NSDictionary *entry in entries) {
                    if ([entry[@"messageId"] isEqual:messageId]) return;
                }
            }
            NSDictionary *entry = @{
                @"time": DYLSNowString(),
                @"epoch": [NSString stringWithFormat:@"%.0f",
                            [[NSDate date] timeIntervalSince1970]],
                @"class": NSStringFromClass([model class]) ?: @"",
                @"text": text,
                @"sender": sender,
                @"conversationId": conversationId,
                @"messageId": messageId,
                @"createTime": createTime,
                @"via": via ?: @"",
            };
            [entries insertObject:entry atIndex:0];
            while (entries.count > kDYLSRecallArchiveCap) {
                [entries removeLastObject];
            }
            NSData *data = [NSJSONSerialization dataWithJSONObject:entries
                                                           options:0
                                                             error:nil];
            if (data) {
                DYLSSetConfigString(
                    @"chat.recallArchive",
                    [[NSString alloc] initWithData:data
                                          encoding:NSUTF8StringEncoding]);
            }
        }
    } @catch (__unused NSException *e) {}
}

#pragma mark - Comment cell processing

static const void *kDYLSGestureInstalledKey = &kDYLSGestureInstalledKey;

static NSArray<id> *DYLSCommentModelCandidates(UIView *cell) {
    NSMutableArray<id> *candidates = [NSMutableArray array];
    for (NSString *key in @[@"model", @"comment", @"commentModel",
                            @"data", @"item", @"viewModel", @"entity"]) {
        id value = DYLSSafeValue(cell, key);
        if (value && value != cell) [candidates addObject:value];
    }
    // One more level: model.comment, viewModel.model, ...
    NSArray<id> *firstLevel = [candidates copy];
    for (id candidate in firstLevel) {
        if ([candidate isKindOfClass:[NSDictionary class]]) continue;
        for (NSString *key in @[@"comment", @"model", @"data", @"item"]) {
            id value = DYLSSafeValue(candidate, key);
            if (value && value != candidate &&
                ![candidates containsObject:value]) {
                [candidates addObject:value];
            }
        }
    }
    [candidates addObject:cell];
    return candidates;
}

static NSDate *DYLSCommentCreateDate(UIView *cell) {
    NSArray<NSString *> *keys = @[
        @"createTime", @"create_time", @"createdAt", @"created_at",
        @"publishTime", @"commentTime", @"timestamp", @"time", @"date"];
    for (id candidate in DYLSCommentModelCandidates(cell)) {
        NSDate *date = DYLSDateFromObject(candidate, keys);
        if (date) return date;
    }
    return nil;
}

static void DYLSProcessCommentCell(UIView *cell) {
    BOOL copyEnabled = DYLSEnabled(kDYLSKeyCommentCopy);
    BOOL timeEnabled = DYLSEnabled(kDYLSKeyCommentTime);
    BOOL blurEnabled = DYLSEnabled(kDYLSKeyCommentBlur);
    BOOL sortEnabled = DYLSEnabled(kDYLSKeyCommentSort);

    // comment.copy: one long-press recognizer per comment cell, only
    // installed while the feature is on. The handler re-checks the
    // toggle, so turning it off later takes effect immediately.
    if (copyEnabled &&
        !objc_getAssociatedObject(cell, kDYLSGestureInstalledKey)) {
        UILongPressGestureRecognizer *recognizer =
            [[UILongPressGestureRecognizer alloc]
                initWithTarget:[DYLiteSocialManager shared]
                        action:@selector(handleCommentLongPress:)];
        recognizer.minimumPressDuration = 0.45;
        recognizer.cancelsTouchesInView = NO;
        recognizer.delegate = [DYLiteSocialManager shared];
        [cell addGestureRecognizer:recognizer];
        objc_setAssociatedObject(cell, kDYLSGestureInstalledKey, @YES,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    // comment.blur: frosted-glass layer behind the cell content.
    UIView *blurView = [cell viewWithTag:kDYLSTagBlurView];
    if (blurEnabled) {
        if (!blurView) {
            UIBlurEffect *effect =
                [UIBlurEffect effectWithStyle:UIBlurEffectStyleLight];
            UIVisualEffectView *effectView =
                [[UIVisualEffectView alloc] initWithEffect:effect];
            effectView.tag = kDYLSTagBlurView;
            effectView.userInteractionEnabled = NO;
            effectView.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                                          UIViewAutoresizingFlexibleHeight;
            [cell insertSubview:effectView atIndex:0];
            blurView = effectView;
        }
        double alpha = DYLSConfigDouble(@"comment.blurAlpha", 0.85);
        blurView.alpha = (CGFloat)MIN(1.0, MAX(0.1, alpha));
        blurView.frame = cell.bounds;
        if ([cell isKindOfClass:[UITableViewCell class]]) {
            ((UITableViewCell *)cell).contentView.backgroundColor =
                [UIColor clearColor];
        } else if ([cell isKindOfClass:[UICollectionViewCell class]]) {
            ((UICollectionViewCell *)cell).contentView.backgroundColor =
                [UIColor clearColor];
        }
        cell.backgroundColor = [UIColor clearColor];
    } else if (blurView) {
        [blurView removeFromSuperview];
    }

    // comment.time: precise createTime label pinned to the cell bottom.
    UILabel *timeLabel = (UILabel *)[cell viewWithTag:kDYLSTagTimeLabel];
    if (timeEnabled) {
        NSDate *date = DYLSCommentCreateDate(cell);
        if (date) {
            if (!timeLabel) {
                timeLabel = [[UILabel alloc] init];
                timeLabel.tag = kDYLSTagTimeLabel;
                timeLabel.font = [UIFont systemFontOfSize:10];
                timeLabel.textColor = [UIColor grayColor];
                timeLabel.backgroundColor =
                    [[UIColor whiteColor] colorWithAlphaComponent:0.75];
                timeLabel.layer.cornerRadius = 3;
                timeLabel.layer.masksToBounds = YES;
                timeLabel.autoresizingMask =
                    UIViewAutoresizingFlexibleTopMargin |
                    UIViewAutoresizingFlexibleRightMargin;
                [cell addSubview:timeLabel];
            }
            NSString *format = DYLSConfigString(@"comment.timeFormat");
            if (format.length == 0) format = @"yyyy-MM-dd HH:mm:ss";
            NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
            formatter.locale =
                [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
            formatter.dateFormat = format;
            NSString *text = [formatter stringFromDate:date];
            if (![timeLabel.text isEqualToString:text]) {
                timeLabel.text = text;
            }
            CGFloat width = MIN(cell.bounds.size.width - 24, 220);
            timeLabel.frame = CGRectMake(
                12, MAX(0, cell.bounds.size.height - 16), MAX(0, width), 14);
            [cell bringSubviewToFront:timeLabel];
        } else if (timeLabel) {
            [timeLabel removeFromSuperview];
        }
    } else if (timeLabel) {
        [timeLabel removeFromSuperview];
    }

    // comment.sort: hint only -- highlight the host's own sort entry.
    // The actual ordering stays whatever the host selected; this module
    // never reorders host data behind its back.
    if (sortEnabled) {
        UIView *root = cell.window ?: cell;
        [[DYLiteSocialManager shared] scanSortHintFromView:root
                                               cleanupOnly:NO];
    }
}

static BOOL DYLSIsCommentCell(UIView *view) {
    return [NSStringFromClass([view class]) containsString:@"Comment"];
}

#pragma mark - Replacement IMPs

static void DYLSTableCellLayoutSubviews(UIView *self, SEL _cmd) {
    IMP original = DYLSOriginalFor([UITableViewCell class], _cmd);
    if (original && original != (IMP)DYLSTableCellLayoutSubviews) {
        ((void (*)(id, SEL))original)(self, _cmd);
    }
    if (DYLSIsCommentCell(self)) DYLSProcessCommentCell(self);
}

static void DYLSCollectionCellLayoutSubviews(UIView *self, SEL _cmd) {
    IMP original = DYLSOriginalFor([UICollectionViewCell class], _cmd);
    if (original && original != (IMP)DYLSCollectionCellLayoutSubviews) {
        ((void (*)(id, SEL))original)(self, _cmd);
    }
    if (DYLSIsCommentCell(self)) DYLSProcessCommentCell(self);
}

static void DYLSViewControllerDidAppear(UIViewController *self, SEL _cmd,
                                        BOOL animated) {
    IMP original = DYLSOriginalFor([UIViewController class], _cmd);
    if (original && original != (IMP)DYLSViewControllerDidAppear) {
        ((void (*)(id, SEL, BOOL))original)(self, _cmd, animated);
    }
    if (DYLSEnabled(kDYLSKeyLiveBag)) {
        // The bag/red-packet view often appears a beat after the room.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(0.6 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
                           [[DYLiteSocialManager shared] scanLiveBag];
                       });
    }
    if (DYLSEnabled(kDYLSKeyCommentSort)) {
        [[DYLiteSocialManager shared] scanSortHintFromView:self.view
                                               cleanupOnly:NO];
    } else {
        [[DYLiteSocialManager shared] scanSortHintFromView:self.view
                                               cleanupOnly:YES];
    }
}

/// setRecalled: / setIsRecalled: / setRevoked: ... (BOOL argument).
static void DYLSMessageRecallSetter(id self, SEL _cmd, BOOL value) {
    IMP original = DYLSOriginalForObject(self, _cmd);
    BOOL callable = original &&
                    original != (IMP)DYLSMessageRecallSetter;
    if (DYLSEnabled(kDYLSKeyAntiRecall) && value) {
        DYLSArchiveRecalledMessage(self, NSStringFromSelector(_cmd));
        // Normalise to not-recalled so the host UI keeps the message.
        if (callable) ((void (*)(id, SEL, BOOL))original)(self, _cmd, NO);
        return;
    }
    if (callable) ((void (*)(id, SEL, BOOL))original)(self, _cmd, value);
}

/// isRecalled / recalled / isRevoked ... (BOOL-like return).
static BOOL DYLSMessageRecallGetter(id self, SEL _cmd) {
    if (DYLSEnabled(kDYLSKeyAntiRecall)) return NO;
    IMP original = DYLSOriginalForObject(self, _cmd);
    if (original && original != (IMP)DYLSMessageRecallGetter) {
        return ((BOOL (*)(id, SEL))original)(self, _cmd);
    }
    return NO;
}

/// setText: / setContent: ... on message models: snapshot the text so
/// a later recall can still be archived if the host clears it first.
static void DYLSMessageTextSetter(id self, SEL _cmd, id value) {
    IMP original = DYLSOriginalForObject(self, _cmd);
    if (original && original != (IMP)DYLSMessageTextSetter) {
        ((void (*)(id, SEL, id))original)(self, _cmd, value);
    }
    if (DYLSEnabled(kDYLSKeyAntiRecall)) {
        NSString *text = DYLSStringFromValue(value);
        if (text.length > 0) {
            objc_setAssociatedObject(self, kDYLSSnapshotTextKey, text,
                                     OBJC_ASSOCIATION_COPY_NONATOMIC);
        }
    }
}

#pragma mark - Hook installation

static void DYLSHookBaseClasses(void) {
    DYLSHookOnce([UITableViewCell class], @selector(layoutSubviews),
                 (IMP)DYLSTableCellLayoutSubviews);
    DYLSHookOnce([UICollectionViewCell class], @selector(layoutSubviews),
                 (IMP)DYLSCollectionCellLayoutSubviews);
    DYLSHookOnce([UIViewController class], @selector(viewDidAppear:),
                 (IMP)DYLSViewControllerDidAppear);
}

/// Scan loaded classes for message models (name contains "Message",
/// not a view/controller) and hook their recall accessors. Only
/// selectors that exist with a BOOL-like signature are hooked; classes
/// that implement none of them are skipped silently. Re-run
/// periodically so models loaded later are covered too.
static void DYLSHookMessageClasses(void) {
    NSArray<NSString *> *setters = @[
        @"setRecalled:", @"setIsRecalled:", @"setRecall:",
        @"setHasRecalled:", @"setRevoked:", @"setIsRevoked:",
        @"setWithdrawn:", @"setIsWithdrawn:", @"setRetracted:",
        @"setIsRetracted:"];
    NSArray<NSString *> *getters = @[
        @"isRecalled", @"recalled", @"hasRecalled", @"isRevoked",
        @"revoked", @"isWithdrawn", @"withdrawn", @"isRetracted",
        @"retracted"];
    NSArray<NSString *> *textSetters = @[
        @"setText:", @"setContent:", @"setMessageText:", @"setMsgText:"];

    int count = objc_getClassList(NULL, 0);
    if (count <= 0) return;
    Class *buffer = (Class *)malloc(sizeof(Class) * (size_t)count);
    if (!buffer) return;
    count = objc_getClassList(buffer, count);
    NSUInteger hookedClasses = 0;
    for (int i = 0; i < count && hookedClasses < 300; i++) {
        Class cls = buffer[i];
        NSString *name = NSStringFromClass(cls);
        if (![name containsString:@"Message"]) continue;
        if ([name hasPrefix:@"NS"] || [name hasPrefix:@"UI"] ||
            [name hasPrefix:@"DYLite"]) {
            continue;
        }
        if ([cls isSubclassOfClass:[UIView class]] ||
            [cls isSubclassOfClass:[UIViewController class]]) {
            continue;
        }
        BOOL hookedAny = NO;
        for (NSString *setterName in setters) {
            SEL sel = NSSelectorFromString(setterName);
            if (!class_getInstanceMethod(cls, sel)) continue;
            if (!DYLSIsBoolLikeType(DYLSMethodArgumentType(cls, sel, 2))) {
                continue;
            }
            if (!DYLSClassDirectlyImplements(cls, sel) &&
                DYLSHookedInSuperclass(cls, sel)) {
                continue;
            }
            if (DYLSHookOnce(cls, sel, (IMP)DYLSMessageRecallSetter)) {
                hookedAny = YES;
            }
        }
        for (NSString *getterName in getters) {
            SEL sel = NSSelectorFromString(getterName);
            if (!class_getInstanceMethod(cls, sel)) continue;
            if (!DYLSIsBoolLikeType(DYLSMethodReturnType(cls, sel))) {
                continue;
            }
            if (!DYLSClassDirectlyImplements(cls, sel) &&
                DYLSHookedInSuperclass(cls, sel)) {
                continue;
            }
            if (DYLSHookOnce(cls, sel, (IMP)DYLSMessageRecallGetter)) {
                hookedAny = YES;
            }
        }
        for (NSString *textSetterName in textSetters) {
            SEL sel = NSSelectorFromString(textSetterName);
            if (!class_getInstanceMethod(cls, sel)) continue;
            if (DYLSMethodArgumentType(cls, sel, 2) != '@') continue;
            if (!DYLSClassDirectlyImplements(cls, sel) &&
                DYLSHookedInSuperclass(cls, sel)) {
                continue;
            }
            if (DYLSHookOnce(cls, sel, (IMP)DYLSMessageTextSetter)) {
                hookedAny = YES;
            }
        }
        if (hookedAny) hookedClasses++;
    }
    free(buffer);
}

#pragma mark - Manager implementation

@interface DYLiteSocialManager ()
@property (nonatomic, assign) BOOL installed;
@property (nonatomic, strong) NSTimer *watcherTimer;
@property (nonatomic, assign) NSUInteger watcherTicks;
@property (nonatomic, strong) NSTimer *liveScanTimer;
@property (nonatomic, strong) NSTimer *fansTimer;
@property (nonatomic, assign) BOOL fansWasEnabled;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *fansState;
@property (nonatomic, strong) id fansTarget;
@property (nonatomic, assign) SEL fansSelector;
@property (nonatomic, strong) NSDate *fansLastProbe;
@property (nonatomic, strong) id sparkTarget;
@property (nonatomic, assign) SEL sparkSelector;
@property (nonatomic, assign) NSInteger sparkArgMode; // 0 target, 1 text+target, 2 target+text
@property (nonatomic, strong) NSDate *lastBagAlertDate;
@property (nonatomic, copy) NSString *lastBagAlertText;
@property (nonatomic, strong) NSDate *lastSortScanDate;
@property (nonatomic, strong) NSDate *lastSortHintDate;
@property (nonatomic, strong) NSTimer *sleepTimer;
@property (nonatomic, assign) double sleepScheduledMinutes;
@property (nonatomic, assign) double sleepFiredMinutes;
@property (nonatomic, strong) NSTimer *batchTimer;
@property (nonatomic, strong) NSMutableArray<NSString *> *batchQueue;
@property (nonatomic, assign) BOOL batchRunning;
@property (nonatomic, assign) BOOL batchCancelled;
@property (nonatomic, assign) NSInteger batchDone;
@property (nonatomic, assign) NSInteger batchFailed;
@property (nonatomic, assign) NSInteger batchTotal;
@property (nonatomic, assign) BOOL batchTotalKnown;
@property (nonatomic, copy) NSString *batchType;
@property (nonatomic, assign) NSInteger batchLimit;
@property (nonatomic, assign) NSInteger batchConsecutiveFailures;
@property (nonatomic, strong) id batchTarget;
@property (nonatomic, assign) SEL batchSelector;
@property (nonatomic, assign) NSInteger batchArgMode; // 0 none, 1 item, 2 type
@property (nonatomic, copy) NSString *batchLastMessage;
- (void)watcherTick;
- (void)fansTimerTick;
- (void)sparkCheckInternalForce:(BOOL)force;
- (void)fansCheckInternalForce:(BOOL)force;
- (void)refreshSleepSchedule;
- (void)sleepTimerFired;
- (void)batchTimerTick;
@end

@implementation DYLiteSocialManager

+ (instancetype)shared {
    static DYLiteSocialManager *manager;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ manager = [[DYLiteSocialManager alloc] init]; });
    return manager;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _fansState = [NSMutableDictionary dictionary];
        _sleepFiredMinutes = -1;
        _batchType = @"history";
        _batchLastMessage = @"";
    }
    return self;
}

- (void)install {
    @synchronized (self) {
        if (self.installed) return;
        self.installed = YES;
    }
    DYLSHookBaseClasses();
    DYLSHookMessageClasses();
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.watcherTimer) {
            self.watcherTimer =
                [NSTimer scheduledTimerWithTimeInterval:15
                                                 target:self
                                               selector:@selector(watcherTick)
                                               userInfo:nil
                                                repeats:YES];
        }
        [self refresh];
    });
}

- (void)watcherTick {
    self.watcherTicks++;
    if (self.watcherTicks % 4 == 0) {
        // Pick up message model classes loaded after install (~60s).
        DYLSHookMessageClasses();
    }
    [self refresh];
}

- (void)refresh {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; });
        return;
    }
    // live.bag: short-interval scan while enabled.
    if (DYLSEnabled(kDYLSKeyLiveBag)) {
        if (!self.liveScanTimer) {
            self.liveScanTimer =
                [NSTimer scheduledTimerWithTimeInterval:3
                                                 target:self
                                               selector:@selector(scanLiveBag)
                                               userInfo:nil
                                                repeats:YES];
        }
    } else if (self.liveScanTimer) {
        [self.liveScanTimer invalidate];
        self.liveScanTimer = nil;
    }
    // fans.special: 60-second poll, immediate check on enable.
    BOOL fansEnabled = DYLSEnabled(kDYLSKeyFansSpecial);
    if (fansEnabled) {
        if (!self.fansTimer) {
            self.fansTimer =
                [NSTimer scheduledTimerWithTimeInterval:60
                                                 target:self
                                               selector:@selector(fansTimerTick)
                                               userInfo:nil
                                                repeats:YES];
        }
        if (!self.fansWasEnabled) [self fansCheckInternalForce:NO];
    } else if (self.fansTimer) {
        [self.fansTimer invalidate];
        self.fansTimer = nil;
    }
    self.fansWasEnabled = fansEnabled;
    // chat.autospark: 30-minute patrol gate lives in the check itself.
    if (DYLSEnabled(kDYLSKeyAutoSpark)) {
        [self sparkCheckInternalForce:NO];
    }
    [self refreshSleepSchedule];
}

#pragma mark Comment copy gesture

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:
        (UIGestureRecognizer *)otherGestureRecognizer {
    return YES;
}

- (void)handleCommentLongPress:(UILongPressGestureRecognizer *)recognizer {
    if (recognizer.state != UIGestureRecognizerStateBegan) return;
    if (!DYLSEnabled(kDYLSKeyCommentCopy)) return;
    NSString *text = DYLSLongestTextInView(recognizer.view);
    if (text.length > 0) {
        [UIPasteboard generalPasteboard].string = text;
        DYLSToast(@"已复制评论");
    } else {
        DYLSToast(@"未找到可复制的评论文本");
    }
}

#pragma mark Comment sort hint

- (void)scanSortHintFromView:(UIView *)rootView cleanupOnly:(BOOL)cleanupOnly {
    if (!rootView) return;
    NSDate *now = [NSDate date];
    if (!cleanupOnly && self.lastSortScanDate &&
        [now timeIntervalSinceDate:self.lastSortScanDate] < 3) {
        return;
    }
    if (!cleanupOnly) self.lastSortScanDate = now;
    static const void *highlightedKey = &highlightedKey;
    BOOL found = NO;
    for (UIView *view in DYLSAllSubviews(rootView, 400)) {
        if (![view isKindOfClass:[UIButton class]]) continue;
        NSString *title = DYLSTextOfView(view);
        if (title.length == 0) continue;
        BOOL isSortEntry = [title containsString:@"排序"] ||
                           [title containsString:@"热门"] ||
                           [title containsString:@"最新"];
        if (!isSortEntry) continue;
        if (cleanupOnly) {
            if (objc_getAssociatedObject(view, highlightedKey)) {
                view.layer.borderWidth = 0;
                view.layer.borderColor = nil;
                objc_setAssociatedObject(view, highlightedKey, nil,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        } else {
            view.layer.borderWidth = 1.5;
            view.layer.borderColor = [UIColor blueColor].CGColor;
            view.layer.cornerRadius = 6;
            objc_setAssociatedObject(view, highlightedKey, @YES,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            found = YES;
        }
    }
    if (found && (!self.lastSortHintDate ||
                  [now timeIntervalSinceDate:self.lastSortHintDate] > 600)) {
        self.lastSortHintDate = now;
        DYLSToast(@"已标记评论排序入口（排序方式以宿主显示为准）");
    }
}

#pragma mark Live bag / red packet reminder

- (void)scanLiveBag {
    if (!DYLSEnabled(kDYLSKeyLiveBag)) return;
    UIViewController *top = nil;
    @try { top = DYLTopVC(); } @catch (__unused NSException *e) {}
    if (!top.view) return;
    BOOL liveContext =
        [NSStringFromClass([top class]) containsString:@"Live"];
    NSString *keywordText = nil;
    for (UIView *view in DYLSAllSubviews(top.view, 400)) {
        if (view.hidden || view.alpha < 0.05) continue;
        NSString *text = DYLSTextOfView(view);
        if (text.length == 0) continue;
        if (!liveContext &&
            ([text containsString:@"直播间"] ||
             [text containsString:@"主播"] ||
             [text containsString:@"观看人数"])) {
            liveContext = YES;
        }
        if (!keywordText &&
            ([text containsString:@"福袋"] ||
             [text containsString:@"红包"])) {
            keywordText = text;
        }
        if (liveContext && keywordText) break;
    }
    if (!liveContext || keywordText.length == 0) return;
    NSDate *now = [NSDate date];
    if (self.lastBagAlertDate) {
        NSTimeInterval elapsed = [now timeIntervalSinceDate:self.lastBagAlertDate];
        if (elapsed < 20) return;
        if (elapsed < 120 &&
            [self.lastBagAlertText isEqualToString:keywordText]) {
            return;
        }
    }
    self.lastBagAlertDate = now;
    self.lastBagAlertText = keywordText;
    NSString *snippet = keywordText.length > 60
        ? [keywordText substringToIndex:60] : keywordText;
    DYLSAppendLog(@"live.bagLog",
                  [NSString stringWithFormat:@"发现福袋/红包：%@", snippet]);
    // Reminder only -- this module never taps or grabs on its own.
    DYLSAlert(@"直播间提醒",
              [NSString stringWithFormat:
                  @"出现「%@」，请自行领取（不会自动抢）", snippet]);
}

#pragma mark Live sleep timer

- (double)sleepMinutes {
    double minutes = DYLSConfigDouble(@"live.sleepMinutes", 0);
    if (minutes <= 0) minutes = DYLSConfigDouble(@"live.sleepDuration", 0);
    return minutes;
}

- (void)refreshSleepSchedule {
    double minutes = [self sleepMinutes];
    if (!DYLSEnabled(kDYLSKeyLiveSleep) || minutes <= 0) {
        [self.sleepTimer invalidate];
        self.sleepTimer = nil;
        self.sleepScheduledMinutes = 0;
        self.sleepFiredMinutes = -1;
        return;
    }
    if (self.sleepTimer &&
        fabs(self.sleepScheduledMinutes - minutes) < 0.01) {
        return;
    }
    if (!self.sleepTimer &&
        fabs(self.sleepFiredMinutes - minutes) < 0.01) {
        return; // already fired for this setting; slider change re-arms
    }
    [self.sleepTimer invalidate];
    self.sleepFiredMinutes = -1;
    self.sleepScheduledMinutes = minutes;
    self.sleepTimer =
        [NSTimer scheduledTimerWithTimeInterval:minutes * 60
                                         target:self
                                       selector:@selector(sleepTimerFired)
                                       userInfo:nil
                                        repeats:NO];
    DYLSAppendLog(@"live.sleepLog",
                  [NSString stringWithFormat:@"已设定 %.0f 分钟后暂停播放",
                                             minutes]);
}

- (void)liveSleepRestart {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.sleepTimer invalidate];
        self.sleepTimer = nil;
        self.sleepScheduledMinutes = 0;
        self.sleepFiredMinutes = -1;
        [self refreshSleepSchedule];
        double minutes = [self sleepMinutes];
        if (DYLSEnabled(kDYLSKeyLiveSleep) && minutes > 0) {
            DYLSToast([NSString stringWithFormat:
                           @"已设定 %.0f 分钟后暂停播放", minutes]);
        } else {
            DYLSToast(@"直播睡眠定时未开启或未设置分钟数");
        }
    });
}

- (NSUInteger)pausePlayers {
    NSMutableSet<NSValue *> *paused = [NSMutableSet set];
    UIViewController *top = nil;
    @try { top = DYLTopVC(); } @catch (__unused NSException *e) {}
    if (top.view) {
        for (UIView *view in DYLSAllSubviews(top.view, 500)) {
            NSString *className = NSStringFromClass([view class]);
            id player = nil;
            if ([className containsString:@"AVPlayerLayer"]) {
                player = DYLSSafeValue(view, @"player");
            } else if ([view.layer isKindOfClass:
                           NSClassFromString(@"AVPlayerLayer")]) {
                player = DYLSSafeValue(view.layer, @"player");
            }
            if (player &&
                DYLSInvoke(player, @selector(pause), @[], NULL, NULL, NULL)) {
                [paused addObject:[NSValue valueWithPointer:(__bridge void *)player]];
                continue;
            }
            if ([className containsString:@"Player"] &&
                DYLSInvoke(view, @selector(pause), @[], NULL, NULL, NULL)) {
                [paused addObject:[NSValue valueWithPointer:(__bridge void *)view]];
            }
        }
    }
    id service = nil;
    SEL selector = NULL;
    if (DYLSFindService(@[@"player"],
                        @[@"pause", @"pausePlayback", @"stopPlayback"],
                        0, &service, &selector) &&
        DYLSInvoke(service, selector, @[], NULL, NULL, NULL)) {
        [paused addObject:[NSValue valueWithPointer:(__bridge void *)service]];
    }
    return paused.count;
}

- (void)sleepTimerFired {
    self.sleepTimer = nil;
    self.sleepFiredMinutes = self.sleepScheduledMinutes;
    self.sleepScheduledMinutes = 0;
    if (!DYLSEnabled(kDYLSKeyLiveSleep)) return;
    NSUInteger paused = [self pausePlayers];
    NSString *message = paused > 0
        ? [NSString stringWithFormat:@"睡眠定时到，已暂停播放（%lu 处）",
                                     (unsigned long)paused]
        : @"睡眠定时到，但未找到可暂停的播放器";
    DYLSAppendLog(@"live.sleepLog", message);
    DYLSToast(message);
}

#pragma mark Auto spark

- (BOOL)resolveSparkService {
    if (self.sparkTarget && self.sparkSelector &&
        [self.sparkTarget respondsToSelector:self.sparkSelector]) {
        return YES;
    }
    self.sparkTarget = nil;
    self.sparkSelector = NULL;
    NSArray<NSString *> *keywords =
        @[@"chat", @"message", @"conversation", @"spark",
          @"instantmessage"];
    NSDictionary<NSString *, NSNumber *> *modes = @{
        @"sendSparkToUser:": @0, @"sendSpark:": @0,
        @"continueSparkWithUser:": @0, @"renewSparkForUser:": @0,
        @"sendFireToUser:": @0,
        @"sendText:toUser:": @1, @"sendTextMessage:toUser:": @1,
        @"sendMessage:toUser:": @1, @"sendText:toUserId:": @1,
        @"sendMessage:toUserId:": @1, @"sendText:toConversation:": @1,
        @"sendTextMessage:toConversation:": @1,
        @"sendMessage:toConversation:": @1,
        @"sendText:toConversationId:": @1,
        @"sendTextMessage:toConversationId:": @1,
        @"sendText:toTarget:": @1, @"sendMessage:toTargetId:": @1,
    };
    id target = nil;
    SEL selector = NULL;
    if (DYLSFindService(keywords,
                        @[@"sendSparkToUser:", @"sendSpark:",
                          @"continueSparkWithUser:", @"renewSparkForUser:",
                          @"sendFireToUser:"],
                        1, &target, &selector) ||
        DYLSFindService(keywords,
                        @[@"sendText:toUser:", @"sendTextMessage:toUser:",
                          @"sendMessage:toUser:", @"sendText:toUserId:",
                          @"sendMessage:toUserId:",
                          @"sendText:toConversation:",
                          @"sendTextMessage:toConversation:",
                          @"sendMessage:toConversation:",
                          @"sendText:toConversationId:",
                          @"sendTextMessage:toConversationId:",
                          @"sendText:toTarget:", @"sendMessage:toTargetId:"],
                        2, &target, &selector)) {
        self.sparkTarget = target;
        self.sparkSelector = selector;
        self.sparkArgMode =
            modes[NSStringFromSelector(selector)].integerValue;
        return YES;
    }
    // Name scan, only where the argument order is unambiguous.
    if (DYLSFindServiceByScan(keywords,
            ^BOOL(NSString *lowerName, NSUInteger argumentCount) {
                if (argumentCount == 1 &&
                    [lowerName containsString:@"send"] &&
                    ([lowerName containsString:@"spark"] ||
                     [lowerName containsString:@"fire"])) {
                    return YES;
                }
                if (argumentCount == 2 &&
                    ([lowerName hasPrefix:@"sendtext"] ||
                     [lowerName hasPrefix:@"sendmessage"]) &&
                    ([lowerName containsString:@"touser"] ||
                     [lowerName containsString:@"toconversation"] ||
                     [lowerName containsString:@"totarget"])) {
                    return YES;
                }
                return NO;
            }, &target, &selector)) {
        NSString *name = NSStringFromSelector(selector);
        NSUInteger colons =
            [[name componentsSeparatedByString:@":"] count] - 1;
        self.sparkTarget = target;
        self.sparkSelector = selector;
        self.sparkArgMode = colons == 1 ? 0 : 1;
        return YES;
    }
    return NO;
}

- (void)sparkCheckNow {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self sparkCheckInternalForce:YES];
    });
}

- (void)sparkCheckInternalForce:(BOOL)force {
    if (!DYLSEnabled(kDYLSKeyAutoSpark)) return;
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    double lastRun = [DYLSConfigString(@"chat.sparkLastRun") doubleValue];
    if (!force && lastRun > 0 && now - lastRun < 30 * 60) return;
    // Record the attempt up front so the 15s watcher cannot re-enter.
    DYLSSetConfigString(@"chat.sparkLastRun",
                        [NSString stringWithFormat:@"%.0f", now]);
    NSInteger hour = [[NSCalendar currentCalendar]
        component:NSCalendarUnitHour fromDate:[NSDate date]];
    if (hour < 8 || hour >= 23) {
        DYLSAppendLog(@"chat.sparkLog",
                      @"不在 08:00-23:00 窗口内，本次巡检跳过");
        return;
    }
    NSArray<NSString *> *targets = DYLSStringList(@"chat.sparkTargets");
    if (targets.count == 0) {
        DYLSAppendLog(@"chat.sparkLog", @"未配置 chat.sparkTargets，跳过");
        return;
    }
    if (targets.count > 50) {
        targets = [targets subarrayWithRange:NSMakeRange(0, 50)];
        DYLSAppendLog(@"chat.sparkLog", @"目标超过 50 个，只处理前 50 个");
    }
    if (![self resolveSparkService]) {
        // No host sending service found: record only, never fake a send.
        DYLSAppendLog(@"chat.sparkLog",
                      @"未找到宿主发送服务，本次只记录，未发送任何消息");
        return;
    }
    NSString *text = DYLSConfigString(@"chat.sparkText");
    if (text.length == 0) text = @"续火花";
    NSString *selectorName =
        self.sparkSelector ? NSStringFromSelector(self.sparkSelector) : @"-";
    NSUInteger sent = 0, unknown = 0, failed = 0;
    for (NSString *targetId in targets) {
        NSArray *args = nil;
        switch (self.sparkArgMode) {
            case 0: args = @[targetId]; break;
            case 2: args = @[targetId, text]; break;
            default: args = @[text, targetId]; break;
        }
        id result = nil;
        long long integer = 0;
        BOOL hasReturn = NO;
        BOOL invoked = DYLSInvoke(self.sparkTarget, self.sparkSelector,
                                  args, &result, &integer, &hasReturn);
        if (!invoked) {
            failed++;
        } else if (!hasReturn) {
            unknown++; // host reported nothing; do not claim success
        } else if (result != nil || integer != 0) {
            sent++;
        } else {
            failed++;
        }
    }
    if (failed == targets.count) {
        // Cached service stopped working; re-probe next patrol.
        self.sparkTarget = nil;
        self.sparkSelector = NULL;
    }
    DYLSAppendLog(@"chat.sparkLog",
        [NSString stringWithFormat:
            @"巡检完成：目标 %lu，宿主确认 %lu，已调用结果未知 %lu，失败 %lu（%@）",
            (unsigned long)targets.count, (unsigned long)sent,
            (unsigned long)unknown, (unsigned long)failed,
            selectorName]);
}

#pragma mark Special-follow online poll

- (void)fansTimerTick {
    [self fansCheckInternalForce:NO];
}

- (void)fansCheckNow {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self fansCheckInternalForce:YES];
    });
}

- (BOOL)resolveFansServiceForce:(BOOL)force {
    if (self.fansTarget && self.fansSelector &&
        [self.fansTarget respondsToSelector:self.fansSelector]) {
        return YES;
    }
    self.fansTarget = nil;
    self.fansSelector = NULL;
    if (!force && self.fansLastProbe &&
        [[NSDate date] timeIntervalSinceDate:self.fansLastProbe] < 600) {
        return NO; // negative-cache: do not rescan every minute
    }
    self.fansLastProbe = [NSDate date];
    NSArray<NSString *> *keywords =
        @[@"profile", @"user", @"follow", @"friend", @"presence", @"online"];
    id target = nil;
    SEL selector = NULL;
    if (DYLSFindService(keywords,
                        @[@"isOnline:", @"isUserOnline:",
                          @"onlineStatusForUser:", @"onlineStatus:",
                          @"userOnlineStatus:", @"checkOnline:",
                          @"isOnlineWithUserId:"],
                        1, &target, &selector) ||
        DYLSFindServiceByScan(keywords,
            ^BOOL(NSString *lowerName, NSUInteger argumentCount) {
                return argumentCount == 1 &&
                       [lowerName containsString:@"online"] &&
                       ![lowerName hasPrefix:@"set"] &&
                       ![lowerName containsString:@"update"];
            }, &target, &selector)) {
        self.fansTarget = target;
        self.fansSelector = selector;
        return YES;
    }
    return NO;
}

- (void)fansCheckInternalForce:(BOOL)force {
    if (!DYLSEnabled(kDYLSKeyFansSpecial)) return;
    NSArray<NSString *> *accounts = DYLSStringList(@"fans.specialList");
    if (accounts.count == 0) {
        accounts = DYLSStringList(@"fans.specialTargets");
    }
    if (accounts.count == 0) return;
    if (![self resolveFansServiceForce:force]) {
        // Silent failure per spec: no alert, just a local log line.
        DYLSAppendLog(@"fans.log", @"未找到宿主 profile 服务，本次静默跳过");
        return;
    }
    NSMutableArray<NSString *> *cameOnline = [NSMutableArray array];
    for (NSString *account in accounts) {
        id result = nil;
        long long integer = 0;
        BOOL hasReturn = NO;
        BOOL invoked = DYLSInvoke(self.fansTarget, self.fansSelector,
                                  @[account], &result, &integer,
                                  &hasReturn);
        if (!invoked || !hasReturn) continue;
        BOOL online = NO;
        if ([result isKindOfClass:[NSString class]]) {
            NSString *lower = [(NSString *)result lowercaseString];
            if ([lower containsString:@"offline"] ||
                [lower containsString:@"离线"]) {
                online = NO;
            } else {
                online = [lower containsString:@"online"] ||
                         [lower containsString:@"在线"] ||
                         [lower isEqualToString:@"1"] ||
                         [lower isEqualToString:@"true"] ||
                         [lower isEqualToString:@"yes"];
            }
        } else {
            online = integer != 0;
        }
        NSNumber *previous = self.fansState[account];
        self.fansState[account] = @(online);
        // Alert only on an offline -> online transition, so the first
        // poll after enabling does not spam for people already online.
        if (previous && !previous.boolValue && online) {
            [cameOnline addObject:account];
        }
    }
    if (cameOnline.count > 0) {
        NSString *names = [cameOnline componentsJoinedByString:@"、"];
        DYLSAppendLog(@"fans.log",
                      [NSString stringWithFormat:@"特别关注上线：%@", names]);
        DYLSAlert(@"特别关注上线", names);
    }
}

#pragma mark Batch clear

- (NSDictionary<NSString *, id> *)batchClearStatus {
    return @{
        @"running": @(self.batchRunning),
        @"done": @(self.batchDone),
        @"failed": @(self.batchFailed),
        @"total": @(self.batchTotal),
        @"totalKnown": @(self.batchTotalKnown),
        @"cancelled": @(self.batchCancelled),
        @"type": self.batchType ?: @"history",
        @"lastMessage": self.batchLastMessage ?: @"",
    };
}

- (void)persistBatchStatus {
    NSData *data = [NSJSONSerialization
        dataWithJSONObject:[self batchClearStatus] options:0 error:nil];
    if (data) {
        DYLSSetConfigString(@"batch.clearStatus",
            [[NSString alloc] initWithData:data
                                  encoding:NSUTF8StringEncoding]);
    }
}

- (NSString *)batchTypeConfig {
    NSString *type = DYLSConfigString(@"batch.clearType");
    return type.length > 0 ? type : @"history";
}

- (NSInteger)batchClearPreviewCount {
    NSArray<NSString *> *items = DYLSStringList(@"batch.clearItems");
    NSInteger result = -1;
    if (items.count > 0) {
        result = (NSInteger)items.count;
    } else {
        NSString *type = [self batchTypeConfig];
        NSArray<NSString *> *keywords =
            @[@"clear", @"history", @"cache", @"batch", @"favorite",
              @"like", @"follow", @"collect"];
        id target = nil;
        SEL selector = NULL;
        id value = nil;
        long long integer = 0;
        BOOL hasReturn = NO;
        if (DYLSFindService(keywords,
                            @[@"countForType:", @"totalCountForType:",
                              @"clearableCountForType:",
                              @"numberOfItemsForType:"],
                            1, &target, &selector) &&
            DYLSInvoke(target, selector, @[type], &value, &integer,
                       &hasReturn) && hasReturn && integer >= 0) {
            result = (NSInteger)integer;
        } else if (DYLSFindService(@[@"clear", @"batch"],
                                   @[@"clearableCount",
                                     @"totalClearableCount",
                                     @"pendingClearCount"],
                                   0, &target, &selector) &&
                   DYLSInvoke(target, selector, @[], &value, &integer,
                              &hasReturn) && hasReturn && integer >= 0) {
            result = (NSInteger)integer;
        }
    }
    DYLSSetConfigString(@"batch.clearPreviewCount",
                        [NSString stringWithFormat:@"%ld", (long)result]);
    DYLSAppendLog(@"batch.clearLog",
        result >= 0
            ? [NSString stringWithFormat:@"预览：将处理 %ld 项（类型 %@）",
                                         (long)result,
                                         [self batchTypeConfig]]
            : @"预览：数量未知（未配置条目且宿主无计数接口）");
    return result;
}

- (BOOL)resolveBatchServiceWithItems:(BOOL)hasItems {
    NSArray<NSString *> *keywords =
        @[@"clear", @"history", @"cache", @"batch", @"favorite", @"like",
          @"follow", @"collect", @"record"];
    id target = nil;
    SEL selector = NULL;
    if (hasItems) {
        if (DYLSFindService(keywords,
                            @[@"deleteItem:", @"removeItem:", @"clearItem:",
                              @"deleteWithId:", @"removeWithId:",
                              @"clearWithId:", @"deleteItemWithId:",
                              @"removeItemWithId:"],
                            1, &target, &selector) ||
            DYLSFindServiceByScan(keywords,
                ^BOOL(NSString *lowerName, NSUInteger argumentCount) {
                    return argumentCount == 1 &&
                           ([lowerName containsString:@"delete"] ||
                            [lowerName containsString:@"remove"] ||
                            [lowerName containsString:@"clear"]) &&
                           ![lowerName containsString:@"all"] &&
                           ![lowerName hasPrefix:@"set"];
                }, &target, &selector)) {
            self.batchTarget = target;
            self.batchSelector = selector;
            self.batchArgMode = 1;
            return YES;
        }
        return NO;
    }
    if (DYLSFindService(keywords,
                        @[@"clearOne", @"clearNext", @"deleteOne",
                          @"removeOne", @"deleteNext", @"clearNextItem"],
                        0, &target, &selector)) {
        self.batchTarget = target;
        self.batchSelector = selector;
        self.batchArgMode = 0;
        return YES;
    }
    if (DYLSFindService(keywords,
                        @[@"clearWithType:", @"deleteWithType:",
                          @"clearNextWithType:", @"clearOneWithType:"],
                        1, &target, &selector)) {
        self.batchTarget = target;
        self.batchSelector = selector;
        self.batchArgMode = 2;
        return YES;
    }
    if (DYLSFindServiceByScan(keywords,
            ^BOOL(NSString *lowerName, NSUInteger argumentCount) {
                return argumentCount <= 1 &&
                       ([lowerName containsString:@"clear"] ||
                        [lowerName containsString:@"delete"] ||
                        [lowerName containsString:@"remove"]) &&
                       ([lowerName containsString:@"next"] ||
                        [lowerName containsString:@"one"]) &&
                       ![lowerName containsString:@"all"];
            }, &target, &selector)) {
        NSString *name = NSStringFromSelector(selector);
        NSUInteger colons =
            [[name componentsSeparatedByString:@":"] count] - 1;
        self.batchTarget = target;
        self.batchSelector = selector;
        self.batchArgMode = colons == 0 ? 0 : 2;
        return YES;
    }
    return NO;
}

- (BOOL)batchClearStart {
    if (![NSThread isMainThread]) {
        DYLSAppendLog(@"batch.clearLog", @"批量清理需在主线程启动，已拒绝");
        return NO;
    }
    if (self.batchRunning) return NO;
    if (!DYLSEnabled(kDYLSKeyBatchClear)) {
        self.batchLastMessage = @"batch.clear 未开启，未执行";
        DYLSAppendLog(@"batch.clearLog", self.batchLastMessage);
        [self persistBatchStatus];
        return NO;
    }
    NSArray<NSString *> *items = DYLSStringList(@"batch.clearItems");
    self.batchType = [self batchTypeConfig];
    if (![self resolveBatchServiceWithItems:items.count > 0]) {
        // No host service: report and stop, never pretend it cleared.
        self.batchLastMessage = @"未找到宿主清理服务，未执行任何清理";
        DYLSAppendLog(@"batch.clearLog", self.batchLastMessage);
        [self persistBatchStatus];
        return NO;
    }
    double interval = DYLSConfigDouble(@"batch.clearInterval", 1);
    interval = MIN(60, MAX(1, interval)); // hard floor: 1 second
    self.batchLimit = (NSInteger)DYLSConfigDouble(@"batch.clearLimit", 0);
    self.batchQueue = [items mutableCopy];
    NSInteger preview = items.count > 0
        ? (NSInteger)items.count : [self batchClearPreviewCount];
    self.batchTotalKnown = preview >= 0;
    self.batchTotal = preview >= 0
        ? preview : (self.batchLimit > 0 ? self.batchLimit : 1000);
    self.batchDone = 0;
    self.batchFailed = 0;
    self.batchConsecutiveFailures = 0;
    self.batchCancelled = NO;
    self.batchRunning = YES;
    self.batchLastMessage =
        [NSString stringWithFormat:@"已启动：共 %@ 项，间隔 %.1f 秒（%@）",
            self.batchTotalKnown
                ? [NSString stringWithFormat:@"%ld", (long)self.batchTotal]
                : @"未知",
            interval, NSStringFromSelector(self.batchSelector) ?: @"-"];
    DYLSAppendLog(@"batch.clearLog", self.batchLastMessage);
    [self persistBatchStatus];
    self.batchTimer =
        [NSTimer scheduledTimerWithTimeInterval:interval
                                         target:self
                                       selector:@selector(batchTimerTick)
                                       userInfo:nil
                                        repeats:YES];
    return YES;
}

- (void)finishBatchWithMessage:(NSString *)message {
    [self.batchTimer invalidate];
    self.batchTimer = nil;
    self.batchRunning = NO;
    self.batchLastMessage = message;
    DYLSAppendLog(@"batch.clearLog", message);
    [self persistBatchStatus];
}

- (void)batchClearCancel {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.batchRunning) return;
        self.batchCancelled = YES;
        [self finishBatchWithMessage:
            [NSString stringWithFormat:@"已取消：完成 %ld，失败 %ld",
                                       (long)self.batchDone,
                                       (long)self.batchFailed]];
    });
}

- (void)batchTimerTick {
    if (!self.batchRunning || self.batchCancelled) return;
    NSInteger acted = self.batchDone + self.batchFailed;
    if (self.batchLimit > 0 && acted >= self.batchLimit) {
        [self finishBatchWithMessage:
            [NSString stringWithFormat:@"已达上限 %ld，停止（完成 %ld，失败 %ld）",
                                       (long)self.batchLimit,
                                       (long)self.batchDone,
                                       (long)self.batchFailed]];
        return;
    }
    if (self.batchArgMode == 1 && self.batchQueue.count == 0) {
        [self finishBatchWithMessage:
            [NSString stringWithFormat:@"完成：成功 %ld，失败 %ld",
                                       (long)self.batchDone,
                                       (long)self.batchFailed]];
        return;
    }
    if (self.batchTotalKnown && acted >= self.batchTotal) {
        [self finishBatchWithMessage:
            [NSString stringWithFormat:@"完成：成功 %ld，失败 %ld",
                                       (long)self.batchDone,
                                       (long)self.batchFailed]];
        return;
    }
    NSArray *args = @[];
    NSString *item = nil;
    if (self.batchArgMode == 1) {
        item = self.batchQueue.firstObject;
        args = @[item ?: @""];
    } else if (self.batchArgMode == 2) {
        args = @[self.batchType ?: @"history"];
    }
    id result = nil;
    long long integer = 0;
    BOOL hasReturn = NO;
    BOOL invoked = DYLSInvoke(self.batchTarget, self.batchSelector, args,
                              &result, &integer, &hasReturn);
    if (self.batchArgMode == 1 && self.batchQueue.count > 0) {
        [self.batchQueue removeObjectAtIndex:0];
    }
    BOOL succeeded = invoked &&
                     (!hasReturn || result != nil || integer != 0);
    if (succeeded) {
        self.batchDone++;
        self.batchConsecutiveFailures = 0;
    } else {
        self.batchFailed++;
        self.batchConsecutiveFailures++;
    }
    self.batchLastMessage =
        [NSString stringWithFormat:@"进行中：完成 %ld，失败 %ld%@",
                                   (long)self.batchDone,
                                   (long)self.batchFailed,
                                   item ? [NSString stringWithFormat:
                                               @"（%@）", item] : @""];
    [self persistBatchStatus];
    if (self.batchConsecutiveFailures >= 3) {
        [self finishBatchWithMessage:
            @"连续失败 3 次，已停止（宿主接口可能已变化）"];
    }
}

@end

#pragma mark - Public entry points

void DYLiteSocialInstall(void) {
    [[DYLiteSocialManager shared] install];
}

void DYLiteSocialRefreshConfig(void) {
    [[DYLiteSocialManager shared] refresh];
}

NSArray<NSDictionary<NSString *, NSString *> *> *DYLiteSocialRecallArchive(void) {
    NSMutableArray<NSDictionary<NSString *, NSString *> *> *result =
        [NSMutableArray array];
    for (NSDictionary *entry in DYLSReadRecallArchive()) {
        NSMutableDictionary<NSString *, NSString *> *clean =
            [NSMutableDictionary dictionary];
        for (id key in entry) {
            if (![key isKindOfClass:[NSString class]]) continue;
            NSString *value = DYLSStringFromValue(entry[key]);
            clean[(NSString *)key] = value ?: @"";
        }
        [result addObject:[clean copy]];
    }
    return [result copy];
}

void DYLiteSocialSparkCheckNow(void) {
    [[DYLiteSocialManager shared] sparkCheckNow];
}

void DYLiteSocialFansCheckNow(void) {
    [[DYLiteSocialManager shared] fansCheckNow];
}

void DYLiteSocialLiveSleepRestart(void) {
    [[DYLiteSocialManager shared] liveSleepRestart];
}

NSInteger DYLiteSocialBatchClearPreviewCount(void) {
    return [[DYLiteSocialManager shared] batchClearPreviewCount];
}

BOOL DYLiteSocialBatchClearStart(void) {
    return [[DYLiteSocialManager shared] batchClearStart];
}

void DYLiteSocialBatchClearCancel(void) {
    [[DYLiteSocialManager shared] batchClearCancel];
}

NSDictionary<NSString *, id> *DYLiteSocialBatchClearStatus(void) {
    return [[DYLiteSocialManager shared] batchClearStatus];
}
