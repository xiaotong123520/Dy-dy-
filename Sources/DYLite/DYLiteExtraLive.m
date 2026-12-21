// DYLiteExtraLive.m
// 见 DYLiteExtraLive.h。轮询扫描实现，无 hook、无自动参与动作。

#import "DYLiteExtraLive.h"
#import "DYLiteCore.h"

#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static const NSInteger kDYLXOverlayTag = 0x44594C58; // "DYLX"

// ---------------------------------------------------------------------------
// 配置（每轮轮询重读；全部默认关）
// ---------------------------------------------------------------------------

typedef struct {
    BOOL clock, infoRecord, pkBar;
    BOOL hidePK, hideSeat, hideEnterBanner, hideLikeHeart;
    BOOL hideShopping, hideFollowPrompt, hideDanmaku, commentFilter;
    BOOL drawReminder, bagRecord, superBagReminder, pointsReminder;
    BOOL giftRecord, audienceRecord, roomHistory;
    BOOL fansBadge, fansLibraryHit, fansCheckin, dock;
    double drawWarnSeconds, clockScale;
} DYLXSettings;

static DYLXSettings DYLXReadSettings(void) {
    DYLXSettings s;
    s.clock            = DYLBool(@"extra.live.clock", NO);
    s.infoRecord       = DYLBool(@"extra.live.infoRecord", NO);
    s.pkBar            = DYLBool(@"extra.live.pkBar", NO);
    s.hidePK           = DYLBool(@"extra.live.hidePK", NO);
    s.hideSeat         = DYLBool(@"extra.live.hideSeat", NO);
    s.hideEnterBanner  = DYLBool(@"extra.live.hideEnterBanner", NO);
    s.hideLikeHeart    = DYLBool(@"extra.live.hideLikeHeart", NO);
    s.hideShopping     = DYLBool(@"extra.live.hideShopping", NO);
    s.hideFollowPrompt = DYLBool(@"extra.live.hideFollowPrompt", NO);
    s.hideDanmaku      = DYLBool(@"extra.live.hideDanmaku", NO);
    s.commentFilter    = DYLBool(@"extra.live.commentFilter", NO);
    s.drawReminder     = DYLBool(@"extra.live.drawReminder", NO);
    s.bagRecord        = DYLBool(@"extra.live.bagRecord", NO);
    s.superBagReminder = DYLBool(@"extra.live.superBagReminder", NO);
    s.pointsReminder   = DYLBool(@"extra.live.pointsReminder", NO);
    s.giftRecord       = DYLBool(@"extra.live.giftRecord", NO);
    s.audienceRecord   = DYLBool(@"extra.live.audienceRecord", NO);
    s.roomHistory      = DYLBool(@"extra.live.roomHistory", NO);
    s.fansBadge        = DYLBool(@"extra.live.fansBadge", NO);
    s.fansLibraryHit   = DYLBool(@"extra.live.fansLibraryHit", NO);
    s.fansCheckin      = DYLBool(@"extra.live.fansCheckin", NO);
    s.dock             = DYLBool(@"extra.live.dock", NO);
    s.drawWarnSeconds  = MIN(300.0, MAX(5.0, DYLDouble(@"extra.live.drawWarnSeconds", 30.0)));
    s.clockScale       = MIN(1.5, MAX(0.75, DYLDouble(@"extra.live.clockScale", 1.0)));
    return s;
}

static BOOL DYLXAnyEnabled(DYLXSettings s) {
    return s.clock || s.infoRecord || s.pkBar || s.hidePK || s.hideSeat ||
           s.hideEnterBanner || s.hideLikeHeart || s.hideShopping ||
           s.hideFollowPrompt || s.hideDanmaku || s.commentFilter ||
           s.drawReminder || s.bagRecord || s.superBagReminder ||
           s.pointsReminder || s.giftRecord || s.audienceRecord ||
           s.roomHistory || s.fansBadge || s.fansLibraryHit ||
           s.fansCheckin || s.dock;
}

// ---------------------------------------------------------------------------
// 小工具
// ---------------------------------------------------------------------------

static BOOL DYLXContains(NSString *haystack, NSString *needle) {
    if (haystack.length == 0 || needle.length == 0) return NO;
    return [haystack rangeOfString:needle
                            options:NSCaseInsensitiveSearch].location != NSNotFound;
}

static BOOL DYLXContainsAny(NSString *haystack, NSArray<NSString *> *needles) {
    for (NSString *n in needles) if (DYLXContains(haystack, n)) return YES;
    return NO;
}

static NSString *DYLXTrim(NSString *text, NSUInteger maxLen) {
    NSString *t = [text stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (t.length <= maxLen) return t ?: @"";
    return [[t substringToIndex:maxLen] stringByAppendingString:@"…"];
}

static UIColor *DYLXHexColor(NSString *hex, UIColor *fallback) {
    if (hex.length == 0) return fallback;
    NSString *h = [hex hasPrefix:@"#"] ? [hex substringFromIndex:1] : hex;
    if (h.length != 6) return fallback;
    unsigned int v = 0;
    if (![[NSScanner scannerWithString:h] scanHexInt:&v]) return fallback;
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0 alpha:1.0];
}

static NSMutableDictionary<NSString *, NSDate *> *DYLXCooldowns(void) {
    static NSMutableDictionary *dict = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ dict = [NSMutableDictionary dictionary]; });
    return dict;
}

/// 同一 key 在 cooldown 秒内只放行一次。
static BOOL DYLXCooldownPassed(NSString *key, NSTimeInterval cooldown) {
    @synchronized (DYLXCooldowns()) {
        NSDate *last = DYLXCooldowns()[key];
        if (last && [[NSDate date] timeIntervalSinceDate:last] < cooldown) return NO;
        DYLXCooldowns()[key] = [NSDate date];
        return YES;
    }
}

static NSString *DYLXStamp(void) {
    static NSDateFormatter *fmt = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        fmt = [[NSDateFormatter alloc] init];
        fmt.dateFormat = @"MM-dd HH:mm";
    });
    return [fmt stringFromDate:[NSDate date]];
}

static NSString *DYLXToday(void) {
    static NSDateFormatter *fmt = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        fmt = [[NSDateFormatter alloc] init];
        fmt.dateFormat = @"yyyy-MM-dd";
    });
    return [fmt stringFromDate:[NSDate date]];
}

/// 向记录键追加一行（最新在前），最多保留 maxLines 行；与首行相同则跳过。
static void DYLXAppendRecord(NSString *key, NSString *line, NSUInteger maxLines) {
    if (line.length == 0) return;
    NSString *old = DYLString(key) ?: @"";
    NSArray<NSString *> *lines =
        old.length ? [old componentsSeparatedByString:@"\n"] : @[];
    if ([lines.firstObject isEqualToString:line]) return;
    NSMutableArray<NSString *> *next = [NSMutableArray arrayWithObject:line];
    for (NSString *l in lines) {
        if (next.count >= maxLines) break;
        if (l.length) [next addObject:l];
    }
    DYLSetString(key, [next componentsJoinedByString:@"\n"]);
}

static NSArray<NSString *> *DYLXSplitList(NSString *raw) {
    if (raw.length == 0) return @[];
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    NSCharacterSet *sep =
        [NSCharacterSet characterSetWithCharactersInString:@",，\n;；"];
    for (NSString *part in [raw componentsSeparatedByCharactersInSet:sep]) {
        NSString *t = [part stringByTrimmingCharactersInSet:
                       [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (t.length >= 2) [out addObject:t];
    }
    return out;
}

static UIWindow *DYLXKeyWindow(void) {
    UIWindow *fallback = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (w.isKeyWindow) return w;
            if (!fallback && !w.hidden) fallback = w;
        }
    }
    return fallback ?: [UIApplication sharedApplication].windows.firstObject;
}

// ---------------------------------------------------------------------------
// 隐藏 / 高亮：只动自己标记过的视图，开关关闭后由轮询恢复，
// 不误伤宿主自己隐藏的视图。
// ---------------------------------------------------------------------------

typedef NS_ENUM(NSInteger, DYLXHideCategory) {
    DYLXHidePK = 1, DYLXHideSeat, DYLXHideEnter, DYLXHideHeart,
    DYLXHideShopping, DYLXHideFollow, DYLXHideDanmaku, DYLXHideComment,
};

static char kDYLXHideCategoryKey;
static char kDYLXOrigHiddenKey;
static char kDYLXOrigColorKey;
static char kDYLXOrigFontKey;

static NSHashTable<UIView *> *DYLXHiddenViews(void) {
    static NSHashTable *t = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [NSHashTable weakObjectsHashTable]; });
    return t;
}

static NSHashTable<UILabel *> *DYLXStyledLabels(void) {
    static NSHashTable *t = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [NSHashTable weakObjectsHashTable]; });
    return t;
}

static BOOL DYLXCategoryEnabled(DYLXHideCategory cat, DYLXSettings s) {
    switch (cat) {
        case DYLXHidePK:       return s.hidePK;
        case DYLXHideSeat:     return s.hideSeat;
        case DYLXHideEnter:    return s.hideEnterBanner;
        case DYLXHideHeart:    return s.hideLikeHeart;
        case DYLXHideShopping: return s.hideShopping;
        case DYLXHideFollow:   return s.hideFollowPrompt;
        case DYLXHideDanmaku:  return s.hideDanmaku;
        case DYLXHideComment:  return s.commentFilter;
    }
    return NO;
}

static void DYLXHideView(UIView *view, DYLXHideCategory cat) {
    if (!view || view.tag == kDYLXOverlayTag) return;
    if (!objc_getAssociatedObject(view, &kDYLXHideCategoryKey)) {
        objc_setAssociatedObject(view, &kDYLXOrigHiddenKey,
                                 @(view.hidden), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(view, &kDYLXHideCategoryKey,
                                 @(cat), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [DYLXHiddenViews() addObject:view];
    }
    view.hidden = YES;
}

/// 恢复所有「对应开关已关闭」的被隐藏视图（s 全关时即全部恢复）。
static void DYLXRestoreHidden(DYLXSettings s) {
    for (UIView *view in [DYLXHiddenViews() allObjects]) {
        NSNumber *cat = objc_getAssociatedObject(view, &kDYLXHideCategoryKey);
        if (cat && DYLXCategoryEnabled((DYLXHideCategory)cat.integerValue, s)) continue;
        NSNumber *orig = objc_getAssociatedObject(view, &kDYLXOrigHiddenKey);
        view.hidden = orig ? orig.boolValue : NO;
        objc_setAssociatedObject(view, &kDYLXHideCategoryKey, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(view, &kDYLXOrigHiddenKey, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [DYLXHiddenViews() removeObject:view];
    }
}

static void DYLXStyleFansLabel(UILabel *label) {
    if (!objc_getAssociatedObject(label, &kDYLXOrigColorKey)) {
        objc_setAssociatedObject(label, &kDYLXOrigColorKey,
                                 label.textColor ?: [UIColor whiteColor],
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(label, &kDYLXOrigFontKey,
                                 label.font ?: [UIFont systemFontOfSize:12],
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [DYLXStyledLabels() addObject:label];
    }
    label.textColor = DYLXHexColor(DYLString(@"extra.live.fansColor"),
                                   [UIColor colorWithRed:1.0 green:0.84 blue:0.04 alpha:1.0]);
    CGFloat size = label.font ? label.font.pointSize : 12.0;
    label.font = [UIFont boldSystemFontOfSize:size];
}

static void DYLXRestoreStyled(void) {
    for (UILabel *label in [DYLXStyledLabels() allObjects]) {
        UIColor *color = objc_getAssociatedObject(label, &kDYLXOrigColorKey);
        UIFont *font = objc_getAssociatedObject(label, &kDYLXOrigFontKey);
        if (color) label.textColor = color;
        if (font) label.font = font;
        objc_setAssociatedObject(label, &kDYLXOrigColorKey, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(label, &kDYLXOrigFontKey, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [DYLXStyledLabels() removeAllObjects];
}

// ---------------------------------------------------------------------------
// 悬浮层：观看时长胶囊 / PK 条 / 工具入口（自有视图，tag 标记，扫描时跳过）
// ---------------------------------------------------------------------------

static UILabel *gDYLXClockLabel = nil;
static UILabel *gDYLXPKLabel = nil;
static UIButton *gDYLXDockButton = nil;
static NSDate *gDYLXSessionStart = nil;
static NSDate *gDYLXLastLiveSeen = nil;

static void DYLXSavePosition(NSString *xKey, NSString *yKey, UIView *view) {
    DYLSetDouble(xKey, view.center.x);
    DYLSetDouble(yKey, view.center.y);
}

@interface DYLXDragTarget : NSObject
+ (instancetype)shared;
- (void)pan:(UIPanGestureRecognizer *)g;
- (void)dockTapped;
@end

@implementation DYLXDragTarget
+ (instancetype)shared {
    static DYLXDragTarget *one = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ one = [[DYLXDragTarget alloc] init]; });
    return one;
}
- (void)pan:(UIPanGestureRecognizer *)g {
    UIView *view = g.view;
    if (!view || !view.superview) return;
    CGPoint move = [g translationInView:view.superview];
    view.center = CGPointMake(view.center.x + move.x, view.center.y + move.y);
    [g setTranslation:CGPointZero inView:view.superview];
    if (g.state == UIGestureRecognizerStateEnded) {
        if (view == gDYLXClockLabel) {
            DYLXSavePosition(@"extra.live.clockX", @"extra.live.clockY", view);
        } else if (view == gDYLXDockButton) {
            DYLXSavePosition(@"extra.live.dockX", @"extra.live.dockY", view);
        }
    }
}
- (void)dockTapped {
    UIViewController *top = DYLTopVC();
    if (!top || top.presentedViewController) return;
    NSMutableString *body = [NSMutableString string];
    if (gDYLXSessionStart) {
        NSTimeInterval sec = [[NSDate date] timeIntervalSinceDate:gDYLXSessionStart];
        [body appendFormat:@"本次观看 %02ld:%02ld:%02ld\n",
         (long)sec / 3600, ((long)sec / 60) % 60, (long)sec % 60];
    }
    NSString *info = DYLString(@"extra.live.lastInfo");
    if (info.length) [body appendFormat:@"直播信息：%@\n", info];
    NSString *pk = DYLString(@"extra.live.lastPK");
    if (pk.length) [body appendFormat:@"PK：%@\n", pk];
    [body appendFormat:@"福袋/红包记录 %.0f 次\n",
     DYLDouble(@"extra.live.bagCount", 0)];
    NSString *gift = DYLString(@"extra.live.giftLedger");
    if (gift.length) {
        [body appendFormat:@"最近礼物：%@\n",
         [gift componentsSeparatedByString:@"\n"].firstObject ?: @""];
    }
    NSString *hit = DYLString(@"extra.live.fansLastHit");
    if (hit.length) [body appendFormat:@"主播库命中：%@\n", hit];
    if (body.length == 0) [body appendString:@"暂无本地记录。开启对应开关后，"
     "进入直播间即可记录；所有参与动作请在官方界面手动完成。"];

    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:@"直播工具（本地记录）"
                                            message:body
                                     preferredStyle:UIAlertControllerStyleAlert];
    NSString *summary = [body copy];
    [alert addAction:[UIAlertAction actionWithTitle:@"复制记录"
                                              style:UIAlertActionStyleDefault
                                            handler:^(__unused UIAlertAction *a) {
        [UIPasteboard generalPasteboard].string = summary;
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"清空记录"
                                              style:UIAlertActionStyleDestructive
                                            handler:^(__unused UIAlertAction *a) {
        for (NSString *key in @[ @"extra.live.lastInfo", @"extra.live.lastPK",
                                 @"extra.live.bagLedger", @"extra.live.giftLedger",
                                 @"extra.live.audienceSnapshot",
                                 @"extra.live.roomHistoryLog",
                                 @"extra.live.fansLastHit" ]) {
            DYLSetString(key, nil);
        }
        DYLSetDouble(@"extra.live.bagCount", 0);
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"关闭"
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    [top presentViewController:alert animated:YES completion:nil];
}
@end

static UILabel *DYLXMakeCapsule(CGFloat fontSize) {
    UILabel *label = [[UILabel alloc] init];
    label.tag = kDYLXOverlayTag;
    label.font = [UIFont boldSystemFontOfSize:fontSize];
    label.textColor = [UIColor whiteColor];
    label.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
    label.textAlignment = NSTextAlignmentCenter;
    label.layer.cornerRadius = 12;
    label.layer.masksToBounds = YES;
    label.userInteractionEnabled = YES;
    [label addGestureRecognizer:
        [[UIPanGestureRecognizer alloc] initWithTarget:[DYLXDragTarget shared]
                                                action:@selector(pan:)]];
    return label;
}

static void DYLXEnsureOverlay(UIView *view, UIWindow *window,
                              NSString *xKey, NSString *yKey,
                              CGPoint defaultCenter) {
    if (!view || !window) return;
    if (view.superview != window) {
        [view removeFromSuperview];
        [window addSubview:view];
        double x = DYLDouble(xKey, 0), y = DYLDouble(yKey, 0);
        view.center = (x > 0 && y > 0) ? CGPointMake(x, y) : defaultCenter;
    }
    [window bringSubviewToFront:view];
}

static void DYLXUpdateOverlays(DYLXSettings s, BOOL inLive,
                               NSString *pkText, UIWindow *window) {
    CGSize screen = window ? window.bounds.size : [UIScreen mainScreen].bounds.size;

    if (s.clock && inLive && window) {
        if (!gDYLXClockLabel) gDYLXClockLabel = DYLXMakeCapsule(13);
        NSTimeInterval sec = gDYLXSessionStart
            ? [[NSDate date] timeIntervalSinceDate:gDYLXSessionStart] : 0;
        NSString *prefix = DYLString(@"extra.live.clockPrefix");
        if (prefix.length == 0) prefix = @"观看";
        gDYLXClockLabel.font =
            [UIFont boldSystemFontOfSize:13.0 * s.clockScale];
        gDYLXClockLabel.textColor =
            DYLXHexColor(DYLString(@"extra.live.clockColor"), [UIColor whiteColor]);
        gDYLXClockLabel.text = [NSString stringWithFormat:@" %@ %02ld:%02ld:%02ld ",
                                prefix, (long)sec / 3600,
                                ((long)sec / 60) % 60, (long)sec % 60];
        [gDYLXClockLabel sizeToFit];
        CGRect f = gDYLXClockLabel.frame;
        f.size.height = MAX(f.size.height, 24.0 * s.clockScale);
        f.size.width += 12;
        gDYLXClockLabel.frame = f;
        gDYLXClockLabel.hidden = NO;
        DYLXEnsureOverlay(gDYLXClockLabel, window,
                          @"extra.live.clockX", @"extra.live.clockY",
                          CGPointMake(screen.width / 2, 110));
    } else if (gDYLXClockLabel) {
        gDYLXClockLabel.hidden = YES;
    }

    if (s.pkBar && inLive && pkText.length && window) {
        if (!gDYLXPKLabel) {
            gDYLXPKLabel = DYLXMakeCapsule(12);
            gDYLXPKLabel.userInteractionEnabled = NO;
        }
        gDYLXPKLabel.text = [NSString stringWithFormat:@" PK %@ ",
                             DYLXTrim(pkText, 40)];
        [gDYLXPKLabel sizeToFit];
        CGRect f = gDYLXPKLabel.frame;
        f.size.width += 12;
        f.size.height = MAX(f.size.height, 22);
        gDYLXPKLabel.frame = f;
        gDYLXPKLabel.hidden = NO;
        if (gDYLXPKLabel.superview != window) [window addSubview:gDYLXPKLabel];
        CGFloat y = (gDYLXClockLabel && !gDYLXClockLabel.hidden)
            ? CGRectGetMaxY(gDYLXClockLabel.frame) + 16 : 110;
        gDYLXPKLabel.center = CGPointMake(screen.width / 2, y);
        [window bringSubviewToFront:gDYLXPKLabel];
    } else if (gDYLXPKLabel) {
        gDYLXPKLabel.hidden = YES;
    }

    if (s.dock && window) {
        if (!gDYLXDockButton) {
            gDYLXDockButton = [UIButton buttonWithType:UIButtonTypeCustom];
            gDYLXDockButton.tag = kDYLXOverlayTag;
            gDYLXDockButton.frame = CGRectMake(0, 0, 48, 48);
            gDYLXDockButton.layer.cornerRadius = 24;
            gDYLXDockButton.layer.masksToBounds = YES;
            gDYLXDockButton.backgroundColor =
                [UIColor colorWithRed:0.85 green:0.16 blue:0.24 alpha:0.85];
            [gDYLXDockButton setTitle:@"直播" forState:UIControlStateNormal];
            gDYLXDockButton.titleLabel.font = [UIFont boldSystemFontOfSize:13];
            [gDYLXDockButton addTarget:[DYLXDragTarget shared]
                                action:@selector(dockTapped)
                      forControlEvents:UIControlEventTouchUpInside];
            [gDYLXDockButton addGestureRecognizer:
                [[UIPanGestureRecognizer alloc]
                    initWithTarget:[DYLXDragTarget shared]
                            action:@selector(pan:)]];
        }
        gDYLXDockButton.hidden = NO;
        DYLXEnsureOverlay(gDYLXDockButton, window,
                          @"extra.live.dockX", @"extra.live.dockY",
                          CGPointMake(screen.width - 36, screen.height * 0.55));
    } else if (gDYLXDockButton) {
        gDYLXDockButton.hidden = YES;
    }
}

// ---------------------------------------------------------------------------
// 扫描与处理：有界 BFS 收集可见文本并就地应用隐藏/高亮，随后按信号处理
// 提醒与记录。所有处理只读文本，绝不点击宿主控件。
// ---------------------------------------------------------------------------

/// 开奖倒计时秒数：支持「还剩 25 秒」「开奖 00:25」两种可见文案；无则 -1。
static NSInteger DYLXCountdownSeconds(NSString *text) {
    static NSRegularExpression *secRe = nil, *clockRe = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        secRe = [NSRegularExpression
            regularExpressionWithPattern:@"(\\d{1,3})\\s*秒" options:0 error:nil];
        clockRe = [NSRegularExpression
            regularExpressionWithPattern:@"(\\d{1,2}):(\\d{2})" options:0 error:nil];
    });
    NSRange full = NSMakeRange(0, text.length);
    NSTextCheckingResult *m = [secRe firstMatchInString:text options:0 range:full];
    if (m && m.numberOfRanges > 1) {
        return [[text substringWithRange:[m rangeAtIndex:1]] integerValue];
    }
    m = [clockRe firstMatchInString:text options:0 range:full];
    if (m && m.numberOfRanges > 2) {
        return [[text substringWithRange:[m rangeAtIndex:1]] integerValue] * 60 +
               [[text substringWithRange:[m rangeAtIndex:2]] integerValue];
    }
    return -1;
}

static void DYLXTick(void) {
    DYLXSettings s = DYLXReadSettings();
    if (!DYLXAnyEnabled(s)) {
        DYLXRestoreHidden(s);
        DYLXRestoreStyled();
        DYLXUpdateOverlays(s, NO, nil, nil);
        gDYLXSessionStart = nil;
        return;
    }
    if ([UIApplication sharedApplication].applicationState !=
        UIApplicationStateActive) return;
    UIWindow *window = DYLXKeyWindow();
    if (!window) return;

    DYLXRestoreHidden(s);
    if (!s.fansBadge) DYLXRestoreStyled();

    NSArray<NSString *> *commentKeywords =
        s.commentFilter ? DYLXSplitList(DYLString(@"extra.live.commentKeywords"))
                        : @[];
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    BOOL strongLive = NO;   // 直播间内（类名/互动文案）
    BOOL weakLive = NO;     // 直播相关（卡片/榜单亦可）

    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:window];
    NSUInteger visited = 0;
    while (queue.count > 0 && visited < 900) {
        UIView *view = queue.firstObject;
        [queue removeObjectAtIndex:0];
        visited++;
        if (view.tag == kDYLXOverlayTag) continue;
        if (view.hidden || view.alpha < 0.01) continue;
        [queue addObjectsFromArray:view.subviews];

        NSString *cls = NSStringFromClass([view class]);
        NSString *text = nil;
        if ([view isKindOfClass:[UILabel class]]) {
            text = ((UILabel *)view).text;
        } else if ([view isKindOfClass:[UIButton class]]) {
            text = ((UIButton *)view).currentTitle;
        }
        if (text.length) [texts addObject:text];

        BOOL liveCls = DYLXContainsAny(cls, @[ @"LiveRoom", @"AudienceLive",
                                               @"LiveAudience", @"LivePlayer" ]);
        if (liveCls) strongLive = YES;
        if (DYLXContains(cls, @"Live")) weakLive = YES;

        // 尺寸护栏：文本/类名命中只隐藏中小型元素，避免误藏整页容器。
        CGFloat h = view.bounds.size.height, w = view.bounds.size.width;
        BOOL small = h > 0 && h < 160 && w > 0 &&
                     w < window.bounds.size.width * 0.98;
        BOOL medium = h > 0 && h < 300 && w > 0 &&
                      w < window.bounds.size.width * 0.98;

        if (s.hideDanmaku && DYLXContainsAny(cls, @[ @"Danmaku", @"Barrage" ])) {
            DYLXHideView(view, DYLXHideDanmaku);
            continue;
        }
        if (s.hidePK && medium &&
            DYLXContainsAny(cls, @[ @"PKBar", @"PKBattle", @"BattleBar",
                                    @"PKProgress", @"PKScore" ])) {
            DYLXHideView(view, DYLXHidePK);
            continue;
        }
        if (s.hideSeat && medium &&
            DYLXContainsAny(cls, @[ @"SeatAudience", @"GuestSeat", @"LinkMic",
                                    @"CoHost", @"MicSeat", @"SeatList" ])) {
            DYLXHideView(view, DYLXHideSeat);
            continue;
        }
        if (s.hideLikeHeart && small &&
            DYLXContainsAny(cls, @[ @"LikeHeart", @"HeartFloat", @"FloatingHeart",
                                    @"PraiseAnim", @"HeartAnim" ])) {
            DYLXHideView(view, DYLXHideHeart);
            continue;
        }
        if (s.hideEnterBanner && small &&
            ((DYLXContainsAny(cls, @[ @"EnterRoom", @"RoomEnter", @"Welcome" ]) &&
              DYLXContainsAny(cls, @[ @"Banner", @"Toast", @"Message", @"Tip" ])) ||
             DYLXContainsAny(text, @[ @"加入了直播间", @"进入了直播间",
                                      @"来到直播间" ]))) {
            DYLXHideView(view, DYLXHideEnter);
            continue;
        }
        if (s.hideShopping && small &&
            (DYLXContainsAny(cls, @[ @"Shopping", @"Ecommerce", @"GoodsCard",
                                     @"ProductCard", @"Commerce" ]) ||
             DYLXContainsAny(text, @[ @"小黄车" ]))) {
            DYLXHideView(view, DYLXHideShopping);
            continue;
        }
        if (s.hideFollowPrompt && small &&
            (DYLXContainsAny(cls, @[ @"FollowGuide", @"FollowPrompt",
                                     @"FollowTip" ]) ||
             ([view isKindOfClass:[UIButton class]] &&
              DYLXContainsAny(text, @[ @"关注主播", @"点关注" ])))) {
            DYLXHideView(view, DYLXHideFollow);
            continue;
        }
        if (s.commentFilter && [view isKindOfClass:[UILabel class]] &&
            text.length && text.length < 200) {
            BOOL hit = NO;
            for (NSString *kw in commentKeywords) {
                if (DYLXContains(text, kw)) { hit = YES; break; }
            }
            if (hit) { DYLXHideView(view, DYLXHideComment); continue; }
        }
        if (s.fansBadge && [view isKindOfClass:[UILabel class]] &&
            DYLXContainsAny(text, @[ @"灯牌", @"粉丝团" ])) {
            DYLXStyleFansLabel((UILabel *)view);
        }
    }

    // 文案信号补强直播间判定（互动入口只在房内出现）。
    for (NSString *t in texts) {
        if (DYLXContainsAny(t, @[ @"说点什么", @"发弹幕", @"送礼物",
                                  @"在线观众", @"贡献榜" ])) {
            strongLive = YES;
        }
        if (DYLXContainsAny(t, @[ @"直播中", @"在线人数", @"粉丝团" ])) {
            weakLive = YES;
        }
    }
    BOOL inLive = strongLive;
    if (inLive) {
        if (!gDYLXSessionStart) gDYLXSessionStart = [NSDate date];
        gDYLXLastLiveSeen = [NSDate date];
    } else if (gDYLXLastLiveSeen &&
               [[NSDate date] timeIntervalSinceDate:gDYLXLastLiveSeen] > 20) {
        gDYLXSessionStart = nil; // 离房超过 20 秒，观看计时清零
        gDYLXLastLiveSeen = nil;
    }

    // ---- 信号处理（只提醒/记录）----
    NSString *pkText = nil;
    NSMutableArray<NSString *> *infoLines = [NSMutableArray array];
    BOOL audienceVisible = NO;

    for (NSString *raw in texts) {
        NSString *t = DYLXTrim(raw, 120);
        if (t.length == 0) continue;

        if (DYLXContainsAny(t, @[ @"在线人数", @"人气", @"累计观看",
                                  @"新增粉丝", @"粉丝团人数" ]) &&
            infoLines.count < 4 && ![infoLines containsObject:t]) {
            [infoLines addObject:t];
        }
        if (!pkText && (DYLXContains(t, @"PK") ||
                        DYLXContainsAny(t, @[ @"领先", @"落后" ])) &&
            [t rangeOfCharacterFromSet:
                [NSCharacterSet decimalDigitCharacterSet]].location != NSNotFound) {
            pkText = t;
        }
        if (DYLXContainsAny(t, @[ @"贡献榜", @"在线观众", @"观众榜" ])) {
            audienceVisible = YES;
        }

        BOOL isSuperBag = DYLXContainsAny(t, @[ @"超级福袋", @"团购福袋" ]);
        BOOL isBag = !isSuperBag &&
                     DYLXContainsAny(t, @[ @"福袋", @"红包" ]);
        if (s.superBagReminder && isSuperBag &&
            DYLXCooldownPassed(@"superBag", 300)) {
            DYLToast([NSString stringWithFormat:@"超级福袋出现：%@（请手动参与）", t]);
            DYLXAppendRecord(@"extra.live.bagLedger",
                             [NSString stringWithFormat:@"%@ 超级福袋 %@",
                              DYLXStamp(), t], 30);
        }
        if (isBag) {
            if (s.bagRecord &&
                DYLXCooldownPassed([@"bag:" stringByAppendingString:t], 120)) {
                DYLSetDouble(@"extra.live.bagCount",
                             DYLDouble(@"extra.live.bagCount", 0) + 1);
                DYLXAppendRecord(@"extra.live.bagLedger",
                                 [NSString stringWithFormat:@"%@ %@",
                                  DYLXStamp(), t], 30);
            }
            if (s.drawReminder) {
                NSInteger remain = DYLXCountdownSeconds(t);
                if (remain > 0 && remain <= (NSInteger)s.drawWarnSeconds &&
                    DYLXCooldownPassed(@"drawWarn", 45)) {
                    DYLToast([NSString stringWithFormat:
                              @"开奖提醒：还剩约 %ld 秒 — %@（请手动参与）",
                              (long)remain, t]);
                }
            }
        }
        if (s.pointsReminder &&
            DYLXContainsAny(t, @[ @"积分任务", @"领取积分", @"直播积分" ]) &&
            DYLXCooldownPassed(@"points", 3600)) {
            DYLToast([NSString stringWithFormat:@"积分任务提醒：%@（请手动领取）", t]);
        }
        if (s.giftRecord && t.length < 80 &&
            DYLXContainsAny(t, @[ @"送出", @"送了" ]) &&
            DYLXCooldownPassed([@"gift:" stringByAppendingString:t], 60)) {
            DYLXAppendRecord(@"extra.live.giftLedger",
                             [NSString stringWithFormat:@"%@ %@",
                              DYLXStamp(), t], 20);
        }
        if (s.fansCheckin &&
            DYLXContainsAny(t, @[ @"已签到", @"签到成功" ])) {
            if (![DYLString(@"extra.live.fansCheckinDoneDate")
                    isEqualToString:DYLXToday()]) {
                DYLSetString(@"extra.live.fansCheckinDoneDate", DYLXToday());
            }
        }
    }

    if (infoLines.count && (s.infoRecord || s.roomHistory)) {
        NSString *joined = [infoLines componentsJoinedByString:@" · "];
        if (s.infoRecord &&
            ![joined isEqualToString:DYLString(@"extra.live.lastInfo")]) {
            DYLSetString(@"extra.live.lastInfo", joined);
        }
        if (s.roomHistory && inLive &&
            DYLXCooldownPassed([@"room:" stringByAppendingString:joined], 600)) {
            DYLXAppendRecord(@"extra.live.roomHistoryLog",
                             [NSString stringWithFormat:@"%@ %@",
                              DYLXStamp(), joined], 30);
        }
    }
    if (pkText && (s.pkBar || s.infoRecord) &&
        ![pkText isEqualToString:DYLString(@"extra.live.lastPK")]) {
        DYLSetString(@"extra.live.lastPK", pkText);
    }
    if (s.audienceRecord && audienceVisible &&
        DYLXCooldownPassed(@"audience", 30)) {
        NSMutableArray<NSString *> *lines = [NSMutableArray array];
        for (NSString *raw in texts) {
            NSString *t = DYLXTrim(raw, 60);
            if (t.length && ![lines containsObject:t]) [lines addObject:t];
            if (lines.count >= 40) break;
        }
        DYLSetString(@"extra.live.audienceSnapshot",
                     [NSString stringWithFormat:@"%@\n%@", DYLXStamp(),
                      [lines componentsJoinedByString:@"\n"]]);
    }

    if (inLive && s.fansLibraryHit) {
        for (NSString *name in DYLXSplitList(DYLString(@"extra.live.fansLibrary"))) {
            BOOL hit = NO;
            for (NSString *t in texts) {
                if (DYLXContains(t, name)) { hit = YES; break; }
            }
            if (hit && DYLXCooldownPassed([@"fansHit:" stringByAppendingString:name],
                                          1800)) {
                NSString *record = [NSString stringWithFormat:@"%@ %@",
                                    DYLXStamp(), name];
                DYLSetString(@"extra.live.fansLastHit", record);
                DYLToast([NSString stringWithFormat:
                          @"主播库命中：已进入「%@」的直播间", name]);
            }
        }
    }
    if (inLive && s.fansCheckin &&
        ![DYLString(@"extra.live.fansCheckinDoneDate")
            isEqualToString:DYLXToday()] &&
        ![DYLString(@"extra.live.fansCheckinRemindDate")
            isEqualToString:DYLXToday()]) {
        DYLSetString(@"extra.live.fansCheckinRemindDate", DYLXToday());
        DYLToast(@"粉丝团签到提醒：今天还没看到已签到记录，请手动签到");
    }

    (void)weakLive;
    DYLXUpdateOverlays(s, inLive, pkText, window);
}

// ---------------------------------------------------------------------------
// 安装：幂等；轮询定时器常驻但全关时每轮只读配置即返回。
// ---------------------------------------------------------------------------

void DYLiteExtraLiveInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            NSTimer *timer = [NSTimer timerWithTimeInterval:1.5
                                                    repeats:YES
                                                      block:^(__unused NSTimer *t) {
                DYLXTick();
            }];
            [[NSRunLoop mainRunLoop] addTimer:timer
                                      forMode:NSRunLoopCommonModes];
        });
    });
}
