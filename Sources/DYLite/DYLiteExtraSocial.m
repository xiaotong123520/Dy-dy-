// DYLiteExtraSocial.m
// See DYLiteExtraSocial.h. Original implementation: visible-view-tree
// scanning + KVC model reads (DYLGet) + DYLHook on a few UIKit classes.
// No host private class is linked or named; unidentifiable elements are
// skipped silently. All features default OFF.

#import "DYLiteExtraSocial.h"
#import "DYLiteCore.h"
#import <objc/runtime.h>
#import <objc/message.h>

#pragma mark - Keys

#define K(name) (@"extra.social." name)
static NSString *const kExpand       = K("comment.expand");
static NSString *const kKeyword      = K("comment.keywordFilter");
static NSString *const kKeywords     = K("comment.keywords");
static NSString *const kTextStyle    = K("comment.textStyle");
static NSString *const kFontSize     = K("comment.fontSize");
static NSString *const kTextColor    = K("comment.textColor");
static NSString *const kSortList     = K("comment.sortList");
static NSString *const kConfirmLike  = K("comment.confirmLike");
static NSString *const kBlueText     = K("comment.blueText");
static NSString *const kBlueMark     = K("comment.blueMark");
static NSString *const kAI           = K("comment.ai");
static NSString *const kAIEndpoint   = K("comment.aiEndpoint");
static NSString *const kAIKey        = K("comment.aiKey");
static NSString *const kAIModel      = K("comment.aiModel");
static NSString *const kAIPersona    = K("comment.aiPersona");
static NSString *const kDraft        = K("comment.draft");
static NSString *const kDraftText    = K("comment.draftText");
static NSString *const kVisibility   = K("comment.visibility");
static NSString *const kVisLog       = K("comment.visibilityLog");
static NSString *const kTimeLabel    = K("chat.timeLabel");
static NSString *const kRecallNotify = K("chat.recallNotify");
static NSString *const kRecallUI     = K("chat.recallArchiveUI");
static NSString *const kEditHistory  = K("chat.editHistory");
static NSString *const kEditData     = K("chat.editHistoryData");
static NSString *const kRetention    = K("chat.retention");
static NSString *const kRetentionData= K("chat.retentionData");
static NSString *const kBubbleColor  = K("chat.bubbleColor");
static NSString *const kBubbleHex    = K("chat.bubbleHex");
static NSString *const kSparkRename  = K("chat.sparkRename");
static NSString *const kSparkOld     = K("chat.sparkOldName");
static NSString *const kSparkNew     = K("chat.sparkNewName");
static NSString *const kNewGroupMute = K("chat.newGroupMute");
static NSString *const kFoldedNotify = K("chat.foldedNotify");
static NSString *const kHideCreate   = K("chat.hideCreateGroup");
static NSString *const kConfirmFollow= K("social.confirmFollow");
static NSString *const kPrivacy      = K("social.profilePrivacy");
static NSString *const kProfileWorks = K("social.profileWorks");
static NSString *const kProfileCopy  = K("social.profileCopy");
static NSString *const kFansBadge    = K("social.fansBadge");
static NSString *const kCheckin      = K("fans.checkin");
static NSString *const kCheckinHour  = K("fans.checkinHour");
static NSString *const kCheckinDay   = K("fans.checkinLastDay");
static NSString *const kFollowClear  = K("fans.followClear");
static NSString *const kFollowExclude= K("fans.followExclude");
static NSString *const kFollowStatus = K("fans.followClearStatus");
static NSString *const kLog          = K("log");

static const NSInteger kTagOverlay = 772001;
static const NSInteger kTagTime    = 772002;
static const NSInteger kTagBadge   = 772003;
static const NSInteger kTagButton  = 772004;
static const NSInteger kTagToolbar = 772005;
static const NSInteger kTagToast   = 772006;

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
static double CfgD(NSString *key, double fallback) {
    @try { return DYLDouble(key, fallback); } @catch (__unused NSException *e) { return fallback; }
}
static NSArray<NSString *> *CfgList(NSString *key) {
    NSString *raw = Cfg(key);
    if (raw.length == 0) return @[];
    NSCharacterSet *sep = [NSCharacterSet characterSetWithCharactersInString:@",，;；\n\r\t"];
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
        NSString *joined = old.length ? [old stringByAppendingFormat:@"\n%@", line] : line;
        if (joined.length > 6000) {
            joined = [joined substringFromIndex:joined.length - 6000];
            NSRange nl = [joined rangeOfString:@"\n"];
            if (nl.location != NSNotFound) joined = [joined substringFromIndex:nl.location + 1];
        }
        SetCfg(kLog, joined);
    }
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
static UIViewController *TopVC(void) {
    UIViewController *vc = KeyWindow().rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    if ([vc isKindOfClass:[UINavigationController class]])
        vc = ((UINavigationController *)vc).visibleViewController ?: vc;
    if ([vc isKindOfClass:[UITabBarController class]])
        vc = ((UITabBarController *)vc).selectedViewController ?: vc;
    return vc;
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
    Collect(KeyWindow(), out, 1500);
    return out;
}
static NSString *TextOf(UIView *v) {
    if ([v isKindOfClass:[UILabel class]]) return ((UILabel *)v).text;
    if ([v isKindOfClass:[UIButton class]]) {
        UIButton *b = (UIButton *)v;
        return b.currentTitle ?: b.titleLabel.text ?: b.accessibilityLabel;
    }
    if ([v isKindOfClass:[UITextView class]]) return ((UITextView *)v).text;
    if ([v isKindOfClass:[UITextField class]]) return ((UITextField *)v).text;
    return v.accessibilityLabel;
}
static UIView *CellOf(UIView *v) {
    for (UIView *p = v; p; p = p.superview)
        if ([p isKindOfClass:[UITableViewCell class]] ||
            [p isKindOfClass:[UICollectionViewCell class]]) return p;
    return nil;
}
static NSString *CellText(UIView *cell) {
    NSMutableArray<UIView *> *subs = [NSMutableArray array];
    Collect(cell, subs, 200);
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (UIView *s in subs) {
        if (s.tag == kTagOverlay || s.tag == kTagTime || s.tag == kTagBadge) continue;
        if (s.hidden || s.alpha < 0.05) continue;
        NSString *t = TextOf(s);
        if ([t isKindOfClass:[NSString class]] && t.length) [parts addObject:t];
    }
    return [parts componentsJoinedByString:@" "];
}
static void Toast(NSString *msg) {
    if (!msg.length) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *w = KeyWindow();
        if (!w) return;
        [[w viewWithTag:kTagToast] removeFromSuperview];
        UILabel *l = [[UILabel alloc] init];
        l.tag = kTagToast; l.text = msg; l.numberOfLines = 0;
        l.font = [UIFont systemFontOfSize:14];
        l.textColor = [UIColor whiteColor];
        l.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.78];
        l.textAlignment = NSTextAlignmentCenter;
        l.layer.cornerRadius = 8; l.layer.masksToBounds = YES;
        CGFloat maxW = MIN(w.bounds.size.width - 48, 340);
        CGSize size = [l sizeThatFits:CGSizeMake(maxW - 24, 220)];
        CGFloat width = MIN(maxW, size.width + 24), height = size.height + 16;
        l.frame = CGRectMake((w.bounds.size.width - width) / 2,
                             w.bounds.size.height - height - 100, width, height);
        l.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin |
                             UIViewAutoresizingFlexibleRightMargin |
                             UIViewAutoresizingFlexibleTopMargin;
        [w addSubview:l];
        [UIView animateWithDuration:0.35 delay:2.2
                            options:UIViewAnimationOptionCurveEaseInOut
                         animations:^{ l.alpha = 0; }
                         completion:^(__unused BOOL done) { [l removeFromSuperview]; }];
    });
}

#pragma mark - Model reads via DYLGet

static id Get(id obj, NSString *key) {
    if (!obj || !key.length) return nil;
    @try { return DYLGet(obj, key); } @catch (__unused NSException *e) { return nil; }
}
static id ModelOfCell(UIView *cell) {
    for (NSString *k in @[@"model", @"message", @"viewModel", @"item",
                          @"data", @"comment", @"msg", @"cellModel"]) {
        id m = Get(cell, k);
        if (m && ![m isKindOfClass:[NSString class]] &&
            ![m isKindOfClass:[NSNumber class]]) {
            for (NSString *inner in @[@"message", @"model", @"msg"]) {
                id n = Get(m, inner);
                if (n && ![n isKindOfClass:[NSString class]] &&
                    ![n isKindOfClass:[NSNumber class]]) return n;
            }
            return m;
        }
    }
    return nil;
}
static NSString *ModelString(id model, NSArray<NSString *> *keys) {
    for (NSString *k in keys) {
        id v = Get(model, k);
        if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) return v;
        if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v stringValue];
    }
    return nil;
}
static NSDate *ModelDate(id model) {
    for (NSString *k in @[@"createTime", @"createdAt", @"timestamp",
                          @"time", @"sendTime", @"serverTime"]) {
        id v = Get(model, k);
        double t = 0;
        if ([v isKindOfClass:[NSNumber class]]) t = [(NSNumber *)v doubleValue];
        else if ([v isKindOfClass:[NSString class]]) t = [(NSString *)v doubleValue];
        else if ([v isKindOfClass:[NSDate class]]) return v;
        if (t > 1e12) t /= 1000.0;            // milliseconds
        if (t > 1e9 && t < 4e9) return [NSDate dateWithTimeIntervalSince1970:t];
    }
    return nil;
}
static NSMutableArray *LoadJSONArray(NSString *key) {
    NSString *raw = Cfg(key);
    if (!raw.length) return [NSMutableArray array];
    id obj = [NSJSONSerialization JSONObjectWithData:
              [raw dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    return [obj isKindOfClass:[NSArray class]] ? [obj mutableCopy]
                                               : [NSMutableArray array];
}
static void SaveJSONArray(NSString *key, NSArray *arr, NSUInteger cap) {
    NSArray *trimmed = arr.count > cap ? [arr subarrayWithRange:NSMakeRange(0, cap)] : arr;
    NSData *d = [NSJSONSerialization dataWithJSONObject:trimmed options:0 error:nil];
    if (d) SetCfg(key, [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding]);
}

#pragma mark - Manager

@interface DYLiteExtraSocialManager : NSObject
+ (instancetype)shared;
- (void)install;
- (void)scan;
- (UIView *)firstResponderInput;
- (NSString *)inputText:(UIView *)input;
@end

static char kAssocDone, kAssocOriginal, kAssocText;

@implementation DYLiteExtraSocialManager {
    NSTimer *_timer;
    BOOL _installed;
    NSUInteger _recallBaseline;   // NSNotFound until first read
    NSMutableSet<NSString *> *_foldedSeen;
    NSMutableSet<NSString *> *_retentionSeen;
    NSString *_checkinRemindedDay;
    BOOL _wasActive;
}
+ (instancetype)shared {
    static DYLiteExtraSocialManager *one;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ one = [[self alloc] init]; });
    return one;
}
- (instancetype)init {
    if ((self = [super init])) {
        _recallBaseline = NSNotFound;
        _foldedSeen = [NSMutableSet set];
        _retentionSeen = [NSMutableSet set];
    }
    return self;
}

- (BOOL)anyScanFeatureOn {
    for (NSString *k in @[kExpand, kKeyword, kTextStyle, kSortList, kDraft,
                          kTimeLabel, kRecallNotify, kRecallUI, kEditHistory,
                          kRetention, kBubbleColor, kSparkRename,
                          kNewGroupMute, kFoldedNotify, kHideCreate,
                          kProfileWorks, kProfileCopy, kFansBadge, kCheckin])
        if (On(k)) return YES;
    return NO;
}

#pragma mark Context

- (NSString *)contextOf:(NSArray<UIView *> *)views {
    NSString *cls = NSStringFromClass([TopVC() class]).lowercaseString ?: @"";
    BOOL comment = [cls containsString:@"comment"];
    BOOL chat = [cls containsString:@"chat"] || [cls containsString:@"message"] ||
                [cls containsString:@"conversation"] || [cls containsString:@"im"];
    BOOL profile = [cls containsString:@"profile"] || [cls containsString:@"user"];
    if (!comment && !chat && !profile) {
        for (UIView *v in views) {
            NSString *t = TextOf(v);
            if (![t isKindOfClass:[NSString class]]) continue;
            if ([t isEqualToString:@"评论"] || [t hasPrefix:@"说点什么"]) comment = YES;
            if ([t containsString:@"发送消息"] || [t isEqualToString:@"发消息"]) chat = YES;
        }
    }
    if (comment) return @"comment";
    if (chat) return @"chat";
    if (profile) return @"profile";
    return @"other";
}

#pragma mark Cleanup of our decorations

- (void)cleanup:(NSArray<UIView *> *)views {
    for (UIView *v in views) {
        if (v.tag == kTagOverlay || v.tag == kTagTime ||
            v.tag == kTagBadge || v.tag == kTagButton)
            [v removeFromSuperview];
        if ([v isKindOfClass:[UILabel class]]) {
            id orig = objc_getAssociatedObject(v, &kAssocOriginal);
            if ([orig isKindOfClass:[NSDictionary class]]) {
                UILabel *l = (UILabel *)v;
                if (orig[@"font"]) l.font = orig[@"font"];
                if (orig[@"color"]) l.textColor = orig[@"color"];
                if (orig[@"alpha"]) l.alpha = [orig[@"alpha"] doubleValue];
                objc_setAssociatedObject(v, &kAssocOriginal, nil,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        id bg = objc_getAssociatedObject(v, &kAssocText);
        if ([bg isKindOfClass:[UIColor class]] && v.tag != kTagOverlay) {
            // Only bubble tint stores a UIColor under this key on plain views.
            if (![v isKindOfClass:[UILabel class]] && ![v isKindOfClass:[UIButton class]]) {
                v.backgroundColor = bg;
                objc_setAssociatedObject(v, &kAssocText, nil,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
    }
}

#pragma mark Scan

- (void)scan {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self scan]; });
        return;
    }
    BOOL active = [self anyScanFeatureOn];
    if (!active) {
        if (_wasActive) { _wasActive = NO; [self cleanup:AllViews()]; }
        return;
    }
    _wasActive = YES;
    NSArray<UIView *> *views = AllViews();
    if (!views.count) return;
    NSString *ctx = [self contextOf:views];
    BOOL isComment = [ctx isEqualToString:@"comment"];
    BOOL isChat = [ctx isEqualToString:@"chat"];
    BOOL isProfile = [ctx isEqualToString:@"profile"];

    // Cells, de-duplicated.
    NSMutableArray<UIView *> *cells = [NSMutableArray array];
    NSMutableSet<NSValue *> *seenCells = [NSMutableSet set];
    for (UIView *v in views) {
        UIView *c = CellOf(v);
        if (c && ![seenCells containsObject:[NSValue valueWithPointer:(__bridge void *)c]]) {
            [seenCells addObject:[NSValue valueWithPointer:(__bridge void *)c]];
            [cells addObject:c];
        }
    }

    [self scanComment:views cells:cells isComment:isComment];
    [self scanChat:views cells:cells isChat:isChat];
    [self scanSocial:views isProfile:isProfile];
    [self scanCheckin:views];
    [self scanRecallNotify];
}

- (void)scanComment:(NSArray<UIView *> *)views
              cells:(NSArray<UIView *> *)cells
          isComment:(BOOL)isComment {
    if (!isComment) return;

    if (On(kExpand)) {
        NSInteger tapped = 0;
        for (UIView *v in views) {
            if (tapped >= 5) break;
            if (![v isKindOfClass:[UIButton class]] || v.hidden) continue;
            NSString *t = TextOf(v);
            if (!([t isEqualToString:@"展开"] || [t isEqualToString:@"展开全部"] ||
                  [t isEqualToString:@"查看更多"] || [t hasPrefix:@"展开 "])) continue;
            if (objc_getAssociatedObject(v, &kAssocDone)) continue;
            objc_setAssociatedObject(v, &kAssocDone, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [(UIButton *)v sendActionsForControlEvents:UIControlEventTouchUpInside];
            tapped++;
        }
    }

    NSArray<NSString *> *words = On(kKeyword) ? CfgList(kKeywords) : @[];
    BOOL style = On(kTextStyle);
    double fontSize = MIN(24, MAX(10, CfgD(kFontSize, 15)));
    UIColor *color = ColorFromHex(Cfg(kTextColor),
                                  [UIColor colorWithWhite:0.2 alpha:1]);

    for (UIView *cell in cells) {
        NSString *text = CellText(cell);
        // Keyword filter: dim + overlay, layout untouched, reversible.
        UIView *overlay = [cell viewWithTag:kTagOverlay];
        BOOL hit = NO;
        for (NSString *w in words)
            if (w.length && [text containsString:w]) { hit = YES; break; }
        if (hit) {
            if (!overlay) {
                UILabel *l = [[UILabel alloc] initWithFrame:cell.bounds];
                l.tag = kTagOverlay; l.text = @"已按关键词过滤";
                l.font = [UIFont systemFontOfSize:12];
                l.textColor = [UIColor grayColor];
                l.textAlignment = NSTextAlignmentCenter;
                l.backgroundColor = [[UIColor systemBackgroundColor]
                                     colorWithAlphaComponent:0.88];
                l.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                                     UIViewAutoresizingFlexibleHeight;
                l.userInteractionEnabled = NO;
                [cell addSubview:l];
            } else overlay.frame = cell.bounds;
        } else if (overlay) {
            [overlay removeFromSuperview];
        }

        if (style) {
            NSMutableArray<UIView *> *subs = [NSMutableArray array];
            Collect(cell, subs, 120);
            for (UIView *s in subs) {
                if (![s isKindOfClass:[UILabel class]] || s.tag == kTagOverlay) continue;
                UILabel *l = (UILabel *)s;
                if ((l.text ?: @"").length < 2) continue;
                if (!objc_getAssociatedObject(l, &kAssocOriginal)) {
                    objc_setAssociatedObject(l, &kAssocOriginal,
                        @{@"font": l.font ?: [UIFont systemFontOfSize:15],
                          @"color": l.textColor ?: [UIColor blackColor]},
                        OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
                l.font = [UIFont systemFontOfSize:fontSize];
                l.textColor = color;
            }
        }
    }

    if (On(kSortList)) [self ensureCornerButton:@"排序"
                                          action:@selector(showSortedComments)];
    else [self removeCornerButton:@"排序"];
}

- (void)scanChat:(NSArray<UIView *> *)views
           cells:(NSArray<UIView *> *)cells
          isChat:(BOOL)isChat {
    // Hide "建群并发送" wherever the share sheet shows it.
    if (On(kHideCreate)) {
        for (UIView *v in views) {
            NSString *t = TextOf(v);
            if ([t isEqualToString:@"建群并发送"] || [t isEqualToString:@"建群发送"]) {
                UIView *target = CellOf(v) ?: v;
                if (!target.hidden) {
                    target.hidden = YES;
                    LogLine(@"已隐藏分享栏的建群发送入口");
                }
            }
        }
    }
    if (On(kSparkRename)) {
        NSString *oldName = Cfg(kSparkOld).length ? Cfg(kSparkOld) : @"火花";
        NSString *newName = Cfg(kSparkNew);
        if (newName.length) {
            for (UIView *v in views) {
                if (![v isKindOfClass:[UILabel class]]) continue;
                UILabel *l = (UILabel *)v;
                if ([l.text isEqualToString:oldName]) l.text = newName;
                else if ([l.text containsString:oldName] && l.text.length <= 12)
                    l.text = [l.text stringByReplacingOccurrencesOfString:oldName
                                                                withString:newName];
            }
        }
    }
    if (On(kFoldedNotify)) {
        for (UIView *v in views) {
            NSString *t = TextOf(v);
            if (![t isKindOfClass:[NSString class]]) continue;
            if (!([t containsString:@"有人@我"] || [t containsString:@"有人 @ 我"]))
                continue;
            if ([_foldedSeen containsObject:t]) continue;
            [_foldedSeen addObject:t];
            if (_foldedSeen.count > 200) [_foldedSeen removeAllObjects];
            Toast([NSString stringWithFormat:@"折叠群聊提醒：%@", t]);
            LogLine([NSString stringWithFormat:@"折叠群聊有人@我：%@", t]);
        }
    }
    if (!isChat) return;

    if (On(kRecallUI)) [self ensureCornerButton:@"撤回记录"
                                         action:@selector(showRecallArchive)];
    else [self removeCornerButton:@"撤回记录"];

    BOOL timeLabel = On(kTimeLabel), retention = On(kRetention);
    BOOL editHistory = On(kEditHistory), bubble = On(kBubbleColor);
    if (!timeLabel && !retention && !editHistory && !bubble) goto groupMute;

    for (UIView *cell in cells) {
        id model = ModelOfCell(cell);
        NSString *msgText = model ? ModelString(model, @[@"text", @"content",
            @"messageText", @"body", @"desc"]) : nil;
        NSString *msgId = model ? ModelString(model, @[@"messageId", @"msgId",
            @"id", @"serverId", @"clientId"]) : nil;
        NSDate *date = model ? ModelDate(model) : nil;

        if (timeLabel && date && ![cell viewWithTag:kTagTime]) {
            NSDateFormatter *f = [[NSDateFormatter alloc] init];
            f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
            f.dateFormat = @"MM-dd HH:mm:ss";
            UILabel *l = [[UILabel alloc] init];
            l.tag = kTagTime;
            l.text = [f stringFromDate:date];
            l.font = [UIFont systemFontOfSize:10];
            l.textColor = [UIColor grayColor];
            [l sizeToFit];
            l.frame = CGRectMake(cell.bounds.size.width - l.bounds.size.width - 8,
                                 cell.bounds.size.height - l.bounds.size.height - 2,
                                 l.bounds.size.width, l.bounds.size.height);
            l.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin |
                                 UIViewAutoresizingFlexibleTopMargin;
            l.userInteractionEnabled = NO;
            [cell addSubview:l];
        }

        if (msgText.length && msgId.length) {
            if (retention) {
                NSString *sig = [NSString stringWithFormat:@"%@|%@", msgId, msgText];
                if (![_retentionSeen containsObject:sig]) {
                    [_retentionSeen addObject:sig];
                    if (_retentionSeen.count > 2000) [_retentionSeen removeAllObjects];
                    NSMutableArray *arr = LoadJSONArray(kRetentionData);
                    [arr insertObject:@{@"id": msgId, @"text": msgText,
                        @"time": [NSString stringWithFormat:@"%.0f",
                                  [NSDate date].timeIntervalSince1970]}
                              atIndex:0];
                    SaveJSONArray(kRetentionData, arr, 500);
                }
            }
            if (editHistory) {
                NSMutableArray *arr = LoadJSONArray(kEditData);
                BOOL known = NO, changed = NO;
                for (NSDictionary *e in arr) {
                    if (![e[@"id"] isEqualToString:msgId]) continue;
                    known = YES;
                    NSArray *versions = e[@"versions"];
                    if ([versions isKindOfClass:[NSArray class]] &&
                        ![versions.firstObject isEqualToString:msgText])
                        changed = YES;
                    break;
                }
                if (!known || changed) {
                    NSMutableArray *next = [NSMutableArray array];
                    for (NSDictionary *e in arr) {
                        if ([e[@"id"] isEqualToString:msgId]) {
                            NSMutableArray *versions =
                                [e[@"versions"] isKindOfClass:[NSArray class]]
                                ? [e[@"versions"] mutableCopy] : [NSMutableArray array];
                            [versions insertObject:msgText atIndex:0];
                            if (versions.count > 10)
                                [versions removeObjectsInRange:
                                 NSMakeRange(10, versions.count - 10)];
                            [next addObject:@{@"id": msgId, @"versions": versions}];
                        } else [next addObject:e];
                    }
                    if (!known)
                        [next insertObject:@{@"id": msgId, @"versions": @[msgText]}
                                   atIndex:0];
                    SaveJSONArray(kEditData, next, 300);
                    if (changed) LogLine([NSString stringWithFormat:
                                          @"消息 %@ 出现新版本，旧版本已留存", msgId]);
                }
            }
        }

        if (bubble) {
            NSMutableArray<UIView *> *subs = [NSMutableArray array];
            Collect(cell, subs, 120);
            UIView *best = nil; CGFloat bestArea = 0;
            for (UIView *s in subs) {
                if (s == cell || [s isKindOfClass:[UILabel class]] ||
                    [s isKindOfClass:[UIImageView class]] ||
                    [s isKindOfClass:[UIButton class]]) continue;
                if (s.layer.cornerRadius < 4 || !s.backgroundColor) continue;
                CGFloat area = s.bounds.size.width * s.bounds.size.height;
                if (area > bestArea && area < cell.bounds.size.width *
                                             cell.bounds.size.height) {
                    bestArea = area; best = s;
                }
            }
            if (best) {
                if (!objc_getAssociatedObject(best, &kAssocText))
                    objc_setAssociatedObject(best, &kAssocText,
                        best.backgroundColor ?: [UIColor clearColor],
                        OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                best.backgroundColor = [ColorFromHex(Cfg(kBubbleHex),
                    [UIColor colorWithRed:0.86 green:0.92 blue:1 alpha:1])
                    colorWithAlphaComponent:0.9];
            }
        }
    }

groupMute:
    if (On(kNewGroupMute)) {
        BOOL joined = NO;
        for (UIView *v in views) {
            NSString *t = TextOf(v);
            if ([t isKindOfClass:[NSString class]] &&
                ([t containsString:@"已加入群聊"] || [t containsString:@"加入了群聊"] ||
                 [t containsString:@"你已加入"] || [t containsString:@"邀请你加入"])) {
                joined = YES; break;
            }
        }
        if (joined) {
            // Only touch a mute switch that is actually on screen.
            for (UIView *v in views) {
                NSString *t = TextOf(v);
                if (![t isKindOfClass:[NSString class]] ||
                    ![t containsString:@"免打扰"]) continue;
                UIView *cell = CellOf(v);
                NSMutableArray<UIView *> *scope = [NSMutableArray array];
                Collect(cell ?: v.superview, scope, 60);
                for (UIView *s in scope) {
                    if (![s isKindOfClass:[UISwitch class]]) continue;
                    UISwitch *sw = (UISwitch *)s;
                    if (sw.isOn || objc_getAssociatedObject(sw, &kAssocDone)) continue;
                    objc_setAssociatedObject(sw, &kAssocDone, @YES,
                                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    [sw setOn:YES animated:YES];
                    [sw sendActionsForControlEvents:UIControlEventValueChanged];
                    LogLine(@"新群免打扰：已打开当前页面可见的免打扰开关");
                    Toast(@"已为新群开启免打扰");
                }
            }
        }
    }
}

- (void)scanSocial:(NSArray<UIView *> *)views isProfile:(BOOL)isProfile {
    if (!isProfile) return;
    if (On(kProfileWorks)) {
        UIViewController *top = TopVC();
        if (top && !objc_getAssociatedObject(top, &kAssocDone)) {
            for (UIView *v in views) {
                if (![v isKindOfClass:[UIButton class]] || v.hidden) continue;
                if ([TextOf(v) isEqualToString:@"作品"]) {
                    objc_setAssociatedObject(top, &kAssocDone, @YES,
                                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    [(UIButton *)v sendActionsForControlEvents:
                     UIControlEventTouchUpInside];
                    break;
                }
            }
        }
    }
    if (On(kProfileCopy)) {
        NSRegularExpression *re = [NSRegularExpression
            regularExpressionWithPattern:@"^[0-9][0-9.,]*\\s*[万亿wWkK]?$"
                                 options:0 error:nil];
        for (UIView *v in views) {
            if (![v isKindOfClass:[UILabel class]]) continue;
            UILabel *l = (UILabel *)v;
            NSString *t = [l.text stringByTrimmingCharactersInSet:
                           [NSCharacterSet whitespaceCharacterSet]];
            if (!t.length || t.length > 12) continue;
            if (![re firstMatchInString:t options:0
                                   range:NSMakeRange(0, t.length)]) continue;
            if (objc_getAssociatedObject(l, &kAssocDone)) continue;
            objc_setAssociatedObject(l, &kAssocDone, @YES,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            l.userInteractionEnabled = YES;
            [l addGestureRecognizer:[[UITapGestureRecognizer alloc]
                initWithTarget:self action:@selector(copyLabel:)]];
        }
    }
    if (On(kFansBadge)) {
        NSString *level = nil;
        for (UIView *v in views) {
            NSString *t = TextOf(v);
            if (![t isKindOfClass:[NSString class]]) continue;
            if (!([t containsString:@"灯牌"] || [t containsString:@"粉丝团"])) continue;
            NSRegularExpression *re = [NSRegularExpression
                regularExpressionWithPattern:@"(Lv\\.?|等级)\\s*([0-9]{1,3})"
                                     options:NSRegularExpressionCaseInsensitive
                                       error:nil];
            NSTextCheckingResult *m = [re firstMatchInString:t options:0
                                                       range:NSMakeRange(0, t.length)];
            if (m && m.numberOfRanges > 2) {
                level = [t substringWithRange:[m rangeAtIndex:2]];
                break;
            }
        }
        UIViewController *top = TopVC();
        UIView *host = top.view;
        UILabel *badge = (UILabel *)[host viewWithTag:kTagBadge];
        if (level.length && host) {
            if (!badge) {
                badge = [[UILabel alloc] init];
                badge.tag = kTagBadge;
                badge.font = [UIFont boldSystemFontOfSize:12];
                badge.textColor = [UIColor whiteColor];
                badge.backgroundColor = [[UIColor systemOrangeColor]
                                         colorWithAlphaComponent:0.92];
                badge.textAlignment = NSTextAlignmentCenter;
                badge.layer.cornerRadius = 9; badge.layer.masksToBounds = YES;
                badge.userInteractionEnabled = NO;
                [host addSubview:badge];
            }
            badge.text = [NSString stringWithFormat:@"粉丝团 Lv.%@", level];
            [badge sizeToFit];
            badge.frame = CGRectMake(host.bounds.size.width - badge.bounds.size.width - 28,
                                     110, badge.bounds.size.width + 16, 22);
            [host bringSubviewToFront:badge];
        } else if (badge) {
            [badge removeFromSuperview];   // no data on screen: show nothing
        }
    }
}
- (void)copyLabel:(UITapGestureRecognizer *)g {
    UILabel *l = (UILabel *)g.view;
    if (l.text.length) {
        [UIPasteboard generalPasteboard].string = l.text;
        Toast([NSString stringWithFormat:@"已复制 %@", l.text]);
    }
}

- (void)scanCheckin:(NSArray<UIView *> *)views {
    if (!On(kCheckin)) return;
    NSDateFormatter *dayFmt = [[NSDateFormatter alloc] init];
    dayFmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    dayFmt.dateFormat = @"yyyy-MM-dd";
    NSString *today = [dayFmt stringFromDate:[NSDate date]];
    if ([Cfg(kCheckinDay) isEqualToString:today]) return;
    NSInteger hour = [[NSCalendar currentCalendar]
                      component:NSCalendarUnitHour fromDate:[NSDate date]];
    NSInteger target = (NSInteger)MIN(23, MAX(0, CfgD(kCheckinHour, 9)));
    if (hour < target) return;
    for (UIView *v in views) {
        if (![v isKindOfClass:[UIButton class]] || v.hidden) continue;
        NSString *t = TextOf(v);
        if ([t isEqualToString:@"签到"] || [t isEqualToString:@"立即签到"] ||
            [t containsString:@"粉丝团签到"]) {
            [(UIButton *)v sendActionsForControlEvents:UIControlEventTouchUpInside];
            SetCfg(kCheckinDay, today);
            LogLine(@"粉丝团签到：已点按页面上可见的签到按钮（结果以官方为准）");
            Toast(@"已尝试粉丝团签到，结果以官方提示为准");
            return;
        }
    }
    if (![_checkinRemindedDay isEqualToString:today]) {
        _checkinRemindedDay = today;
        Toast(@"粉丝团签到时间到了，打开粉丝团页面即可自动点签到");
        LogLine(@"粉丝团签到：未见签到按钮，仅提醒，未伪造签到");
    }
}

- (void)scanRecallNotify {
    if (!On(kRecallNotify)) { _recallBaseline = NSNotFound; return; }
    NSString *raw = Cfg(@"chat.recallArchive");
    NSUInteger count = 0;
    if (raw.length) {
        id obj = [NSJSONSerialization JSONObjectWithData:
                  [raw dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
        if ([obj isKindOfClass:[NSArray class]]) count = [(NSArray *)obj count];
    }
    if (_recallBaseline == NSNotFound) { _recallBaseline = count; return; }
    if (count > _recallBaseline) {
        Toast(@"对方撤回了一条消息，已存入撤回记录");
        LogLine(@"撤回提醒：撤回记录新增一条");
    }
    _recallBaseline = count;
}

#pragma mark Corner buttons / read-only viewers

- (void)ensureCornerButton:(NSString *)title action:(SEL)action {
UIViewController *top = TopVC();
if (!top.view) return;
for (UIView *v in top.view.subviews)
if (v.tag == kTagButton && [TextOf(v) isEqualToString:title]) {
[top.view bringSubviewToFront:v];
return;
}
UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
b.tag = kTagButton;
[b setTitle:title forState:UIControlStateNormal];
b.titleLabel.font = [UIFont systemFontOfSize:13];
b.backgroundColor = [[UIColor systemBackgroundColor] colorWithAlphaComponent:0.92];
b.layer.cornerRadius = 14; b.layer.masksToBounds = YES;
b.layer.borderWidth = 0.5;
b.layer.borderColor = [UIColor separatorColor].CGColor;
[b sizeToFit];
CGFloat w = b.bounds.size.width + 20;
CGFloat y = [title isEqualToString:@"排序"]? 150: 110;
b.frame = CGRectMake(top.view.bounds.size.width - w - 12, y, w, 30);
b.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
[b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
[top.view addSubview:b];
}
- (void)removeCornerButton:(NSString *)title {
UIViewController *top = TopVC();
for (UIView *v in [top.view.subviews copy])
if (v.tag == kTagButton && [TextOf(v) isEqualToString:title])
[v removeFromSuperview];
}
- (void)presentText:(NSString *)title body:(NSString *)body {
UIViewController *top = TopVC();
if (!top) return;
UIViewController *vc = [[UIViewController alloc] init];
vc.title = title;
vc.view.backgroundColor = [UIColor systemBackgroundColor];
UITextView *tv = [[UITextView alloc] initWithFrame:vc.view.bounds];
tv.autoresizingMask = UIViewAutoresizingFlexibleWidth |
UIViewAutoresizingFlexibleHeight;
tv.editable = NO;
tv.font = [UIFont systemFontOfSize:14];
tv.text = body.length? body: @"（暂无记录）";
[vc.view addSubview:tv];
UINavigationController *nav = [[UINavigationController alloc]
initWithRootViewController:vc];
vc.navigationItem.rightBarButtonItem =
[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
target:self action:@selector(dismissViewer:)];
// Keep a strong ref to the nav through the bar item's target chain is
// not needed: presentation retains it.
[top presentViewController:nav animated:YES completion:nil];
}
- (void)dismissViewer:(id)sender {
[TopVC() dismissViewControllerAnimated:YES completion:nil];
}
- (void)showRecallArchive {
NSMutableArray *arr = LoadJSONArray(@"chat.recallArchive");
NSMutableString *body = [NSMutableString string];
for (NSDictionary *e in arr) {
if (![e isKindOfClass:[NSDictionary class]]) continue;
[body appendFormat:@"%@ %@\n%@\n\n",
e[@"time"]?: @"", e[@"sender"]?: @"", e[@"text"]?: @""];
}
[self presentText:@"撤回记录" body:body];
}
- (void)showSortedComments {
// Read-only: only comments already loaded on screen, by like count
// parsed from their visible labels. The host list is not reordered.
NSMutableArray<NSDictionary *> *rows = [NSMutableArray array];
NSMutableSet<NSValue *> *seen = [NSMutableSet set];
for (UIView *v in AllViews()) {
UIView *cell = CellOf(v);
if (!cell) continue;
NSValue *ptr = [NSValue valueWithPointer:(__bridge void *)cell];
if ([seen containsObject:ptr]) continue;
[seen addObject:ptr];
NSString *text = CellText(cell);
if (text.length < 2) continue;
double likes = 0;
NSRegularExpression *re = [NSRegularExpression
regularExpressionWithPattern:@"([0-9]+(?:\\.[0-9]+)?)\\s*(万)?\\s*赞"
options:0 error:nil];
NSTextCheckingResult *m = [re firstMatchInString:text options:0
range:NSMakeRange(0, text.length)];
if (m) {
likes = [[text substringWithRange:[m rangeAtIndex:1]] doubleValue];
if ([m rangeAtIndex:2].location!= NSNotFound) likes *= 10000;
}
[rows addObject:@{@"text": text, @"likes": @(likes)}];
}
[rows sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
return [b[@"likes"] compare:a[@"likes"]];
}];
NSMutableString *body = [NSMutableString stringWithString:
@"仅整理当前已加载的评论，按可见点赞数从高到低：\n\n"];
for (NSDictionary *r in rows)
[body appendFormat:@"♥ %.0f %@\n\n", [r[@"likes"] doubleValue], r[@"text"]];
[self presentText:@"评论排序（已加载）" body:body];
}

#pragma mark Comment input toolbar (AI / blue text / draft)

- (UIView *)firstResponderInput {
for (UIView *v in AllViews()) {
if (!v.isFirstResponder) continue;
if (([v isKindOfClass:[UITextView class]] ||
[v isKindOfClass:[UITextField class]])) return v;
}
return nil;
}
- (NSString *)inputText:(UIView *)input {
return [input isKindOfClass:[UITextView class]]
? ((UITextView *)input).text: ((UITextField *)input).text;
}
- (void)setInputText:(NSString *)text on:(UIView *)input {
if ([input isKindOfClass:[UITextView class]])
((UITextView *)input).text = text;
else if ([input isKindOfClass:[UITextField class]])
((UITextField *)input).text = text;
}
- (void)keyboardWillShow:(NSNotification *)note {
if (!On(kAI) &&!On(kBlueText) &&!On(kDraft)) return;
UIWindow *w = KeyWindow();
if (!w) return;
[[w viewWithTag:kTagToolbar] removeFromSuperview];
NSValue *frameValue = note.userInfo[UIKeyboardFrameEndUserInfoKey];
CGFloat kbTop = frameValue? frameValue.CGRectValue.origin.y
: w.bounds.size.height - 300;
UIView *bar = [[UIView alloc] initWithFrame:
CGRectMake(0, kbTop - 44, w.bounds.size.width, 44)];
bar.tag = kTagToolbar;
bar.backgroundColor = [[UIColor systemBackgroundColor] colorWithAlphaComponent:0.95];
bar.autoresizingMask = UIViewAutoresizingFlexibleWidth |
UIViewAutoresizingFlexibleTopMargin;
NSArray<NSArray *> *items = @[
@[@"AI评论", NSStringFromSelector(@selector(aiDraft))],
@[@"蓝字", NSStringFromSelector(@selector(blueWrap))],
@[@"草稿", NSStringFromSelector(@selector(restoreDraft))],
];
CGFloat x = 12;
for (NSArray *item in items) {
BOOL enabled = ([item[0] isEqualToString:@"AI评论"] && On(kAI)) ||
([item[0] isEqualToString:@"蓝字"] && On(kBlueText)) ||
([item[0] isEqualToString:@"草稿"] && On(kDraft));
if (!enabled) continue;
UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
[b setTitle:item[0] forState:UIControlStateNormal];
b.titleLabel.font = [UIFont systemFontOfSize:14];
[b sizeToFit];
b.frame = CGRectMake(x, 6, b.bounds.size.width + 24, 32);
b.layer.cornerRadius = 16; b.layer.masksToBounds = YES;
b.backgroundColor = [UIColor secondarySystemBackgroundColor];
[b addTarget:self action:NSSelectorFromString(item[1])
forControlEvents:UIControlEventTouchUpInside];
[bar addSubview:b];
x += b.bounds.size.width + 10;
}
if (bar.subviews.count) [w addSubview:bar];
}
- (void)keyboardWillHide:(NSNotification *)note {
[[KeyWindow() viewWithTag:kTagToolbar] removeFromSuperview];
if (On(kDraft)) {
UIView *input = [self firstResponderInput];
NSString *text = input? [self inputText:input]: nil;
if (text.length) SetCfg(kDraftText, text);
}
}
- (void)restoreDraft {
UIView *input = [self firstResponderInput];
NSString *draft = Cfg(kDraftText);
if (!input) { Toast(@"先点开评论输入框"); return;}
if (!draft.length) { Toast(@"暂无保存的草稿"); return;}
[self setInputText:draft on:input];
Toast(@"已恢复草稿（未发送）");
}
- (void)blueWrap {
UIView *input = [self firstResponderInput];
if (!input) { Toast(@"先点开评论输入框"); return;}
NSString *text = [self inputText:input]?: @"";
if (!text.length) { Toast(@"先输入评论内容"); return;}
NSString *mark = Cfg(kBlueMark).length >= 2? Cfg(kBlueMark): @"";
NSString *open = [mark substringToIndex:1];
NSString *close = [mark substringFromIndex:mark.length - 1];
if ([text hasPrefix:open] && [text hasSuffix:close]) {
Toast(@"已经是蓝字标记了");
return;
}
[self setInputText:[NSString stringWithFormat:@"%@%@%@", open, text, close]
on:input];
Toast(@"已加蓝字标记，发布前请确认效果");
}
- (void)aiDraft {
UIView *input = [self firstResponderInput];
if (!input) { Toast(@"先点开评论输入框"); return;}
NSString *endpoint = Cfg(kAIEndpoint), *key = Cfg(kAIKey), *model = Cfg(kAIModel);
if (!endpoint.length ||!key.length ||!model.length) {
Toast(@"请先在设置里填写 AI 接口地址、Key 和模型");
return;
}
NSString *urlString = [endpoint containsString:@"/chat/completions"]
? endpoint
: [[endpoint stringByTrimmingCharactersInSet:
[NSCharacterSet characterSetWithCharactersInString:@"/"]]
stringByAppendingString:@"/chat/completions"];
NSURL *url = [NSURL URLWithString:urlString];
if (!url) { Toast(@"AI 接口地址无效"); return;}
NSString *persona = Cfg(kAIPersona).length? Cfg(kAIPersona)
: @"你是普通观众，用中文写一句自然的评论，不堆表情，不带话题标签。";
NSString *hint = [self inputText:input]?: @"";
NSDictionary *payload = @{
@"model": model,
@"messages": @[
@{@"role": @"system", @"content": persona},
@{@"role": @"user", @"content":
hint.length? [NSString stringWithFormat:@"围绕这个想法写评论：%@", hint]
: @"写一句评论。"}],
@"temperature": @0.8,
};
NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
req.HTTPMethod = @"POST";
req.timeoutInterval = 30;
[req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
[req setValue:[NSString stringWithFormat:@"Bearer %@", key]
forHTTPHeaderField:@"Authorization"];
req.HTTPBody = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
Toast(@"AI 生成中…");
__weak UIView *weakInput = input;
[[[NSURLSession sharedSession] dataTaskWithRequest:req
completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
dispatch_async(dispatch_get_main_queue(), ^{
if (err ||!data.length) {
Toast(@"AI 生成失败，请检查接口与网络");
LogLine([NSString stringWithFormat:@"AI评论失败：%@",
err.localizedDescription?: @"空响应"]);
return;
}
id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
NSString *content = nil;
@try {
content = json[@"choices"][0][@"message"][@"content"];
} @catch (__unused NSException *e) {}
if (![content isKindOfClass:[NSString class]] ||!content.length) {
Toast(@"AI 返回内容无法解析");
return;
}
UIView *target = weakInput?: [self firstResponderInput];
if (target) {
[self setInputText:[content stringByTrimmingCharactersInSet:
[NSCharacterSet whitespaceAndNewlineCharacterSet]] on:target];
Toast(@"已填入输入框，未发送，可修改后手动发布");
}
});
}] resume];
}

#pragma mark Install

- (void)install {
dispatch_async(dispatch_get_main_queue(), ^{
if (self->_installed) return;
self->_installed = YES;
[[NSNotificationCenter defaultCenter]
addObserver:self selector:@selector(keyboardWillShow:)
name:UIKeyboardWillShowNotification object:nil];
[[NSNotificationCenter defaultCenter]
addObserver:self selector:@selector(keyboardWillHide:)
name:UIKeyboardWillHideNotification object:nil];
self->_timer = [NSTimer scheduledTimerWithTimeInterval:3.0
target:self selector:@selector(scan) userInfo:nil repeats:YES];
[self scan];
});
}
@end

#pragma mark - Hooks

static IMP origViewDidAppear, origSendAction, origTaskResume;
static BOOL gBypassConfirm;

static void HookViewDidAppear(id self_, SEL _cmd, BOOL animated) {
if (origViewDidAppear)
((void (*)(id, SEL, BOOL))origViewDidAppear)(self_, _cmd, animated);
dispatch_async(dispatch_get_main_queue(), ^{
[[DYLiteExtraSocialManager shared] scan];
});
}

static void NoteVisibilityPost(NSString *label) {
if (!On(kVisibility)) return;
if (!([label isEqualToString:@"发布"] || [label isEqualToString:@"发送"] ||
[label isEqualToString:@"回复"])) return;
UIView *input = [[DYLiteExtraSocialManager shared] firstResponderInput];
NSString *text = input
? [[DYLiteExtraSocialManager shared] inputText:input]: nil;
NSString *line = [NSString stringWithFormat:@"已提交评论%@，8 秒后请手动核对是否可见",
text.length? [NSString stringWithFormat:@"「%@」",
text.length > 30? [text substringToIndex:30]: text]: @""];
NSString *old = Cfg(kVisLog)?: @"";
SetCfg(kVisLog, old.length? [old stringByAppendingFormat:@"\n%@", line]: line);
dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)),
dispatch_get_main_queue(), ^{
if (On(kVisibility))
Toast(@"请打开评论列表核对刚发布的评论（未检出不等于被屏蔽）");
});
}

static void HookSendAction(id self_, SEL _cmd, SEL action, id target, UIEvent *event) {
NSString *label = nil;
if ([self_ isKindOfClass:[UIButton class]])
label = ((UIButton *)self_).currentTitle?:
((UIButton *)self_).accessibilityLabel;
else if ([self_ isKindOfClass:[UIView class]])
label = ((UIView *)self_).accessibilityLabel;

if (label.length &&!gBypassConfirm) {
NoteVisibilityPost(label);
BOOL likeHit = On(kConfirmLike) &&
([label containsString:@"点赞"] || [label containsString:@"点踩"]) &&
![label containsString:@"取消"] &&
![label containsString:@"数"];
BOOL followHit = On(kConfirmFollow) &&
[label containsString:@"关注"] &&
![label containsString:@"已关注"] &&
![label containsString:@"取消"] &&
![label containsString:@"粉丝"] &&
![label containsString:@"互关"] &&
![label containsString:@"列表"] &&
![label containsString:@"的人"] &&
![label containsString:@"动态"];
if (likeHit || followHit) {
UIViewController *top = TopVC();
if (top &&!top.presentedViewController) {
NSString *what = likeHit? @"这个评论互动": @"关注";
UIAlertController *alert = [UIAlertController
alertControllerWithTitle:@"确认操作"
message:[NSString stringWithFormat:@"确定要%@吗？（%@）",
what, label]
preferredStyle:UIAlertControllerStyleAlert];
UIControl *control = self_;
[alert addAction:[UIAlertAction actionWithTitle:@"取消"
style:UIAlertActionStyleCancel handler:nil]];
[alert addAction:[UIAlertAction actionWithTitle:@"确定"
style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
gBypassConfirm = YES;
[control sendActionsForControlEvents:
UIControlEventTouchUpInside];
gBypassConfirm = NO;
}]];
[top presentViewController:alert animated:YES completion:nil];
return; // swallow the original tap
}
}
}
if (origSendAction)
((void (*)(id, SEL, SEL, id, UIEvent *))origSendAction)
(self_, _cmd, action, target, event);
}

static void HookTaskResume(id self_, SEL _cmd) {
if (On(kPrivacy) && [self_ isKindOfClass:[NSURLSessionTask class]]) {
NSString *url = ((NSURLSessionTask *)self_).originalRequest.URL
.absoluteString.lowercaseString?: @"";
BOOL hostHit = [url containsString:@"douyin"] ||
[url containsString:@"aweme"] ||
[url containsString:@"snssdk"];
BOOL visitHit = [url containsString:@"visitor"] ||
[url containsString:@"visit_record"] ||
[url containsString:@"profile_visit"] ||
[url containsString:@"visitrecord"];
if (hostHit && visitHit) {
LogLine(@"主页隐私：已阻止一条访客记录上传请求（未删除已有记录）");
return; // do not resume: upload never leaves the device
}
}
if (origTaskResume)
((void (*)(id, SEL))origTaskResume)(self_, _cmd);
}

void DYLiteExtraSocialInstall(void) {
static dispatch_once_t once;
dispatch_once(&once, ^{
DYLHook([UIViewController class], @selector(viewDidAppear:),
(IMP)HookViewDidAppear, &origViewDidAppear);
DYLHook([UIControl class], @selector(sendAction:to:forEvent:),
(IMP)HookSendAction, &origSendAction);
// NSURLSessionTask is a class cluster; hook the concrete class
// too when present so resume is actually intercepted.
DYLHook([NSURLSessionTask class], @selector(resume),
(IMP)HookTaskResume, &origTaskResume);
Class concrete = NSClassFromString(@"__NSCFLocalSessionTask");
if (concrete && concrete!= [NSURLSessionTask class]) {
IMP ignored = NULL;
DYLHook(concrete, @selector(resume), (IMP)HookTaskResume, &ignored);
// Keep the first original: both resolve to the same IMP in
// practice, and HookTaskResume must call through exactly once.
if (!origTaskResume) origTaskResume = ignored;
}
[[DYLiteExtraSocialManager shared] install];
});
}

NSInteger DYLiteExtraSocialFollowClearPreview(NSArray<NSString *> *candidates) {
if (!On(kFollowClear)) return -1;
NSSet<NSString *> *exclude = [NSSet setWithArray:CfgList(kFollowExclude)];
NSMutableArray<NSString *> *keep = [NSMutableArray array];
for (NSString *c in candidates?: @[]) {
NSString *t = [c stringByTrimmingCharactersInSet:
[NSCharacterSet whitespaceAndNewlineCharacterSet]];
if (t.length && ![exclude containsObject:t]) [keep addObject:t];
}
NSDictionary *status = @{
@"total": @(candidates.count),
@"excluded": @(candidates.count - keep.count),
@"remaining": @(keep.count),
@"note": @"仅本地预览，未执行取关；实际清理走已有 batch.clear 流程",
};
NSData *d = [NSJSONSerialization dataWithJSONObject:status options:0 error:nil];
if (d) SetCfg(kFollowStatus,
[[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding]);
return (NSInteger)keep.count;
}
