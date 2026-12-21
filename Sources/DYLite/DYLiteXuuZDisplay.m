// DYLiteXuuZDisplay.m — module 5: local-only display tweaks （火花天数 /
// 粉丝团等级， incl. wallet 粉丝团数据 rows). Clean-room, ARC, DYLiteCore
// API only. See the header: this only rewrites rendered label text on
// this device; it never touches server data or any network traffic.
//
// No hooks: UILabel.setText: is already hooked by DYLiteLive and DYLHook
// is first-wins, so this module scans the view tree on a throttled timer
// that exists only while a switch is on with a value set.
#import "DYLiteXuuZDisplay.h"
#import "DYLiteCore.h"
#import <objc/runtime.h>
#import <math.h>

static NSString *const kSparkOn    = @"xuuz.display.sparkDays";
static NSString *const kSparkValue = @"xuuz.display.sparkDaysValue";
static NSString *const kFansOn     = @"xuuz.display.fansLevel";
static NSString *const kFansValue  = @"xuuz.display.fansLevelValue";

static char kAssocOrigText;    // host's own text before our replacement
static char kAssocAppliedText; // text we last wrote (== current if untouched)
static char kAssocOrigAttr;    // original NSAttributedString (labels only)
static char kAssocContext;     // sibling context used for the replacement

#pragma mark - Config

typedef struct {
    BOOL sparkOn;
    NSInteger sparkValue;   // >= 1 when usable
    BOOL fansOn;
    NSInteger fansValue;    // >= 1 when usable
} DYLXDConfig;

static NSInteger DYLXDValue(NSString *key, NSInteger cap) {
    double v = DYLDouble(key, 0);
    if (!(v >= 1.0)) return 0;              // unset / 0 / NaN: not configured
    return MIN((NSInteger)llround(v), cap);
}

static DYLXDConfig DYLXDReadConfig(void) {
    DYLXDConfig c;
    c.sparkValue = DYLXDValue(kSparkValue, 999999);
    c.fansValue  = DYLXDValue(kFansValue, 999);
    c.sparkOn = DYLBool(kSparkOn, NO) && c.sparkValue >= 1;
    c.fansOn  = DYLBool(kFansOn, NO) && c.fansValue >= 1;
    return c;
}

static BOOL DYLXDActive(DYLXDConfig c) { return c.sparkOn || c.fansOn; }

#pragma mark - Regex helpers (main thread only, cached)

static NSRegularExpression *DYLXDRegex(NSString *pattern) {
    static NSMutableDictionary<NSString *, NSRegularExpression *> *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    NSRegularExpression *re = cache[pattern];
    if (!re) {
        re = [NSRegularExpression regularExpressionWithPattern:pattern
                                                       options:0 error:nil];
        if (re) cache[pattern] = re;
    }
    return re;
}

/// Returns text with every match replaced via template, or nil when the
/// pattern does not match at all (so callers can try the next pattern).
static NSString *DYLXDReplace(NSString *text, NSString *pattern,
                              NSString *template) {
    NSRegularExpression *re = DYLXDRegex(pattern);
    if (!re) return nil;
    NSRange full = NSMakeRange(0, text.length);
    if (![re firstMatchInString:text options:0 range:full]) return nil;
    return [re stringByReplacingMatchesInString:text options:0
                                          range:full withTemplate:template];
}

static BOOL DYLXDHasDigit(NSString *text) {
    return [text rangeOfCharacterFromSet:
            NSCharacterSet.decimalDigitCharacterSet].location != NSNotFound;
}

#pragma mark - Text transforms (pure; context = nearby sibling captions)

static NSString *DYLXDApplySpark(NSString *text, NSString *context,
                                 NSInteger value) {
    BOOL direct = [text containsString:@"火花"] || [text containsString:@"🔥"];
    BOOL inContext = [context containsString:@"火花"];
    if (!direct && !inContext) return text;
    NSString *v = [NSString stringWithFormat:@"%ld", (long)value];
    NSString *punct = @"[^0-9，。；,.!?！？、]";
    NSString *out = nil;
    // 火花12天 / 火花已连续 12 天 / 火花天数 12天
    out = DYLXDReplace(text,
        [NSString stringWithFormat:@"(火花%@{0,8}?)([0-9][0-9,]*)(\\s*天(?!前|后))", punct],
        [NSString stringWithFormat:@"$1%@$3", v]);
    if (out) return out;
    // 12天火花 / 已连续聊天12天 · 火花
    out = DYLXDReplace(text,
        [NSString stringWithFormat:@"([0-9][0-9,]*)(\\s*天(?!前|后)%@{0,10}?火花)", punct],
        [NSString stringWithFormat:@"%@$2", v]);
    if (out) return out;
    // 🔥12天
    out = DYLXDReplace(text, @"(🔥\\s*)([0-9][0-9,]*)(\\s*天(?!前|后))",
                       [NSString stringWithFormat:@"$1%@$3", v]);
    if (out) return out;
    // 火花天数：12 / 火花：12 (no trailing 天）
    out = DYLXDReplace(text, @"(火花天数\\s*[:：]?\\s*)([0-9][0-9,]*)",
                       [NSString stringWithFormat:@"$1%@", v]);
    if (out) return out;
    out = DYLXDReplace(text, @"(火花\\s*[:：]\\s*)([0-9][0-9,]*)",
                       [NSString stringWithFormat:@"$1%@", v]);
    if (out) return out;
    if (inContext && text.length <= 24 &&
        ![text containsString:@"会员"] && ![text containsString:@"到期"] &&
        ![text containsString:@"剩余"] && ![text containsString:@"有效"]) {
        // Standalone "12天" / "连续12天" next to a 火花 caption.
        // 天前/天后 are timestamps, never the streak count.
        out = DYLXDReplace(text,
            @"(?s)^([^0-9]*)([0-9][0-9,]*)(\\s*天(?!前|后).*)$",
            [NSString stringWithFormat:@"$1%@$3", v]);
        if (out) return out;
        // Bare number under a 火花天数/连续天数 caption.
        if ([context containsString:@"火花天数"] ||
            [context containsString:@"连续天数"]) {
            out = DYLXDReplace(text, @"^(\\s*)([0-9]+)(\\s*)$",
                               [NSString stringWithFormat:@"$1%@$3", v]);
            if (out) return out;
        }
    }
    return text;
}

static NSString *DYLXDApplyFans(NSString *text, NSString *context,
                                NSInteger value) {
    BOOL direct = [text containsString:@"粉丝团"] ||
                  [text containsString:@"灯牌"];
    BOOL inContext = [context containsString:@"粉丝团"] ||
                     [context containsString:@"灯牌"];
    NSString *trimmed = [text stringByTrimmingCharactersInSet:
                         NSCharacterSet.whitespaceCharacterSet];
    BOOL hasLv = [trimmed.lowercaseString containsString:@"lv"];
    // Standalone short "Lv.5" badges count; other systems' Lv labels
    // （财富/荣誉/会员/主播） do not, unless 粉丝团/灯牌 is right there.
    BOOL otherSystem = [text containsString:@"财富"] ||
                       [text containsString:@"荣誉"] ||
                       [text containsString:@"会员"] ||
                       [text containsString:@"主播"];
    BOOL standaloneLv = hasLv && trimmed.length <= 16 && !otherSystem;
    if (!direct && !inContext && !standaloneLv) return text;
    if (otherSystem && !direct) return text;
    // 粉丝团人数/成员 counts are not the level.
    BOOL memberCount = ([text containsString:@"粉丝团人数"] ||
                        [text containsString:@"粉丝团成员"]) &&
                       ![text containsString:@"等级"];
    NSString *v = [NSString stringWithFormat:@"%ld", (long)value];
    NSString *punct = @"[^0-9，。；,.!?！？、]";
    NSString *out = nil;
    // 粉丝团 Lv.5 / 灯牌Lv5 / wallet row "等级 Lv.5" with 粉丝团 nearby /
    // standalone "Lv.5". This is also the 钱包粉丝团数据 replacement:
    // only the level number is touched, never 亲密度/人数 figures.
    if (direct || inContext || standaloneLv) {
        out = DYLXDReplace(text,
            @"((?:Lv|LV|lv|lV|Level|LEVEL|level)\\.?\\s*)([0-9]+)",
            [NSString stringWithFormat:@"$1%@", v]);
        if (out) return out;
    }
    if (!memberCount) {
        // 粉丝团5级 / 粉丝团等级 5级 / 灯牌 5级
        out = DYLXDReplace(text,
            [NSString stringWithFormat:
                @"((?:粉丝团|灯牌)%@{0,8}?)([0-9]+)(\\s*级)", punct],
            [NSString stringWithFormat:@"$1%@$3", v]);
        if (out) return out;
        // 5级粉丝团
        out = DYLXDReplace(text,
            [NSString stringWithFormat:
                @"([0-9]+)(\\s*级%@{0,8}?(?:粉丝团|灯牌))", punct],
            [NSString stringWithFormat:@"%@$2", v]);
        if (out) return out;
        // 粉丝团等级：5 / 粉丝团数据 5 / 灯牌等级5
        out = DYLXDReplace(text,
            @"((?:粉丝团|灯牌)(?:等级|数据)\\s*[:：]?\\s*)([0-9]+)",
            [NSString stringWithFormat:@"$1%@", v]);
        if (out) return out;
        // 粉丝团：5 (but not 粉丝团：5人）
        out = DYLXDReplace(text,
            @"((?:粉丝团|灯牌)\\s*[:：]\\s*)([0-9]+)(?!\\s*(?:人|名|位))",
            [NSString stringWithFormat:@"$1%@", v]);
        if (out) return out;
    }
    if (inContext && text.length <= 24) {
        // Standalone "5级" / "等级 5级" next to a 粉丝团/灯牌 caption
        // (typical wallet card layout).
        out = DYLXDReplace(text, @"(?s)^([^0-9]*)([0-9]+)(\\s*级.*)$",
                           [NSString stringWithFormat:@"$1%@$3", v]);
        if (out) return out;
        // Bare number under a 粉丝团等级/数据 caption.
        if ([context containsString:@"粉丝团等级"] ||
            [context containsString:@"灯牌等级"] ||
            [context containsString:@"粉丝团数据"]) {
            out = DYLXDReplace(text, @"^(\\s*)([0-9]+)(\\s*)$",
                               [NSString stringWithFormat:@"$1%@$3", v]);
            if (out) return out;
        }
    }
    return text;
}

static NSString *DYLXDTransform(NSString *text, NSString *context,
                                DYLXDConfig c) {
    NSString *out = text;
    if (c.sparkOn) out = DYLXDApplySpark(out, context, c.sparkValue);
    if (c.fansOn) out = DYLXDApplyFans(out, context, c.fansValue);
    return out;
}

#pragma mark - Sibling context

/// Captions around a standalone number/badge: texts inside the parent,
/// then grandparent, subtree (bounded), plus class-name hints from the
/// ancestor chain (wallet / fans / spark containers). Returns @"" when
/// nothing relevant is nearby.
static NSString *DYLXDContextFor(UIView *view) {
    NSMutableString *hints = [NSMutableString string];
    UIView *ancestor = view.superview;
    for (NSInteger i = 0; ancestor && i < 4; i++, ancestor = ancestor.superview) {
        NSString *cls = NSStringFromClass(ancestor.class).lowercaseString;
        if ([cls containsString:@"wallet"]) [hints appendString:@" 钱包"];
        if ([cls containsString:@"fans"]) [hints appendString:@" 粉丝团"];
        if ([cls containsString:@"spark"] || [cls containsString:@"streak"])
            [hints appendString:@" 火花"];
    }
    ancestor = view.superview;
    for (NSInteger level = 0; ancestor && level < 2;
         level++, ancestor = ancestor.superview) {
        // A whole screen is not a caption card; stop before that.
        if (level > 0 && ancestor.bounds.size.height > 260) break;
        NSMutableString *joined = [NSMutableString stringWithString:hints];
        NSMutableArray<UIView *> *stack =
            [NSMutableArray arrayWithObject:ancestor];
        NSInteger seen = 0;
        while (stack.count && seen < 80) {
            UIView *v = stack.lastObject;
            [stack removeLastObject];
            seen++;
            NSString *t = nil;
            if ([v isKindOfClass:[UILabel class]]) {
                t = ((UILabel *)v).text;
            } else if ([v isKindOfClass:[UIButton class]]) {
                t = [(UIButton *)v titleForState:UIControlStateNormal];
            }
            if (t.length && t.length <= 40) {
                [joined appendFormat:@" %@", t];
            }
            if (v != ancestor && v.subviews.count > 24) continue;
            [stack addObjectsFromArray:v.subviews];
        }
        if ([joined containsString:@"火花"] ||
            [joined containsString:@"粉丝团"] ||
            [joined containsString:@"灯牌"]) {
            return joined;
        }
    }
    return hints.length ? hints : @"";
}

#pragma mark - Per-view apply / restore

static NSHashTable<UIView *> *DYLXDTracked(void) {
    static NSHashTable<UIView *> *table;
    if (!table) table = [NSHashTable weakObjectsHashTable];
    return table;
}

static NSString *DYLXDCurrentText(UIView *view) {
    if ([view isKindOfClass:[UILabel class]])
        return ((UILabel *)view).text ?: @"";
    if ([view isKindOfClass:[UIButton class]])
        return [(UIButton *)view titleForState:UIControlStateNormal] ?: @"";
    return @"";
}

/// Write `desired` (derived from `base`) into the view, preserving a
/// label's attributed styling across the swapped number. `hostText` is
/// what the view showed before this write.
static void DYLXDWriteText(UIView *view, NSString *base, NSString *desired,
                           NSString *hostText) {
    if ([view isKindOfClass:[UILabel class]]) {
        UILabel *label = (UILabel *)view;
        NSAttributedString *attr = label.attributedText;
        NSAttributedString *origAttr =
            objc_getAssociatedObject(label, &kAssocOrigAttr);
        if (attr.length && [attr.string isEqualToString:hostText] &&
            [hostText isEqualToString:base]) {
            // First touch of host-attributed text: remember it verbatim.
            origAttr = [attr copy];
            objc_setAssociatedObject(label, &kAssocOrigAttr, origAttr,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        NSAttributedString *source =
            (origAttr && [origAttr.string isEqualToString:base])
                ? origAttr : nil;
        if (source) {
            // Replace only the differing middle (the number), so fonts,
            // colours and attachments around it survive.
            NSUInteger pre = 0, suf = 0;
            NSUInteger bl = base.length, dl = desired.length;
            while (pre < bl && pre < dl &&
                   [base characterAtIndex:pre] ==
                       [desired characterAtIndex:pre]) pre++;
            while (suf < bl - pre && suf < dl - pre &&
                   [base characterAtIndex:bl - 1 - suf] ==
                       [desired characterAtIndex:dl - 1 - suf]) suf++;
            NSMutableAttributedString *m = [source mutableCopy];
            [m replaceCharactersInRange:NSMakeRange(pre, bl - pre - suf)
                             withString:[desired substringWithRange:
                                 NSMakeRange(pre, dl - pre - suf)]];
            label.attributedText = m;
            return;
        }
        objc_setAssociatedObject(label, &kAssocOrigAttr, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        label.text = desired;
        return;
    }
    if ([view isKindOfClass:[UIButton class]]) {
        UIButton *button = (UIButton *)view;
        // Attributed titles are left alone entirely (see process step).
        UIControlState states[] = {UIControlStateNormal,
                                   UIControlStateHighlighted,
                                   UIControlStateSelected,
                                   UIControlStateDisabled};
        for (NSUInteger i = 0; i < 4; i++) {
            NSString *t = [button titleForState:states[i]];
            if (states[i] == UIControlStateNormal ||
                [t isEqualToString:hostText] || [t isEqualToString:base]) {
                [button setTitle:desired forState:states[i]];
            }
        }
    }
}

static void DYLXDClearTracking(UIView *view) {
    objc_setAssociatedObject(view, &kAssocOrigText, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view, &kAssocAppliedText, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view, &kAssocOrigAttr, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view, &kAssocContext, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [DYLXDTracked() removeObject:view];
}

/// Recompute one label/button under config `c`. `forcedContext` is the
/// context captured when the view was first rewritten (restore path);
/// pass nil to derive context from the live hierarchy (scan path).
static void DYLXDProcessView(UIView *view, DYLXDConfig c,
                             NSString *forcedContext) {
    if ([NSStringFromClass(view.class) hasPrefix:@"DYLite"]) return;
    if ([view isKindOfClass:[UIButton class]] &&
        [(UIButton *)view attributedTitleForState:UIControlStateNormal]) {
        return;
    }
    NSString *current = DYLXDCurrentText(view);
    NSString *orig = objc_getAssociatedObject(view, &kAssocOrigText);
    NSString *applied = objc_getAssociatedObject(view, &kAssocAppliedText);
    NSString *base;
    if (orig && ([current isEqualToString:applied] ||
                 [current isEqualToString:orig])) {
        base = orig;                    // our text, or host reset to orig
    } else {
        base = current;                 // host rewrote it (cell reuse…)
        orig = nil;
    }
    if (base.length == 0 || base.length > 120 || !DYLXDHasDigit(base)) {
        if (applied && [current isEqualToString:applied]) {
            // Cannot happen for our own output (it always has a digit),
            // but never leave a tracked view half-restored.
            DYLXDWriteText(view, base, base, current);
        }
        if (orig || applied) DYLXDClearTracking(view);
        return;
    }
    NSString *context = forcedContext ?: @"";
    NSString *desired = DYLXDTransform(base, context, c);
    if (!forcedContext && [desired isEqualToString:base] &&
        base.length <= 32) {
        context = DYLXDContextFor(view);
        if (context.length) desired = DYLXDTransform(base, context, c);
    }
    if ([desired isEqualToString:base]) {
        // Nothing to show (feature off / value unset / no match):
        // restore once if we had rewritten it, then forget the view.
        if (applied && [current isEqualToString:applied] &&
            ![current isEqualToString:base]) {
            DYLXDWriteText(view, base, base, current);
        }
        if (orig || applied) DYLXDClearTracking(view);
        return;
    }
    objc_setAssociatedObject(view, &kAssocOrigText, base,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view, &kAssocAppliedText, desired,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view, &kAssocContext, context,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [DYLXDTracked() addObject:view];
    // Anti-flicker: already showing the target text -> do not rewrite.
    if (![current isEqualToString:desired]) {
        DYLXDWriteText(view, base, desired, current);
    }
}

/// Restore/recompute every view we ever rewrote, without scanning the
/// tree. Used when a switch turns off: labels still on screen get their
/// original text back immediately, off-screen ones are forgotten (the
/// host re-renders them from real data anyway).
static void DYLXDRestoreTracked(DYLXDConfig c) {
    for (UIView *view in DYLXDTracked().allObjects) {
        NSString *context =
            objc_getAssociatedObject(view, &kAssocContext) ?: @"";
        DYLXDProcessView(view, c, context);
    }
}

#pragma mark - Scan / install

static NSTimer *DYLXDTimer = nil;
static BOOL DYLXDInstalled = NO;
static BOOL DYLXDScanning = NO;
static NSTimeInterval DYLXDLastScan = 0;

static void DYLXDScan(BOOL force) {
    DYLXDConfig c = DYLXDReadConfig();
    if (!DYLXDActive(c) || DYLXDScanning) return;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (!force && now - DYLXDLastScan < 0.45) return;   // throttle
    DYLXDLastScan = now;
    if (UIApplication.sharedApplication.applicationState !=
        UIApplicationStateActive) return;
    DYLXDScanning = YES;
    NSInteger budget = 6000;                            // views per pass
    for (UIWindow *window in UIApplication.sharedApplication.windows) {
        if (budget <= 0) break;
        NSMutableArray<NSArray *> *stack =
            [NSMutableArray arrayWithObject:@[window, @0]];
        while (stack.count && budget > 0) {
            NSArray *item = stack.lastObject;
            [stack removeLastObject];
            UIView *view = item[0];
            NSInteger depth = [item[1] integerValue];
            budget--;
            if (view != window && view.hidden) continue;
            if ([view isKindOfClass:[UILabel class]] ||
                [view isKindOfClass:[UIButton class]]) {
                DYLXDProcessView(view, c, nil);
            }
            if (depth >= 16) continue;
            for (UIView *sub in view.subviews) {
                [stack addObject:@[sub, @(depth + 1)]];
            }
        }
    }
    DYLXDScanning = NO;
}

static void DYLXDReconcile(BOOL forceScan) {
    DYLXDConfig c = DYLXDReadConfig();
    if (DYLXDActive(c)) {
        if (!DYLXDTimer) {
            DYLXDTimer = [NSTimer timerWithTimeInterval:1.0 repeats:YES
                block:^(__unused NSTimer *t) { DYLXDScan(NO); }];
            DYLXDTimer.tolerance = 0.2;
            [[NSRunLoop mainRunLoop] addTimer:DYLXDTimer
                                      forMode:NSRunLoopCommonModes];
        }
        DYLXDScan(forceScan);
    } else {
        // Off means off: no timer, no tree scan -- just put back the
        // originals of the labels we touched.
        [DYLXDTimer invalidate];
        DYLXDTimer = nil;
        DYLXDRestoreTracked(c);
    }
}

void DYLiteXuuZDisplayInstall(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!DYLXDInstalled) {
            DYLXDInstalled = YES;
            NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
            [nc addObserverForName:DYLiteSettingsChangedNotification
                            object:nil queue:NSOperationQueue.mainQueue
                        usingBlock:^(NSNotification *n) {
                            NSString *key = n.userInfo[@"key"];
                            if (key.length &&
                                ![key hasPrefix:@"xuuz.display."]) return;
                            // One feature may have turned off while the
                            // other stays on: restore first, then scan.
                            DYLXDRestoreTracked(DYLXDReadConfig());
                            DYLXDReconcile(YES);
                        }];
            [nc addObserverForName:UIWindowDidBecomeKeyNotification
                            object:nil queue:NSOperationQueue.mainQueue
                        usingBlock:^(__unused NSNotification *n) {
                            DYLXDScan(NO);
                        }];
            [nc addObserverForName:UIApplicationDidBecomeActiveNotification
                            object:nil queue:NSOperationQueue.mainQueue
                        usingBlock:^(__unused NSNotification *n) {
                            DYLXDScan(NO);
                        }];
        }
        DYLXDReconcile(NO);
    });
}
