// DYLiteGapWtrwx.m — Wtrwx 版 DYYY 缺口补齐（见头文件对照说明）。
// Written from scratch; Wtrwx/DYYY (MIT License, https://github.com/
// Wtrwx/DYYY) credited for the feature list only, no code copied.
// MIT 致谢保留：感谢 Wtrwx、huami1314 及贡献者开源 DYYY。
// Scan-based, no hooks (常用选择器已被旧模块占用且 DYLHook 首胜)。
#import "DYLiteGapWtrwx.h"
#import "DYLiteCore.h"
#import <AVFoundation/AVFoundation.h>
#import <Photos/Photos.h>
#import <objc/runtime.h>

#pragma mark - Keys (gap.wtrwx.*, all default off)

static NSString *GWKey(const char *s) {
    return [@"gap.wtrwx." stringByAppendingString:@(s)];
}
static BOOL GWOn(const char *s) { return DYLBool(GWKey(s), NO); }
static double GWNum(const char *s, double d) {
    return DYLDouble(GWKey(s), d);
}
static NSString *GWStr(const char *s) {
    return DYLString(GWKey(s)) ?: @"";
}
static BOOL GWScanAnyOn(void) {
    return GWOn("commentPause") || GWOn("loginAutoClose") ||
           GWOn("hideStarMall") || GWOn("hideMineAICreate") ||
           GWOn("hideCommentCollect") || GWOn("hideLiveCompanion") ||
           GWOn("friendFilter") || GWOn("exactCounts") ||
           GWOn("floatEdgeDock");
}

#pragma mark - View helpers

static BOOL GWClassHas(UIView *v, NSArray<NSString *> *needles) {
    NSString *cls = NSStringFromClass(v.class).lowercaseString;
    for (NSString *n in needles)
        if ([cls containsString:n.lowercaseString]) return YES;
    return NO;
}
static NSString *GWText(UIView *v) {
    if ([v isKindOfClass:[UILabel class]])
        return ((UILabel *)v).text ?: @"";
    if ([v isKindOfClass:[UIButton class]])
        return [(UIButton *)v titleForState:UIControlStateNormal] ?: @"";
    return v.accessibilityLabel ?: @"";
}
static BOOL GWIsOurs(UIView *v) {
    return [NSStringFromClass(v.class) hasPrefix:@"DYLiteGapWtrwx"];
}
static UIWindow *GWWindow(void) {
    for (UIWindow *w in UIApplication.sharedApplication.windows)
        if (w.isKeyWindow) return w;
    return UIApplication.sharedApplication.windows.firstObject;
}
/// Bounded DFS; visit(view, inCommentContainer).
static void GWWalk(void (^visit)(UIView *view, BOOL inComment)) {
    NSMutableArray *stack = [NSMutableArray array];
    for (UIWindow *w in UIApplication.sharedApplication.windows)
        [stack addObject:@[w, @NO]];
    NSInteger seen = 0;
    while (stack.count && seen < 6000) {
        NSArray *item = stack.lastObject;
        [stack removeLastObject];
        UIView *v = item[0];
        BOOL inComment = [item[1] boolValue] ||
            GWClassHas(v, @[@"CommentPanel", @"CommentList",
                            @"CommentContainer", @"CommentSheet"]);
        seen++;
        if (!GWIsOurs(v)) visit(v, inComment);
        for (UIView *sub in v.subviews)
            [stack addObject:@[sub, @(inComment)]];
    }
}
static NSArray<UIView *> *GWAllViews(void) {
    NSMutableArray<UIView *> *out = [NSMutableArray array];
    GWWalk(^(UIView *v, BOOL c) { [out addObject:v]; });
    return out;
}

#pragma mark - Original-state bookkeeping

static char kGWState;
static NSHashTable<UIView *> *gTouched;
static void GWTouch(UIView *v) {
    if (!gTouched) gTouched = [NSHashTable weakObjectsHashTable];
    if ([gTouched containsObject:v]) return;
    [gTouched addObject:v];
    NSMutableDictionary *orig = [@{
        @"hidden": @(v.hidden), @"alpha": @(v.alpha),
        @"transform": [NSValue valueWithCGAffineTransform:v.transform],
        @"center": [NSValue valueWithCGPoint:v.center],
    } mutableCopy];
    if ([v isKindOfClass:[UILabel class]])
        orig[@"text"] = ((UILabel *)v).text ?: @"";
    objc_setAssociatedObject(v, &kGWState, orig,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void GWRestoreView(UIView *v) {
    NSDictionary *orig = objc_getAssociatedObject(v, &kGWState);
    if (!orig) return;
    v.hidden = [orig[@"hidden"] boolValue];
    v.alpha = [orig[@"alpha"] doubleValue];
    v.transform = [orig[@"transform"] CGAffineTransformValue];
    if (orig[@"text"] && [v isKindOfClass:[UILabel class]])
        ((UILabel *)v).text = orig[@"text"];
    objc_setAssociatedObject(v, &kGWState, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void GWRestoreAll(void) {
    for (UIView *v in [gTouched allObjects]) GWRestoreView(v);
    [gTouched removeAllObjects];
}

#pragma mark - Model / player probe (heuristic, best-effort)

static id GWProbe(id obj, NSArray<NSString *> *keys) {
    if (!obj) return nil;
    for (NSString *k in keys) {
        id v = DYLGet(obj, k);
        if (v && v != [NSNull null]) return v;
    }
    return nil;
}
static NSString *GWProbeStr(id obj, NSArray<NSString *> *keys) {
    id v = GWProbe(obj, keys);
    if ([v isKindOfClass:[NSString class]]) return v;
    if ([v isKindOfClass:[NSNumber class]]) return [v stringValue];
    if ([v isKindOfClass:[NSURL class]]) return [v absoluteString];
    return nil;
}
static id GWCurrentModel(void) {
    static __weak id cached = nil;
    NSMutableArray *cands = [NSMutableArray array];
    UIViewController *top = DYLTopVC();
    if (top) [cands addObject:top];
    NSMutableSet *seen = [NSMutableSet set];
    for (UIView *v in GWAllViews()) {
        UIResponder *r = v.nextResponder;
        if ([r isKindOfClass:[UIViewController class]] &&
            ![seen containsObject:r]) {
            [seen addObject:r];
            [cands addObject:r];
            if (cands.count > 40) break;
        }
    }
    for (id c in cands) {
        id m = GWProbe(c, @[@"awemeModel", @"currentAwemeModel", @"aweme",
                            @"itemModel", @"currentModel", @"model"]);
        if (m && ![m isKindOfClass:[NSString class]] &&
            ![m isKindOfClass:[NSNumber class]]) {
            cached = m;
            return m;
        }
    }
    return cached;
}
static NSArray<AVPlayer *> *GWPlayers(void) {
    NSMutableArray<AVPlayer *> *out = [NSMutableArray array];
    for (UIView *v in GWAllViews()) {
        NSMutableArray *layers = [NSMutableArray arrayWithObject:v.layer];
        if (v.layer.sublayers) [layers addObjectsFromArray:v.layer.sublayers];
        for (CALayer *l in layers)
            if ([l isKindOfClass:[AVPlayerLayer class]]) {
                AVPlayer *p = [(AVPlayerLayer *)l player];
                if (p && ![out containsObject:p]) [out addObject:p];
            }
    }
    return out;
}

#pragma mark - 1 查看评论暂停 / 2 登录后自动关闭

static __weak AVPlayer *gPausedPlayer = nil;
static float gPausedRate = 1.0;
static BOOL gCommentWasOpen = NO;
static BOOL GWCommentOpen(void) {
    __block BOOL open = NO;
    GWWalk(^(UIView *v, BOOL inComment) {
        if (open || v.hidden || v.alpha < 0.05) return;
        if (GWClassHas(v, @[@"CommentPanel", @"CommentList",
                            @"CommentContainer", @"CommentSheet"]) &&
            v.bounds.size.height > 200)
            open = YES;
    });
    if (!open) {
        UIViewController *top = DYLTopVC();
        NSString *cls = NSStringFromClass(top.class);
        if ([cls containsString:@"Comment"] &&
            ![cls containsString:@"DYLite"])
            open = YES;
    }
    return open;
}
static void GWCommentPauseTick(void) {
    if (!GWOn("commentPause")) {
        if (gPausedPlayer && gPausedPlayer.rate == 0)
            gPausedPlayer.rate = gPausedRate;
        gPausedPlayer = nil;
        gCommentWasOpen = NO;
        return;
    }
    BOOL open = GWCommentOpen();
    if (open && !gCommentWasOpen) {
        for (AVPlayer *p in GWPlayers())
            if (p.rate > 0) {
                gPausedPlayer = p;
                gPausedRate = p.rate;
                [p pause];
                break;
            }
    } else if (!open && gCommentWasOpen) {
        if (gPausedPlayer && gPausedPlayer.rate == 0)
            gPausedPlayer.rate = gPausedRate;
        gPausedPlayer = nil;
    }
    gCommentWasOpen = open;
}

static BOOL gLoginClosePending = NO;
static void GWLoginTick(void) {
    if (!GWOn("loginAutoClose") || gLoginClosePending) return;
    __block BOOL success = NO;
    GWWalk(^(UIView *v, BOOL c) {
        if (!success && !v.hidden &&
            [GWText(v) containsString:@"登录成功"])
            success = YES;
    });
    if (!success) return;
    // 只关闭仍在呈现的登录页；不代填、不绕过任何登录校验。
    UIViewController *top = DYLTopVC();
    NSString *cls = NSStringFromClass(top.class).lowercaseString;
    if (![cls containsString:@"login"] &&
        ![cls containsString:@"account"] &&
        ![cls containsString:@"passport"])
        return;
    gLoginClosePending = YES;
    double delay = MIN(MAX(GWNum("loginCloseDelay", 0.8), 0), 10);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(delay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        gLoginClosePending = NO;
        UIViewController *vc = DYLTopVC();
        NSString *c = NSStringFromClass(vc.class).lowercaseString;
        if ([c containsString:@"login"] ||
            [c containsString:@"account"] ||
            [c containsString:@"passport"]) {
            if (vc.presentingViewController)
                [vc dismissViewControllerAnimated:YES completion:nil];
            else if (vc.navigationController.viewControllers.count > 1)
                [vc.navigationController popViewControllerAnimated:YES];
        }
    });
}

#pragma mark - 3-6 隐藏入口（星光商城 / AI创作 / 评论收藏 / 直播伴侣）

static void GWHideTick(void) {
    BOOL star = GWOn("hideStarMall"), ai = GWOn("hideMineAICreate");
    BOOL collect = GWOn("hideCommentCollect");
    BOOL companion = GWOn("hideLiveCompanion");
    if (!star && !ai && !collect && !companion) return;
    GWWalk(^(UIView *v, BOOL inComment) {
        if (v.hidden) return;
        CGRect f = v.frame;
        if (f.size.width <= 0 || f.size.width > 360 ||
            f.size.height <= 0 || f.size.height > 200)
            return;
        NSString *t = GWText(v);
        BOOL hit = NO;
        if (star && ([t containsString:@"星光商城"] ||
                     GWClassHas(v, @[@"StarMall", @"StarlightMall",
                                     @"Xingguang"])))
            hit = YES;
        if (ai && ([t isEqualToString:@"AI创作"] ||
                   [t containsString:@"AI 创作"] ||
                   GWClassHas(v, @[@"AICreate", @"AiCreation",
                                   @"AIGenerateEntry"])))
            hit = YES;
        // 评论收藏：只认评论容器内的收藏入口，不动右侧栏收藏计数。
        if (collect && inComment &&
            ([t isEqualToString:@"收藏"] ||
             GWClassHas(v, @[@"CommentCollect", @"CommentFavorite"])))
            hit = YES;
        if (companion && ([t containsString:@"直播伴侣"] ||
                          GWClassHas(v, @[@"LiveCompanion",
                                          @"BroadcastCompanion"])))
            hit = YES;
        if (hit) {
            GWTouch(v);
            v.hidden = YES;
        }
    });
}

#pragma mark - 7 推荐流朋友视频过滤

static NSMutableSet<NSString *> *gFriendSkipped = nil;
static NSDate *gFriendLastSkip = nil;
static void GWFriendTick(void) {
    if (!GWOn("friendFilter")) return;
    if (gFriendLastSkip &&
        [NSDate.date timeIntervalSinceDate:gFriendLastSkip] < 1.5)
        return;
    id m = GWCurrentModel();
    if (!m) return;
    id author = GWProbe(m, @[@"author", @"user"]);
    BOOL friend = NO;
    for (id src in @[m, author ?: [NSNull null]]) {
        if (src == [NSNull null]) continue;
        for (NSString *k in @[@"isFriend", @"isFriendVideo",
                              @"friendVideo", @"isMutualFollow"]) {
            id v = GWProbe(src, @[k]);
            if ([v respondsToSelector:@selector(boolValue)] &&
                [v boolValue])
                friend = YES;
        }
        // followStatus 2 = 互相关注（朋友）；1 只是单向关注，不滤。
        id fs = GWProbe(src, @[@"followStatus", @"follow_status",
                               @"relationStatus"]);
        if ([fs respondsToSelector:@selector(longValue)] &&
            [fs longValue] == 2)
            friend = YES;
        NSString *rel = GWProbeStr(src, @[@"relation", @"relationType",
                                          @"friendRelation"]);
        if ([rel containsString:@"朋友"] ||
            [rel.lowercaseString containsString:@"friend"] ||
            [rel.lowercaseString containsString:@"mutual"])
            friend = YES;
    }
    if (!friend) return;
    NSString *mid = GWProbeStr(m, @[@"awemeId", @"aweme_id", @"itemId",
                                    @"id", @"groupId"]) ?: @"";
    if (!mid.length) return;
    if (!gFriendSkipped) gFriendSkipped = [NSMutableSet set];
    if ([gFriendSkipped containsObject:mid]) return;
    for (UIView *v in GWAllViews()) {
        if (![v isKindOfClass:[UIScrollView class]]) continue;
        UIScrollView *sv = (UIScrollView *)v;
        if (!sv.pagingEnabled || sv.bounds.size.height < 400) continue;
        [gFriendSkipped addObject:mid];
        gFriendLastSkip = NSDate.date;
        [sv setContentOffset:CGPointMake(sv.contentOffset.x,
            sv.contentOffset.y + sv.bounds.size.height) animated:YES];
        return;
    }
}

#pragma mark - 8 显示完整互动数

static void GWExactTick(void) {
    if (!GWOn("exactCounts")) return;
    id m = GWCurrentModel();
    if (!m) return;
    id stats = GWProbe(m, @[@"statistics", @"stats", @"statistic"]) ?: m;
    NSArray<NSArray<NSString *> *> *fields = @[
        @[@"diggCount", @"digg_count", @"likeCount", @"like_count"],
        @[@"commentCount", @"comment_count"],
        @[@"collectCount", @"collect_count", @"favoriteCount",
          @"favouriteCount"],
        @[@"shareCount", @"share_count"],
    ];
    NSMutableArray<NSNumber *> *values = [NSMutableArray array];
    for (NSArray *keys in fields) {
        id v = GWProbe(stats, keys);
        [values addObject:
            [v respondsToSelector:@selector(longLongValue)]
                ? @([v longLongValue]) : @(-1)];
    }
    UIWindow *w = GWWindow();
    if (!w) return;
    CGFloat width = w.bounds.size.width;
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    GWWalk(^(UIView *v, BOOL c) {
        if (![v isKindOfClass:[UILabel class]] || v.hidden) return;
        UILabel *l = (UILabel *)v;
        NSString *t = l.text ?: @"";
        BOOL abbreviated = [t containsString:@"万"] ||
                           [t containsString:@"亿"] ||
                           [t.lowercaseString hasSuffix:@"k"] ||
                           [t.lowercaseString hasSuffix:@"w"];
        if (!abbreviated) return;
        CGRect r = [l convertRect:l.bounds toView:w];
        if (r.origin.x < width - 120 || r.size.width > 120) return;
        [labels addObject:l];
    });
    [labels sortUsingComparator:^NSComparisonResult(UILabel *a,
                                                    UILabel *b) {
        CGFloat ay = [a convertRect:a.bounds toView:w].origin.y;
        CGFloat by = [b convertRect:b.bounds toView:w].origin.y;
        return ay < by ? NSOrderedAscending
                       : (ay > by ? NSOrderedDescending : NSOrderedSame);
    }];
    // 右侧栏自上而下通常为点赞/评论/收藏/分享；探不到的字段不改。
    NSUInteger n = MIN(labels.count, values.count);
    for (NSUInteger i = 0; i < n; i++) {
        long long val = values[i].longLongValue;
        if (val < 0) continue;
        GWTouch(labels[i]);
        labels[i].text = [NSString stringWithFormat:@"%lld", val];
    }
}

#pragma mark - 12/13 浮钮四边贴边·定时收边·坐标·复位

@interface DYLiteGapWtrwxTarget : NSObject
+ (instancetype)shared;
- (void)undockTap:(UITapGestureRecognizer *)g;
@end
static char kGWDocked, kGWLastCenter, kGWLastMove, kGWUndockGesture;
@implementation DYLiteGapWtrwxTarget
+ (instancetype)shared {
    static DYLiteGapWtrwxTarget *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}
- (void)undockTap:(UITapGestureRecognizer *)g {
    UIView *v = g.view;
    if (![objc_getAssociatedObject(v, &kGWDocked) boolValue]) return;
    objc_setAssociatedObject(v, &kGWDocked, @NO,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(v, &kGWLastMove, NSDate.date,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    g.cancelsTouchesInView = NO;
    [UIView animateWithDuration:0.2 animations:^{
        v.transform = CGAffineTransformIdentity;
        NSDictionary *orig = objc_getAssociatedObject(v, &kGWState);
        v.alpha = orig ? [orig[@"alpha"] doubleValue] : 1.0;
    }];
}
@end

/// 已存在的倍速/清屏浮钮（ExtraDYYY / GapDYYYAction 的窗口级按钮）。
static NSArray<UIButton *> *GWFloatButtons(BOOL *isSpeedOut) {
    NSMutableArray<UIButton *> *out = [NSMutableArray array];
    UIWindow *w = GWWindow();
    if (!w) return out;
    for (UIView *v in w.subviews) {
        if (![v isKindOfClass:[UIButton class]] || GWIsOurs(v)) continue;
        NSString *t = GWText(v);
        BOOL speed = [t hasSuffix:@"x"] &&
            [[t substringToIndex:t.length - 1]
                rangeOfCharacterFromSet:
                    [NSCharacterSet characterSetWithCharactersInString:
                        @"0123456789."]].location != NSNotFound &&
            t.length <= 6;
        BOOL clear = [t isEqualToString:@"清屏"] ||
                     [t isEqualToString:@"恢复"] ||
                     [t isEqualToString:@"显示"] ||
                     [t isEqualToString:@"隐藏"];
        if (!speed && !clear) continue;
        if (v.bounds.size.width > 90 || v.bounds.size.height > 90)
            continue;
        [out addObject:(UIButton *)v];
        if (isSpeedOut) *isSpeedOut = speed;
    }
    return out;
}
static UIButton *GWFloatButton(BOOL speed) {
    UIWindow *w = GWWindow();
    if (!w) return nil;
    for (UIView *v in w.subviews) {
        if (![v isKindOfClass:[UIButton class]] || GWIsOurs(v)) continue;
        NSString *t = GWText(v);
        BOOL isSpeed = [t hasSuffix:@"x"] && t.length <= 6;
        BOOL isClear = [t isEqualToString:@"清屏"] ||
                       [t isEqualToString:@"恢复"] ||
                       [t isEqualToString:@"显示"] ||
                       [t isEqualToString:@"隐藏"];
        if ((speed && isSpeed) || (!speed && isClear)) return (UIButton *)v;
    }
    return nil;
}
static void GWWriteFloatCoords(BOOL speed, CGPoint center, CGSize win) {
    // 同步写入现有两个浮钮模块的位置键，下次出现即在新坐标。
    if (speed) {
        DYLSetDouble(@"extra.dyyy.float.speedX", center.x);
        DYLSetDouble(@"extra.dyyy.float.speedY", center.y);
        if (win.width > 0) {
            DYLSetDouble(@"gap.dyyyaction.floatSpeedXPct",
                         center.x / win.width);
            DYLSetDouble(@"gap.dyyyaction.floatSpeedYPct",
                         center.y / win.height);
        }
    } else {
        DYLSetDouble(@"extra.dyyy.float.clearX", center.x);
        DYLSetDouble(@"extra.dyyy.float.clearY", center.y);
        if (win.width > 0) {
            DYLSetDouble(@"gap.dyyyaction.floatClearXPct",
                         center.x / win.width);
            DYLSetDouble(@"gap.dyyyaction.floatClearYPct",
                         center.y / win.height);
        }
    }
}
static void GWFloatTick(void) {
    if (!GWOn("floatEdgeDock")) return;
    UIWindow *w = GWWindow();
    if (!w) return;
    CGFloat W = w.bounds.size.width, H = w.bounds.size.height;
    int edge = (int)MIN(MAX(GWNum("floatEdge", 0), 0), 3); // 0右1左2上3下
    double dockSec = MIN(MAX(GWNum("floatDockSec", 4), 1), 120);
    for (UIButton *b in GWFloatButtons(NULL)) {
        GWTouch(b);
        if (!objc_getAssociatedObject(b, &kGWUndockGesture)) {
            UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
                initWithTarget:[DYLiteGapWtrwxTarget shared]
                        action:@selector(undockTap:)];
            tap.cancelsTouchesInView = NO;
            [b addGestureRecognizer:tap];
            objc_setAssociatedObject(b, &kGWUndockGesture, tap,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        NSValue *lastCenter =
            objc_getAssociatedObject(b, &kGWLastCenter);
        BOOL moved = !lastCenter ||
            hypot(b.center.x - lastCenter.CGPointValue.x,
                  b.center.y - lastCenter.CGPointValue.y) > 2;
        BOOL docked =
            [objc_getAssociatedObject(b, &kGWDocked) boolValue];
        if (docked) {
            // 每轮扫描先恢复原值，这里重新应用收边位移/透明度。
            CGFloat out = MAX(b.bounds.size.width,
                              b.bounds.size.height) * 0.45;
            CGAffineTransform tr = CGAffineTransformIdentity;
            if (edge == 0) tr = CGAffineTransformMakeTranslation(out, 0);
            else if (edge == 1)
                tr = CGAffineTransformMakeTranslation(-out, 0);
            else if (edge == 2)
                tr = CGAffineTransformMakeTranslation(0, -out);
            else tr = CGAffineTransformMakeTranslation(0, out);
            b.transform = tr;
            b.alpha = 0.55;
            continue;
        }
        if (moved && !docked) {
            objc_setAssociatedObject(
                b, &kGWLastCenter, [NSValue valueWithCGPoint:b.center],
                OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(b, &kGWLastMove, NSDate.date,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            // 四边固定贴边：把中心吸到所选边内侧。
            CGFloat half = MAX(b.bounds.size.width,
                               b.bounds.size.height) / 2 + 4;
            CGPoint c = b.center;
            if (edge == 0) c.x = W - half;
            else if (edge == 1) c.x = half;
            else if (edge == 2) c.y = half + 44;
            else c.y = H - half - 44;
            if (hypot(c.x - b.center.x, c.y - b.center.y) > 1) {
                b.center = c;
                objc_setAssociatedObject(
                    b, &kGWLastCenter, [NSValue valueWithCGPoint:c],
                    OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            continue;
        }
        NSDate *lastMove = objc_getAssociatedObject(b, &kGWLastMove);
        if (!docked && lastMove &&
            [NSDate.date timeIntervalSinceDate:lastMove] >= dockSec) {
            // 定时收边：半收出所选边并变淡，点按先展开不触发原动作。
            CGFloat out = MAX(b.bounds.size.width,
                              b.bounds.size.height) * 0.45;
            CGAffineTransform tr = CGAffineTransformIdentity;
            if (edge == 0) tr = CGAffineTransformMakeTranslation(out, 0);
            else if (edge == 1)
                tr = CGAffineTransformMakeTranslation(-out, 0);
            else if (edge == 2)
                tr = CGAffineTransformMakeTranslation(0, -out);
            else tr = CGAffineTransformMakeTranslation(0, out);
            objc_setAssociatedObject(b, &kGWDocked, @YES,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            UITapGestureRecognizer *tap =
                objc_getAssociatedObject(b, &kGWUndockGesture);
            tap.cancelsTouchesInView = YES;
            [UIView animateWithDuration:0.25 animations:^{
                b.transform = tr;
                b.alpha = 0.55;
            }];
        }
    }
}
static void GWApplyFloatCoords(void) {
    if (!GWOn("floatCoordReset")) {
        DYLToast(@"先开启「浮钮坐标设置与复位」");
        return;
    }
    UIWindow *w = GWWindow();
    CGSize win = w ? w.bounds.size : UIScreen.mainScreen.bounds.size;
    struct { BOOL speed; const char *x, *y; } defs[2] = {
        {YES, "floatSpeedX", "floatSpeedY"},
        {NO, "floatClearX", "floatClearY"},
    };
    NSInteger applied = 0;
    for (int i = 0; i < 2; i++) {
        double x = GWNum(defs[i].x, 0), y = GWNum(defs[i].y, 0);
        if (x <= 0 || y <= 0) continue;
        CGPoint c = CGPointMake(MIN(MAX(x, 20), win.width - 20),
                                MIN(MAX(y, 60), win.height - 60));
        GWWriteFloatCoords(defs[i].speed, c, win);
        UIButton *b = GWFloatButton(defs[i].speed);
        if (b) {
            b.transform = CGAffineTransformIdentity;
            b.center = c;
        }
        applied++;
    }
    DYLPostSettingsChanged(nil);
    DYLToast(applied ? @"浮钮坐标已应用" : @"坐标未填（0 表示不改）");
}
static void GWResetFloatCoords(void) {
    if (!GWOn("floatCoordReset")) {
        DYLToast(@"先开启「浮钮坐标设置与复位」");
        return;
    }
    UIWindow *w = GWWindow();
    CGSize win = w ? w.bounds.size : UIScreen.mainScreen.bounds.size;
    CGPoint speedC = CGPointMake(win.width - 40, win.height * 0.55);
    CGPoint clearC = CGPointMake(win.width - 40, win.height * 0.65);
    GWWriteFloatCoords(YES, speedC, win);
    GWWriteFloatCoords(NO, clearC, win);
    DYLSetDouble(GWKey("floatSpeedX"), speedC.x);
    DYLSetDouble(GWKey("floatSpeedY"), speedC.y);
    DYLSetDouble(GWKey("floatClearX"), clearC.x);
    DYLSetDouble(GWKey("floatClearY"), clearC.y);
    UIButton *s = GWFloatButton(YES), *c = GWFloatButton(NO);
    if (s) { s.transform = CGAffineTransformIdentity; s.center = speedC; }
    if (c) { c.transform = CGAffineTransformIdentity; c.center = clearC; }
    DYLPostSettingsChanged(nil);
    DYLToast(@"浮钮位置已复位");
}

#pragma mark - 9 保存媒体附带信息（sidecar）

static NSDictionary *GWCurrentWorkInfo(void) {
    id m = GWCurrentModel();
    if (!m) return nil;
    id author = GWProbe(m, @[@"author", @"user"]);
    NSString *nick = GWProbeStr(author, @[@"nickname", @"nickName",
                                          @"name"]) ?: @"";
    NSString *uid = GWProbeStr(author, @[@"uid", @"userId", @"id",
                                         @"secUid"]) ?: @"";
    NSString *desc = GWProbeStr(m, @[@"descriptionString", @"desc",
                                     @"title", @"caption"]) ?: @"";
    NSString *awemeId = GWProbeStr(m, @[@"awemeId", @"aweme_id",
                                        @"itemId", @"id"]) ?: @"";
    NSString *link = GWProbeStr(m, @[@"shareUrl", @"share_url",
                                     @"awemeUrl", @"url"]) ?: @"";
    if (!link.length && awemeId.length)
        link = [NSString stringWithFormat:
                    @"https://www.douyin.com/video/%@", awemeId];
    double ts = [GWProbe(m, @[@"createTime", @"create_time"])
                    doubleValue];
    NSString *when = @"";
    if (ts > 0) {
        NSDateFormatter *f = [[NSDateFormatter alloc] init];
        f.dateFormat = @"yyyy-MM-dd HH:mm:ss";
        when = [f stringFromDate:[NSDate dateWithTimeIntervalSince1970:ts]];
    }
    if (!nick.length && !desc.length && !awemeId.length) return nil;
    return @{@"author": nick, @"authorID": uid, @"caption": desc,
             @"link": link, @"awemeID": awemeId, @"publishedAt": when,
             @"savedAt": [NSDateFormatter localizedStringFromDate:NSDate.date
                    dateStyle:NSDateFormatterMediumStyle
                    timeStyle:NSDateFormatterMediumStyle]};
}
static void GWPresentShare(NSArray *items) {
    UIViewController *top = DYLTopVC();
    if (!top || !items.count) return;
    UIActivityViewController *vc = [[UIActivityViewController alloc]
        initWithActivityItems:items applicationActivities:nil];
    vc.popoverPresentationController.sourceView = top.view;
    vc.popoverPresentationController.sourceRect =
        CGRectMake(top.view.bounds.size.width / 2,
                   top.view.bounds.size.height / 2, 1, 1);
    [top presentViewController:vc animated:YES completion:nil];
}
static void GWSaveSidecar(void) {
    if (!GWOn("saveSidecar")) {
        DYLToast(@"先开启「保存附带信息」");
        return;
    }
    NSDictionary *info = GWCurrentWorkInfo();
    if (!info) {
        DYLToast(@"未探到当前作品信息");
        return;
    }
    NSString *base = [NSString stringWithFormat:@"DYLite-%@",
        [info[@"awemeID"] length] ? info[@"awemeID"] : @"work"];
    NSString *dir = [NSSearchPathForDirectoriesInDomains(
        NSDocumentDirectory, NSUserDomainMask, YES).firstObject
        stringByAppendingPathComponent:@"GapWtrwx"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir
        withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *txt = [NSString stringWithFormat:
        @"作者：%@\n作者ID：%@\n文案：%@\n链接：%@\n发布时间：%@\n"
         "作品ID：%@\n保存时间：%@\n",
        info[@"author"], info[@"authorID"], info[@"caption"],
        info[@"link"], info[@"publishedAt"], info[@"awemeID"],
        info[@"savedAt"]];
    NSString *txtPath = [dir stringByAppendingPathComponent:
                             [base stringByAppendingPathExtension:@"txt"]];
    NSString *jsonPath = [dir stringByAppendingPathComponent:
                              [base stringByAppendingPathExtension:@"json"]];
    [txt writeToFile:txtPath atomically:YES
            encoding:NSUTF8StringEncoding error:nil];
    NSData *json = [NSJSONSerialization dataWithJSONObject:info
        options:NSJSONWritingPrettyPrinted error:nil];
    [json writeToFile:jsonPath atomically:YES];
    UIPasteboard.generalPasteboard.string = txt;
    GWPresentShare(@[[NSURL fileURLWithPath:txtPath],
                     [NSURL fileURLWithPath:jsonPath]]);
    DYLToast(@"附带信息已生成（文本已复制）");
}

#pragma mark - 10 解析接口多字段清单

static void GWCollectParseItems(id node, NSString *category,
                                NSMutableArray *out, NSInteger depth) {
    if (!node || depth > 4 || out.count > 200) return;
    if ([node isKindOfClass:[NSString class]]) {
        NSString *s = node;
        if ([s hasPrefix:@"http://"] || [s hasPrefix:@"https://"])
            [out addObject:@{@"cat": category, @"url": s, @"level": @""}];
        return;
    }
    if ([node isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)node)
            GWCollectParseItems(item, category, out, depth + 1);
        return;
    }
    if (![node isKindOfClass:[NSDictionary class]]) return;
    NSDictionary *d = node;
    // video_list 元素带 level（清晰度名）。
    NSString *level = GWProbeStr(d, @[@"level", @"quality", @"name",
                                      @"label"]) ?: @"";
    NSString *url = GWProbeStr(d, @[@"url", @"video_url", @"video",
                                    @"play_url", @"download_url"]);
    if (url.length && [category isEqualToString:@"视频"] &&
        ([url hasPrefix:@"http://"] || [url hasPrefix:@"https://"])) {
        [out addObject:@{@"cat": category, @"url": url,
                         @"level": level}];
        return;
    }
    static NSDictionary *fieldCat = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        fieldCat = @{
            @"video_list": @"视频", @"videos": @"视频",
            @"video_url": @"视频", @"video": @"视频", @"url": @"视频",
            @"cover": @"封面", @"pics": @"封面", @"poster": @"封面",
            @"music": @"音乐", @"music_url": @"音乐",
            @"audio": @"音乐", @"audio_url": @"音乐",
            @"images": @"图片", @"img": @"图片", @"image": @"图片",
        };
    });
    for (NSString *key in d) {
        NSString *cat = fieldCat[key.lowercaseString];
        if (cat)
            GWCollectParseItems(d[key], cat, out, depth + 1);
        else if ([d[key] isKindOfClass:[NSDictionary class]] ||
                 [d[key] isKindOfClass:[NSArray class]])
            GWCollectParseItems(d[key], category, out, depth + 1);
    }
}
@interface DYLiteGapWtrwxParseVC : UITableViewController
@property (nonatomic, strong) NSArray<NSDictionary *> *items;
@end
@implementation DYLiteGapWtrwxParseVC
- (void)dismissSelf {
    [self dismissViewControllerAnimated:YES completion:nil];
}
- (NSInteger)tableView:(UITableView *)tv
    numberOfRowsInSection:(NSInteger)s {
    return (NSInteger)self.items.count;
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell =
        [tv dequeueReusableCellWithIdentifier:@"c"] ?:
        [[UITableViewCell alloc]
            initWithStyle:UITableViewCellStyleSubtitle
          reuseIdentifier:@"c"];
    NSDictionary *item = self.items[(NSUInteger)ip.row];
    NSString *level = item[@"level"];
    cell.textLabel.text = level.length
        ? [NSString stringWithFormat:@"%@ · %@", item[@"cat"], level]
        : item[@"cat"];
    cell.detailTextLabel.text = item[@"url"];
    cell.detailTextLabel.numberOfLines = 2;
    return cell;
}
- (void)tableView:(UITableView *)tv
    didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    UIPasteboard.generalPasteboard.string =
        self.items[(NSUInteger)ip.row][@"url"];
    DYLToast(@"链接已复制（长按行可保存到相册）");
}
- (BOOL)tableView:(UITableView *)tv
    shouldShowMenuForRowAtIndexPath:(NSIndexPath *)ip {
    return YES;
}
- (BOOL)tableView:(UITableView *)tv
    canPerformAction:(SEL)action forRowAtIndexPath:(NSIndexPath *)ip
          withSender:(id)sender {
    return action == @selector(copy:);
}
- (void)tableView:(UITableView *)tv performAction:(SEL)action
    forRowAtIndexPath:(NSIndexPath *)ip withSender:(id)sender {
    if (action == @selector(copy:))
        UIPasteboard.generalPasteboard.string =
            self.items[(NSUInteger)ip.row][@"url"];
}
@end
static void GWSaveParseItemToAlbum(NSDictionary *item) {
    NSURL *url = [NSURL URLWithString:item[@"url"]];
    if (!url) return;
    DYLToast(@"正在下载…");
    [[[NSURLSession sharedSession] downloadTaskWithURL:url
        completionHandler:^(NSURL *loc, NSURLResponse *resp,
                            NSError *err) {
        if (!loc || err) {
            dispatch_async(dispatch_get_main_queue(), ^{
                DYLToast(@"下载失败");
            });
            return;
        }
        NSString *ext = url.pathExtension.lowercaseString;
        BOOL isVideo = [@[@"mp4", @"mov", @"m4v"] containsObject:ext] ||
                       [item[@"cat"] isEqualToString:@"视频"];
        NSString *tmp = [NSTemporaryDirectory()
            stringByAppendingPathComponent:
                [NSString stringWithFormat:@"gapwtrwx-%@.%@",
                    NSUUID.UUID.UUIDString,
                    ext.length ? ext : (isVideo ? @"mp4" : @"jpg")]];
        [NSFileManager.defaultManager copyItemAtURL:loc
            toURL:[NSURL fileURLWithPath:tmp] error:nil];
        void (^save)(void) = ^{
            [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
                if (isVideo)
                    [PHAssetChangeRequest
                        creationRequestForAssetFromVideoAtFileURL:
                            [NSURL fileURLWithPath:tmp]];
                else
                    [PHAssetChangeRequest
                        creationRequestForAssetFromImageAtFileURL:
                            [NSURL fileURLWithPath:tmp]];
            } completionHandler:^(BOOL ok, NSError *e) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    DYLToast(ok ? @"已保存到相册" : @"保存失败");
                });
            }];
        };
        if (@available(iOS 14.0, *)) {
            [PHPhotoLibrary
                requestAuthorizationForAccessLevel:PHAccessLevelAddOnly
                handler:^(PHAuthorizationStatus st) {
                    if (st == PHAuthorizationStatusAuthorized ||
                        st == PHAuthorizationStatusLimited)
                        save();
                    else
                        dispatch_async(dispatch_get_main_queue(), ^{
                            DYLToast(@"相册权限未授予");
                        });
                }];
        } else {
            [PHPhotoLibrary requestAuthorization:
                ^(PHAuthorizationStatus st) {
                    if (st == PHAuthorizationStatusAuthorized) save();
                }];
        }
    }] resume];
}
static void GWParseClipboard(void) {
    if (!GWOn("parseFields")) {
        DYLToast(@"先开启「解析接口多字段清单」");
        return;
    }
    NSString *text = UIPasteboard.generalPasteboard.string ?: @"";
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    id json = data ? [NSJSONSerialization JSONObjectWithData:data
                                                     options:0
                                                       error:nil]
                   : nil;
    if (!json) {
        DYLToast(@"剪贴板不是 JSON");
        return;
    }
    NSMutableArray *items = [NSMutableArray array];
    GWCollectParseItems(json, @"资源", items, 0);
    // 去重（同 URL 只留首个分类）。
    NSMutableSet *seen = [NSMutableSet set];
    NSMutableArray *dedup = [NSMutableArray array];
    for (NSDictionary *item in items)
        if (![seen containsObject:item[@"url"]]) {
            [seen addObject:item[@"url"]];
            [dedup addObject:item];
        }
    if (!dedup.count) {
        DYLToast(@"未解析到媒体字段");
        return;
    }
    DYLiteGapWtrwxParseVC *vc = [DYLiteGapWtrwxParseVC new];
    vc.title = [NSString stringWithFormat:@"解析清单 %lu 项",
                                          (unsigned long)dedup.count];
    vc.items = dedup;
    vc.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc]
            initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                 target:vc
                                 action:@selector(dismissSelf)];
    // 长按保存：用上下文菜单（iOS 13+）。
    __weak DYLiteGapWtrwxParseVC *weakVC = vc;
    vc.tableView.contextMenuInteractionEnabled = YES;
    (void)weakVC;
    UINavigationController *nav =
        [[UINavigationController alloc] initWithRootViewController:vc];
    [DYLTopVC() presentViewController:nav animated:YES completion:nil];
    // 保存入口：双击行保存到相册（与点按复制区分）。
    UITapGestureRecognizer *dbl = [[UITapGestureRecognizer alloc]
        initWithTarget:[DYLiteGapWtrwxTarget shared]
                action:@selector(parseDoubleTap:)];
    dbl.numberOfTapsRequired = 2;
    [vc.tableView addGestureRecognizer:dbl];
    // ASSIGN：手势由 vc.tableView 持有，RETAIN 会与 vc 构成循环引用。
    objc_setAssociatedObject(dbl, &kGWState, vc,
                             OBJC_ASSOCIATION_ASSIGN);
}

@implementation DYLiteGapWtrwxTarget (Parse)
- (void)parseDoubleTap:(UITapGestureRecognizer *)g {
    DYLiteGapWtrwxParseVC *vc =
        objc_getAssociatedObject(g, &kGWState);
    UITableView *tv = (UITableView *)g.view;
    NSIndexPath *ip =
        [tv indexPathForRowAtPoint:[g locationInView:tv]];
    if (vc && ip && ip.row < (NSInteger)vc.items.count)
        GWSaveParseItemToAlbum(vc.items[(NSUInteger)ip.row]);
}
@end

#pragma mark - 11 远程配置自动拉取（仅 gap.wtrwx.* 键）

static BOOL GWApplyRemotePayload(id json) {
    if (![json isKindOfClass:[NSDictionary class]]) return NO;
    NSDictionary *root = json;
    NSDictionary *data = [root[@"data"] isKindOfClass:[NSDictionary class]]
        ? root[@"data"] : root;
    NSString *mode = [root[@"mode"] isKindOfClass:[NSString class]]
        ? root[@"mode"] : @"";
    BOOL replace = GWOn("remoteReplace") ||
                   [mode containsString:@"REPLACE"] ||
                   [mode isEqualToString:@"replace"];
    // replace：先清本模块已有键（保留远程地址本身，避免自锁）。
    if (replace) {
        NSDictionary *all = [DYLDefaults() dictionaryRepresentation];
        for (NSString *k in all.allKeys)
            if ([k hasPrefix:@"gap.wtrwx."] &&
                ![k isEqualToString:GWKey("remoteURL")] &&
                ![k isEqualToString:GWKey("remoteAuto")])
                [DYLDefaults() removeObjectForKey:k];
    }
    NSInteger applied = 0;
    for (NSString *k in data) {
        NSString *full = [k hasPrefix:@"gap.wtrwx."]
            ? k : GWKey(k.UTF8String);
        // 只接受本模块键，绝不覆盖宿主或其它模块设置。
        if (![full hasPrefix:@"gap.wtrwx."]) continue;
        id v = data[k];
        if ([v isKindOfClass:[NSNumber class]]) {
            // 布尔与数值都存 NSNumber，DYLBool/DYLDouble 均可读。
            [DYLDefaults() setObject:v forKey:full];
            applied++;
        } else if ([v isKindOfClass:[NSString class]]) {
            DYLSetString(full, v);
            applied++;
        }
    }
    DYLSetDouble(GWKey("remoteLastFetch"),
                 NSDate.date.timeIntervalSince1970);
    DYLPostSettingsChanged(nil);
    DYLToast([NSString stringWithFormat:@"远程配置已应用 %ld 项",
                                        (long)applied]);
    return applied > 0;
}
static void GWFetchRemote(BOOL manual) {
    if (!GWOn("remoteAuto") && !manual) return;
    NSString *urlStr = GWStr("remoteURL");
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url || ![url.scheme isEqualToString:@"https"]) {
        if (manual) DYLToast(@"远程地址须为 https");
        return;
    }
    if (!manual) {
        double hours = MIN(MAX(GWNum("remoteHours", 24), 1), 720);
        double last = GWNum("remoteLastFetch", 0);
        if (last > 0 &&
            NSDate.date.timeIntervalSince1970 - last < hours * 3600)
            return;
    }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.timeoutInterval = 15;
    req.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    [[[NSURLSession sharedSession] dataTaskWithRequest:req
        completionHandler:^(NSData *data, NSURLResponse *resp,
                            NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            id json = data
                ? [NSJSONSerialization JSONObjectWithData:data
                                                  options:0 error:nil]
                : nil;
            if (err || !json || !GWApplyRemotePayload(json)) {
                if (manual) DYLToast(@"远程配置拉取失败");
            }
        });
    }] resume];
}

#pragma mark - Panel

typedef struct { const char *key, *title; } GWRow;
static const GWRow kSwitchRows[] = {
    {"commentPause", "1 查看评论暂停视频"},
    {"loginAutoClose", "2 登录成功后自动关闭登录页"},
    {"hideStarMall", "3 隐藏消息星光商城"},
    {"hideMineAICreate", "4 隐藏我的页AI创作"},
    {"hideCommentCollect", "5 隐藏评论区收藏入口"},
    {"hideLiveCompanion", "6 隐藏直播伴侣提示"},
    {"friendFilter", "7 推荐流朋友视频过滤"},
    {"exactCounts", "8 显示完整互动数"},
    {"saveSidecar", "9 保存附带信息(作者/链接/文案/时间)"},
    {"parseFields", "10 解析接口多字段清单"},
    {"remoteAuto", "11 远程配置自动拉取(仅本模块键)"},
    {"remoteReplace", "11b 远程配置 replace 模式"},
    {"floatEdgeDock", "12 浮钮四边贴边+定时收边"},
    {"floatCoordReset", "13 浮钮坐标设置与复位"},
};
static const GWRow kNumberRows[] = {
    {"loginCloseDelay", "登录关闭延迟秒(默认0.8)"},
    {"floatEdge", "贴边 0右 1左 2上 3下"},
    {"floatDockSec", "收边等待秒(默认4)"},
    {"floatSpeedX", "倍速钮坐标X(0不改)"},
    {"floatSpeedY", "倍速钮坐标Y(0不改)"},
    {"floatClearX", "清屏钮坐标X(0不改)"},
    {"floatClearY", "清屏钮坐标Y(0不改)"},
    {"remoteHours", "远程拉取间隔小时(默认24)"},
};

@interface DYLiteGapWtrwxPanelVC : UIViewController <UITextFieldDelegate>
@end
@implementation DYLiteGapWtrwxPanelVC
- (void)switchChanged:(UISwitch *)sw {
    const char *key = kSwitchRows[sw.tag].key;
    DYLSetBool(GWKey(key), sw.isOn);
    DYLPostSettingsChanged(GWKey(key));
    DYLiteGapWtrwxRefresh();
}
- (void)numberChanged:(UITextField *)tf {
    const char *key = kNumberRows[tf.tag].key;
    DYLSetDouble(GWKey(key), tf.text.doubleValue);
    DYLPostSettingsChanged(GWKey(key));
    DYLiteGapWtrwxRefresh();
}
- (void)remoteURLChanged:(UITextField *)tf {
    DYLSetString(GWKey("remoteURL"),
                 tf.text.length ? tf.text : nil);
    DYLPostSettingsChanged(GWKey("remoteURL"));
}
- (void)actionTap:(UIButton *)b {
    [self.view endEditing:YES];
    switch (b.tag) {
        case 0: GWSaveSidecar(); break;
        case 1: GWParseClipboard(); break;
        case 2: GWFetchRemote(YES); break;
        case 3: GWApplyFloatCoords(); break;
        case 4: GWResetFloatCoords(); break;
        default: break;
    }
}
- (void)closeTap {
    [self dismissViewControllerAnimated:YES completion:nil];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Wtrwx缺口补齐";
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc]
            initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                 target:self action:@selector(closeTap)];
    UIScrollView *scroll = [[UIScrollView alloc]
        initWithFrame:self.view.bounds];
    scroll.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.view addSubview:scroll];
    CGFloat w = self.view.bounds.size.width, y = 16;
    UILabel *note = [[UILabel alloc]
        initWithFrame:CGRectMake(16, y, w - 32, 54)];
    note.numberOfLines = 0;
    note.font = [UIFont systemFontOfSize:12];
    note.textColor = UIColor.secondaryLabelColor;
    note.text = @"对照 Wtrwx/DYYY（MIT，致谢开源）功能清单自写，"
                @"13 项默认关。识别不到宿主元素时静默跳过；"
                @"远程配置只写 gap.wtrwx.* 键。";
    [scroll addSubview:note];
    y += 62;
    NSUInteger nSwitch = sizeof(kSwitchRows) / sizeof(kSwitchRows[0]);
    for (NSUInteger i = 0; i < nSwitch; i++) {
        UILabel *label = [[UILabel alloc]
            initWithFrame:CGRectMake(16, y, w - 96, 36)];
        label.text = @(kSwitchRows[i].title);
        label.font = [UIFont systemFontOfSize:14];
        label.numberOfLines = 2;
        [scroll addSubview:label];
        UISwitch *sw = [[UISwitch alloc]
            initWithFrame:CGRectMake(w - 72, y + 2, 56, 32)];
        sw.tag = (NSInteger)i;
        sw.on = GWOn(kSwitchRows[i].key);
        [sw addTarget:self action:@selector(switchChanged:)
            forControlEvents:UIControlEventValueChanged];
        [scroll addSubview:sw];
        y += 44;
    }
    y += 8;
    NSUInteger nNum = sizeof(kNumberRows) / sizeof(kNumberRows[0]);
    for (NSUInteger i = 0; i < nNum; i++) {
        UILabel *label = [[UILabel alloc]
            initWithFrame:CGRectMake(16, y, w - 136, 36)];
        label.text = @(kNumberRows[i].title);
        label.font = [UIFont systemFontOfSize:13];
        label.numberOfLines = 2;
        [scroll addSubview:label];
        UITextField *tf = [[UITextField alloc]
            initWithFrame:CGRectMake(w - 112, y + 2, 96, 32)];
        tf.tag = (NSInteger)i;
        tf.borderStyle = UITextBorderStyleRoundedRect;
        tf.keyboardType = UIKeyboardTypeDecimalPad;
        tf.textAlignment = NSTextAlignmentRight;
        double v = GWNum(kNumberRows[i].key, 0);
        tf.text = v == 0 ? @"" : [NSString stringWithFormat:@"%g", v];
        tf.placeholder = @"0";
        [tf addTarget:self action:@selector(numberChanged:)
            forControlEvents:UIControlEventEditingDidEnd];
        [scroll addSubview:tf];
        y += 44;
    }
    UILabel *urlLabel = [[UILabel alloc]
        initWithFrame:CGRectMake(16, y, w - 32, 24)];
    urlLabel.text = @"远程配置地址（https，用户自填）";
    urlLabel.font = [UIFont systemFontOfSize:13];
    [scroll addSubview:urlLabel];
    y += 28;
    UITextField *urlField = [[UITextField alloc]
        initWithFrame:CGRectMake(16, y, w - 32, 36)];
    urlField.borderStyle = UITextBorderStyleRoundedRect;
    urlField.keyboardType = UIKeyboardTypeURL;
    urlField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    urlField.autocorrectionType = UITextAutocorrectionTypeNo;
    urlField.placeholder = @"https://example.com/config.json";
    urlField.text = GWStr("remoteURL");
    [urlField addTarget:self action:@selector(remoteURLChanged:)
        forControlEvents:UIControlEventEditingDidEnd];
    [scroll addSubview:urlField];
    y += 52;
    NSArray<NSString *> *actions = @[
        @"生成当前作品附带信息", @"解析剪贴板 JSON 清单",
        @"立即拉取远程配置", @"应用浮钮坐标", @"浮钮位置复位",
    ];
    for (NSUInteger i = 0; i < actions.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.frame = CGRectMake(16, y, w - 32, 42);
        b.tag = (NSInteger)i;
        [b setTitle:actions[i] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:15];
        b.backgroundColor = UIColor.secondarySystemBackgroundColor;
        b.layer.cornerRadius = 10;
        [b addTarget:self action:@selector(actionTap:)
            forControlEvents:UIControlEventTouchUpInside];
        [scroll addSubview:b];
        y += 52;
    }
    scroll.contentSize = CGSizeMake(w, y + 24);
}
@end

void DYLiteGapWtrwxPresentPanel(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top) return;
        DYLiteGapWtrwxPanelVC *vc = [DYLiteGapWtrwxPanelVC new];
        UINavigationController *nav =
            [[UINavigationController alloc] initWithRootViewController:vc];
        [top presentViewController:nav animated:YES completion:nil];
    });
}

#pragma mark - Install / refresh

static NSTimer *gTimer = nil;
static BOOL gInstalled = NO;
static void GWTick(void) {
    if (!GWScanAnyOn()) {
        GWRestoreAll();
        GWCommentPauseTick(); // 关开关时恢复被暂停的播放
        return;
    }
    // 每轮先恢复再应用：关掉单项即还原，exactCounts 不叠加改字。
    GWRestoreAll();
    GWCommentPauseTick();
    GWLoginTick();
    GWHideTick();
    GWFriendTick();
    GWExactTick();
    GWFloatTick();
}
void DYLiteGapWtrwxRefresh(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!gInstalled) return;
        if (GWScanAnyOn()) {
            if (!gTimer)
                gTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                    repeats:YES block:^(NSTimer *t) { GWTick(); }];
            GWTick();
        } else {
            [gTimer invalidate];
            gTimer = nil;
            GWRestoreAll();
            GWCommentPauseTick();
        }
        if (GWOn("remoteAuto")) GWFetchRemote(NO);
    });
}
void DYLiteGapWtrwxInstall(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gInstalled) {
            DYLiteGapWtrwxRefresh();
            return;
        }
        gInstalled = YES;
        [NSNotificationCenter.defaultCenter
            addObserverForName:DYLiteSettingsChangedNotification
                        object:nil
                         queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *note) {
                        DYLiteGapWtrwxRefresh();
                    }];
        DYLiteGapWtrwxRefresh();
    });
}
