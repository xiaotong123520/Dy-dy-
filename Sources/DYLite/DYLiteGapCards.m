// DYLiteGapCards.m — agent 9/10: DYins 工具/卡片/音乐/消息装扮缺口补齐。
// 见 DYLiteGapCards.h 的 32 项对照清单。ARC; DYLiteCore API only;
// 无新 method hook (首胜冲突), 有界视图扫描 + 窗口手势 + 覆盖层。
#import "DYLiteGapCards.h"
#import "DYLiteCore.h"
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIGestureRecognizerSubclass.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>

static NSString *K(NSString *n){return [@"gap.cards." stringByAppendingString:n];}
static BOOL B(NSString *k) { return DYLBool(K(k), NO); }
static double D(NSString *k, double d) { return DYLDouble(K(k), d); }
static NSString *S(NSString *k) { return DYLString(K(k)) ?: @""; }
static void SB(NSString *k, BOOL v) { DYLSetBool(K(k), v); DYLPostSettingsChanged(K(k)); }
static void SD(NSString *k, double v) { DYLSetDouble(K(k), v); DYLPostSettingsChanged(K(k)); }
static void SS(NSString *k, NSString *v) { DYLSetString(K(k), v.length ? v : nil); DYLPostSettingsChanged(K(k)); }

static UIColor *GCColor(NSString *hex, UIColor *fallback) {
    if (hex.length != 7 || ![hex hasPrefix:@"#"]) return fallback;
    unsigned v = 0;
    if (![[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&v])
        return fallback;
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0 alpha:1];
}
static UIWindow *GCWindow(void) {
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows)
            if (w.isKeyWindow) return w;
    }
    return UIApplication.sharedApplication.windows.firstObject;
}
static void GCWalk(UIView *root, NSInteger depth, NSInteger cap,
                   BOOL (^visit)(UIView *, NSInteger)) {
    if (!root) return;
    NSMutableArray *stack = [NSMutableArray arrayWithObject:@[root, @0]];
    NSInteger seen = 0;
    while (stack.count && seen < cap) {
        NSArray *it = stack.lastObject; [stack removeLastObject];
        UIView *v = it[0]; NSInteger d = [it[1] integerValue]; seen++;
        if (!visit(v, d)) continue;
        if (d >= depth) continue;
        for (UIView *sub in v.subviews) [stack addObject:@[sub, @(d + 1)]];
    }
}
static BOOL GCClassHas(UIView *v, NSString *needle) {
    return [NSStringFromClass(v.class).lowercaseString
            containsString:needle.lowercaseString];
}
static NSString *GCLabelText(UIView *v) {
    if ([v isKindOfClass:UILabel.class]) return ((UILabel *)v).text ?: @"";
    if ([v isKindOfClass:UIButton.class])
        return [((UIButton *)v) titleForState:UIControlStateNormal] ?: @"";
    return v.accessibilityLabel ?: @"";
}
// 原值存档/恢复 (alpha/hidden/corner/transform/font)
static char kOrig;
static NSMutableDictionary *GCOrig(UIView *v, BOOL create) {
    NSMutableDictionary *d = objc_getAssociatedObject(v, &kOrig);
    if (!d && create) {
        d = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(v, &kOrig, d, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return d;
}
static void GCSetAlpha(UIView *v, double a) { // a<0 恢复
    NSMutableDictionary *d = GCOrig(v, a >= 0);
    if (a >= 0) { if (!d[@"alpha"]) d[@"alpha"] = @(v.alpha); v.alpha = a; }
    else if (d[@"alpha"]) { v.alpha = [d[@"alpha"] doubleValue]; [d removeObjectForKey:@"alpha"]; }
}
static void GCSetCorner(UIView *v, double r) { // r<0 恢复
    NSMutableDictionary *d = GCOrig(v, r >= 0);
    if (r >= 0) {
        if (!d[@"corner"]) { d[@"corner"] = @(v.layer.cornerRadius); d[@"masks"] = @(v.layer.masksToBounds); }
        v.layer.cornerRadius = r; v.layer.masksToBounds = YES;
    } else if (d[@"corner"]) {
        v.layer.cornerRadius = [d[@"corner"] doubleValue];
        v.layer.masksToBounds = [d[@"masks"] boolValue];
        [d removeObjectForKey:@"corner"]; [d removeObjectForKey:@"masks"];
    }
}
static BOOL GCIsMessagePage(void) {
    UIViewController *vc = DYLTopVC(); if (!vc) return NO;
    NSString *c = NSStringFromClass(vc.class).lowercaseString;
    NSString *t = vc.title ?: @"";
    BOOL chat = [c containsString:@"chat"] || [c containsString:@"conversationdetail"];
    return !chat && ([c containsString:@"message"] || [c containsString:@"inbox"] ||
                     [t containsString:@"消息"] || [t containsString:@"私信"]);
}
static BOOL GCIsChatPage(void) {
    UIViewController *vc = DYLTopVC(); if (!vc) return NO;
    NSString *c = NSStringFromClass(vc.class).lowercaseString;
    return [c containsString:@"chat"] || [c containsString:@"conversation"] ||
           [c containsString:@"imdetail"];
}
static NSDate *GCParseDate(NSString *s) {
    if (!s.length) return nil;
    NSDateFormatter *f = [NSDateFormatter new];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    for (NSString *fmt in @[@"yyyy-MM-dd", @"yyyy/MM/dd", @"yyyy-MM-dd HH:mm"]) {
        f.dateFormat = fmt;
        NSDate *d = [f dateFromString:s];
        if (d) return d;
    }
    return nil;
}
static NSInteger GCDays(NSDate *from, NSDate *to) {
    NSCalendar *cal = NSCalendar.currentCalendar;
    NSDate *a = [cal startOfDayForDate:from], *b = [cal startOfDayForDate:to];
    return [cal components:NSCalendarUnitDay fromDate:a toDate:b options:0].day;
}

#pragma mark - 看板卡片 (1-9)

static NSArray<NSDictionary *> *GCPieces(void) {
    NSMutableArray *out = [NSMutableArray array];
    if (B(@"piece.countdown")) {
        NSDate *d = GCParseDate(S(@"piece.countdownDate"));
        NSString *title = S(@"piece.countdownTitle").length ? S(@"piece.countdownTitle") : @"倒计时";
        NSString *body = d ? [NSString stringWithFormat:@"%@ 天",
                               @(MAX(GCDays(NSDate.date, d), 0))]
                           : @"在卡片工坊填日期";
        [out addObject:@{@"icon": @"hourglass", @"title": title, @"body": body}];
    }
    if (B(@"piece.couple")) {
        NSDate *d = GCParseDate(S(@"piece.coupleDate"));
        NSString *names = S(@"piece.coupleNames").length ? S(@"piece.coupleNames") : @"我们";
        NSString *body = d ? [NSString stringWithFormat:@"第 %@ 天",
                               @(MAX(GCDays(d, NSDate.date), 0) + 1)]
                           : @"在卡片工坊填起始日";
        [out addObject:@{@"icon": @"heart.fill", @"title": names, @"body": body}];
    }
    if (B(@"piece.daily")) {
        NSArray *lines = @[@"慢慢来, 比较快。", @"今天也要好好吃饭。",
                           @"把小事做好, 就是大事。", @"风会吹走烦恼的。",
                           @"先完成, 再完美。", @"记得抬头看看天。",
                           @"一步一步, 也算前进。"];
        NSInteger i = labs(GCDays([NSDate dateWithTimeIntervalSince1970:0], NSDate.date)) % lines.count;
        [out addObject:@{@"icon": @"sun.max.fill", @"title": @"每日一句", @"body": lines[i]}];
    }
    if (B(@"piece.weather")) {
        NSString *w = S(@"piece.weatherText");
        [out addObject:@{@"icon": @"cloud.sun.fill", @"title": @"天气",
                         @"body": w.length ? w : @"在卡片工坊手填天气"}];
    }
    if (B(@"piece.note")) {
        NSString *n = S(@"piece.noteText");
        [out addObject:@{@"icon": @"note.text", @"title": @"便签",
                         @"body": n.length ? n : @"在卡片工坊写便签"}];
    }
    return out;
}

/// 构建看板视图 (消息页覆盖层与卡片工坊预览共用)。flip 时点按翻到背面。
static UIView *GCBuildBoard(CGFloat width, BOOL flipped) {
    NSInteger style = (NSInteger)D(@"board.style", 0); // 0经典 1玻璃 2极简
    double blur = MIN(MAX(D(@"board.blur", 40), 0), 100) / 100.0;
    double tone = MIN(MAX(D(@"board.tone", 50), 0), 100) / 100.0;
    UIView *board = [UIView new];
    board.layer.cornerRadius = 18;
    board.layer.masksToBounds = YES;
    board.accessibilityIdentifier = @"gap.cards.boardView";
    if (style == 1) {
        UIBlurEffect *fx = [UIBlurEffect effectWithStyle:
            tone > 0.5 ? UIBlurEffectStyleSystemMaterialLight
                       : UIBlurEffectStyleSystemMaterialDark];
        UIVisualEffectView *ve = [[UIVisualEffectView alloc] initWithEffect:fx];
        ve.alpha = 0.35 + blur * 0.65;
        ve.frame = board.bounds; ve.autoresizingMask =
            UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [board addSubview:ve];
    } else {
        board.backgroundColor = style == 2
            ? [UIColor.systemBackgroundColor colorWithAlphaComponent:0.92]
            : [UIColor colorWithWhite:tone alpha:0.16 + blur * 0.5];
    }
    UILabel *body = [UILabel new];
    body.numberOfLines = 0;
    body.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    body.textColor = style == 2 ? UIColor.labelColor : UIColor.whiteColor;
    if (flipped) {
        NSString *back = S(@"board.backText");
        body.text = back.length ? back : @"(背面: 在卡片工坊填写)";
        body.textAlignment = NSTextAlignmentCenter;
    } else {
        NSMutableArray *lines = [NSMutableArray array];
        for (NSDictionary *p in GCPieces())
            [lines addObject:[NSString stringWithFormat:@"%@  %@", p[@"title"], p[@"body"]]];
        body.text = lines.count ? [lines componentsJoinedByString:@"\n"]
                                : @"看板已开启, 在卡片工坊添加组件";
    }
    CGFloat pad = 14;
    CGSize fit = [body sizeThatFits:CGSizeMake(width - pad * 2, CGFLOAT_MAX)];
    body.frame = CGRectMake(pad, pad, width - pad * 2, fit.height);
    [board addSubview:body];
    board.frame = CGRectMake(0, 0, width, fit.height + pad * 2);
    return board;
}

#pragma mark - 覆盖层 (看板/头卡/跑马灯/音乐卡/律动/转盘)

static UIView *gBoard, *gHeader, *gMarquee, *gMusicCard, *gViz, *gDisc;
static BOOL gBoardFlipped;
static void GCRemoveOverlay(UIView * __strong *slot) {
    [*slot removeFromSuperview]; *slot = nil;
}
static BOOL GCNowPlaying(void) {
    NSDictionary *info = MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo;
    return [info[MPNowPlayingInfoPropertyPlaybackRate] doubleValue] > 0;
}
static void GCRefreshOverlays(void) {
    UIWindow *win = GCWindow(); if (!win) return;
    CGFloat W = win.bounds.size.width;
    CGFloat top = win.safeAreaInsets.top + 52;
    // 1 看板: 仅消息页
    if (B(@"board") && GCIsMessagePage()) {
        if (!gBoard) {
            gBoard = GCBuildBoard(W - 32, gBoardFlipped);
            CGRect bf = gBoard.frame; bf.origin = CGPointMake(16, top); gBoard.frame = bf;
            gBoard.userInteractionEnabled = B(@"board.flip");
            if (B(@"board.flip"))
                [gBoard addGestureRecognizer:[[UITapGestureRecognizer alloc]
                    initWithTarget:((id (*)(id, SEL))objc_msgSend)(NSClassFromString(@"DYLiteGapCardsHub"), @selector(shared))
                            action:@selector(boardTapped:)]];
            [win addSubview:gBoard];
        }
    } else GCRemoveOverlay(&gBoard);
    // 26 消息头卡
    if (B(@"msgHeader") && GCIsMessagePage()) {
        if (!gHeader) {
            gHeader = [UIView new];
            gHeader.backgroundColor = [UIColor.systemBackgroundColor colorWithAlphaComponent:0.9];
            gHeader.layer.cornerRadius = 14; gHeader.layer.masksToBounds = YES;
            UIImageView *iv = [[UIImageView alloc] initWithImage:
                [UIImage systemImageNamed:S(@"msgHeader.icon").length ? S(@"msgHeader.icon") : @"envelope.fill"]];
            iv.tintColor = UIColor.systemPinkColor;
            iv.frame = CGRectMake(14, 10, 24, 24);
            UILabel *l = [UILabel new];
            l.text = S(@"msgHeader.title").length ? S(@"msgHeader.title") : @"消息";
            l.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
            l.frame = CGRectMake(48, 10, W - 110, 24);
            [gHeader addSubview:iv]; [gHeader addSubview:l];
            gHeader.frame = CGRectMake(16, top + (gBoard ? gBoard.frame.size.height + 10 : 0),
                                       W - 32, 44);
            gHeader.userInteractionEnabled = NO;
            [win addSubview:gHeader];
        }
    } else GCRemoveOverlay(&gHeader);
    // 32 跑马灯: 聊天页顶部
    if (B(@"marquee") && GCIsChatPage() && S(@"marquee.text").length) {
        if (!gMarquee) {
            gMarquee = [UIView new];
            gMarquee.clipsToBounds = YES; gMarquee.userInteractionEnabled = NO;
            gMarquee.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.25];
            UILabel *l = [UILabel new];
            l.text = S(@"marquee.text");
            l.textColor = UIColor.whiteColor;
            l.font = [UIFont systemFontOfSize:13];
            [l sizeToFit];
            l.frame = CGRectMake(W, 3, MAX(l.frame.size.width, W), 18);
            [gMarquee addSubview:l];
            gMarquee.frame = CGRectMake(0, top - 28, W, 24);
            [win addSubview:gMarquee];
            [UIView animateWithDuration:12 delay:0
                options:UIViewAnimationOptionRepeat | UIViewAnimationOptionCurveLinear
                animations:^{ CGRect lf = l.frame; lf.origin.x = -lf.size.width; l.frame = lf; }
                completion:nil];
        }
    } else GCRemoveOverlay(&gMarquee);
    // 22 音乐信息卡 + 21 律动 + 23 转盘
    NSDictionary *np = MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo;
    NSString *title = np[MPMediaItemPropertyTitle];
    if (B(@"musicCard") && title.length) {
        if (!gMusicCard) {
            gMusicCard = [UIView new];
            gMusicCard.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.55];
            gMusicCard.layer.cornerRadius = 14; gMusicCard.layer.masksToBounds = YES;
            UILabel *l = [UILabel new];
            l.tag = 1; l.textColor = UIColor.whiteColor; l.numberOfLines = 2;
            l.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
            l.frame = CGRectMake(12, 8, 176, 36);
            [gMusicCard addSubview:l];
            [gMusicCard addGestureRecognizer:[[UITapGestureRecognizer alloc]
                initWithTarget:((id (*)(id, SEL))objc_msgSend)(NSClassFromString(@"DYLiteGapCardsHub"), @selector(shared))
                        action:@selector(musicCardTapped:)]];
            [win addSubview:gMusicCard];
        }
        double scale = MIN(MAX(D(@"music.scale", 1), 0.6), 1.6);
        double alpha = D(@"music.alpha", 100);
        gMusicCard.alpha = alpha <= 0 ? 1 : MIN(alpha, 100) / 100.0;
        gMusicCard.transform = CGAffineTransformIdentity;
        gMusicCard.frame = CGRectMake(16, win.bounds.size.height - 190, 200, 52);
        gMusicCard.transform = CGAffineTransformMakeScale(scale, scale);
        NSString *artist = np[MPMediaItemPropertyArtist] ?: @"";
        ((UILabel *)[gMusicCard viewWithTag:1]).text =
            artist.length ? [NSString stringWithFormat:@"%@\n%@", title, artist] : title;
    } else GCRemoveOverlay(&gMusicCard);
    if (B(@"musicViz")) {
        if (!gViz) {
            gViz = [UIView new]; gViz.userInteractionEnabled = NO;
            NSInteger style = (NSInteger)D(@"musicViz.style", 0); // 0柱 1点 2线
            for (int i = 0; i < 16; i++) {
                UIView *bar = [UIView new];
                bar.backgroundColor = UIColor.systemPinkColor;
                bar.layer.cornerRadius = style == 1 ? 3 : 2;
                bar.frame = CGRectMake(i * 7, 24, style == 2 ? 6 : 4, 4);
                bar.tag = i + 1;
                [gViz addSubview:bar];
            }
            [win addSubview:gViz];
        }
        NSInteger pos = (NSInteger)D(@"musicViz.pos", 0); // 0左下 1右下 2顶部
        CGFloat y = pos == 2 ? top : win.bounds.size.height - 150;
        CGFloat x = pos == 1 ? W - 128 : 16;
        gViz.frame = CGRectMake(x, y, 112, 30);
        BOOL playing = GCNowPlaying();
        for (UIView *bar in gViz.subviews) {
            [bar.layer removeAllAnimations];
            if (!playing) { CGRect brf = bar.frame; brf.size.height = 4; brf.origin.y = 24; bar.frame = brf; continue; }
            if ([bar.layer animationForKey:@"viz"]) continue;
            CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"bounds.size.height"];
            double h = 8 + (bar.tag * 37 % 20);
            a.fromValue = @4; a.toValue = @(h);
            a.duration = 0.28 + (bar.tag % 5) * 0.07;
            a.autoreverses = YES; a.repeatCount = HUGE_VALF;
            [bar.layer addAnimation:a forKey:@"viz"];
        }
    } else GCRemoveOverlay(&gViz);
    if (B(@"musicDisc")) {
        if (!gDisc) {
            gDisc = [UIView new]; gDisc.userInteractionEnabled = NO;
            gDisc.backgroundColor = UIColor.blackColor;
            gDisc.layer.cornerRadius = 22; gDisc.layer.masksToBounds = YES;
            gDisc.layer.borderWidth = 2;
            gDisc.layer.borderColor = UIColor.systemPinkColor.CGColor;
            UIImageView *iv = [[UIImageView alloc] initWithImage:
                [UIImage systemImageNamed:@"music.note"]];
            iv.tintColor = UIColor.whiteColor;
            iv.frame = CGRectMake(12, 12, 20, 20);
            [gDisc addSubview:iv];
            [win addSubview:gDisc];
        }
        NSInteger pos = (NSInteger)D(@"musicDisc.pos", 0); // 0右下 1左下 2右上
        CGFloat x = pos == 1 ? 16 : W - 60;
        CGFloat y = pos == 2 ? top : win.bounds.size.height - 210;
        gDisc.frame = CGRectMake(x, y, 44, 44);
        if (!GCNowPlaying()) [gDisc.layer removeAllAnimations];
        else if (![gDisc.layer animationForKey:@"spin"]) {
            CABasicAnimation *r = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
            r.fromValue = @0; r.toValue = @(M_PI * 2);
            r.duration = 6; r.repeatCount = HUGE_VALF;
            [gDisc.layer addAnimation:r forKey:@"spin"];
        }
    } else GCRemoveOverlay(&gDisc);
}

#pragma mark - 分页面壁纸 (27)

static NSString *GCWallpaperPath(NSString *which) {
    NSString *dir = [NSSearchPathForDirectoriesInDomains(
        NSDocumentDirectory, NSUserDomainMask, YES).firstObject
        stringByAppendingPathComponent:@"DYLiteGapCards"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir
        withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:
            [NSString stringWithFormat:@"wallpaper-%@.jpg", which]];
}
static void GCRefreshWallpaper(void) {
    UIViewController *vc = DYLTopVC(); if (!vc) return;
    NSString *which = nil;
    if (GCIsMessagePage() && B(@"msgWallpaper")) which = @"msg";
    if (GCIsChatPage() && B(@"chatWallpaper")) which = @"chat";
    UIView *old = [vc.view viewWithTag:0x47435057];
    if (!which) { [old removeFromSuperview]; return; }
    UIImage *img = [UIImage imageWithContentsOfFile:GCWallpaperPath(which)];
    if (!img) { [old removeFromSuperview]; return; }
    if (old) return; // 已铺
    UIImageView *iv = [[UIImageView alloc] initWithImage:img];
    iv.tag = 0x47435057;
    iv.contentMode = UIViewContentModeScaleAspectFill;
    iv.clipsToBounds = YES; iv.userInteractionEnabled = NO;
    iv.frame = vc.view.bounds;
    iv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    double blur = MIN(MAX(D(@"wallpaper.blur", 30), 0), 100) / 100.0;
    UIVisualEffectView *ve = [[UIVisualEffectView alloc] initWithEffect:
        [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
    ve.alpha = blur; ve.frame = iv.bounds;
    ve.autoresizingMask = iv.autoresizingMask;
    [iv addSubview:ve];
    [vc.view insertSubview:iv atIndex:0];
}

#pragma mark - 扫描应用 (10/11/12/20/28/29/30/31)

static void GCScanApply(void) {
    UIWindow *win = GCWindow(); if (!win) return;
    BOOL msg = GCIsMessagePage(), chat = GCIsChatPage();
    BOOL rail = B(@"railSeparate") && msg;
    NSInteger listStyle = (NSInteger)D(@"listStyle", 0);
    BOOL channel = B(@"channelCard");
    double fontScale = D(@"fontScale", 1);
    NSString *fontName = S(@"fontName");
    BOOL fontOn = fabs(fontScale - 1) > 0.01 || fontName.length;
    double bubbleR = D(@"bubble.radius", 0);
    double gravity = D(@"bubble.gravity", 0); // -20..20 pt 横移
    NSInteger avatarShape = (NSInteger)D(@"avatarShape", 0);
    double shareR = D(@"shareCard.radius", 0);
    BOOL shareGlass = B(@"shareCard.glass");
    NSDictionary<NSString *, NSNumber *> *entryModes = @{
        @"日常": @((NSInteger)D(@"entry.daily", 0)),
        @"互动消息": @((NSInteger)D(@"entry.interact", 0)),
        @"加号": @((NSInteger)D(@"entry.plus", 0)),
        @"搜索": @((NSInteger)D(@"entry.search", 0)),
        @"侧边栏": @((NSInteger)D(@"entry.sidebar", 0)),
        @"槽位": @((NSInteger)D(@"entry.slot", 0)),
    };
    GCWalk(win, 14, 2500, ^BOOL(UIView *v, NSInteger depth) {
        if (v == gBoard || v == gHeader || v == gMusicCard || v == gViz ||
            v == gDisc || v == gMarquee) return NO;
        NSString *cls = NSStringFromClass(v.class).lowercaseString;
        // 20 字体
        if ([v isKindOfClass:UILabel.class]) {
            UILabel *l = (UILabel *)v;
            NSMutableDictionary *d = GCOrig(v, fontOn);
            if (fontOn) {
                if (!d[@"font"]) d[@"font"] = l.font;
                UIFont *base = d[@"font"];
                double sz = base.pointSize * MIN(MAX(fontScale, 0.7), 1.6);
                UIFont *f = fontName.length ? [UIFont fontWithName:fontName size:sz] : nil;
                l.font = f ?: [base fontWithSize:sz];
            } else if (d[@"font"]) {
                l.font = d[@"font"]; [d removeObjectForKey:@"font"];
            }
        }
        // 10/12 消息列表卡片化: 列表 cell 圆角+内缩感
        if (msg && ([cls containsString:@"cell"] || [v isKindOfClass:UITableViewCell.class] ||
                    [v isKindOfClass:UICollectionViewCell.class])) {
            if (rail || listStyle == 1) GCSetCorner(v, 14);
            else if (listStyle == 2) { GCSetCorner(v, 0); }
            else GCSetCorner(v, -1);
        }
        // 11 频道卡片玻璃: 顶栏频道 pill
        if ([cls containsString:@"channel"] || [cls containsString:@"tabitem"] ||
            [cls containsString:@"segment"]) {
            if (channel) {
                GCSetCorner(v, v.bounds.size.height / 2);
                NSMutableDictionary *d = GCOrig(v, YES);
                if (!d[@"bg"]) d[@"bg"] = v.backgroundColor ?: NSNull.null;
                double b = MIN(MAX(D(@"channelBlur", 40), 0), 100) / 100.0;
                v.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.08 + b * 0.25];
            } else {
                GCSetCorner(v, -1);
                NSMutableDictionary *d = GCOrig(v, NO);
                if (d[@"bg"]) {
                    v.backgroundColor = d[@"bg"] == NSNull.null ? nil : d[@"bg"];
                    [d removeObjectForKey:@"bg"];
                }
            }
        }
        // 31 消息页入口模式 (按可见文案命中整行容器)
        if (msg && depth >= 2) {
            NSString *text = GCLabelText(v);
            for (NSString *key in entryModes) {
                if (![text containsString:key]) continue;
                NSInteger mode = entryModes[key].integerValue;
                UIView *row = v.superview ?: v;
                GCSetAlpha(row, mode == 1 ? 0 : mode == 2 ? 0.35 : -1);
                break;
            }
        }
        // 28 气泡圆角/重力, 29 头像形状 (聊天页)
        if (chat && [cls containsString:@"bubble"]) {
            GCSetCorner(v, bubbleR > 0 ? MIN(bubbleR, 30) : -1);
            NSMutableDictionary *d = GCOrig(v, gravity != 0);
            if (gravity != 0) {
                if (!d[@"transform"]) d[@"transform"] = [NSValue valueWithCGAffineTransform:v.transform];
                v.transform = CGAffineTransformMakeTranslation(
                    MIN(MAX(gravity, -20), 20), 0);
            } else if (d[@"transform"]) {
                v.transform = [d[@"transform"] CGAffineTransformValue];
                [d removeObjectForKey:@"transform"];
            }
        }
        if (chat && [v isKindOfClass:UIImageView.class] &&
            ([cls containsString:@"avatar"] || v.bounds.size.width <= 56) &&
            v.bounds.size.width > 20 &&
            fabs(v.bounds.size.width - v.bounds.size.height) < 4) {
            double r = avatarShape == 1 ? v.bounds.size.width / 2
                     : avatarShape == 2 ? 10 : avatarShape == 3 ? 0 : -1;
            GCSetCorner(v, r);
        }
        // 30 分享卡片玻璃/圆角
        if ([cls containsString:@"share"] && ([cls containsString:@"card"] ||
            [cls containsString:@"panel"] || [cls containsString:@"sheet"])) {
            GCSetCorner(v, shareR > 0 ? MIN(shareR, 36) : -1);
            if (shareGlass) {
                NSMutableDictionary *d = GCOrig(v, YES);
                if (!d[@"sbg"]) d[@"sbg"] = v.backgroundColor ?: NSNull.null;
                v.backgroundColor = [UIColor.systemBackgroundColor colorWithAlphaComponent:0.75];
            } else {
                NSMutableDictionary *d = GCOrig(v, NO);
                if (d[@"sbg"]) {
                    v.backgroundColor = d[@"sbg"] == NSNull.null ? nil : d[@"sbg"];
                    [d removeObjectForKey:@"sbg"];
                }
            }
        }
        return YES;
    });
}

#pragma mark - 触摸可视化 (17/18) + 分区双击 (19)

@interface DYLiteGapCardsTouchRecognizer : UIGestureRecognizer
@property (nonatomic, strong) NSMutableDictionary<NSValue *, UIView *> *marks;
@end
@implementation DYLiteGapCardsTouchRecognizer
- (instancetype)init {
    if ((self = [super init])) {
        _marks = [NSMutableDictionary dictionary];
        self.cancelsTouchesInView = NO;
        self.delaysTouchesBegan = NO;
        self.delaysTouchesEnded = NO;
    }
    return self;
}
- (void)show:(UITouch *)t {
    UIWindow *win = GCWindow(); if (!win) return;
    NSValue *key = [NSValue valueWithPointer:(__bridge void *)t];
    UIView *mark = self.marks[key];
    if (!mark) {
        mark = [UIView new]; mark.userInteractionEnabled = NO;
        NSString *sym = S(@"touchVizSymbol");
        UIColor *color = GCColor(S(@"touchVizColor"), UIColor.systemPinkColor);
        if (sym.length && [UIImage systemImageNamed:sym]) {
            UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:sym]];
            iv.tintColor = color; iv.frame = CGRectMake(0, 0, 36, 36);
            [mark addSubview:iv];
        } else {
            mark.backgroundColor = [color colorWithAlphaComponent:0.35];
            mark.layer.cornerRadius = 18;
            mark.layer.borderWidth = 2; mark.layer.borderColor = color.CGColor;
        }
        mark.frame = CGRectMake(0, 0, 36, 36);
        [win addSubview:mark];
        self.marks[key] = mark;
    }
    mark.center = [t locationInView:win];
}
- (void)hide:(UITouch *)t {
    NSValue *key = [NSValue valueWithPointer:(__bridge void *)t];
    UIView *mark = self.marks[key];
    [self.marks removeObjectForKey:key];
    [UIView animateWithDuration:0.25 animations:^{ mark.alpha = 0; }
                     completion:^(BOOL f) { [mark removeFromSuperview]; }];
}
- (void)touchesBegan:(NSSet<UITouch *> *)ts withEvent:(UIEvent *)e {
    for (UITouch *t in ts) [self show:t];
    self.state = UIGestureRecognizerStateBegan;
}
- (void)touchesMoved:(NSSet<UITouch *> *)ts withEvent:(UIEvent *)e {
    for (UITouch *t in ts) [self show:t];
    self.state = UIGestureRecognizerStateChanged;
}
- (void)touchesEnded:(NSSet<UITouch *> *)ts withEvent:(UIEvent *)e {
    for (UITouch *t in ts) [self hide:t];
    self.state = UIGestureRecognizerStateEnded;
}
- (void)touchesCancelled:(NSSet<UITouch *> *)ts withEvent:(UIEvent *)e {
    for (UITouch *t in ts) [self hide:t];
    self.state = UIGestureRecognizerStateCancelled;
}
- (void)reset { [super reset]; }
@end

static void GCZoneAction(NSString *action) {
    if (!action.length || [action isEqualToString:@"none"]) return;
    if ([action isEqualToString:@"panel"]) DYLiteGapCardsPresentPanel();
    else if ([action isEqualToString:@"studio"]) DYLiteGapCardsPresentCardStudio();
    else if ([action isEqualToString:@"toolbox"]) DYLiteGapCardsPresentToolbox();
    else if ([action isEqualToString:@"voice"]) DYLiteGapCardsPresentVoiceChanger();
    else if ([action isEqualToString:@"board"]) { SB(@"board", !B(@"board")); }
    else if ([action isEqualToString:@"music"]) {
        void (*toggle)(void) = (void (*)(void))dlsym(RTLD_DEFAULT, "DYLiteMusicTogglePlayback");
        if (toggle) toggle(); else DYLToast(@"音乐模块未就绪");
    } else DYLToast([NSString stringWithFormat:@"未知分区动作: %@", action]);
}

#pragma mark - Hub (定时扫描/通知/手势装卸)

static BOOL GCAnyOn(void) {
    for (NSString *k in @[@"board", @"railSeparate", @"channelCard", @"touchViz",
                          @"zoneTap", @"musicViz", @"musicCard", @"musicDisc",
                          @"msgHeader", @"msgWallpaper", @"chatWallpaper",
                          @"shareCard.glass", @"marquee"])
        if (B(k)) return YES;
    if ((NSInteger)D(@"listStyle", 0) != 0) return YES;
    if (fabs(D(@"fontScale", 1) - 1) > 0.01 || S(@"fontName").length) return YES;
    if (D(@"bubble.radius", 0) > 0 || D(@"bubble.gravity", 0) != 0) return YES;
    if ((NSInteger)D(@"avatarShape", 0) != 0) return YES;
    if (D(@"shareCard.radius", 0) > 0) return YES;
    for (NSString *k in @[@"entry.daily", @"entry.interact", @"entry.plus",
                          @"entry.search", @"entry.sidebar", @"entry.slot"])
        if ((NSInteger)D(k, 0) != 0) return YES;
    return NO;
}

@interface DYLiteGapCardsHub : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, strong) DYLiteGapCardsTouchRecognizer *touchRec;
@property (nonatomic, strong) UITapGestureRecognizer *zoneRec;
+ (instancetype)shared;
- (void)refresh;
@end
@implementation DYLiteGapCardsHub
+ (instancetype)shared {
    static DYLiteGapCardsHub *hub;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ hub = [DYLiteGapCardsHub new]; });
    return hub;
}
- (void)boardTapped:(UITapGestureRecognizer *)g {
    gBoardFlipped = !gBoardFlipped;
    UIView *old = gBoard; gBoard = nil;
    [UIView transitionWithView:old duration:0.35
        options:UIViewAnimationOptionTransitionFlipFromRight
        animations:^{ GCRefreshOverlays(); }
        completion:^(BOOL f) { [old removeFromSuperview]; }];
}
- (void)musicCardTapped:(UITapGestureRecognizer *)g { GCZoneAction(@"music"); }
- (void)zoneTapped:(UITapGestureRecognizer *)g {
    UIWindow *win = GCWindow(); if (!win) return;
    CGPoint p = [g locationInView:win];
    CGFloat W = win.bounds.size.width, H = win.bounds.size.height;
    NSString *zone;
    if (fabs(p.x - W / 2) < W * 0.18 && fabs(p.y - H / 2) < H * 0.18) zone = @"C";
    else zone = [NSString stringWithFormat:@"%@%@",
                 p.y < H / 2 ? @"T" : @"B", p.x < W / 2 ? @"L" : @"R"];
    // actions 格式 "TL=panel,TR=toolbox,BL=board,BR=music,C=studio"
    for (NSString *pair in [S(@"zoneTap.actions") componentsSeparatedByString:@","]) {
        NSArray *kv = [pair componentsSeparatedByString:@"="];
        if (kv.count == 2 && [kv[0] isEqualToString:zone]) {
            GCZoneAction([kv[1] stringByTrimmingCharactersInSet:
                          NSCharacterSet.whitespaceCharacterSet]);
            return;
        }
    }
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o {
    return YES;
}
- (void)syncGestures {
    UIWindow *win = GCWindow(); if (!win) return;
    if (B(@"touchViz") && !self.touchRec) {
        self.touchRec = [DYLiteGapCardsTouchRecognizer new];
        self.touchRec.delegate = self;
        [win addGestureRecognizer:self.touchRec];
    } else if (!B(@"touchViz") && self.touchRec) {
        [win removeGestureRecognizer:self.touchRec]; self.touchRec = nil;
    }
    if (B(@"zoneTap") && !self.zoneRec) {
        self.zoneRec = [[UITapGestureRecognizer alloc] initWithTarget:self
                                                               action:@selector(zoneTapped:)];
        self.zoneRec.numberOfTapsRequired = 2;
        self.zoneRec.cancelsTouchesInView = NO;
        self.zoneRec.delegate = self;
        [win addGestureRecognizer:self.zoneRec];
    } else if (!B(@"zoneTap") && self.zoneRec) {
        [win removeGestureRecognizer:self.zoneRec]; self.zoneRec = nil;
    }
}
- (void)refresh {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; });
        return;
    }
    BOOL any = GCAnyOn();
    if (any && !self.timer)
        self.timer = [NSTimer scheduledTimerWithTimeInterval:1.2 target:self
            selector:@selector(tick) userInfo:nil repeats:YES];
    if (!any && self.timer) { [self.timer invalidate]; self.timer = nil; }
    [self syncGestures];
    if (!B(@"board")) { GCRemoveOverlay(&gBoard); gBoardFlipped = NO; }
    else if (gBoard) { GCRemoveOverlay(&gBoard); } // 重建以反映新配置
    GCRemoveOverlay(&gHeader); GCRemoveOverlay(&gMarquee);
    GCRefreshOverlays();
    GCRefreshWallpaper();
    GCScanApply();
}
- (void)tick {
    GCRefreshOverlays();
    GCRefreshWallpaper();
    GCScanApply();
}
@end

void DYLiteGapCardsRefresh(void) { [[DYLiteGapCardsHub shared] refresh]; }
void DYLiteGapCardsInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [[NSNotificationCenter defaultCenter] addObserverForName:
            DYLiteSettingsChangedNotification object:nil
            queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *n) {
                NSString *key = n.userInfo[@"key"];
                if (!key || [key hasPrefix:@"gap.cards."])
                    DYLiteGapCardsRefresh();
            }];
    });
    DYLiteGapCardsRefresh();
}

#pragma mark - 变声 (24/25, 本地录制/试听/分享, 手动发送)

@interface DYLiteGapCardsVoiceVC : UITableViewController
@property (nonatomic, strong) AVAudioRecorder *recorder;
@property (nonatomic, strong) AVAudioEngine *engine;
@property (nonatomic, strong) AVAudioPlayerNode *player;
@property (nonatomic, strong) AVAudioUnitTimePitch *pitchUnit;
@property (nonatomic, strong) NSURL *currentURL;
@end
@implementation DYLiteGapCardsVoiceVC
- (NSString *)voiceDir {
    NSString *dir = [NSSearchPathForDirectoriesInDomains(
        NSDocumentDirectory, NSUserDomainMask, YES).firstObject
        stringByAppendingPathComponent:@"DYLiteGapCards/Voice"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir
        withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}
- (NSMutableArray<NSString *> *)saved {
    NSData *d = [S(@"voice.saved") dataUsingEncoding:NSUTF8StringEncoding];
    id arr = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
    return [arr isKindOfClass:NSArray.class] ? [arr mutableCopy]
                                             : [NSMutableArray array];
}
- (void)saveList:(NSArray *)list {
    NSData *d = [NSJSONSerialization dataWithJSONObject:list options:0 error:nil];
    SS(@"voice.saved", [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding]);
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"本地变声";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(close)];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (NSArray *)rows {
    return @[@"开始/停止录音", @"变声试听当前录音", @"预设: 原声",
             @"预设: 萌系 (音调+600)", @"预设: 低沉 (音调-500)",
             @"预设: 快速 (速率1.4)", @"预设: 慢速 (速率0.7)",
             @"保存当前录音到列表", @"分享当前录音 (手动发送)"];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 2; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    return s == 0 ? (NSInteger)[self rows].count : (NSInteger)[self saved].count;
}
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    return s == 0 ? [NSString stringWithFormat:@"音调 %.0f 音分 / 速率 %.2f (gap.cards.voice.pitch/rate)",
                     D(@"voice.pitch", 0), D(@"voice.rate", 1) > 0 ? D(@"voice.rate", 1) : 1]
                  : @"已保存音频 (点按试听, 左滑删除)";
}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"c"];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                                       reuseIdentifier:@"c"];
    c.textLabel.text = ip.section == 0 ? [self rows][ip.row] : [self saved][ip.row];
    c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return c;
}
- (void)toggleRecord {
    if (self.recorder.isRecording) {
        [self.recorder stop];
        self.currentURL = self.recorder.url;
        DYLToast(@"录音完成, 可变声试听");
        return;
    }
    AVAudioSession *session = AVAudioSession.sharedInstance;
    [session requestRecordPermission:^(BOOL granted) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!granted) { DYLToast(@"未获得麦克风权限"); return; }
            [session setCategory:AVAudioSessionCategoryPlayAndRecord
                     withOptions:AVAudioSessionCategoryOptionDefaultToSpeaker error:nil];
            [session setActive:YES error:nil];
            NSString *name = [NSString stringWithFormat:@"voice-%@.m4a",
                @((NSInteger)NSDate.date.timeIntervalSince1970)];
            NSURL *url = [NSURL fileURLWithPath:
                [NSTemporaryDirectory() stringByAppendingPathComponent:name]];
            NSDictionary *settings = @{
                AVFormatIDKey: @(kAudioFormatMPEG4AAC),
                AVSampleRateKey: @44100, AVNumberOfChannelsKey: @1};
            NSError *err = nil;
            self.recorder = [[AVAudioRecorder alloc] initWithURL:url
                                                        settings:settings error:&err];
            if (err || ![self.recorder record]) DYLToast(@"录音启动失败");
            else DYLToast(@"录音中, 再点一次停止");
        });
    }];
}
- (void)playURL:(NSURL *)url {
    if (!url) { DYLToast(@"先录一段或选择已保存音频"); return; }
    NSError *err = nil;
    AVAudioFile *file = [[AVAudioFile alloc] initForReading:url error:&err];
    if (!file) { DYLToast(@"音频读取失败"); return; }
    [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback error:nil];
    [AVAudioSession.sharedInstance setActive:YES error:nil];
    self.engine = [AVAudioEngine new];
    self.player = [AVAudioPlayerNode new];
    self.pitchUnit = [AVAudioUnitTimePitch new];
    self.pitchUnit.pitch = MIN(MAX(D(@"voice.pitch", 0), -2400), 2400);
    double rate = D(@"voice.rate", 1);
    self.pitchUnit.rate = rate > 0 ? MIN(MAX(rate, 0.25), 4) : 1;
    [self.engine attachNode:self.player];
    [self.engine attachNode:self.pitchUnit];
    [self.engine connect:self.player to:self.pitchUnit format:file.processingFormat];
    [self.engine connect:self.pitchUnit to:self.engine.mainMixerNode
                  format:file.processingFormat];
    if (![self.engine startAndReturnError:&err]) { DYLToast(@"播放引擎启动失败"); return; }
    [self.player scheduleFile:file atTime:nil completionHandler:nil];
    [self.player play];
}
- (void)applyPreset:(NSInteger)i {
    NSArray *presets = @[@[@0, @1], @[@600, @1], @[@-500, @1], @[@0, @1.4], @[@0, @0.7]];
    SD(@"voice.preset", i);
    SD(@"voice.pitch", [presets[i][0] doubleValue]);
    SD(@"voice.rate", [presets[i][1] doubleValue]);
    [self.tableView reloadData];
    DYLToast(@"预设已应用, 点变声试听");
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == 1) {
        NSString *name = [self saved][ip.row];
        self.currentURL = [NSURL fileURLWithPath:
            [[self voiceDir] stringByAppendingPathComponent:name]];
        [self playURL:self.currentURL];
        return;
    }
    switch (ip.row) {
        case 0: [self toggleRecord]; break;
        case 1: [self playURL:self.currentURL]; break;
        case 2: case 3: case 4: case 5: case 6:
            [self applyPreset:ip.row - 2]; break;
        case 7: {
            if (!self.currentURL) { DYLToast(@"先录一段"); break; }
            NSString *name = self.currentURL.lastPathComponent;
            NSString *dst = [[self voiceDir] stringByAppendingPathComponent:name];
            [NSFileManager.defaultManager removeItemAtPath:dst error:nil];
            NSError *err = nil;
            if ([NSFileManager.defaultManager copyItemAtPath:self.currentURL.path
                                                      toPath:dst error:&err]) {
                NSMutableArray *list = [self saved];
                if (![list containsObject:name]) [list insertObject:name atIndex:0];
                [self saveList:list];
                [t reloadData];
                DYLToast(@"已保存到音频列表");
            } else DYLToast(@"保存失败");
            break;
        }
        case 8: {
            if (!self.currentURL) { DYLToast(@"先录一段"); break; }
            UIActivityViewController *share = [[UIActivityViewController alloc]
                initWithActivityItems:@[self.currentURL] applicationActivities:nil];
            share.popoverPresentationController.sourceView = self.view;
            [self presentViewController:share animated:YES completion:nil];
            DYLToast(@"分享的是原录音文件, 变声为试听效果");
            break;
        }
    }
}
- (void)tableView:(UITableView *)t commitEditingStyle:(UITableViewCellEditingStyle)style
    forRowAtIndexPath:(NSIndexPath *)ip {
    if (style != UITableViewCellEditingStyleDelete || ip.section != 1) return;
    NSMutableArray *list = [self saved];
    NSString *name = list[ip.row];
    [NSFileManager.defaultManager removeItemAtPath:
        [[self voiceDir] stringByAppendingPathComponent:name] error:nil];
    [list removeObjectAtIndex:ip.row];
    [self saveList:list];
    [t reloadData];
}
@end

#pragma mark - 工具箱 (13-16)

static NSArray<NSDictionary *> *GCToolboxCatalog(void) {
    return @[@{@"id": @"studio", @"title": @"卡片工坊", @"icon": @"rectangle.stack.fill"},
             @{@"id": @"voice", @"title": @"本地变声", @"icon": @"waveform"},
             @{@"id": @"panel", @"title": @"卡片设置", @"icon": @"slider.horizontal.3"},
             @{@"id": @"board", @"title": @"看板开关", @"icon": @"note.text"},
             @{@"id": @"touch", @"title": @"触摸可视", @"icon": @"hand.tap.fill"},
             @{@"id": @"music", @"title": @"音乐播放", @"icon": @"music.note"},
             @{@"id": @"cache", @"title": @"缓存清理", @"icon": @"trash"},
             @{@"id": @"backup", @"title": @"配置备份", @"icon": @"archivebox"}];
}
static void GCToolboxRun(NSString *tid) {
    if ([tid isEqualToString:@"studio"]) DYLiteGapCardsPresentCardStudio();
    else if ([tid isEqualToString:@"voice"]) DYLiteGapCardsPresentVoiceChanger();
    else if ([tid isEqualToString:@"panel"]) DYLiteGapCardsPresentPanel();
    else if ([tid isEqualToString:@"board"]) { SB(@"board", !B(@"board")); DYLToast(B(@"board") ? @"看板开 (消息页显示)" : @"看板关"); }
    else if ([tid isEqualToString:@"touch"]) { SB(@"touchViz", !B(@"touchViz")); DYLToast(B(@"touchViz") ? @"触摸可视开" : @"触摸可视关"); }
    else if ([tid isEqualToString:@"music"]) {
        void (*present)(void) = (void (*)(void))dlsym(RTLD_DEFAULT, "DYLiteMusicPresent");
        if (present) present(); else DYLToast(@"音乐模块未就绪");
    } else if ([tid isEqualToString:@"cache"]) {
        void (*present)(void) = (void (*)(void))dlsym(RTLD_DEFAULT, "DYLiteExtraToolsPresentCache");
        if (present) present(); else DYLToast(@"缓存模块未就绪");
    } else if ([tid isEqualToString:@"backup"]) {
        void (*present)(void) = (void (*)(void))dlsym(RTLD_DEFAULT, "DYLiteExtraToolsPresentBackup");
        if (present) present(); else DYLToast(@"备份模块未就绪");
    }
}
@interface DYLiteGapCardsToolboxVC : UIViewController
@end
@implementation DYLiteGapCardsToolboxVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"工具箱";
    NSInteger material = (NSInteger)D(@"toolbox.material", 0); // 0玻璃 1实色 2深色
    self.view.backgroundColor = material == 1 ? UIColor.systemBackgroundColor
                              : material == 2 ? UIColor.blackColor
                                              : UIColor.secondarySystemBackgroundColor;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(close)];
    NSArray *catalog = GCToolboxCatalog();
    NSMutableDictionary *byID = [NSMutableDictionary dictionary];
    for (NSDictionary *item in catalog) byID[item[@"id"]] = item;
    NSMutableArray *ids = [NSMutableArray array];
    for (NSString *tid in [S(@"toolbox.selected") componentsSeparatedByString:@","]) {
        NSString *t = [tid stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (byID[t]) [ids addObject:t];
    }
    if (!ids.count) for (NSDictionary *item in catalog) [ids addObject:item[@"id"]];
    NSInteger cols = (NSInteger)D(@"toolbox.cols", 4);
    cols = MIN(MAX(cols, 2), 6);
    CGFloat W = self.view.bounds.size.width;
    CGFloat cellW = (W - 32 - (cols - 1) * 12) / cols;
    CGFloat y = 110;
    for (NSInteger i = 0; i < (NSInteger)ids.count; i++) {
        NSDictionary *item = byID[ids[i]];
        UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
        btn.frame = CGRectMake(16 + (i % cols) * (cellW + 12),
                               y + (i / cols) * (cellW + 12), cellW, cellW);
        btn.backgroundColor = material == 2
            ? [UIColor.whiteColor colorWithAlphaComponent:0.14]
            : [UIColor.systemBackgroundColor colorWithAlphaComponent:0.85];
        btn.layer.cornerRadius = 16;
        if (B(@"toolbox.halo")) {
            btn.layer.shadowColor = UIColor.systemPinkColor.CGColor;
            btn.layer.shadowOpacity = 0.55; btn.layer.shadowRadius = 10;
            btn.layer.shadowOffset = CGSizeZero;
        }
        [btn setImage:[UIImage systemImageNamed:item[@"icon"]]
             forState:UIControlStateNormal];
        [btn setTitle:item[@"title"] forState:UIControlStateNormal];
        btn.titleLabel.font = [UIFont systemFontOfSize:12];
        btn.tintColor = UIColor.systemPinkColor;
        btn.accessibilityIdentifier = item[@"id"];
        [btn addTarget:self action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:btn];
    }
    // 底栏自选 (footer IDs)
    NSMutableArray *footer = [NSMutableArray array];
    for (NSString *tid in [S(@"toolbox.footer") componentsSeparatedByString:@","]) {
        NSString *t = [tid stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (byID[t]) [footer addObject:t];
    }
    if (footer.count) {
        UIView *bar = [UIView new];
        bar.frame = CGRectMake(16, self.view.bounds.size.height - 96, W - 32, 56);
        bar.backgroundColor = [UIColor.systemBackgroundColor colorWithAlphaComponent:0.9];
        bar.layer.cornerRadius = 28;
        CGFloat bw = bar.frame.size.width / footer.count;
        for (NSInteger i = 0; i < (NSInteger)footer.count; i++) {
            UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
            btn.frame = CGRectMake(i * bw, 0, bw, 56);
            [btn setImage:[UIImage systemImageNamed:byID[footer[i]][@"icon"]]
                 forState:UIControlStateNormal];
            btn.tintColor = UIColor.systemPinkColor;
            btn.accessibilityIdentifier = footer[i];
            [btn addTarget:self action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
            [bar addSubview:btn];
        }
        [self.view addSubview:bar];
    }
}
- (void)tap:(UIButton *)btn { GCToolboxRun(btn.accessibilityIdentifier); }
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

#pragma mark - 卡片工坊 (7) + 设置面板

static NSString *GCExportShareCode(void) {
    NSMutableDictionary *cfg = [NSMutableDictionary dictionary];
    NSDictionary *all = DYLDefaults().dictionaryRepresentation;
    for (NSString *key in all)
        if ([key hasPrefix:@"gap.cards."] &&
            ![key isEqualToString:K(@"voice.saved")])
            cfg[key] = all[key];
    NSData *json = [NSJSONSerialization dataWithJSONObject:cfg options:0 error:nil];
    return [@"DYLiteCards1:" stringByAppendingString:
            [json base64EncodedStringWithOptions:0]];
}
static BOOL GCImportShareCode(NSString *code) {
    if (![code hasPrefix:@"DYLiteCards1:"]) return NO;
    NSData *json = [[NSData alloc] initWithBase64EncodedString:
        [code substringFromIndex:@"DYLiteCards1:".length] options:0];
    id obj = json ? [NSJSONSerialization JSONObjectWithData:json options:0 error:nil] : nil;
    if (![obj isKindOfClass:NSDictionary.class]) return NO;
    for (NSString *key in obj) {
        if (![key hasPrefix:@"gap.cards."]) continue;
        id v = obj[key];
        if ([v isKindOfClass:NSNumber.class] || [v isKindOfClass:NSString.class])
            [DYLDefaults() setObject:v forKey:key];
    }
    DYLPostSettingsChanged(nil);
    return YES;
}

@interface DYLiteGapCardsPanelVC : UITableViewController
    <UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@property (nonatomic, copy) NSString *wallpaperWhich;
@property (nonatomic, assign) BOOL studioMode;
@end
@implementation DYLiteGapCardsPanelVC
// row: [title, key, type, optsOrHint]  type: switch/seg/text/num/action
- (NSArray *)sections {
    NSArray *entryOpts = @[@"显示", @"隐藏", @"弱化"];
    NSArray *all = @[
      @[@"卡片看板", @[
        @[@"消息页看板卡片", @"board", @"switch", @""],
        @[@"Bento 翻转 (点看板翻面)", @"board.flip", @"switch", @""],
        @[@"看板背面文字", @"board.backText", @"text", @""],
        @[@"卡片材质", @"board.style", @"seg", @[@"经典", @"玻璃", @"极简"]],
        @[@"材质模糊 %", @"board.blur", @"num", @"0-100"],
        @[@"材质色调 %", @"board.tone", @"num", @"0-100"],
        @[@"倒计时件", @"piece.countdown", @"switch", @""],
        @[@"倒计时标题", @"piece.countdownTitle", @"text", @""],
        @[@"倒计时日期 yyyy-MM-dd", @"piece.countdownDate", @"text", @""],
        @[@"情侣天数件", @"piece.couple", @"switch", @""],
        @[@"情侣名字", @"piece.coupleNames", @"text", @""],
        @[@"在一起日期 yyyy-MM-dd", @"piece.coupleDate", @"text", @""],
        @[@"每日一句件", @"piece.daily", @"switch", @""],
        @[@"天气件 (手填)", @"piece.weather", @"switch", @""],
        @[@"天气文字", @"piece.weatherText", @"text", @"如: 合肥 晴 18°"],
        @[@"便签件", @"piece.note", @"switch", @""],
        @[@"便签文字", @"piece.noteText", @"text", @""],
        @[@"导出方案分享码", @"@export", @"action", @""],
        @[@"导入方案分享码", @"@import", @"action", @""],
      ]],
      @[@"消息装扮", @[
        @[@"消息列表独立卡片", @"railSeparate", @"switch", @""],
        @[@"消息列表样式", @"listStyle", @"seg", @[@"经典", @"分组卡片", @"极简"]],
        @[@"频道卡片玻璃", @"channelCard", @"switch", @""],
        @[@"频道玻璃浓度 %", @"channelBlur", @"num", @"0-100"],
        @[@"消息头卡", @"msgHeader", @"switch", @""],
        @[@"头卡标题", @"msgHeader.title", @"text", @""],
        @[@"头卡图标 (SF Symbol)", @"msgHeader.icon", @"text", @"envelope.fill"],
        @[@"消息页独立壁纸", @"msgWallpaper", @"switch", @""],
        @[@"选消息页壁纸图", @"@pickMsg", @"action", @""],
        @[@"聊天页独立壁纸", @"chatWallpaper", @"switch", @""],
        @[@"选聊天页壁纸图", @"@pickChat", @"action", @""],
        @[@"壁纸模糊 %", @"wallpaper.blur", @"num", @"0-100"],
        @[@"气泡圆角 pt (0关)", @"bubble.radius", @"num", @"0-30"],
        @[@"气泡重力横移 pt", @"bubble.gravity", @"num", @"-20..20"],
        @[@"聊天头像形状", @"avatarShape", @"seg", @[@"默认", @"圆形", @"圆角方", @"方形"]],
        @[@"分享卡片玻璃", @"shareCard.glass", @"switch", @""],
        @[@"分享卡片圆角 pt (0关)", @"shareCard.radius", @"num", @"0-36"],
        @[@"日常入口", @"entry.daily", @"seg", entryOpts],
        @[@"互动消息入口", @"entry.interact", @"seg", entryOpts],
        @[@"加号入口", @"entry.plus", @"seg", entryOpts],
        @[@"搜索入口", @"entry.search", @"seg", entryOpts],
        @[@"侧边栏入口", @"entry.sidebar", @"seg", entryOpts],
        @[@"槽位入口", @"entry.slot", @"seg", entryOpts],
        @[@"聊天跑马灯", @"marquee", @"switch", @""],
        @[@"跑马灯文字", @"marquee.text", @"text", @""],
      ]],
      @[@"工具", @[
        @[@"打开工具箱", @"@toolbox", @"action", @""],
        @[@"工具箱列数", @"toolbox.cols", @"num", @"2-6"],
        @[@"工具箱材质", @"toolbox.material", @"seg", @[@"玻璃", @"实色", @"深色"]],
        @[@"工具箱图标光晕", @"toolbox.halo", @"switch", @""],
        @[@"工具箱自选 ID (逗号)", @"toolbox.selected", @"text",
          @"studio,voice,panel,board,touch,music,cache,backup"],
        @[@"工具箱底栏 ID (逗号)", @"toolbox.footer", @"text", @"同上"],
        @[@"触摸可视化", @"touchViz", @"switch", @""],
        @[@"触摸标记图标 (SF, 空=圆圈)", @"touchVizSymbol", @"text", @"heart.fill"],
        @[@"触摸标记颜色 #RRGGBB", @"touchVizColor", @"text", @"#FF2D55"],
        @[@"分区双击动作", @"zoneTap", @"switch", @""],
        @[@"分区动作映射", @"zoneTap.actions", @"text",
          @"TL=panel,TR=toolbox,BL=board,BR=music,C=studio"],
        @[@"字体缩放 (1=关)", @"fontScale", @"num", @"0.7-1.6"],
        @[@"字体名 (空=系统)", @"fontName", @"text", @""],
      ]],
      @[@"音乐", @[
        @[@"音频律动 (装饰)", @"musicViz", @"switch", @"随播放状态启停"],
        @[@"律动样式", @"musicViz.style", @"seg", @[@"柱", @"点", @"线"]],
        @[@"律动位置", @"musicViz.pos", @"seg", @[@"左下", @"右下", @"顶部"]],
        @[@"音乐信息卡", @"musicCard", @"switch", @"点卡切播放/暂停"],
        @[@"音乐卡透明度 %", @"music.alpha", @"num", @"0-100"],
        @[@"音乐卡缩放", @"music.scale", @"num", @"0.6-1.6"],
        @[@"音乐转盘", @"musicDisc", @"switch", @""],
        @[@"转盘位置", @"musicDisc.pos", @"seg", @[@"右下", @"左下", @"右上"]],
        @[@"本地变声", @"voice.enabled", @"switch", @""],
        @[@"打开变声页", @"@voice", @"action", @""],
        @[@"变声音调音分", @"voice.pitch", @"num", @"-2400..2400"],
        @[@"变声速率", @"voice.rate", @"num", @"0.25-4"],
      ]],
    ];
    return self.studioMode ? @[all[0]] : all;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.studioMode ? @"卡片工坊" : @"工具/卡片/音乐/装扮";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(close)];
    if (self.studioMode) {
        UIView *head = [UIView new];
        CGFloat W = self.view.bounds.size.width;
        UIView *preview = GCBuildBoard(W - 32, NO);
        CGRect pf = preview.frame; pf.origin = CGPointMake(16, 16); preview.frame = pf;
        preview.backgroundColor = preview.backgroundColor ?:
            [UIColor.systemPinkColor colorWithAlphaComponent:0.25];
        [head addSubview:preview];
        head.frame = CGRectMake(0, 0, W, preview.frame.size.height + 32);
        self.tableView.tableHeaderView = head;
    }
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t {
    return (NSInteger)[self sections].count;
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    return (NSInteger)[[self sections][s][1] count];
}
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    return [self sections][s][0];
}
- (NSArray *)rowAt:(NSIndexPath *)ip { return [self sections][ip.section][1][ip.row]; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"c"];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                                       reuseIdentifier:@"c"];
    NSArray *row = [self rowAt:ip];
    c.textLabel.text = row[0];
    c.detailTextLabel.text = nil;
    c.accessoryView = nil;
    c.accessoryType = UITableViewCellAccessoryNone;
    NSString *key = row[1], *type = row[2];
    if ([type isEqualToString:@"switch"]) {
        UISwitch *sw = [UISwitch new];
        sw.on = B(key);
        sw.accessibilityIdentifier = key;
        [sw addTarget:self action:@selector(switchChanged:)
            forControlEvents:UIControlEventValueChanged];
        c.accessoryView = sw;
        c.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if ([type isEqualToString:@"seg"]) {
        NSArray *opts = row[3];
        NSInteger i = MIN(MAX((NSInteger)D(key, 0), 0), (NSInteger)opts.count - 1);
        c.detailTextLabel.text = opts[i];
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if ([type isEqualToString:@"text"]) {
        NSString *v = S(key);
        c.detailTextLabel.text = v.length ? v : (NSString *)row[3];
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if ([type isEqualToString:@"num"]) {
        double dflt = [key isEqualToString:@"fontScale"] ||
                      [key isEqualToString:@"music.scale"] ||
                      [key isEqualToString:@"voice.rate"] ? 1 : 0;
        c.detailTextLabel.text = [NSString stringWithFormat:@"%g", D(key, dflt)];
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else {
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return c;
}
- (void)switchChanged:(UISwitch *)sw {
    SB(sw.accessibilityIdentifier, sw.on);
    if (self.studioMode) [self viewDidLoad];
}
- (void)editText:(NSString *)title key:(NSString *)key numeric:(BOOL)numeric {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title
        message:nil preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = numeric ? [NSString stringWithFormat:@"%g",
            D(key, [key hasSuffix:@"Scale"] || [key hasSuffix:@"scale"] ||
                   [key isEqualToString:@"voice.rate"] ? 1 : 0)] : S(key);
        if (numeric) tf.keyboardType = UIKeyboardTypeDecimalPad;
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"保存"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
            NSString *v = a.textFields.firstObject.text ?: @"";
            if (numeric) SD(key, v.doubleValue); else SS(key, v);
            [self.tableView reloadData];
            if (self.studioMode) [self viewDidLoad];
        }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)pickWallpaper:(NSString *)which {
    self.wallpaperWhich = which;
    UIImagePickerController *p = [UIImagePickerController new];
    p.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
    p.delegate = self;
    [self presentViewController:p animated:YES completion:nil];
}
- (void)imagePickerController:(UIImagePickerController *)p
    didFinishPickingMediaWithInfo:(NSDictionary *)info {
    UIImage *img = info[UIImagePickerControllerOriginalImage];
    [p dismissViewControllerAnimated:YES completion:nil];
    if (!img || !self.wallpaperWhich) return;
    NSData *jpg = UIImageJPEGRepresentation(img, 0.85);
    if ([jpg writeToFile:GCWallpaperPath(self.wallpaperWhich) atomically:YES]) {
        SB([self.wallpaperWhich isEqualToString:@"msg"] ? @"msgWallpaper"
                                                        : @"chatWallpaper", YES);
        DYLToast(@"壁纸已保存并开启");
        [self.tableView reloadData];
    } else DYLToast(@"壁纸保存失败");
}
- (void)imagePickerControllerDidCancel:(UIImagePickerController *)p {
    [p dismissViewControllerAnimated:YES completion:nil];
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    NSArray *row = [self rowAt:ip];
    NSString *key = row[1], *type = row[2];
    if ([type isEqualToString:@"seg"]) {
        NSArray *opts = row[3];
        NSInteger next = ((NSInteger)D(key, 0) + 1) % (NSInteger)opts.count;
        SD(key, next);
        [t reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
    } else if ([type isEqualToString:@"text"]) {
        [self editText:row[0] key:key numeric:NO];
    } else if ([type isEqualToString:@"num"]) {
        [self editText:row[0] key:key numeric:YES];
    } else if ([type isEqualToString:@"action"]) {
        if ([key isEqualToString:@"@toolbox"]) DYLiteGapCardsPresentToolbox();
        else if ([key isEqualToString:@"@voice"]) {
            if (B(@"voice.enabled")) DYLiteGapCardsPresentVoiceChanger();
            else DYLToast(@"先打开本地变声开关");
        } else if ([key isEqualToString:@"@pickMsg"]) [self pickWallpaper:@"msg"];
        else if ([key isEqualToString:@"@pickChat"]) [self pickWallpaper:@"chat"];
        else if ([key isEqualToString:@"@export"]) {
            [UIPasteboard generalPasteboard].string = GCExportShareCode();
            DYLToast(@"方案分享码已复制");
        } else if ([key isEqualToString:@"@import"]) {
            UIAlertController *a = [UIAlertController
                alertControllerWithTitle:@"导入方案分享码" message:nil
                preferredStyle:UIAlertControllerStyleAlert];
            [a addTextFieldWithConfigurationHandler:nil];
            [a addAction:[UIAlertAction actionWithTitle:@"取消"
                style:UIAlertActionStyleCancel handler:nil]];
            [a addAction:[UIAlertAction actionWithTitle:@"导入"
                style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
                    BOOL ok = GCImportShareCode(a.textFields.firstObject.text ?: @"");
                    DYLToast(ok ? @"导入成功" : @"分享码无效");
                    [self.tableView reloadData];
                }]];
            [self presentViewController:a animated:YES completion:nil];
        }
    }
}
@end

static void GCPresent(UIViewController *vc) {
    UIViewController *top = DYLTopVC();
    if (!top) { DYLToast(@"当前页面无法打开面板"); return; }
    UINavigationController *nav = [[UINavigationController alloc]
        initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    [top presentViewController:nav animated:YES completion:nil];
}
void DYLiteGapCardsPresentPanel(void) {
    GCPresent([DYLiteGapCardsPanelVC new]);
}
void DYLiteGapCardsPresentCardStudio(void) {
    DYLiteGapCardsPanelVC *vc = [DYLiteGapCardsPanelVC new];
    vc.studioMode = YES;
    GCPresent(vc);
}
void DYLiteGapCardsPresentToolbox(void) {
    GCPresent([DYLiteGapCardsToolboxVC new]);
}
void DYLiteGapCardsPresentVoiceChanger(void) {
    if (!B(@"voice.enabled")) { DYLToast(@"先在面板打开本地变声"); return; }
    GCPresent([DYLiteGapCardsVoiceVC new]);
}
