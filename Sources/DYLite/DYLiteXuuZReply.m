// DYLiteXuuZReply.m — see DYLiteXuuZReply.h. Original implementation:
// visible-view-tree scanning + KVC model reads, no hooks, and by design
// no sending path at all — a hit only copies a draft to the pasteboard
// for the user to paste and send manually.

#import "DYLiteXuuZReply.h"
#import "DYLiteCore.h"
#import <objc/runtime.h>

#pragma mark - Keys

static NSString *const kEnabled = @"xuuz.reply.enabled";
static NSString *const kRules   = @"xuuz.reply.rules";
static NSString *const kLog     = @"xuuz.reply.log";

static const NSInteger kTagToast = 774401;
static const NSUInteger kLogCap  = 200;
static const NSTimeInterval kRecentWindow = 90;    // baseline exception
static const NSTimeInterval kStaleWindow  = 300;   // older = history
static const NSTimeInterval kCooldown     = 15;    // same conv+keyword

#pragma mark - Config helpers

static BOOL ReplyOn(void) {
    @try { return DYLBool(kEnabled, NO); }
    @catch (__unused NSException *e) { return NO; }
}
static NSString *Cfg(NSString *key) {
    @try {
        NSString *v = DYLString(key);
        return [v isKindOfClass:[NSString class]] ? v : nil;
    } @catch (__unused NSException *e) { return nil; }
}
static void SetCfg(NSString *key, NSString *value) {
    @try { DYLSetString(key, value ?: @""); }
    @catch (__unused NSException *e) {}
}
static NSString *Trim(NSString *s) {
    return [s stringByTrimmingCharactersInSet:
        [NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
}
static NSString *Trunc(NSString *s, NSUInteger cap) {
    return s.length > cap ? [s substringToIndex:cap] : (s ?: @"");
}

#pragma mark - Rules

// One parsed rule: @{ @"keywords": @[NSString], @"reply": NSString }
static NSArray<NSDictionary *> *ParseRules(NSString *raw,
                                           NSArray<NSNumber *> **badLines) {
    NSMutableArray<NSDictionary *> *rules = [NSMutableArray array];
    NSMutableArray<NSNumber *> *bad = [NSMutableArray array];
    NSArray<NSString *> *lines =
        [(raw ?: @"") componentsSeparatedByCharactersInSet:
            [NSCharacterSet newlineCharacterSet]];
    for (NSUInteger i = 0; i < lines.count; i++) {
        NSString *line = Trim(lines[i]);
        if (!line.length || [line hasPrefix:@"#"]) continue;
        NSRange eq = [line rangeOfString:@"="];
        NSRange full = [line rangeOfString:@"＝"];
        if (full.location != NSNotFound &&
            (eq.location == NSNotFound || full.location < eq.location))
            eq = full;
        if (eq.location == NSNotFound) { [bad addObject:@(i + 1)]; continue; }
        NSString *kwPart = Trim([line substringToIndex:eq.location]);
        NSString *reply = Trim([line substringFromIndex:eq.location + 1]);
        NSMutableArray<NSString *> *keywords = [NSMutableArray array];
        for (NSString *p in [kwPart componentsSeparatedByString:@"|"]) {
            NSString *k = Trim(p);
            if (k.length && ![keywords containsObject:k])
                [keywords addObject:k];
        }
        if (!keywords.count || !reply.length) {
            [bad addObject:@(i + 1)];
            continue;
        }
        [rules addObject:@{@"keywords": [keywords copy], @"reply": reply}];
    }
    if (badLines) *badLines = [bad copy];
    return [rules copy];
}

// Longest matching keyword wins; ties go to the earlier rule.
static NSDictionary *MatchRule(NSArray<NSDictionary *> *rules,
                               NSString *text, NSString **keywordOut) {
    NSDictionary *best = nil;
    NSString *bestKeyword = nil;
    for (NSDictionary *rule in rules) {
        for (NSString *keyword in rule[@"keywords"]) {
            if (keyword.length <= bestKeyword.length) continue;
            if ([text rangeOfString:keyword
                             options:NSCaseInsensitiveSearch].location
                    != NSNotFound) {
                best = rule;
                bestKeyword = keyword;
            }
        }
    }
    if (keywordOut) *keywordOut = bestKeyword;
    return best;
}

static NSString *RenderDraft(NSString *reply, NSString *keyword,
                             NSString *message, NSString *conv) {
    NSString *out = reply ?: @"";
    out = [out stringByReplacingOccurrencesOfString:@"{keyword}"
                                         withString:keyword ?: @""];
    out = [out stringByReplacingOccurrencesOfString:@"{message}"
                                         withString:Trunc(message, 200)];
    out = [out stringByReplacingOccurrencesOfString:@"{conv}"
                                         withString:conv ?: @""];
    return out;
}

#pragma mark - Hit log (xuuz.reply.log, JSON array, newest first)

static NSMutableArray<NSDictionary *> *LoadLog(void) {
    NSString *raw = Cfg(kLog);
    if (!raw.length) return [NSMutableArray array];
    id obj = [NSJSONSerialization JSONObjectWithData:
        [raw dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL];
    if (![obj isKindOfClass:[NSArray class]])
        return [NSMutableArray array];
    NSMutableArray<NSDictionary *> *out = [NSMutableArray array];
    for (id e in (NSArray *)obj)
        if ([e isKindOfClass:[NSDictionary class]]) [out addObject:e];
    return out;
}
static void SaveLog(NSArray<NSDictionary *> *entries) {
    NSArray *trimmed = entries.count > kLogCap
        ? [entries subarrayWithRange:NSMakeRange(0, kLogCap)] : entries;
    NSData *d = [NSJSONSerialization dataWithJSONObject:trimmed
                                                options:0 error:NULL];
    if (d) SetCfg(kLog, [[NSString alloc] initWithData:d
                                              encoding:NSUTF8StringEncoding]);
}
static void AppendLog(NSString *conv, NSString *keyword, NSString *message,
                      NSString *draft, BOOL copied, NSString *note) {
    @synchronized ([NSObject class]) {
        NSMutableArray<NSDictionary *> *entries = LoadLog();
        [entries insertObject:@{
            @"time": @([NSDate date].timeIntervalSince1970),
            @"conv": Trunc(conv, 80),
            @"keyword": Trunc(keyword, 80),
            @"message": Trunc(message, 300),
            @"draft": Trunc(draft, 500),
            @"copied": @(copied),
            @"note": note ?: @"",
        } atIndex:0];
        SaveLog(entries);
    }
}
static NSString *FormatLog(NSArray<NSDictionary *> *entries) {
    if (!entries.count) return @"暂无命中记录。\n\n开启后，在聊天页收到命中关键词的新消息时，这里会记录会话、关键词、原消息和生成的草稿。";
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    f.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (NSDictionary *e in entries) {
        NSDate *date = [NSDate dateWithTimeIntervalSince1970:
            [e[@"time"] doubleValue]];
        NSString *note = [e[@"note"] isKindOfClass:[NSString class]]
            ? e[@"note"] : @"";
        [lines addObject:[NSString stringWithFormat:
            @"[%@] %@ · 关键词「%@」%@%@\n收到：%@\n草稿：%@",
            [f stringFromDate:date], e[@"conv"] ?: @"", e[@"keyword"] ?: @"",
            [e[@"copied"] boolValue] ? @"（已复制）" : @"（未复制）",
            note.length ? [NSString stringWithFormat:@" %@", note] : @"",
            e[@"message"] ?: @"", e[@"draft"] ?: @""]];
    }
    return [lines componentsJoinedByString:@"\n\n"];
}

#pragma mark - View tree helpers

static UIWindow *KeyWindow(void) {
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in
             [UIApplication sharedApplication].connectedScenes) {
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
static void Collect(UIView *v, NSMutableArray<UIView *> *out,
                    NSUInteger cap) {
    if (!v || v.hidden || v.alpha < 0.01 || out.count >= cap) return;
    [out addObject:v];
    for (UIView *s in v.subviews) {
        if (out.count >= cap) return;
        Collect(s, out, cap);
    }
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
        l.backgroundColor = [[UIColor blackColor]
            colorWithAlphaComponent:0.78];
        l.layer.cornerRadius = 10;
        l.layer.masksToBounds = YES;
        l.userInteractionEnabled = NO;
        CGFloat width = MIN(CGRectGetWidth(w.bounds) - 48, 340);
        CGSize fit = [l sizeThatFits:CGSizeMake(width - 24, 200)];
        l.frame = CGRectMake((CGRectGetWidth(w.bounds) - width) / 2,
                             CGRectGetHeight(w.bounds) - fit.height - 110,
                             width, fit.height + 18);
        [w addSubview:l];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(3.2 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [UIView animateWithDuration:0.25 animations:^{ l.alpha = 0; }
                             completion:^(__unused BOOL done) {
                [l removeFromSuperview];
            }];
        });
    });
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
// YES when the cell's list is scrolled to (near) its bottom, i.e. the
// newest messages are on screen. No scroll ancestor: fail open and let
// the date / position checks decide.
static BOOL NearListBottom(UIView *cell) {
    UIView *cur = cell.superview;
    while (cur) {
        if ([cur isKindOfClass:[UIScrollView class]]) {
            UIScrollView *sv = (UIScrollView *)cur;
            if (sv.contentSize.height <= sv.bounds.size.height + 1)
                return YES;
            CGFloat bottom = sv.contentOffset.y + sv.bounds.size.height;
            return bottom >= sv.contentSize.height - 160;
        }
        cur = cur.superview;
    }
    return YES;
}
static id ModelOfCell(UIView *cell) {
    for (NSString *key in @[@"model", @"cellModel", @"messageModel",
                            @"dataModel", @"item", @"viewModel",
                            @"contentModel", @"message"]) {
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
                            @"timestamp", @"sendTime", @"serverTime",
                            @"time", @"date"]) {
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
// @YES own message, @NO peer message, nil unknown.
static NSNumber *ModelIsSelf(id model) {
    for (NSString *key in @[@"isSelf", @"isMe", @"isOwn", @"fromSelf",
                            @"isSender", @"isMine", @"selfSent"]) {
        id v = DYLGet(model, key);
        if ([v isKindOfClass:[NSNumber class]]) return v;
    }
    return nil;
}
static BOOL IsSystemText(NSString *text) {
    for (NSString *mark in @[@"撤回了一条消息", @"加入了群聊",
                             @"退出了群聊", @"邀请你加入", @"已成为好友",
                             @"以上是打招呼", @"对方正在输入",
                             @"消息已发出，但被对方拒收"])
        if ([text containsString:mark]) return YES;
    // Pure time / date divider, e.g. "昨天 21:03", "2026-12-22 09:41".
    static NSRegularExpression *re = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        re = [NSRegularExpression regularExpressionWithPattern:
            @"^(昨天|前天|星期.|周.|\\d{4}[-/]\\d{1,2}[-/]\\d{1,2}|"
             "\\d{1,2}月\\d{1,2}日)?\\s*(上午|下午|晚上|凌晨)?\\s*"
             "\\d{1,2}:\\d{2}(:\\d{2})?$"
            options:0 error:NULL];
    });
    return [re firstMatchInString:text options:0
                            range:NSMakeRange(0, text.length)] != nil;
}

#pragma mark - Manager

@interface DYLiteXuuZReplyManager : NSObject
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, strong) NSMutableSet<NSString *> *seen;
@property (nonatomic, copy) NSString *cachedRawRules;
@property (nonatomic, strong) NSArray<NSDictionary *> *cachedRules;
@property (nonatomic, copy) NSString *lastChatKey;   // VC ptr + title
@property (nonatomic, assign) BOOL baselined;
@property (nonatomic, copy) NSString *lastDraft;
@property (nonatomic, copy) NSString *lastTriggerKey;
@property (nonatomic, assign) NSTimeInterval lastTriggerAt;
+ (instancetype)shared;
- (void)install;
- (void)scan;
@end

@implementation DYLiteXuuZReplyManager

+ (instancetype)shared {
    static DYLiteXuuZReplyManager *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[self alloc] init]; });
    return shared;
}
- (instancetype)init {
    self = [super init];
    if (self) {
        _seen = [NSMutableSet set];
        [[NSNotificationCenter defaultCenter]
            addObserver:self selector:@selector(settingsChanged:)
                   name:DYLiteSettingsChangedNotification object:nil];
    }
    return self;
}
- (void)settingsChanged:(NSNotification *)note {
    NSString *key = note.userInfo[@"key"];
    if ([key isEqualToString:kEnabled] && ReplyOn()) {
        // Just switched on: history already on screen must not fire.
        self.baselined = NO;
        self.lastChatKey = nil;
    } else if ([key isEqualToString:kRules]) {
        self.cachedRawRules = nil;   // reparse next scan; seen kept
    }
}
- (void)install {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.timer) return;
        self.timer = [NSTimer scheduledTimerWithTimeInterval:2.0
            target:self selector:@selector(scan) userInfo:nil repeats:YES];
        self.timer.tolerance = 0.5;
    });
}
- (NSArray<NSDictionary *> *)rules {
    NSString *raw = Cfg(kRules) ?: @"";
    if (![raw isEqualToString:self.cachedRawRules]) {
        self.cachedRawRules = raw;
        self.cachedRules = ParseRules(raw, NULL);
    }
    return self.cachedRules ?: @[];
}
- (BOOL)inChat:(UIViewController *)top {
    NSString *cls = [NSStringFromClass([top class]) lowercaseString];
    // Conversation list previews are not chat messages; matching them
    // would also double-fire when the chat itself is opened.
    if ([cls containsString:@"list"] || [cls containsString:@"inbox"])
        return NO;
    return [cls containsString:@"chat"] ||
           [cls containsString:@"conversation"] ||
           [cls containsString:@"message"] ||
           [cls containsString:@"imchat"] ||
           [cls containsString:@"im_chat"];
}
- (NSString *)conversationTitle:(UIViewController *)top {
    NSString *title = Trim(top.title ?: top.navigationItem.title ?: @"");
    return title.length ? title : @"(未知会话)";
}

- (void)scan {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self scan]; });
        return;
    }
    if (!ReplyOn()) return;
    NSArray<NSDictionary *> *rules = [self rules];
    if (!rules.count) return;
    UIViewController *top = DYLTopVC();
    if (!top || ![self inChat:top]) return;
    UIWindow *window = KeyWindow();
    if (!window) return;
    NSString *conv = [self conversationTitle:top];

    // Entering a (different) conversation: first pass only baselines
    // what is already visible, so history never fires. A message whose
    // model time is very recent still counts as new (it may have
    // arrived just before the chat was opened).
    NSString *chatKey = [NSString stringWithFormat:@"%p|%@",
        (__bridge void *)top, conv];
    BOOL baselinePass = NO;
    if (![chatKey isEqualToString:self.lastChatKey] || !self.baselined) {
        self.lastChatKey = chatKey;
        self.baselined = YES;
        baselinePass = YES;
    }

    NSMutableArray<UIView *> *views = [NSMutableArray array];
    Collect(window, views, 2500);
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
    // Oldest-to-newest on screen, so the last hit is the newest.
    [cells sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGRect fa = [a convertRect:a.bounds toView:window];
        CGRect fb = [b convertRect:b.bounds toView:window];
        if (CGRectGetMaxY(fa) < CGRectGetMaxY(fb)) return NSOrderedAscending;
        if (CGRectGetMaxY(fa) > CGRectGetMaxY(fb)) return NSOrderedDescending;
        return NSOrderedSame;
    }];

    NSMutableArray<NSDictionary *> *hits = [NSMutableArray array];
    for (UIView *cell in cells) {
        id model = ModelOfCell(cell);
        NSString *text = model ? ModelString(model,
            @[@"text", @"content", @"messageText", @"body", @"desc"]) : nil;

        // Longest visible label: fallback text + bubble position.
        NSMutableArray<UIView *> *subs = [NSMutableArray array];
        Collect(cell, subs, 160);
        UILabel *longest = nil;
        for (UIView *s in subs) {
            if (![s isKindOfClass:[UILabel class]]) continue;
            NSString *t = Trim(((UILabel *)s).text ?: @"");
            if (t.length > Trim(longest.text ?: @"").length)
                longest = (UILabel *)s;
        }
        if (!text.length) text = Trim(longest.text ?: @"");
        text = Trim(text ?: @"");
        if (!text.length || [text isEqualToString:conv] ||
            IsSystemText(text))
            continue;

        NSString *msgId = model ? ModelString(model,
            @[@"messageId", @"msgId", @"serverId", @"clientId", @"id"]) : nil;
        NSString *sig = [NSString stringWithFormat:@"%@|%@|%@",
            conv, msgId ?: @"", text];
        if ([self.seen containsObject:sig]) continue;
        [self.seen addObject:sig];
        if (self.seen.count > 3000) [self.seen removeAllObjects];

        NSDate *date = model ? ModelDate(model) : nil;
        NSTimeInterval age = date
            ? [[NSDate date] timeIntervalSinceDate:date] : -1;
        if (baselinePass && !(age >= 0 && age <= kRecentWindow)) continue;
        if (age > kStaleWindow) continue;      // scrolled-up history
        if (!NearListBottom(cell)) continue;   // reading old messages

        NSNumber *isSelf = model ? ModelIsSelf(model) : nil;
        if (isSelf) {
            if (isSelf.boolValue) continue;
        } else if (longest) {
            // Own bubbles hug the right edge; peer bubbles are capped
            // well short of it. Misreading a very wide peer bubble as
            // own only misses a draft, never self-triggers.
            CGRect f = [longest convertRect:longest.bounds toView:window];
            if (CGRectGetMaxX(f) > CGRectGetWidth(window.bounds) * 0.84)
                continue;
        }

        NSString *keyword = nil;
        NSDictionary *rule = MatchRule(rules, text, &keyword);
        if (!rule) continue;
        NSString *draft = RenderDraft(rule[@"reply"], keyword, text, conv);
        [hits addObject:@{@"keyword": keyword ?: @"", @"message": text,
                          @"draft": draft}];
    }
    if (!hits.count) return;

    // Copy only the newest hit's draft; log every hit. Never send.
    NSDictionary *newest = hits.lastObject;
    NSString *triggerKey = [NSString stringWithFormat:@"%@|%@",
        conv, newest[@"keyword"]];
    NSTimeInterval now = [NSDate date].timeIntervalSince1970;
    BOOL cooling = [triggerKey isEqualToString:self.lastTriggerKey] &&
                   now - self.lastTriggerAt < kCooldown;
    BOOL pasteboardBusy = [UIPasteboard generalPasteboard].hasImages &&
                          ![UIPasteboard generalPasteboard].hasStrings;
    BOOL copied = NO;
    NSString *note = @"";
    if (cooling) {
        note = @"短时间内重复命中，未重复复制";
    } else if (pasteboardBusy) {
        note = @"剪贴板中有图片，未覆盖（面板里可复制最近草稿）";
    } else {
        [UIPasteboard generalPasteboard].string = newest[@"draft"];
        copied = YES;
    }
    self.lastDraft = newest[@"draft"];
    if (!cooling) {
        self.lastTriggerKey = triggerKey;
        self.lastTriggerAt = now;
    }
    for (NSDictionary *hit in hits) {
        BOOL isNewest = (hit == newest);
        AppendLog(conv, hit[@"keyword"], hit[@"message"], hit[@"draft"],
                  isNewest && copied,
                  isNewest ? note : @"同批命中，仅复制最新一条草稿");
    }
    if (cooling) return;
    NSString *extra = hits.count > 1
        ? [NSString stringWithFormat:@"（另有 %lu 条命中见日志）",
              (unsigned long)(hits.count - 1)] : @"";
    Toast(copied
        ? [NSString stringWithFormat:
              @"命中关键词「%@」，回复草稿已复制，粘贴后请手动发送%@",
              newest[@"keyword"], extra]
        : [NSString stringWithFormat:
              @"命中关键词「%@」，草稿已生成但未复制：%@",
              newest[@"keyword"], note]);
}

@end

#pragma mark - Log panel

@interface DYLiteXuuZReplyLogVC : UIViewController
@property (nonatomic, strong) UITextView *textView;
@end

@implementation DYLiteXuuZReplyLogVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"命中日志";
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.textView = [[UITextView alloc] initWithFrame:self.view.bounds];
    self.textView.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                                     UIViewAutoresizingFlexibleHeight;
    self.textView.editable = NO;
    self.textView.font = [UIFont systemFontOfSize:13];
    self.textView.textContainerInset = UIEdgeInsetsMake(12, 12, 12, 12);
    [self.view addSubview:self.textView];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"清空" style:UIBarButtonItemStylePlain
               target:self action:@selector(clearTapped)];
    [self reload];
}
- (void)reload {
    self.textView.text = FormatLog(LoadLog());
}
- (void)clearTapped {
    if (!LoadLog().count) { Toast(@"日志已经是空的"); return; }
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:@"清空命中日志？"
                         message:@"只删本机记录，不影响规则。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weak = self;
    [a addAction:[UIAlertAction actionWithTitle:@"清空"
        style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *x) {
        SetCfg(kLog, @"");
        DYLPostSettingsChanged(kLog);
        [weak reload];
        Toast(@"命中日志已清空");
    }]];
    [self presentViewController:a animated:YES completion:nil];
}
@end

#pragma mark - Rules panel

@interface DYLiteXuuZReplyPanelVC : UITableViewController
@property (nonatomic, strong) UISwitch *enableSwitch;
@property (nonatomic, strong) UITextView *rulesView;
@property (nonatomic, copy) NSString *loadedRules;
@end

@implementation DYLiteXuuZReplyPanelVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"关键词回复";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"完成" style:UIBarButtonItemStyleDone
               target:self action:@selector(closeTapped)];
    self.loadedRules = Cfg(kRules) ?: @"";
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    if (self.isMovingFromParentViewController ||
        self.isBeingDismissed ||
        self.navigationController.isBeingDismissed)
        [self saveRulesQuietly];
}
- (void)closeTapped {
    [self saveRulesQuietly];
    [self dismissViewControllerAnimated:YES completion:nil];
}
- (void)saveRulesQuietly {
    if (!self.rulesView) return;
    NSString *raw = self.rulesView.text ?: @"";
    if ([raw isEqualToString:self.loadedRules]) return;
    self.loadedRules = raw;
    SetCfg(kRules, raw);
    DYLPostSettingsChanged(kRules);
}
- (NSString *)rulesStatus {
    NSArray<NSNumber *> *bad = nil;
    NSArray *rules = ParseRules(self.rulesView ? self.rulesView.text
                                               : Cfg(kRules), &bad);
    if (!rules.count && !bad.count) return @"尚未配置规则";
    NSMutableString *s = [NSMutableString stringWithFormat:
        @"有效规则 %lu 条", (unsigned long)rules.count];
    if (bad.count) {
        NSMutableArray<NSString *> *nums = [NSMutableArray array];
        for (NSNumber *n in bad) [nums addObject:n.stringValue];
        [s appendFormat:@"；第 %@ 行格式不对，已忽略",
            [nums componentsJoinedByString:@"、"]];
    }
    return s;
}

#pragma mark Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 3; }
- (NSInteger)tableView:(UITableView *)tv
 numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 1 : (section == 1 ? 4 : 3);
}
- (NSString *)tableView:(UITableView *)tv
titleForHeaderInSection:(NSInteger)section {
    return @[@"启用", @"规则", @"命中记录"][section];
}
- (NSString *)tableView:(UITableView *)tv
titleForFooterInSection:(NSInteger)section {
    if (section == 0)
        return @"与自动回复不同：命中后绝不自动发送，只把回复草稿复制到剪贴板并提示，由你粘贴检查后手动发送，避免自动化账号风险。进入会话前的历史消息不会触发。";
    if (section == 1)
        return @"每行一条：关键词=回复。关键词可用 | 写多个备选（如 价格|多少钱=私聊我）；# 开头为注释。回复里可用 {keyword} {message} {conv} 占位符。离开面板自动保存；多条命中时取最长关键词。";
    return @"日志只存在本机，最多保留 200 条。";
}
- (CGFloat)tableView:(UITableView *)tv
heightForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section == 1 && ip.row == 0) return 190;
    return 44;
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSString *reuse = [NSString stringWithFormat:@"%ld-%ld",
        (long)ip.section, (long)ip.row];
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:reuse];
    if (!cell)
        cell = [[UITableViewCell alloc]
            initWithStyle:UITableViewCellStyleValue1
          reuseIdentifier:reuse];
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.accessoryView = nil;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.textColor = [UIColor labelColor];
    cell.detailTextLabel.text = nil;

    if (ip.section == 0) {
        cell.textLabel.text = @"启用关键词回复草稿";
        if (!self.enableSwitch) {
            self.enableSwitch = [[UISwitch alloc] init];
            [self.enableSwitch addTarget:self
                action:@selector(enableChanged:)
                forControlEvents:UIControlEventValueChanged];
        }
        self.enableSwitch.on = ReplyOn();
        cell.accessoryView = self.enableSwitch;
    } else if (ip.section == 1 && ip.row == 0) {
        cell.textLabel.text = nil;
        if (!self.rulesView) {
            self.rulesView = [[UITextView alloc] init];
            self.rulesView.font = [UIFont systemFontOfSize:14];
            self.rulesView.backgroundColor =
                [UIColor secondarySystemBackgroundColor];
            self.rulesView.layer.cornerRadius = 8;
            self.rulesView.text = self.loadedRules;
            self.rulesView.autocorrectionType =
                UITextAutocorrectionTypeNo;
            self.rulesView.autocapitalizationType =
                UITextAutocapitalizationTypeNone;
        }
        if (self.rulesView.superview != cell.contentView) {
            [cell.contentView addSubview:self.rulesView];
            self.rulesView.translatesAutoresizingMaskIntoConstraints = NO;
            [NSLayoutConstraint activateConstraints:@[
                [self.rulesView.topAnchor
                    constraintEqualToAnchor:cell.contentView.topAnchor
                                   constant:6],
                [self.rulesView.bottomAnchor
                    constraintEqualToAnchor:cell.contentView.bottomAnchor
                                   constant:-6],
                [self.rulesView.leadingAnchor
                    constraintEqualToAnchor:cell.contentView.leadingAnchor
                                   constant:16],
                [self.rulesView.trailingAnchor
                    constraintEqualToAnchor:cell.contentView.trailingAnchor
                                   constant:-16],
            ]];
        }
    } else if (ip.section == 1 && ip.row == 1) {
        cell.textLabel.text = [self rulesStatus];
        cell.textLabel.font = [UIFont systemFontOfSize:13];
        cell.textLabel.textColor = [UIColor secondaryLabelColor];
    } else if (ip.section == 1 && ip.row == 2) {
        cell.textLabel.text = @"保存规则";
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    } else if (ip.section == 1 && ip.row == 3) {
        cell.textLabel.text = @"测试匹配（不发送）";
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    } else if (ip.section == 2 && ip.row == 0) {
        cell.textLabel.text = @"查看命中日志";
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu 条",
            (unsigned long)LoadLog().count];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    } else if (ip.section == 2 && ip.row == 1) {
        NSString *draft = [DYLiteXuuZReplyManager shared].lastDraft;
        cell.textLabel.text = @"复制最近一条草稿";
        cell.detailTextLabel.text = draft.length ? Trunc(draft, 18) : @"暂无";
        cell.selectionStyle = draft.length
            ? UITableViewCellSelectionStyleDefault
            : UITableViewCellSelectionStyleNone;
    } else if (ip.section == 2 && ip.row == 2) {
        cell.textLabel.text = @"清空命中日志";
        cell.textLabel.textColor = [UIColor systemRedColor];
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    }
    return cell;
}
- (void)enableChanged:(UISwitch *)sw {
    @try { DYLSetBool(kEnabled, sw.isOn); }
    @catch (__unused NSException *e) {}
    DYLPostSettingsChanged(kEnabled);
    Toast(sw.isOn ? @"关键词回复草稿已启用（命中只复制，不自动发送）"
                  : @"关键词回复草稿已关闭");
}
- (void)tableView:(UITableView *)tv
didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == 1 && ip.row == 2) {
        [self.view endEditing:YES];
        BOOL changed = ![Trim(self.rulesView.text ?: @"")
            isEqualToString:Trim(self.loadedRules ?: @"")];
        [self saveRulesQuietly];
        [tv reloadData];
        Toast([NSString stringWithFormat:@"%@：%@",
            changed ? @"规则已保存" : @"规则无变化", [self rulesStatus]]);
    } else if (ip.section == 1 && ip.row == 3) {
        [self testMatch];
    } else if (ip.section == 2 && ip.row == 0) {
        [self.navigationController pushViewController:
            [[DYLiteXuuZReplyLogVC alloc] init] animated:YES];
    } else if (ip.section == 2 && ip.row == 1) {
        NSString *draft = [DYLiteXuuZReplyManager shared].lastDraft;
        if (draft.length) {
            [UIPasteboard generalPasteboard].string = draft;
            Toast(@"最近草稿已复制，粘贴后请手动发送");
        }
    } else if (ip.section == 2 && ip.row == 2) {
        if (!LoadLog().count) { Toast(@"日志已经是空的"); return; }
        UIAlertController *a = [UIAlertController
            alertControllerWithTitle:@"清空命中日志？"
                             message:@"只删本机记录，不影响规则。"
                      preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"取消"
            style:UIAlertActionStyleCancel handler:nil]];
        __weak typeof(self) weak = self;
        [a addAction:[UIAlertAction actionWithTitle:@"清空"
            style:UIAlertActionStyleDestructive
            handler:^(__unused UIAlertAction *x) {
            SetCfg(kLog, @"");
            DYLPostSettingsChanged(kLog);
            [weak.tableView reloadData];
            Toast(@"命中日志已清空");
        }]];
        [self presentViewController:a animated:YES completion:nil];
    }
}
- (void)testMatch {
    [self saveRulesQuietly];
    NSArray *rules = ParseRules(Cfg(kRules), NULL);
    if (!rules.count) { Toast(@"先写至少一条有效规则再测试"); return; }
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:@"测试匹配"
                         message:@"输入一句假装收到的消息，只预览草稿，不发送、不记日志。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"例如：这个多少钱";
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weak = self;
    [a addAction:[UIAlertAction actionWithTitle:@"匹配"
        style:UIAlertActionStyleDefault
        handler:^(__unused UIAlertAction *x) {
        NSString *text = Trim(a.textFields.firstObject.text ?: @"");
        if (!text.length) return;
        NSString *keyword = nil;
        NSDictionary *rule = MatchRule(rules, text, &keyword);
        if (!rule) { Toast(@"未命中任何关键词"); return; }
        NSString *draft = RenderDraft(rule[@"reply"], keyword, text,
                                      @"(测试)");
        UIAlertController *r = [UIAlertController
            alertControllerWithTitle:
                [NSString stringWithFormat:@"命中「%@」", keyword]
                             message:[NSString stringWithFormat:
                                 @"草稿：%@", draft]
                      preferredStyle:UIAlertControllerStyleAlert];
        [r addAction:[UIAlertAction actionWithTitle:@"好"
            style:UIAlertActionStyleCancel handler:nil]];
        [r addAction:[UIAlertAction actionWithTitle:@"复制草稿"
            style:UIAlertActionStyleDefault
            handler:^(__unused UIAlertAction *y) {
            [UIPasteboard generalPasteboard].string = draft;
            Toast(@"草稿已复制，粘贴后请手动发送");
        }]];
        [weak presentViewController:r animated:YES completion:nil];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}
@end

#pragma mark - Entry points

void DYLiteXuuZReplyInstall(void) {
    [[DYLiteXuuZReplyManager shared] install];
}

void DYLiteXuuZReplyPresentPanel(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top) return;
        if ([top isKindOfClass:[DYLiteXuuZReplyPanelVC class]]) return;
        DYLiteXuuZReplyPanelVC *panel = [[DYLiteXuuZReplyPanelVC alloc]
            initWithStyle:UITableViewStyleInsetGrouped];
        UINavigationController *nav = [[UINavigationController alloc]
            initWithRootViewController:panel];
        [top presentViewController:nav animated:YES completion:nil];
    });
}
