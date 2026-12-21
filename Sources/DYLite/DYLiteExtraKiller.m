// DYLiteExtraKiller.m — 模块8 DYKiller 清单对照缺失补齐（自写）。
// 扫描启发式 + 原值恢复；见头文件说明。ARC，DYLiteCore API only。
#import "DYLiteExtraKiller.h"
#import "DYLiteCore.h"
#import <AVFoundation/AVFoundation.h>
#import <Photos/Photos.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static NSString *const kP = @"extra.killer.";
static NSString *K(NSString *n) { return [kP stringByAppendingString:n]; }
static BOOL On(NSString *n) { return DYLBool(K(n), NO); }
static double Num(NSString *n) { return DYLDouble(K(n), 0); }
static NSString *Str(NSString *n) { return DYLString(K(n)) ?: @""; }
static NSArray<NSString *> *List(NSString *n) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *s in [Str(n) componentsSeparatedByCharactersInSet:
         [NSCharacterSet characterSetWithCharactersInString:@",，;；\n"]]) {
        NSString *t = [s stringByTrimmingCharactersInSet:
                       NSCharacterSet.whitespaceCharacterSet];
        if (t.length) [out addObject:t];
    }
    return out;
}

// 面板规格：key 后缀 / 标题 / 类型 b=开关 d=数值 s=文本
static NSArray<NSArray<NSString *> *> *Specs(void) {
    return @[
      @[@"commentSurvey",@"移除评论氛围评价卡",@"b"],
      @[@"commentBottomBar",@"评论回复底栏 0关/1隐形/2移除",@"d"],
      @[@"searchClean",@"搜索页净化(历史/猜你想搜/热榜)",@"b"],
      @[@"searchCamera",@"隐藏搜索页相机入口",@"b"],
      @[@"friendRecommend",@"朋友页推荐卡/限时日常净化",@"b"],
      @[@"messageClean",@"消息页互动消息/限时日常净化",@"b"],
      @[@"profileGuide",@"隐藏主页发布引导横幅",@"b"],
      @[@"profileService",@"隐藏主页服务行(历史/全部功能)",@"b"],
      @[@"profileTabs",@"主页隐藏分页名(逗号分隔)",@"s"],
      @[@"playbackAnchors",@"隐藏播放页锚点/话题贴纸",@"b"],
      @[@"anchorTexts",@"额外锚点文案(逗号分隔)",@"s"],
      @[@"playbackBottom",@"隐藏相关搜索/合集等底部栏目",@"b"],
      @[@"doubleColumnAI",@"隐藏双列流 AI 按钮",@"b"],
      @[@"topChannels",@"顶栏隐藏频道名(逗号分隔)",@"s"],
      @[@"topBadge",@"隐藏顶栏红点",@"b"],
      @[@"sideBadge",@"隐藏侧栏红点",@"b"],
      @[@"topBarAlpha",@"顶栏透明度%(0=关)",@"d"],
      @[@"hidePlus",@"底栏拍摄键隐形(仍可点)",@"b"],
      @[@"avatarRing",@"隐藏头像外环装饰",@"b"],
      @[@"chatTopClean",@"聊天顶栏在线/火花净化",@"b"],
      @[@"chatInputClean",@"聊天表情建议/相册入口净化",@"b"],
      @[@"noteTopClean",@"图文详情顶部分段净化",@"b"],
      @[@"detailClean",@"详情页底栏/搜索净化",@"b"],
      @[@"menuHideTexts",@"长按菜单隐藏项文案(逗号分隔)",@"s"],
      @[@"splashSkip",@"开屏广告自动跳过",@"b"],
      @[@"categorySkip",@"特殊卡片类作品自动跳过",@"b"],
      @[@"categoryWords",@"类别词(逗号分隔,空=内置)",@"s"],
      @[@"interactionOffsetY",@"右侧互动列上移pt",@"d"],
      @[@"infoOffsetY",@"昵称/文案上移pt",@"d"],
      @[@"progressOffsetY",@"进度条上移pt",@"d"],
      @[@"nicknameAlpha",@"昵称透明度%(0=关)",@"d"],
      @[@"captionAlpha",@"文案透明度%(0=关)",@"d"],
      @[@"danmakuColor",@"弹幕固定改色",@"b"],
      @[@"danmakuHex",@"弹幕颜色 #RRGGBB",@"s"],
      @[@"danmakuRainbow",@"弹幕彩虹色",@"b"],
      @[@"publishInfo",@"发布时间/地区悬浮行",@"b"],
      @[@"progressTime",@"已播/总时长悬浮标签",@"b"],
      @[@"glassSurfaces",@"评论/分享等面板毛玻璃背板",@"b"],
      @[@"iconStyle",@"互动图标 0关/1描边/2填充",@"d"],
      @[@"plusStyle",@"拍摄键图标 0关/1相机/2加号",@"d"],
      @[@"cardFit",@"视频不裁切(AspectFit)",@"b"],
      @[@"doubleTapComment",@"双击打开评论(可能误赞)",@"b"],
      @[@"longPressCopy",@"长按昵称/文案复制",@"b"],
      @[@"commentCopyStrip",@"复制评论去掉@用户名:",@"b"],
      @[@"speedFloat",@"倍速悬浮按钮",@"b"],
      @[@"speedFloatList",@"倍速档位(逗号分隔)",@"s"],
      @[@"speedFloatAlpha",@"倍速按钮透明度%(0=85)",@"d"],
      @[@"speedSticky",@"倍速持续到下一条",@"b"],
      @[@"stickerSave",@"允许保存表情/评论图",@"b"],
      @[@"saveHaptic",@"保存成功震动",@"b"],
    ];
}
static BOOL AnyOn(void) {
    for (NSArray<NSString *> *s in Specs()) {
        if ([s[2] isEqualToString:@"b"] && On(s[0])) return YES;
        if ([s[2] isEqualToString:@"d"] && Num(s[0]) != 0) return YES;
        if ([s[2] isEqualToString:@"s"] && Str(s[0]).length &&
            ([s[0] isEqualToString:@"profileTabs"] ||
             [s[0] isEqualToString:@"topChannels"] ||
             [s[0] isEqualToString:@"menuHideTexts"])) return YES;
    }
    return NO;
}

#pragma mark - 原值存取 / 恢复

static char kOrig, kTouchedFlag, kGestureFlag, kTapAt;
static NSHashTable<UIView *> *Touched(void) {
    static NSHashTable *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [NSHashTable weakObjectsHashTable]; });
    return t;
}
static NSMutableDictionary *Orig(UIView *v, BOOL create) {
    NSMutableDictionary *d = objc_getAssociatedObject(v, &kOrig);
    if (!d && create) {
        d = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(v, &kOrig, d, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return d;
}
static void Touch(UIView *v) {
    NSMutableDictionary *d = Orig(v, YES);
    if (!d[@"hidden"]) {
        d[@"hidden"] = @(v.hidden);
        d[@"alpha"] = @(v.alpha);
        d[@"transform"] = [NSValue valueWithCGAffineTransform:v.transform];
        if ([v isKindOfClass:[UILabel class]])
            d[@"textColor"] = ((UILabel *)v).textColor ?: [NSNull null];
        if ([v isKindOfClass:[UIImageView class]])
            d[@"image"] = ((UIImageView *)v).image ?: [NSNull null];
    }
    [Touched() addObject:v];
}
static NSHashTable<AVPlayerLayer *> *GravityLayers(void) {
    static NSHashTable *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [NSHashTable weakObjectsHashTable]; });
    return t;
}
static void RestoreAll(void) {
    for (AVPlayerLayer *pl in GravityLayers().allObjects) {
        NSString *g = objc_getAssociatedObject(pl, &kOrig);
        if (g) pl.videoGravity = g;
        objc_setAssociatedObject(pl, &kOrig, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [GravityLayers() removeAllObjects];
    for (UIView *v in Touched().allObjects) {
        NSMutableDictionary *d = Orig(v, NO);
        if (!d) continue;
        v.hidden = [d[@"hidden"] boolValue];
        v.alpha = [d[@"alpha"] doubleValue];
        v.transform = [d[@"transform"] CGAffineTransformValue];
        if ([v isKindOfClass:[UILabel class]] && d[@"textColor"] &&
            d[@"textColor"] != [NSNull null])
            ((UILabel *)v).textColor = d[@"textColor"];
        if ([v isKindOfClass:[UIImageView class]] && d[@"image"])
            ((UIImageView *)v).image =
                d[@"image"] == [NSNull null] ? nil : d[@"image"];
        if (!On(@"glassSurfaces"))
            [[v viewWithTag:0x4B494C01] removeFromSuperview];
        objc_setAssociatedObject(v, &kOrig, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [Touched() removeAllObjects];
}
static void Hide(UIView *v) { if (v) { Touch(v); v.hidden = YES; } }
static void Alpha0(UIView *v) { if (v) { Touch(v); v.alpha = 0; } }

#pragma mark - 视图树工具

static UIWindow *KeyWindow(void) {
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows)
            if (w.isKeyWindow) return w;
    }
    return UIApplication.sharedApplication.windows.firstObject;
}
static NSArray<UIView *> *AllViews(UIWindow *win) {
    NSMutableArray *out = [NSMutableArray array];
    if (!win) return out;
    NSMutableArray<NSArray *> *stack = [NSMutableArray arrayWithObject:@[win, @0]];
    while (stack.count && out.count < 3000) {
        NSArray *it = stack.lastObject; [stack removeLastObject];
        UIView *v = it[0]; NSInteger depth = [it[1] integerValue];
        if (v.tag >= 0x4B494C00 && v.tag <= 0x4B494CFF) continue; // 自有视图
        [out addObject:v];
        if (depth >= 16) continue;
        for (UIView *sub in v.subviews)
            [stack addObject:@[sub, @(depth + 1)]];
    }
    return out;
}
static NSString *Cls(UIView *v) {
    return NSStringFromClass(v.class).lowercaseString;
}
static BOOL ClsHas(UIView *v, NSString *n) { return [Cls(v) containsString:n]; }
static NSString *TextOf(UIView *v) {
    if ([v isKindOfClass:[UILabel class]]) return ((UILabel *)v).text ?: @"";
    if ([v isKindOfClass:[UIButton class]])
        return [(UIButton *)v titleForState:UIControlStateNormal] ?: @"";
    if ([v isKindOfClass:[UITextField class]])
        return ((UITextField *)v).placeholder ?: @"";
    if ([v isKindOfClass:[UITextView class]]) return ((UITextView *)v).text ?: @"";
    return @"";
}
static CGRect FrameW(UIView *v) {
    return v.window ? [v convertRect:v.bounds toView:v.window] : v.frame;
}
/// 找可整行隐藏的祖先（高<=140、宽>屏宽40%），找不到返回自身。
static UIView *RowAncestor(UIView *v, CGFloat screenW) {
    UIView *cur = v;
    for (int i = 0; i < 4 && cur.superview; i++) {
        UIView *p = cur.superview;
        CGRect f = FrameW(p);
        if (f.size.height > 24 && f.size.height <= 140 &&
            f.size.width > screenW * 0.4 && ![p isKindOfClass:[UIWindow class]])
            return p;
        cur = p;
    }
    return v;
}
static BOOL AncestorClsHas(UIView *v, NSArray<NSString *> *needles) {
    UIView *cur = v;
    for (int i = 0; i < 5 && cur; i++, cur = cur.superview)
        for (NSString *n in needles)
            if (ClsHas(cur, n)) return YES;
    return NO;
}
static UIColor *HexColor(NSString *hex, UIColor *fallback) {
    if (hex.length != 7 || ![hex hasPrefix:@"#"]) return fallback;
    unsigned v = 0;
    if (![[NSScanner scannerWithString:[hex substringFromIndex:1]]
            scanHexInt:&v]) return fallback;
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0 alpha:1];
}
static AVPlayer *FindPlayer(NSArray<UIView *> *views) {
    for (UIView *v in views) {
        NSMutableArray<CALayer *> *stack =
            [NSMutableArray arrayWithObject:v.layer];
        int guard = 0;
        while (stack.count && guard++ < 200) {
            CALayer *l = stack.lastObject; [stack removeLastObject];
            if ([l isKindOfClass:[AVPlayerLayer class]] &&
                ((AVPlayerLayer *)l).player)
                return ((AVPlayerLayer *)l).player;
            for (CALayer *sub in l.sublayers) [stack addObject:sub];
        }
    }
    return nil;
}

#pragma mark - 悬浮层（发布时间 / 进度时长 / 倍速按钮）

static UILabel *OverlayLabel(UIWindow *win, NSInteger tag, CGRect frame) {
    UILabel *l = (UILabel *)[win viewWithTag:tag];
    if (!l) {
        l = [[UILabel alloc] initWithFrame:frame];
        l.tag = tag;
        l.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        l.textColor = UIColor.whiteColor;
        l.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.45];
        l.layer.cornerRadius = 8;
        l.layer.masksToBounds = YES;
        l.textAlignment = NSTextAlignmentCenter;
        l.userInteractionEnabled = NO;
        [win addSubview:l];
    }
    [win bringSubviewToFront:l];
    return l;
}
static id CurrentModel(void) {
    UIViewController *vc = DYLTopVC();
    for (int i = 0; i < 6 && vc; i++, vc = vc.parentViewController) {
        for (NSString *k in @[@"awemeModel", @"currentAwemeModel", @"aweme",
                              @"itemModel", @"currentModel"]) {
            id m = DYLGet(vc, k);
            if (m && ![m isKindOfClass:[NSString class]] &&
                ![m isKindOfClass:[NSNumber class]]) return m;
        }
    }
    return nil;
}
static NSString *PublishText(void) {
    id m = CurrentModel();
    if (!m) return nil;
    double t = [DYLGet(m, @"createTime") doubleValue];
    if (t > 1e12) t /= 1000.0;
    NSString *loc = nil;
    for (NSString *k in @[@"ipLocation", @"cityName", @"region", @"location"]) {
        id v = DYLGet(m, k);
        if ([v isKindOfClass:[NSString class]] && [v length]) { loc = v; break; }
    }
    if (t <= 0 && !loc) return nil;
    NSMutableString *s = [NSMutableString string];
    if (t > 0) {
        NSDateFormatter *f = [NSDateFormatter new];
        f.dateFormat = @"yyyy-MM-dd HH:mm";
        [s appendString:[f stringFromDate:
                         [NSDate dateWithTimeIntervalSince1970:t]]];
    }
    if (loc) [s appendFormat:@"%@%@", s.length ? @" · " : @"", loc];
    return s;
}
static NSString *TimeText(AVPlayer *p) {
    if (!p.currentItem) return nil;
    double cur = CMTimeGetSeconds(p.currentTime);
    double dur = CMTimeGetSeconds(p.currentItem.duration);
    if (!isfinite(cur) || !isfinite(dur) || dur <= 0) return nil;
    return [NSString stringWithFormat:@"%02d:%02d / %02d:%02d",
            (int)cur / 60, (int)cur % 60, (int)dur / 60, (int)dur % 60];
}

static double gStickyRate = 0;
static NSInteger gSpeedIdx = 0;
static NSArray<NSNumber *> *SpeedList(void) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *s in List(@"speedFloatList")) {
        double v = s.doubleValue;
        if (v >= 0.25 && v <= 5) [out addObject:@(v)];
    }
    return out.count ? out : @[@1, @1.5, @2, @3];
}

@interface DYKillerHelper : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
@end
@implementation DYKillerHelper
+ (instancetype)shared {
    static DYKillerHelper *h;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ h = [DYKillerHelper new]; });
    return h;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o {
    return YES;
}
- (void)onDoubleTap:(UITapGestureRecognizer *)g {
    if (!On(@"doubleTapComment") || g.state != UIGestureRecognizerStateEnded)
        return;
    UIWindow *win = KeyWindow();
    CGFloat W = win.bounds.size.width, H = win.bounds.size.height;
    for (UIView *v in AllViews(win)) {
        if (![v isKindOfClass:[UIControl class]]) continue;
        NSString *a = v.accessibilityLabel ?: @"";
        CGRect f = FrameW(v);
        if ([a containsString:@"评论"] && f.origin.x > W * 0.75 &&
            f.origin.y > H * 0.35 && f.origin.y < H * 0.9) {
            [(UIControl *)v sendActionsForControlEvents:
                UIControlEventTouchUpInside];
            return;
        }
    }
}
- (void)onLongPress:(UILongPressGestureRecognizer *)g {
    if (!On(@"longPressCopy") || g.state != UIGestureRecognizerStateBegan)
        return;
    NSString *t = TextOf(g.view);
    if (t.length) {
        UIPasteboard.generalPasteboard.string = t;
        DYLToast(@"已复制");
    }
}
- (void)onSpeedTap:(UIButton *)b {
    NSArray<NSNumber *> *list = SpeedList();
    gSpeedIdx = (gSpeedIdx + 1) % (NSInteger)list.count;
    double rate = [list[gSpeedIdx] doubleValue];
    gStickyRate = rate;
    AVPlayer *p = FindPlayer(AllViews(KeyWindow()));
    if (p && p.rate > 0) p.rate = rate;
    [b setTitle:[NSString stringWithFormat:@"%@x",
                 rate == (int)rate ? [NSString stringWithFormat:@"%d", (int)rate]
                                   : [NSString stringWithFormat:@"%.2g", rate]]
       forState:UIControlStateNormal];
}
- (void)onSpeedPan:(UIPanGestureRecognizer *)g {
    UIView *v = g.view;
    CGPoint d = [g translationInView:v.superview];
    v.center = CGPointMake(v.center.x + d.x, v.center.y + d.y);
    [g setTranslation:CGPointZero inView:v.superview];
}
@end

static void UpdateOverlays(UIWindow *win, NSArray<UIView *> *views) {
    CGFloat W = win.bounds.size.width, H = win.bounds.size.height;
    // 发布时间/地区
    UILabel *pub = (UILabel *)[win viewWithTag:0x4B494C02];
    NSString *pt = On(@"publishInfo") ? PublishText() : nil;
    if (pt) {
        pub = OverlayLabel(win, 0x4B494C02, CGRectMake(12, H - 190, 220, 24));
        pub.frame = CGRectMake(12, H - 190,
                               MIN(W - 24, 24 + pt.length * 8.0), 24);
        pub.text = pt;
    } else [pub removeFromSuperview];
    // 进度时长
    UILabel *tm = (UILabel *)[win viewWithTag:0x4B494C03];
    AVPlayer *player = FindPlayer(views);
    NSString *tt = On(@"progressTime") ? TimeText(player) : nil;
    if (tt) {
        tm = OverlayLabel(win, 0x4B494C03, CGRectMake(W - 132, H - 150, 120, 24));
        tm.frame = CGRectMake(W - 132, H - 150, 120, 24);
        tm.text = tt;
    } else [tm removeFromSuperview];
    // 倍速悬浮按钮
    UIButton *btn = (UIButton *)[win viewWithTag:0x4B494C04];
    if (On(@"speedFloat")) {
        if (!btn) {
            btn = [UIButton buttonWithType:UIButtonTypeSystem];
            btn.tag = 0x4B494C04;
            btn.frame = CGRectMake(W - 76, H * 0.45, 56, 36);
            btn.backgroundColor =
                [UIColor.blackColor colorWithAlphaComponent:0.55];
            btn.layer.cornerRadius = 18;
            [btn setTitleColor:UIColor.whiteColor
                      forState:UIControlStateNormal];
            btn.titleLabel.font =
                [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
            [btn setTitle:@"1x" forState:UIControlStateNormal];
            [btn addTarget:[DYKillerHelper shared]
                    action:@selector(onSpeedTap:)
          forControlEvents:UIControlEventTouchUpInside];
            UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc]
                initWithTarget:[DYKillerHelper shared]
                        action:@selector(onSpeedPan:)];
            [btn addGestureRecognizer:pan];
            [win addSubview:btn];
        }
        double a = Num(@"speedFloatAlpha");
        btn.alpha = a > 0 ? MIN(MAX(a, 10), 100) / 100.0 : 0.85;
        [win bringSubviewToFront:btn];
    } else [btn removeFromSuperview];
    // 倍速持续：播放中且档位漂移时重申；tool.speed 在用时不打架
    if (On(@"speedSticky") && player && player.rate > 0 &&
        DYLDouble(@"tool.speed", 0) <= 0) {
        if (gStickyRate <= 0 && fabs(player.rate - 1) > 0.01)
            gStickyRate = player.rate;
        else if (gStickyRate > 0 && fabs(player.rate - gStickyRate) > 0.01)
            player.rate = gStickyRate;
    }
    // 双击评论手势（挂 window 一次，handler 内查开关）
    if (On(@"doubleTapComment") &&
        !objc_getAssociatedObject(win, &kGestureFlag)) {
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
            initWithTarget:[DYKillerHelper shared]
                    action:@selector(onDoubleTap:)];
        tap.numberOfTapsRequired = 2;
        tap.cancelsTouchesInView = NO;
        tap.delegate = [DYKillerHelper shared];
        [win addGestureRecognizer:tap];
        objc_setAssociatedObject(win, &kGestureFlag, @YES,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

#pragma mark - 特殊卡片跳过

static void MaybeSkipCategory(UIWindow *win, NSArray<UIView *> *views) {
    if (!On(@"categorySkip")) return;
    static NSTimeInterval lastSkip = 0;
    static __weak id lastModel = nil;
    if (NSDate.date.timeIntervalSince1970 - lastSkip < 2.5) return;
    id m = CurrentModel();
    if (!m || m == lastModel) return;
    NSArray<NSString *> *words = List(@"categoryWords");
    if (!words.count) words = @[@"商家笔记", @"团购", @"电商", @"小游戏",
        @"小程序", @"热点卡片", @"创作灵感", @"社交卡片", @"兴趣卡片",
        @"音乐卡片", @"文章卡片", @"特殊卡片"];
    NSMutableString *hay = [NSMutableString string];
    for (NSString *k in @[@"descriptionString", @"desc", @"cardTypeName",
                          @"typeName", @"anchorText"]) {
        id v = DYLGet(m, k);
        if ([v isKindOfClass:[NSString class]]) [hay appendFormat:@" %@", v];
    }
    BOOL hit = NO;
    for (NSString *w in words) if ([hay containsString:w]) { hit = YES; break; }
    if (!hit) return;
    // 分页滚动视图翻一页（与自动连播同原理，自写）
    UIScrollView *best = nil;
    for (UIView *v in views) {
        if (![v isKindOfClass:[UIScrollView class]]) continue;
        UIScrollView *s = (UIScrollView *)v;
        if (s.bounds.size.height < 400 ||
            s.contentSize.height < s.bounds.size.height + 10) continue;
        if (!best || (s.pagingEnabled && !best.pagingEnabled)) best = s;
    }
    if (!best) return;
    CGFloat page = best.bounds.size.height;
    CGFloat target = MIN(best.contentOffset.y + page,
                         best.contentSize.height - page);
    if (target <= best.contentOffset.y + 1) return;
    lastModel = m;
    lastSkip = NSDate.date.timeIntervalSince1970;
    [best setContentOffset:CGPointMake(best.contentOffset.x, target)
                  animated:YES];
}

#pragma mark - 扫描应用

static void Scan(void) {
    UIWindow *win = KeyWindow();
    if (!win) return;
    RestoreAll();
    if (!AnyOn()) { UpdateOverlays(win, @[]); return; }
    NSArray<UIView *> *views = AllViews(win);
    CGFloat W = win.bounds.size.width, H = win.bounds.size.height;
    NSString *topCls = NSStringFromClass(DYLTopVC().class).lowercaseString;
    BOOL inSearch = [topCls containsString:@"search"];
    BOOL inMessage = [topCls containsString:@"message"] ||
                     [topCls containsString:@"inbox"];
    BOOL inProfile = [topCls containsString:@"profile"] ||
                     [topCls containsString:@"user"];
    BOOL inChat = [topCls containsString:@"chat"] ||
                  [topCls containsString:@"conversation"];
    BOOL inNote = [topCls containsString:@"note"] ||
                  [topCls containsString:@"article"];
    BOOL inDetail = [topCls containsString:@"detail"];

    NSArray<NSString *> *profileTabs = List(@"profileTabs");
    NSArray<NSString *> *topChannels = List(@"topChannels");
    NSArray<NSString *> *menuHide = List(@"menuHideTexts");
    NSArray<NSString *> *anchorTexts = List(@"anchorTexts");
    NSInteger commentBarMode = (NSInteger)Num(@"commentBottomBar");
    double topAlpha = Num(@"topBarAlpha");
    double nickAlpha = Num(@"nicknameAlpha");
    double capAlpha = Num(@"captionAlpha");
    NSInteger iconStyle = (NSInteger)Num(@"iconStyle");
    NSInteger plusStyle = (NSInteger)Num(@"plusStyle");

    for (UIView *v in views) {
        if (v == win || v.hidden) continue; // 宿主已隐藏的不处理
        NSString *text = TextOf(v);
        NSString *a11y = v.accessibilityLabel ?: @"";
        CGRect f = FrameW(v);
        if (f.size.width <= 0 || f.size.height <= 0) continue;
        BOOL isLabel = [v isKindOfClass:[UILabel class]];

        if (On(@"commentSurvey") &&
            ([text containsString:@"评论氛围"] ||
             [text containsString:@"氛围是否满意"]))
            Hide(RowAncestor(v, W));
        if (commentBarMode > 0 &&
            ([text containsString:@"说点什么"] ||
             [text containsString:@"精彩评论"] ||
             [text isEqualToString:@"写评论"]) && f.origin.y > H * 0.45) {
            UIView *bar = RowAncestor(v, W);
            if (commentBarMode == 1) Alpha0(bar); else Hide(bar);
        }
        if (On(@"searchClean") && inSearch &&
            ([text hasPrefix:@"历史记录"] || [text hasPrefix:@"猜你想搜"] ||
             [text containsString:@"热榜"] || [text hasPrefix:@"热门搜索"]))
            Hide(RowAncestor(v, W));
        if (On(@"searchCamera") && inSearch && f.size.width < 80 &&
            ([a11y containsString:@"相机"] || ClsHas(v, @"camera")))
            Hide(v);
        if (On(@"friendRecommend") &&
            ([text containsString:@"朋友推荐"] ||
             ([text isEqualToString:@"限时日常"] && f.origin.y < 170)))
            Hide(RowAncestor(v, W));
        if (On(@"messageClean") && inMessage &&
            ([text isEqualToString:@"互动消息"] ||
             [text isEqualToString:@"限时日常"]))
            Hide(RowAncestor(v, W));
        if (On(@"profileGuide") &&
            ([text containsString:@"幸福瞬间"] ||
             [text containsString:@"记录美好"]))
            Hide(RowAncestor(v, W));
        if (On(@"profileService") && inProfile &&
            ([text isEqualToString:@"观看历史"] ||
             [text isEqualToString:@"全部功能"]))
            Hide(RowAncestor(v, W));
        if (profileTabs.count && inProfile && isLabel &&
            [profileTabs containsObject:text] &&
            f.origin.y > 140 && f.origin.y < H * 0.75)
            Alpha0(RowAncestor(v, W));
        if (On(@"playbackAnchors") &&
            (ClsHas(v, @"anchor") || ClsHas(v, @"topicsticker") ||
             [text containsString:@"剪映同款"] ||
             [text containsString:@"付费内容"] ||
             [anchorTexts containsObject:text]))
            Hide(f.size.height <= 80 ? v : RowAncestor(v, W));
        if (On(@"playbackBottom") && f.origin.y > H * 0.5 &&
            ([text hasPrefix:@"相关搜索"] || [text hasPrefix:@"相关视频"] ||
             [text hasPrefix:@"大家都在搜"] || [text hasPrefix:@"视频合集"]))
            Hide(RowAncestor(v, W));
        if (On(@"doubleColumnAI") &&
            (ClsHas(v, @"copilot") ||
             ([text isEqualToString:@"AI"] && f.size.width < 80 &&
              f.origin.x > W * 0.65 && f.origin.y > H * 0.45)))
            Hide(v);
        if (topChannels.count && isLabel &&
            [topChannels containsObject:text] && f.origin.y < 180 &&
            f.size.width < 180)
            Alpha0(v);
        if (On(@"topBadge") && ClsHas(v, @"badge") && f.origin.y < 180)
            Hide(v);
        if (On(@"sideBadge") && ClsHas(v, @"badge") && f.origin.x < 80)
            Hide(v);
        if (topAlpha > 0 && topAlpha < 100 && f.origin.y < 130 &&
            f.size.width > W * 0.5 && f.size.height >= 30 &&
            f.size.height <= 130 &&
            (ClsHas(v, @"topbar") || ClsHas(v, @"navigationbar") ||
             ClsHas(v, @"channelbar"))) {
            Touch(v); v.alpha = topAlpha / 100.0;
        }
        BOOL bottomCenter = f.origin.y > H - 120 &&
            fabs(CGRectGetMidX(f) - W / 2) < 60 && f.size.width < 110;
        if (On(@"hidePlus") && bottomCenter &&
            (ClsHas(v, @"publish") || ClsHas(v, @"plus") ||
             [a11y containsString:@"发布"] || [a11y containsString:@"拍摄"]))
            Alpha0(v);
        if (On(@"avatarRing") &&
            (ClsHas(v, @"avatarring") || ClsHas(v, @"avatardecoration") ||
             ClsHas(v, @"ringdecoration")))
            Hide(v);
        if (On(@"chatTopClean") && inChat && f.origin.y < 150 &&
            ([text containsString:@"在线"] || [text containsString:@"火花"] ||
             ClsHas(v, @"online") || ClsHas(v, @"streak")))
            Hide(v);
        if (On(@"chatInputClean") && inChat &&
            (ClsHas(v, @"emojisuggest") || ClsHas(v, @"suggestion") ||
             (([text isEqualToString:@"相册"] ||
               [text isEqualToString:@"照片"]) && f.origin.y > H * 0.5)))
            Hide(RowAncestor(v, W));
        if (On(@"noteTopClean") && inNote &&
            [v isKindOfClass:[UISegmentedControl class]])
            Hide(v);
        if (On(@"detailClean") && inDetail &&
            ((f.origin.y > H - 120 &&
              (ClsHas(v, @"bottombar") || ClsHas(v, @"toolbar"))) ||
             (f.origin.y < 150 && [a11y containsString:@"搜索"] &&
              f.size.width < 80)))
            Hide(v);
        if (menuHide.count && isLabel && [menuHide containsObject:text] &&
            AncestorClsHas(v, @[@"menu", @"panel", @"popover", @"sheet"]))
            Hide(RowAncestor(v, W));
        if (On(@"splashSkip")) {
            if (ClsHas(v, @"splashad") || ClsHas(v, @"launchad")) Hide(v);
            BOOL skipText = [text isEqualToString:@"跳过"] ||
                            [text hasPrefix:@"跳过 "];
            if (skipText && f.origin.y < 220 && f.origin.x > W * 0.55) {
                NSTimeInterval last =
                    [objc_getAssociatedObject(v, &kTapAt) doubleValue];
                if (NSDate.date.timeIntervalSince1970 - last > 5) {
                    objc_setAssociatedObject(
                        v, &kTapAt, @(NSDate.date.timeIntervalSince1970),
                        OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    UIView *cur = v;
                    for (int i = 0; i < 4 && cur; i++, cur = cur.superview)
                        if ([cur isKindOfClass:[UIControl class]]) {
                            [(UIControl *)cur sendActionsForControlEvents:
                                UIControlEventTouchUpInside];
                            break;
                        }
                }
            }
        }
        // 位移 / 透明度
        double off;
        if ((off = Num(@"interactionOffsetY")) != 0 &&
            ClsHas(v, @"interaction") && f.origin.x > W * 0.7 &&
            f.size.height > 180) {
            Touch(v);
            v.transform = CGAffineTransformMakeTranslation(0, -off);
        }
        BOOL isNick = isLabel && ([text hasPrefix:@"@"] ||
                                  ClsHas(v, @"nickname"));
        BOOL isCap = isLabel && (ClsHas(v, @"description") ||
                                 ClsHas(v, @"caption"));
        if ((off = Num(@"infoOffsetY")) != 0 && (isNick || isCap) &&
            f.origin.y > H * 0.55) {
            Touch(v);
            v.transform = CGAffineTransformMakeTranslation(0, -off);
        }
        if ((off = Num(@"progressOffsetY")) != 0 &&
            (ClsHas(v, @"progress") || ClsHas(v, @"slider")) &&
            f.origin.y > H * 0.65 && f.size.height < 50) {
            Touch(v);
            v.transform = CGAffineTransformMakeTranslation(0, -off);
        }
        if (nickAlpha > 0 && nickAlpha < 100 && isNick) {
            Touch(v); v.alpha = nickAlpha / 100.0;
        }
        if (capAlpha > 0 && capAlpha < 100 && isCap) {
            Touch(v); v.alpha = capAlpha / 100.0;
        }
        // 弹幕改色
        if (isLabel && (ClsHas(v, @"danmaku") || ClsHas(v, @"barrage"))) {
            if (On(@"danmakuRainbow")) {
                Touch(v);
                ((UILabel *)v).textColor = [UIColor
                    colorWithHue:(text.hash % 360) / 360.0
                      saturation:0.85 brightness:1 alpha:1];
            } else if (On(@"danmakuColor")) {
                Touch(v);
                ((UILabel *)v).textColor =
                    HexColor(Str(@"danmakuHex"),
                             [UIColor colorWithRed:1 green:0.84 blue:0.04
                                             alpha:1]);
            }
        }
        // 面板毛玻璃背板
        if (On(@"glassSurfaces") && f.size.width > W * 0.8 &&
            f.size.height > 120 &&
            (ClsHas(v, @"commentpanel") || ClsHas(v, @"sharepanel") ||
             ClsHas(v, @"chatinput") || ClsHas(v, @"notedetail") ||
             ClsHas(v, @"listen"))) {
            if (![v viewWithTag:0x4B494C01]) {
                Touch(v);
                UIVisualEffectView *frost = [[UIVisualEffectView alloc]
                    initWithEffect:[UIBlurEffect effectWithStyle:
                                    UIBlurEffectStyleSystemMaterial]];
                frost.tag = 0x4B494C01;
                frost.userInteractionEnabled = NO;
                frost.alpha = 0.85;
                frost.frame = v.bounds;
                frost.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                                         UIViewAutoresizingFlexibleHeight;
                [v insertSubview:frost atIndex:0];
            }
        }
        // 互动图标 / 拍摄键图标（SF Symbol 替换，恢复走 Orig image）
        if (iconStyle > 0 && [v isKindOfClass:[UIControl class]] &&
            f.origin.x > W * 0.78) {
            NSString *sym = nil;
            BOOL filled = iconStyle == 2;
            if ([a11y containsString:@"点赞"])
                sym = filled ? @"heart.fill" : @"heart";
            else if ([a11y containsString:@"评论"])
                sym = filled ? @"message.fill" : @"message";
            else if ([a11y containsString:@"收藏"])
                sym = filled ? @"star.fill" : @"star";
            else if ([a11y containsString:@"分享"])
                sym = filled ? @"arrowshape.turn.up.right.fill"
                             : @"arrowshape.turn.up.right";
            if (sym) {
                for (UIView *sub in v.subviews)
                    if ([sub isKindOfClass:[UIImageView class]]) {
                        Touch(sub);
                        ((UIImageView *)sub).image =
                            [UIImage systemImageNamed:sym];
                        sub.tintColor = UIColor.whiteColor;
                        break;
                    }
            }
        }
        if (plusStyle > 0 && bottomCenter &&
            [v isKindOfClass:[UIControl class]]) {
            for (UIView *sub in v.subviews)
                if ([sub isKindOfClass:[UIImageView class]]) {
                    Touch(sub);
                    ((UIImageView *)sub).image = [UIImage systemImageNamed:
                        plusStyle == 1 ? @"camera.fill" : @"plus.circle.fill"];
                    sub.tintColor = UIColor.whiteColor;
                    break;
                }
        }
        // 长按复制手势（挂一次，handler 查开关）
        if (On(@"longPressCopy") && isLabel && text.length &&
            (isNick || isCap) &&
            !objc_getAssociatedObject(v, &kGestureFlag)) {
            v.userInteractionEnabled = YES;
            UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer
                alloc] initWithTarget:[DYKillerHelper shared]
                               action:@selector(onLongPress:)];
            [v addGestureRecognizer:lp];
            objc_setAssociatedObject(v, &kGestureFlag, @YES,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    // 视频不裁切
    if (On(@"cardFit")) {
        for (UIView *v in views) {
            NSMutableArray<CALayer *> *stack =
                [NSMutableArray arrayWithObject:v.layer];
            int guard = 0;
            while (stack.count && guard++ < 100) {
                CALayer *l = stack.lastObject; [stack removeLastObject];
                if ([l isKindOfClass:[AVPlayerLayer class]]) {
                    AVPlayerLayer *pl = (AVPlayerLayer *)l;
                    if (!objc_getAssociatedObject(pl, &kOrig))
                        objc_setAssociatedObject(pl, &kOrig, pl.videoGravity,
                            OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    pl.videoGravity = AVLayerVideoGravityResizeAspect;
                    [GravityLayers() addObject:pl];
                }
                for (CALayer *sub in l.sublayers) [stack addObject:sub];
            }
        }
    }
    MaybeSkipCategory(win, views);
    UpdateOverlays(win, views);
}

#pragma mark - 复制评论去名（UIPasteboard，未被其它模块占用）

static IMP origPasteboardSetString;
static void HookedSetString(UIPasteboard *self, SEL _cmd, NSString *s) {
    if (On(@"commentCopyStrip") && s.length) {
        NSRegularExpression *re = [NSRegularExpression
            regularExpressionWithPattern:@"^@[^:：\\n]{1,40}[:：]\\s*"
                                 options:0 error:nil];
        s = [re stringByReplacingMatchesInString:s options:0
                                           range:NSMakeRange(0, s.length)
                                    withTemplate:@""];
    }
    ((void (*)(id, SEL, NSString *))origPasteboardSetString)(self, _cmd, s);
}

#pragma mark - 表情 / 评论图保存

static void SaveStickerImage(void) {
    if (!On(@"stickerSave")) { DYLToast(@"先打开「允许保存表情/评论图」"); return; }
    UIWindow *win = KeyWindow();
    UIImageView *best = nil;
    CGFloat bestArea = 0;
    for (UIView *v in AllViews(win)) {
        if (![v isKindOfClass:[UIImageView class]]) continue;
        UIImageView *iv = (UIImageView *)v;
        if (!iv.image) continue;
        BOOL stickerCls = ClsHas(v, @"sticker") || ClsHas(v, @"emoticon") ||
                          ClsHas(v, @"emoji");
        CGRect f = FrameW(v);
        CGFloat area = f.size.width * f.size.height;
        if (stickerCls && area > bestArea) { best = iv; bestArea = area; }
    }
    if (!best) { DYLToast(@"没找到表情图（先打开表情预览）"); return; }
    UIImage *img = best.image;
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly
        handler:^(PHAuthorizationStatus status) {
        if (status != PHAuthorizationStatusAuthorized &&
            status != PHAuthorizationStatusLimited) {
            dispatch_async(dispatch_get_main_queue(),
                           ^{ DYLToast(@"相册权限未授权"); });
            return;
        }
        [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
            [PHAssetCreationRequest creationRequestForAssetFromImage:img];
        } completionHandler:^(BOOL ok, NSError *err) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (ok && On(@"saveHaptic"))
                    [[[UINotificationFeedbackGenerator alloc] init]
                        notificationOccurred:UINotificationFeedbackTypeSuccess];
                DYLToast(ok ? @"已保存到相册" : @"保存失败");
            });
        }];
    }];
}

#pragma mark - 设置面板

@interface DYKillerPanelVC : UIViewController
@end
@implementation DYKillerPanelVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"DYKiller 补齐";
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    for (UIView *sub in self.view.subviews.copy) [sub removeFromSuperview];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                             target:self action:@selector(close)];
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                              UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:scroll];
    CGFloat w = self.view.bounds.size.width, y = 16;
    for (NSArray<NSString *> *s in Specs()) {
        UILabel *label = [[UILabel alloc]
            initWithFrame:CGRectMake(16, y, w - 120, 36)];
        label.text = s[1];
        label.font = [UIFont systemFontOfSize:14];
        label.numberOfLines = 2;
        [scroll addSubview:label];
        if ([s[2] isEqualToString:@"b"]) {
            UISwitch *sw = [[UISwitch alloc]
                initWithFrame:CGRectMake(w - 72, y + 2, 52, 32)];
            sw.on = On(s[0]);
            objc_setAssociatedObject(sw, &kTouchedFlag, s[0],
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [sw addTarget:self action:@selector(toggle:)
         forControlEvents:UIControlEventValueChanged];
            [scroll addSubview:sw];
        } else {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
            b.frame = CGRectMake(w - 110, y, 94, 36);
            b.contentHorizontalAlignment =
                UIControlContentHorizontalAlignmentRight;
            NSString *val = [s[2] isEqualToString:@"d"]
                ? [NSString stringWithFormat:@"%g", Num(s[0])]
                : (Str(s[0]).length ? Str(s[0]) : @"未设置");
            [b setTitle:val forState:UIControlStateNormal];
            objc_setAssociatedObject(b, &kTouchedFlag, s,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [b addTarget:self action:@selector(edit:)
        forControlEvents:UIControlEventTouchUpInside];
            [scroll addSubview:b];
        }
        y += 44;
    }
    UIButton *save = [UIButton buttonWithType:UIButtonTypeSystem];
    save.frame = CGRectMake(16, y + 8, w - 32, 44);
    [save setTitle:@"保存当前表情图到相册" forState:UIControlStateNormal];
    [save addTarget:self action:@selector(saveSticker)
   forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:save];
    scroll.contentSize = CGSizeMake(w, y + 80);
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)saveSticker { SaveStickerImage(); }
- (void)toggle:(UISwitch *)sw {
    NSString *name = objc_getAssociatedObject(sw, &kTouchedFlag);
    DYLSetBool(K(name), sw.isOn);
    DYLPostSettingsChanged(K(name));
    DYLiteExtraKillerRefresh();
}
- (void)edit:(UIButton *)b {
    NSArray<NSString *> *s = objc_getAssociatedObject(b, &kTouchedFlag);
    UIAlertController *ac = [UIAlertController
        alertControllerWithTitle:s[1] message:nil
                  preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = [s[2] isEqualToString:@"d"]
            ? [NSString stringWithFormat:@"%g", Num(s[0])] : Str(s[0]);
        if ([s[2] isEqualToString:@"d"])
            tf.keyboardType = UIKeyboardTypeDecimalPad;
    }];
    __weak typeof(self) weak = self;
    __weak UIAlertController *weakAC = ac;
    [ac addAction:[UIAlertAction actionWithTitle:@"保存"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *val = weakAC.textFields.firstObject.text ?: @"";
        if ([s[2] isEqualToString:@"d"])
            DYLSetDouble(K(s[0]), val.doubleValue);
        else
            DYLSetString(K(s[0]), val.length ? val : nil);
        DYLPostSettingsChanged(K(s[0]));
        DYLiteExtraKillerRefresh();
        [weak viewDidLoad]; // 重建面板刷新显示值
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}
@end

void DYLiteExtraKillerPresentPanel(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top) return;
        UINavigationController *nav = [[UINavigationController alloc]
            initWithRootViewController:[DYKillerPanelVC new]];
        [top presentViewController:nav animated:YES completion:nil];
    });
}

#pragma mark - Install / Refresh

static NSTimer *gTimer;
static BOOL gInstalled = NO;

void DYLiteExtraKillerRefresh(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (AnyOn()) {
            if (!gTimer) {
                gTimer = [NSTimer scheduledTimerWithTimeInterval:1.2
                    repeats:YES block:^(NSTimer *t) { Scan(); }];
            }
            Scan();
        } else {
            [gTimer invalidate]; gTimer = nil;
            RestoreAll();
            UIWindow *win = KeyWindow();
            if (win) UpdateOverlays(win, @[]);
        }
    });
}

void DYLiteExtraKillerInstall(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gInstalled) { DYLiteExtraKillerRefresh(); return; }
        gInstalled = YES;
        DYLHook([UIPasteboard class], @selector(setString:),
                (IMP)HookedSetString, &origPasteboardSetString);
        [[NSNotificationCenter defaultCenter]
            addObserverForName:DYLiteSettingsChangedNotification
                        object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *n) {
                        DYLiteExtraKillerRefresh();
                    }];
        DYLiteExtraKillerRefresh();
    });
}
