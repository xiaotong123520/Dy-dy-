// DYLiteGapLive.m — 见 DYLiteGapLive.h。轮询扫描，无 hook，无自动参与动作。
#import "DYLiteGapLive.h"
#import "DYLiteCore.h"
#import <UIKit/UIKit.h>
#import <math.h> // fabs

static const NSInteger kDGLTag = 0x44474C31; // "DGL1"

typedef struct {
    BOOL cardInfo, audienceTrend, giftTally, pkDiff, seatCounts;
    BOOL bagFilter, bagResult, drawSchedule, likeCounter, lightboard;
    BOOL pointsChecklist, fansRoster, fansLevelLog, libraryLog;
    BOOL entryDim, panel, danmakuPresets, batchPlan, presets, roomReturn;
} DGLSettings;

static DGLSettings DGLRead(void) {
    DGLSettings s;
    s.cardInfo        = DYLBool(@"gap.live.cardInfo", NO);
    s.audienceTrend   = DYLBool(@"gap.live.audienceTrend", NO);
    s.giftTally       = DYLBool(@"gap.live.giftTally", NO);
    s.pkDiff          = DYLBool(@"gap.live.pkDiff", NO);
    s.seatCounts      = DYLBool(@"gap.live.seatCounts", NO);
    s.bagFilter       = DYLBool(@"gap.live.bagFilter", NO);
    s.bagResult       = DYLBool(@"gap.live.bagResult", NO);
    s.drawSchedule    = DYLBool(@"gap.live.drawSchedule", NO);
    s.likeCounter     = DYLBool(@"gap.live.likeCounter", NO);
    s.lightboard      = DYLBool(@"gap.live.lightboard", NO);
    s.pointsChecklist = DYLBool(@"gap.live.pointsChecklist", NO);
    s.fansRoster      = DYLBool(@"gap.live.fansRoster", NO);
    s.fansLevelLog    = DYLBool(@"gap.live.fansLevelLog", NO);
    s.libraryLog      = DYLBool(@"gap.live.libraryLog", NO);
    s.entryDim        = DYLBool(@"gap.live.entryDim", NO);
    s.panel           = DYLBool(@"gap.live.panel", NO);
    s.danmakuPresets  = DYLBool(@"gap.live.danmakuPresets", NO);
    s.batchPlan       = DYLBool(@"gap.live.batchPlan", NO);
    s.presets         = DYLBool(@"gap.live.presets", NO);
    s.roomReturn      = DYLBool(@"gap.live.roomReturn", NO);
    return s;
}
static BOOL DGLAny(DGLSettings s) {
    return s.cardInfo || s.audienceTrend || s.giftTally || s.pkDiff ||
           s.seatCounts || s.bagFilter || s.bagResult || s.drawSchedule ||
           s.likeCounter || s.lightboard || s.pointsChecklist || s.fansRoster ||
           s.fansLevelLog || s.libraryLog || s.entryDim || s.panel ||
           s.danmakuPresets || s.batchPlan || s.presets || s.roomReturn;
}

// ---------- 小工具 ----------
static BOOL DGLHas(NSString *t, NSString *n) {
    return t.length && n.length &&
        [t rangeOfString:n options:NSCaseInsensitiveSearch].location != NSNotFound;
}
static BOOL DGLHasAny(NSString *t, NSArray<NSString *> *ns) {
    for (NSString *n in ns) if (DGLHas(t, n)) return YES;
    return NO;
}
static NSString *DGLTrim(NSString *t, NSUInteger max) {
    NSString *s = [t stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    return s.length <= max ? s
        : [[s substringToIndex:max] stringByAppendingString:@"…"];
}
static NSArray<NSString *> *DGLList(NSString *key) {
    NSString *raw = DYLString(key);
    if (!raw.length) return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *p in [raw componentsSeparatedByCharactersInSet:
            [NSCharacterSet characterSetWithCharactersInString:@",，;；\n"]]) {
        NSString *s = DGLTrim(p, 200);
        if (s.length && ![out containsObject:s]) [out addObject:s];
    }
    return out;
}
static NSString *DGLStamp(void) {
    static NSDateFormatter *f; static dispatch_once_t once;
    dispatch_once(&once, ^{ f = [NSDateFormatter new];
                            f.dateFormat = @"MM-dd HH:mm"; });
    return [f stringFromDate:[NSDate date]];
}
static NSString *DGLToday(void) {
    static NSDateFormatter *f; static dispatch_once_t once;
    dispatch_once(&once, ^{ f = [NSDateFormatter new];
                            f.dateFormat = @"yyyy-MM-dd"; });
    return [f stringFromDate:[NSDate date]];
}
static BOOL DGLCooldown(NSString *key, NSTimeInterval secs) {
    static NSMutableDictionary *d; static dispatch_once_t once;
    dispatch_once(&once, ^{ d = [NSMutableDictionary dictionary]; });
    @synchronized (d) {
        NSDate *last = d[key];
        if (last && -[last timeIntervalSinceNow] < secs) return NO;
        d[key] = [NSDate date]; return YES;
    }
}
/// 追加一行到台账键（最新在前，限行数）。
static void DGLAppend(NSString *key, NSString *line, NSUInteger cap) {
    NSString *old = DYLString(key) ?: @"";
    if ([old hasPrefix:line]) return;
    NSMutableArray *lines = [[old componentsSeparatedByString:@"\n"] mutableCopy];
    [lines insertObject:line atIndex:0];
    while (lines.count > cap) [lines removeLastObject];
    DYLSetString(key, [lines componentsJoinedByString:@"\n"]);
}
static NSMutableDictionary *DGLJSONDict(NSString *key) {
    NSData *data = [DYLString(key) dataUsingEncoding:NSUTF8StringEncoding];
    id obj = data ? [NSJSONSerialization JSONObjectWithData:data options:0
                                                      error:nil] : nil;
    return [obj isKindOfClass:[NSDictionary class]]
        ? [obj mutableCopy] : [NSMutableDictionary dictionary];
}
static void DGLSaveJSON(NSString *key, NSDictionary *dict) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:dict options:0
                                                     error:nil];
    if (data) DYLSetString(key, [[NSString alloc] initWithData:data
                                   encoding:NSUTF8StringEncoding]);
}
/// 文本中所有数值（支持 万/亿 后缀）。
static NSArray<NSNumber *> *DGLNumbers(NSString *t) {
    static NSRegularExpression *re; static dispatch_once_t once;
    dispatch_once(&once, ^{
        re = [NSRegularExpression regularExpressionWithPattern:
              @"([0-9]+(?:\\.[0-9]+)?)\\s*(万|亿)?" options:0 error:nil]; });
    NSMutableArray *out = [NSMutableArray array];
    for (NSTextCheckingResult *m in
         [re matchesInString:t options:0 range:NSMakeRange(0, t.length)]) {
        double v = [[t substringWithRange:[m rangeAtIndex:1]] doubleValue];
        if ([m rangeAtIndex:2].location != NSNotFound) {
            NSString *u = [t substringWithRange:[m rangeAtIndex:2]];
            v *= [u isEqualToString:@"亿"] ? 1e8 : 1e4;
        }
        [out addObject:@(v)];
    }
    return out;
}
static NSString *DGLFmtNum(double v) {
    if (v >= 1e8) return [NSString stringWithFormat:@"%.2f亿", v / 1e8];
    if (v >= 1e4) return [NSString stringWithFormat:@"%.1f万", v / 1e4];
    return [NSString stringWithFormat:@"%.0f", v];
}

// ---------- 批量清理计划（只计划，不执行） ----------
static NSString *DGLBatchPlanText(void) {
    NSArray *cand = DGLList(@"gap.live.batchCandidates");
    NSSet *exclude = [NSSet setWithArray:DGLList(@"gap.live.batchExclude")];
    NSMutableArray *keep = [NSMutableArray array];
    for (NSString *c in cand) if (![exclude containsObject:c]) [keep addObject:c];
    NSInteger chunk = (NSInteger)MIN(200, MAX(1,
        DYLDouble(@"gap.live.batchChunk", 20)));
    NSInteger batches = keep.count ? (keep.count + chunk - 1) / chunk : 0;
    NSString *type = DYLString(@"gap.live.batchType");
    if (!type.length) type = @"关注";
    NSMutableString *s = [NSMutableString stringWithFormat:
        @"批量清理计划（%@）：候选 %lu，排除 %lu，待处理 %lu，分 %ld 批（每批 %ld）\n",
        type, (unsigned long)cand.count,
        (unsigned long)(cand.count - keep.count),
        (unsigned long)keep.count, (long)batches, (long)chunk];
    for (NSInteger i = 0; i < batches; i++) {
        NSUInteger loc = i * chunk;
        NSUInteger len = MIN((NSUInteger)chunk, keep.count - loc);
        [s appendFormat:@"第%ld批：%@\n", (long)i + 1,
         [[keep subarrayWithRange:NSMakeRange(loc, len)]
          componentsJoinedByString:@"、"]];
    }
    [s appendString:@"仅为本地计划，未执行任何取关/删除，请逐批手动确认。"];
    DYLSetString(@"gap.live.batchPlanStatus", s);
    return s;
}

// ---------- 悬浮入口与面板 ----------
static UIButton *gDGLButton = nil;

static void DGLApplyPreset(NSString *name) {
    NSDictionary *map = @{
        @"数据": @[@"cardInfo", @"audienceTrend", @"giftTally", @"pkDiff",
                   @"seatCounts", @"fansLevelLog", @"libraryLog"],
        @"清爽": @[@"entryDim", @"panel"],
        @"提醒": @[@"bagFilter", @"bagResult", @"drawSchedule",
                   @"lightboard", @"pointsChecklist", @"fansRoster"],
    };
    for (NSString *k in map[name] ?: @[])
        DYLSetBool([@"gap.live." stringByAppendingString:k], YES);
    DYLPostSettingsChanged(@"gap.live.presets");
    DYLToast([NSString stringWithFormat:@"已套用「%@」预设（仅打开对应开关）", name]);
}

@interface DGLPanelTarget : NSObject
@end
@implementation DGLPanelTarget
- (void)openPanel {
    DGLSettings s = DGLRead();
    NSMutableString *body = [NSMutableString string];
    void (^add)(NSString *, NSString *) = ^(NSString *label, NSString *key) {
        NSString *v = DYLString(key);
        if (v.length) [body appendFormat:@"%@：%@\n", label, DGLTrim(v, 300)];
    };
    add(@"最近直播间", @"gap.live.lastRoom");
    add(@"在线趋势", @"gap.live.audienceTrendStatus");
    add(@"PK分差", @"gap.live.pkDiffStatus");
    add(@"席位人数", @"gap.live.seatCountsStatus");
    add(@"点赞增量", @"gap.live.likeCounterStatus");
    add(@"积分清单", @"gap.live.pointsStatus");
    add(@"签到名册", @"gap.live.fansRosterStatus");
    add(@"开奖结果", @"gap.live.bagResultLog");
    if (s.batchPlan) [body appendFormat:@"%@\n", DGLTrim(DGLBatchPlanText(), 500)];
    if (!body.length) body = [@"暂无本地记录。打开对应 gap.live.* 开关后，"
        @"进入直播间即可记录；所有参与动作请手动完成。" mutableCopy];
    UIAlertController *ac = [UIAlertController
        alertControllerWithTitle:@"直播缺口面板（本地）" message:body
        preferredStyle:UIAlertControllerStyleAlert];
    if (s.danmakuPresets) {
        [ac addAction:[UIAlertAction actionWithTitle:@"复制下一条弹幕预设"
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            NSArray *list = DGLList(@"gap.live.danmakuPresetList");
            if (!list.count) { DYLToast(@"未配置 gap.live.danmakuPresetList"); return; }
            NSUInteger i = (NSUInteger)DYLDouble(@"gap.live.danmakuPresetIndex", 0);
            [UIPasteboard generalPasteboard].string = list[i % list.count];
            DYLSetDouble(@"gap.live.danmakuPresetIndex", i + 1);
            DYLToast(@"预设已复制，请粘贴后手动发送");
        }]];
    }
    if (s.batchPlan) {
        [ac addAction:[UIAlertAction actionWithTitle:@"复制批量清理计划"
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [UIPasteboard generalPasteboard].string = DGLBatchPlanText();
            DYLToast(@"计划已复制（未执行清理）");
        }]];
    }
    if (s.presets) {
        for (NSString *name in @[@"数据", @"清爽", @"提醒"]) {
            [ac addAction:[UIAlertAction
                actionWithTitle:[NSString stringWithFormat:@"套用「%@」预设", name]
                style:UIAlertActionStyleDefault
                handler:^(UIAlertAction *a) { DGLApplyPreset(name); }]];
        }
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"清空本模块记录"
        style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        for (NSString *k in @[@"cardInfoLog", @"audienceTrendStatus",
             @"giftTallyData", @"pkDiffStatus", @"seatCountsStatus",
             @"bagFilterLog", @"bagResultLog", @"likeCounterStatus",
             @"pointsStatus", @"fansRosterStatus", @"fansLevelLog",
             @"libraryLogData", @"lastRoom", @"batchPlanStatus"])
            DYLSetString([@"gap.live." stringByAppendingString:k], nil);
        DYLToast(@"已清空");
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"关闭"
        style:UIAlertActionStyleCancel handler:nil]];
    [DYLTopVC() presentViewController:ac animated:YES completion:nil];
}
- (void)pan:(UIPanGestureRecognizer *)g {
    UIView *v = g.view, *win = v.window;
    if (!win) return;
    CGPoint p = [g translationInView:win];
    v.center = CGPointMake(v.center.x + p.x, v.center.y + p.y);
    [g setTranslation:CGPointZero inView:win];
    if (g.state == UIGestureRecognizerStateEnded) { // 贴边
        BOOL left = DYLDouble(@"gap.live.panelEdge", 0) >= 1;
        CGFloat x = left ? 34 : win.bounds.size.width - 34;
        [UIView animateWithDuration:0.2 animations:^{
            v.center = CGPointMake(x, MIN(MAX(v.center.y, 80),
                                          win.bounds.size.height - 80)); }];
    }
}
@end

static DGLPanelTarget *DGLTarget(void) {
    static DGLPanelTarget *t; static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [DGLPanelTarget new]; });
    return t;
}

static void DGLRefreshPanel(UIWindow *win, DGLSettings s) {
    if (!s.panel) { gDGLButton.hidden = YES; return; }
    if (!gDGLButton) {
        gDGLButton = [UIButton buttonWithType:UIButtonTypeSystem];
        gDGLButton.tag = kDGLTag;
        gDGLButton.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
        gDGLButton.layer.cornerRadius = 18;
        [gDGLButton setTitleColor:[UIColor whiteColor]
                         forState:UIControlStateNormal];
        gDGLButton.titleLabel.font = [UIFont systemFontOfSize:13];
        [gDGLButton addTarget:DGLTarget() action:@selector(openPanel)
             forControlEvents:UIControlEventTouchUpInside];
        [gDGLButton addGestureRecognizer:[[UIPanGestureRecognizer alloc]
            initWithTarget:DGLTarget() action:@selector(pan:)]];
    }
    NSString *title = DYLString(@"gap.live.panelTitle");
    [gDGLButton setTitle:title.length ? title : @"直播"
                forState:UIControlStateNormal];
    gDGLButton.alpha = MIN(1.0, MAX(0.3, DYLDouble(@"gap.live.panelOpacity", 0.9)));
    if (gDGLButton.superview != win) {
        gDGLButton.frame = CGRectMake(win.bounds.size.width - 68, 220, 56, 36);
        [win addSubview:gDGLButton];
    }
    gDGLButton.hidden = NO;
    [win bringSubviewToFront:gDGLButton];
}

// ---------- 扫描 ----------
static NSHashTable *DGLDimmed(void) {
    static NSHashTable *t; static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [NSHashTable weakObjectsHashTable]; });
    return t;
}

static void DGLScan(void) {
    DGLSettings s = DGLRead();
    if (!DGLAny(s)) { gDGLButton.hidden = YES; return; }
    UIWindow *win = nil;
    for (UIWindow *w in UIApplication.sharedApplication.windows)
        if (w.isKeyWindow) { win = w; break; }
    if (!win) win = UIApplication.sharedApplication.windows.firstObject;
    if (!win) return;
    DGLRefreshPanel(win, s);
    if (!s.entryDim) { // 恢复被半透明的入口
        for (UIView *v in DGLDimmed().allObjects) v.alpha = 1.0;
        [DGLDimmed() removeAllObjects];
    }
    if (s.batchPlan && DGLCooldown(@"batchPlan", 30)) DGLBatchPlanText();

    // 有界 BFS 收集可见文本与候选视图
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:win];
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    NSMutableArray<NSString *> *seatLines = [NSMutableArray array];
    NSUInteger visited = 0;
    while (queue.count && visited < 1500) {
        UIView *v = queue.firstObject; [queue removeObjectAtIndex:0]; visited++;
        if (v.tag == kDGLTag || v.hidden || v.alpha < 0.05) continue;
        [queue addObjectsFromArray:v.subviews];
        NSString *cls = NSStringFromClass(v.class);
        NSString *text = nil;
        if ([v isKindOfClass:[UILabel class]]) text = ((UILabel *)v).text;
        else if ([v isKindOfClass:[UIButton class]])
            text = ((UIButton *)v).currentTitle;
        if (!text.length) text = v.accessibilityLabel;
        text = DGLTrim(text ?: @"", 120);
        if (text.length) [texts addObject:text];
        if (s.seatCounts && text.length && DGLNumbers(text).count &&
            DGLHasAny(cls, @[@"Seat", @"LinkMic", @"CoHost", @"Audience"]))
            [seatLines addObject:text];
        if (s.entryDim && text.length &&
            DGLHasAny(text, @[@"小黄车", @"购物", @"关注主播", @"送礼物"]) &&
            v.bounds.size.width < 220) {
            if (![DGLDimmed() containsObject:v]) {
                [DGLDimmed() addObject:v]; v.alpha = 0.25;
            }
        }
    }
    NSString *all = [texts componentsJoinedByString:@"\n"];
    BOOL inLive = DGLHasAny(all, @[@"说点什么", @"发弹幕", @"送礼物",
                                   @"在线观众", @"贡献榜", @"直播中"]);

    for (NSString *t in texts) {
        NSArray<NSNumber *> *nums = DGLNumbers(t);
        if (s.cardInfo && DGLHas(t, @"直播中") &&
            DGLCooldown([@"card" stringByAppendingString:t], 600))
            DGLAppend(@"gap.live.cardInfoLog",
                      [NSString stringWithFormat:@"%@ %@", DGLStamp(), t], 30);
        if (s.audienceTrend && nums.count &&
            DGLHasAny(t, @[@"在线", @"人气", @"观看人数"])) {
            double v = nums.firstObject.doubleValue;
            double last = DYLDouble(@"gap.live.audienceLast", -1);
            if (v > 0 && v != last) {
                double mx = MAX(v, DYLDouble(@"gap.live.audienceMax", v));
                double mn = MIN(v, DYLDouble(@"gap.live.audienceMin", v));
                DYLSetDouble(@"gap.live.audienceLast", v);
                DYLSetDouble(@"gap.live.audienceMax", mx);
                DYLSetDouble(@"gap.live.audienceMin", mn);
                DYLSetString(@"gap.live.audienceTrendStatus",
                    [NSString stringWithFormat:@"当前%@ 峰值%@ 谷值%@（%@）",
                     DGLFmtNum(v), DGLFmtNum(mx), DGLFmtNum(mn), DGLStamp()]);
            }
        }
        if (s.giftTally && DGLHasAny(t, @[@"送出", @"送了", @"赠送"]) &&
            DGLCooldown([@"gift" stringByAppendingString:t], 8)) {
            NSMutableDictionary *tally = DGLJSONDict(@"gap.live.giftTallyData");
            tally[t] = @([tally[t] integerValue] + 1);
            DGLSaveJSON(@"gap.live.giftTallyData", tally);
        }
        if (s.pkDiff && nums.count >= 2 &&
            DGLHasAny(t, @[@"PK", @"领先", @"落后"])) {
            double a = nums[0].doubleValue, b = nums[1].doubleValue;
            NSString *st = [NSString stringWithFormat:@"%@ : %@，分差%@（%@）",
                DGLFmtNum(a), DGLFmtNum(b), DGLFmtNum(fabs(a - b)), DGLStamp()];
            if (![st isEqualToString:DYLString(@"gap.live.pkDiffStatus")])
                DYLSetString(@"gap.live.pkDiffStatus", st);
        }
        if (s.bagFilter && DGLHasAny(t, @[@"福袋", @"红包"])) {
            NSArray *kw = DGLList(@"gap.live.bagKeywords");
            BOOL hit = !kw.count || DGLHasAny(t, kw);
            if (hit && DGLCooldown([@"bag" stringByAppendingString:t], 120)) {
                DGLAppend(@"gap.live.bagFilterLog",
                    [NSString stringWithFormat:@"%@ %@", DGLStamp(), t], 30);
                DYLToast([NSString stringWithFormat:
                    @"福袋条件命中：%@（请手动参与）", t]);
            }
        }
        if (s.bagResult &&
            DGLHasAny(t, @[@"中奖", @"未中奖", @"恭喜获得", @"开奖结果"]) &&
            DGLCooldown([@"res" stringByAppendingString:t], 300))
            DGLAppend(@"gap.live.bagResultLog",
                [NSString stringWithFormat:@"%@ [%@] %@", DGLStamp(),
                 DGLHas(t, @"超级") ? @"超级" : @"普通", t], 50);
        if (s.likeCounter && nums.count &&
            DGLHasAny(t, @[@"点赞", @"获赞"]) && !DGLHas(t, @"万赞")) {
            double v = nums.firstObject.doubleValue;
            double last = DYLDouble(@"gap.live.likeLast", -1);
            if (last >= 0 && v > last && v - last < 100000) {
                double total = DYLDouble(@"gap.live.likeTotal", 0) + (v - last);
                DYLSetDouble(@"gap.live.likeTotal", total);
                DYLSetString(@"gap.live.likeCounterStatus",
                    [NSString stringWithFormat:@"本场增量%@（%@）",
                     DGLFmtNum(total), DGLStamp()]);
                if ((NSInteger)(total / 1000) >
                    (NSInteger)((total - (v - last)) / 1000))
                    DYLToast([NSString stringWithFormat:
                        @"点赞增量已达 %@", DGLFmtNum(total)]);
            }
            if (v > 0) DYLSetDouble(@"gap.live.likeLast", v);
        }
        if (s.lightboard && DGLHas(t, @"灯牌") &&
            DGLHasAny(t, @[@"熄灭", @"续", @"到期", @"点亮"]) &&
            DGLCooldown(@"lightboard", 6 * 3600)) {
            DGLAppend(@"gap.live.lightboardLog",
                [NSString stringWithFormat:@"%@ %@", DGLStamp(), t], 30);
            DYLToast([NSString stringWithFormat:@"灯牌提醒：%@（续灯请手动确认）", t]);
        }
        if (s.pointsChecklist &&
            DGLHasAny(t, @[@"积分任务", @"领取积分", @"直播积分"])) {
            BOOL done = DGLHasAny(all, @[@"已领取", @"积分已到账"]);
            DYLSetString(@"gap.live.pointsStatus",
                [NSString stringWithFormat:@"%@ %@：%@",
                 DGLToday(), t, done ? @"已领取" : @"待手动领取"]);
        }
        if (s.fansLevelLog && DGLHasAny(t, @[@"粉丝团", @"灯牌", @"等级"])) {
            static NSRegularExpression *re; static dispatch_once_t once;
            dispatch_once(&once, ^{ re = [NSRegularExpression
                regularExpressionWithPattern:@"[Ll]v\\.?\\s*([0-9]{1,3})"
                options:0 error:nil]; });
            NSTextCheckingResult *m = [re firstMatchInString:t options:0
                range:NSMakeRange(0, t.length)];
            if (m) {
                NSString *lv = [t substringWithRange:[m rangeAtIndex:1]];
                if (![lv isEqualToString:DYLString(@"gap.live.fansLevelLast")]) {
                    DYLSetString(@"gap.live.fansLevelLast", lv);
                    DGLAppend(@"gap.live.fansLevelLog",
                        [NSString stringWithFormat:@"%@ Lv.%@ %@", DGLStamp(), lv, t], 50);
                }
            }
        }
    }

    if (s.seatCounts && seatLines.count) {
        NSString *st = [NSString stringWithFormat:@"%@（%@）",
            [[NSSet setWithArray:seatLines].allObjects
             componentsJoinedByString:@"；"], DGLStamp()];
        DYLSetString(@"gap.live.seatCountsStatus", DGLTrim(st, 300));
    }
    if (s.roomReturn && inLive &&
        DGLCooldown(@"roomReturn", 300)) {
        for (NSString *t in texts)
            if (DGLHasAny(t, @[@"在线", @"直播中"])) {
                DYLSetString(@"gap.live.lastRoom",
                    [NSString stringWithFormat:@"%@ %@", DGLStamp(), t]);
                break;
            }
    }
    if (s.fansRoster) {
        NSArray *roster = DGLList(@"gap.live.fansRosterList");
        NSMutableDictionary *done = DGLJSONDict(@"gap.live.fansRosterDone");
        if (![done[@"_day"] isEqualToString:DGLToday()])
            done = [@{@"_day": DGLToday()} mutableCopy];
        BOOL checkedIn = DGLHasAny(all, @[@"已签到", @"签到成功"]);
        for (NSString *name in roster)
            if (checkedIn && DGLHas(all, name)) done[name] = @YES;
        DGLSaveJSON(@"gap.live.fansRosterDone", done);
        NSMutableArray *pending = [NSMutableArray array];
        for (NSString *name in roster) if (!done[name]) [pending addObject:name];
        DYLSetString(@"gap.live.fansRosterStatus",
            [NSString stringWithFormat:@"%@ 待签：%@",
             DGLToday(), pending.count ? [pending componentsJoinedByString:@"、"]
                                       : @"全部完成"]);
        NSInteger hour = [NSCalendar.currentCalendar
            component:NSCalendarUnitHour fromDate:[NSDate date]];
        if (pending.count && hour >= (NSInteger)DYLDouble(
                @"gap.live.fansCheckinHour", 9) &&
            DGLCooldown([@"roster" stringByAppendingString:DGLToday()], 86400))
            DYLToast([NSString stringWithFormat:@"粉丝团待签到：%@（请手动签到）",
                      [pending componentsJoinedByString:@"、"]]);
    }
    if (s.libraryLog && inLive) {
        NSMutableDictionary *log = DGLJSONDict(@"gap.live.libraryLogData");
        for (NSString *entry in DGLList(@"gap.live.libraryList")) {
            NSString *name = [entry componentsSeparatedByString:@"|"].firstObject;
            if (name.length && DGLHas(all, name) &&
                DGLCooldown([@"lib" stringByAppendingString:name], 1800)) {
                NSMutableDictionary *rec = [log[name] mutableCopy]
                    ?: [NSMutableDictionary dictionary];
                rec[@"count"] = @([rec[@"count"] integerValue] + 1);
                rec[@"last"] = DGLStamp();
                if ([entry containsString:@"|"])
                    rec[@"note"] = [entry componentsSeparatedByString:@"|"].lastObject;
                log[name] = rec;
                DGLSaveJSON(@"gap.live.libraryLogData", log);
                DYLToast([NSString stringWithFormat:@"主播库命中：「%@」", name]);
            }
        }
    }
    if (s.drawSchedule) {
        double warn = MIN(60, MAX(1, DYLDouble(@"gap.live.drawWarnMinutes", 5)));
        NSDateComponents *now = [NSCalendar.currentCalendar
            components:NSCalendarUnitHour | NSCalendarUnitMinute
              fromDate:[NSDate date]];
        NSInteger nowMin = now.hour * 60 + now.minute;
        for (NSString *line in DGLList(@"gap.live.drawScheduleList")) {
            NSArray *parts = [line componentsSeparatedByString:@" "];
            NSArray *hm = [parts.firstObject componentsSeparatedByString:@":"];
            if (hm.count != 2) continue;
            NSInteger target = [hm[0] integerValue] * 60 + [hm[1] integerValue];
            NSInteger diff = target - nowMin;
            if (diff >= 0 && diff <= warn &&
                DGLCooldown([NSString stringWithFormat:@"draw%@%@",
                             DGLToday(), line], 86400))
                DYLToast([NSString stringWithFormat:
                    @"开奖提醒：%@ 将在 %ld 分钟后开奖，请手动回房",
                    line, (long)diff]);
        }
    }
}

void DYLiteGapLiveInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            [NSTimer scheduledTimerWithTimeInterval:2.0 repeats:YES
                block:^(NSTimer *t) { DGLScan(); }];
        });
    });
}
