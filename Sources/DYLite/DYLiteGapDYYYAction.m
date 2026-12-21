// DYLiteGapDYYYAction.m — 见 .h 对照结论（29 项，gap.dyyyaction.*，默认关）
// 自写实现，仅用 DYLiteCore API + 公开 UIKit/AVFoundation/Photos。
// 无新 hook：窗口手势（同时识别、不取消宿主触摸）+ 1s 有界扫描
// （任一相关开关开才跑）。改动存原值于关联对象，关开关恢复。

#import "DYLiteGapDYYYAction.h"
#import "DYLiteCore.h"
#import <AVFoundation/AVFoundation.h>
#import <Photos/Photos.h>
#import <objc/runtime.h>
#include <math.h>
#include <stdlib.h>

static NSString *GAKey(const char *s) {
    return [@"gap.dyyyaction." stringByAppendingString:@(s)];
}
static BOOL GAOn(const char *s) { return DYLBool(GAKey(s), NO); }
static double GANum(const char *s, double d) { return DYLDouble(GAKey(s), d); }
static NSString *GAStr(const char *s) { return DYLString(GAKey(s)) ?: @""; }

typedef struct { const char *key, *title, *group; } GABoolRow;
static const GABoolRow kBoolRows[] = {
    {"lpMenu", "自有长按菜单(载体)", "长按面板"},
    {"lpSaveVideo", "长按保存当前视频", "长按面板"},
    {"lpSaveCover", "长按保存视频封面", "长按面板"},
    {"lpSaveAudio", "长按保存视频音乐", "长按面板"},
    {"lpCurrentImage", "长按保存当前图片", "长按面板"},
    {"lpAllImages", "长按保存所有图片", "长按面板"},
    {"lpLivePhoto", "长按保存实况", "长按面板"},
    {"lpCreateVideo", "长按制作视频", "长按面板"},
    {"lpCopyText", "长按复制视频文案", "长按面板"},
    {"lpCopyLink", "长按复制分享链接", "长按面板"},
    {"lpApiDownload", "长按接口解析下载", "长按面板"},
    {"lpFilterUser", "长按过滤用户", "长按面板"},
    {"lpFilterTitle", "长按过滤文案", "长按面板"},
    {"lpTimerClose", "长按定时关闭", "长按面板"},
    {"modernPanel", "新版长按面板样式", "双击与入口"},
    {"dmMenu", "自有双击菜单(载体)", "双击与入口"},
    {"dmCreateVideo", "双击菜单·制作视频", "双击与入口"},
    {"disableSettingsGesture", "禁用双指长按入口", "双击与入口"},
    {"sidebarEntrance", "左侧边栏快捷入口", "双击与入口"},
    {"floatSpeed", "快捷倍速按钮(载体)", "悬浮按钮"},
    {"floatSpeedAutoRestore", "自动恢复默认倍速", "悬浮按钮"},
    {"floatSpeedShowX", "倍速按钮显示后缀", "悬浮按钮"},
    {"floatClear", "一键清屏按钮(载体)", "悬浮按钮"},
};
static const NSUInteger kBoolCount = sizeof(kBoolRows) / sizeof(kBoolRows[0]);
typedef struct { const char *key, *title, *group, *kind, *hint; } GAValRow;
static const GAValRow kValRows[] = {
    {"elementScale", "右侧栏缩放度", "双击与入口", "d", "1"},
    {"floatSpeedList", "快捷倍速数值(逗号)", "悬浮按钮", "s", "1,1.25,1.5,2"},
    {"floatDefaultSpeed", "默认倍速", "悬浮按钮", "d", "1"},
    {"floatSpeedSize", "倍速按钮大小", "悬浮按钮", "d", "44"},
    {"floatSpeedAlpha", "倍速按钮透明度0-1", "悬浮按钮", "d", "0.9"},
    {"floatClearSize", "清屏按钮大小", "悬浮按钮", "d", "40"},
    {"apiTemplate", "接口模板(含{url})", "长按面板", "s", "https://…?url={url}"},
};
static const NSUInteger kValCount = sizeof(kValRows) / sizeof(kValRows[0]);
static const char *kIconNames[] = {"likeBefore", "likeAfter", "comment",
                                   "unfavorite", "favorite", "share", "clear"};
static const char *kIconTitles[] = {"未点赞图标", "已点赞图标", "评论图标",
                                    "未收藏图标", "已收藏图标", "分享图标",
                                    "清屏按钮图标"};

static BOOL gInstalled = NO, gClearActive = NO;
static NSTimer *gTimer = nil, *gCloseTimer = nil;
static char kOrigImage, kOrigTransform, kOrigHidden, kOurs, kGestureOrig;
static const NSInteger kTagSpeed = 0x47415301, kTagClear = 0x47415302,
                       kTagEdge = 0x47415303, kTagPanel = 0x47415304;

#pragma mark - View / model probing (heuristics, silent on miss)

static UIWindow *GAWindow(void) {
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:[UIWindowScene class]])
            for (UIWindow *w in ((UIWindowScene *)s).windows)
                if (w.isKeyWindow) return w;
    return UIApplication.sharedApplication.windows.firstObject;
}
static NSArray<UIView *> *GAAllViews(void) {
    UIWindow *w = GAWindow();
    if (!w) return @[];
    NSMutableArray *out = [NSMutableArray arrayWithObject:w];
    for (NSUInteger i = 0; i < out.count && out.count < 4000; i++)
        [out addObjectsFromArray:((UIView *)out[i]).subviews];
    return out;
}
static BOOL GAIsOurs(UIView *v) {
    for (UIView *p = v; p; p = p.superview)
        if (objc_getAssociatedObject(p, &kOurs) || p.tag == kTagPanel)
            return YES;
    return NO;
}
static id GAGet(id o, NSArray<NSString *> *keys) {
    if (!o) return nil;
    for (NSString *k in keys) {
        id v = nil;
        @try { v = [o valueForKey:k]; } @catch (__unused NSException *e) {}
        if (v && v != [NSNull null]) return v;
    }
    return nil;
}
static NSString *GAURLString(id v) {
    if ([v isKindOfClass:[NSURL class]]) return ((NSURL *)v).absoluteString;
    if ([v isKindOfClass:[NSString class]] &&
        [(NSString *)v hasPrefix:@"http"]) return v;
    if ([v isKindOfClass:[NSArray class]])
        for (id e in (NSArray *)v) { NSString *u = GAURLString(e); if (u) return u; }
    if (v && ![v isKindOfClass:[NSNumber class]])
        return GAURLString(GAGet(v, @[@"urlList", @"url_list", @"url",
                                      @"uri", @"downloadUrl"]));
    return nil;
}
static id GAModel(void) {
    NSArray *mk = @[@"awemeModel", @"model", @"itemModel", @"aweme",
                    @"dataModel", @"currentModel", @"videoModel"];
    for (UIView *v in GAAllViews()) {
        if (GAIsOurs(v)) continue;
        for (id o = v; o; o = [o nextResponder]) {
            id m = GAGet(o, mk);
            if (m && GAGet(m, @[@"awemeId", @"aweme_id", @"desc",
                                @"descriptionString", @"video", @"author"]))
                return m;
            if ([o isKindOfClass:[UIViewController class]]) break;
        }
    }
    return nil;
}
static NSString *GAModelString(id m, NSArray *keys) {
    id v = GAGet(m, keys);
    return [v isKindOfClass:[NSString class]] ? v : nil;
}
static NSString *GADesc(id m) {
    return GAModelString(m, @[@"descriptionString", @"desc", @"title"]) ?: @"";
}
static NSString *GAAuthor(id m) {
    id a = GAGet(m, @[@"author", @"authorInfo", @"user"]);
    NSString *n = GAModelString(a, @[@"nickname", @"name", @"uniqueId",
                                     @"shortId", @"uid"]);
    return n ?: (GAModelString(m, @[@"authorName", @"nickname"]) ?: @"");
}
static NSString *GAShareLink(id m) {
    NSString *u = GAURLString(GAGet(m, @[@"shareURL", @"shareUrl",
                                         @"share_info", @"shareInfo"]));
    if (u) return u;
    NSString *mid = GAModelString(m, @[@"awemeId", @"aweme_id", @"itemId"]);
    if (!mid) { id n = GAGet(m, @[@"awemeId", @"itemId"]);
                if ([n isKindOfClass:[NSNumber class]]) mid = [n stringValue]; }
    return mid.length ? [@"https://www.douyin.com/video/"
                         stringByAppendingString:mid] : nil;
}
static NSString *GAVideoURL(id m) {
    id v = GAGet(m, @[@"video", @"videoInfo"]);
    return GAURLString(GAGet(v, @[@"playAddr", @"play_addr", @"downloadAddr",
                                  @"download_addr", @"playUrl"]))
        ?: GAURLString(GAGet(m, @[@"playAddr", @"videoUrl", @"playUrl"]));
}
static NSString *GACoverURL(id m) {
    id v = GAGet(m, @[@"video", @"videoInfo"]);
    return GAURLString(GAGet(v, @[@"cover", @"originCover", @"dynamicCover",
                                  @"coverUrl"]))
        ?: GAURLString(GAGet(m, @[@"cover", @"coverUrl", @"poster"]));
}
static NSString *GAAudioURL(id m) {
    id mu = GAGet(m, @[@"music", @"musicInfo", @"audio"]);
    return GAURLString(GAGet(mu, @[@"playUrl", @"play_url", @"url",
                                   @"audioUrl", @"downloadUrl"]));
}
static NSArray<NSString *> *GAImageURLs(id m) {
    NSMutableArray *out = [NSMutableArray array];
    id list = GAGet(m, @[@"imageList", @"images", @"image_list", @"photos"]);
    if ([list isKindOfClass:[NSArray class]])
        for (id e in (NSArray *)list) {
            NSString *u = GAURLString(GAGet(e, @[@"urlList", @"url_list",
                                                 @"url", @"downloadUrl"]))
                          ?: GAURLString(e);
            if (u && ![out containsObject:u]) [out addObject:u];
        }
    return out;
}
static AVPlayer *GAPlayer(void) {
    for (UIView *v in GAAllViews()) {
        if ([v.layer isKindOfClass:[AVPlayerLayer class]])
            return ((AVPlayerLayer *)v.layer).player;
        id p = GAGet(v, @[@"player"]);
        if ([p isKindOfClass:[AVPlayer class]]) return p;
    }
    return nil;
}

#pragma mark - Save / share helpers

static void GASaveFile(NSString *path, BOOL video) {
    [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
        if (video) [PHAssetChangeRequest
            creationRequestForAssetFromVideoAtFileURL:
                [NSURL fileURLWithPath:path]];
        else [PHAssetChangeRequest
            creationRequestForAssetFromImageAtFileURL:
                [NSURL fileURLWithPath:path]];
    } completionHandler:^(BOOL ok, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            DYLToast(ok ? @"已保存到相册" : @"保存失败(相册权限/格式)");
        });
    }];
}
static void GADownload(NSString *url, NSString *ext,
                       void (^done)(NSString *_Nullable)) {
    if (!url.length) { DYLToast(@"未探测到地址"); done(nil); return; }
    DYLToast(@"正在下载…");
    NSURLSessionDownloadTask *t = [NSURLSession.sharedSession
        downloadTaskWithURL:[NSURL URLWithString:url]
        completionHandler:^(NSURL *loc, NSURLResponse *r, NSError *e) {
            NSString *path = nil;
            if (loc && !e) {
                path = [NSTemporaryDirectory() stringByAppendingPathComponent:
                    [NSString stringWithFormat:@"gap-%@.%@",
                        NSUUID.UUID.UUIDString, ext ?: @"bin"]];
                [NSFileManager.defaultManager moveItemAtURL:loc
                    toURL:[NSURL fileURLWithPath:path] error:nil];
            }
            dispatch_async(dispatch_get_main_queue(), ^{ done(path); });
        }];
    [t resume];
}
static void GASaveURL(NSString *url, NSString *ext, BOOL video) {
    GADownload(url, ext, ^(NSString *p) {
        if (p) GASaveFile(p, video); else DYLToast(@"下载失败");
    });
}
static void GAShareFile(NSString *path) {
    UIViewController *top = DYLTopVC();
    if (!top || !path) { DYLToast(@"未找到文件"); return; }
    UIActivityViewController *a = [[UIActivityViewController alloc]
        initWithActivityItems:@[[NSURL fileURLWithPath:path]]
        applicationActivities:nil];
    a.popoverPresentationController.sourceView = top.view;
    a.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetMidX(top.view.bounds),
                   CGRectGetMidY(top.view.bounds), 1, 1);
    [top presentViewController:a animated:YES completion:nil];
}
static UIImage *GALargestVisibleImage(void) {
    UIImage *best = nil; CGFloat area = 0;
    for (UIView *v in GAAllViews()) {
        if (GAIsOurs(v) || ![v isKindOfClass:[UIImageView class]] ||
            v.hidden || v.alpha < 0.05) continue;
        UIImageView *iv = (UIImageView *)v;
        CGFloat a = iv.bounds.size.width * iv.bounds.size.height;
        if (iv.image && a > area && a > 20000) { area = a; best = iv.image; }
    }
    return best;
}

@interface DYLiteGapDYYYActionTarget : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)modernTap:(UIButton *)b;
- (void)modernDismiss:(UITapGestureRecognizer *)g;
@end

#pragma mark - Actions (long-press / double-tap menu items)

static NSArray<NSString *> *GAList(const char *key) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *s in [GAStr(key) componentsSeparatedByCharactersInSet:
            [NSCharacterSet characterSetWithCharactersInString:@",\n"]]) {
        NSString *t = [s stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (t.length && ![out containsObject:t]) [out addObject:t];
    }
    return out;
}
static void GASetList(const char *key, NSArray<NSString *> *list) {
    DYLSetString(GAKey(key), list.count ? [list componentsJoinedByString:@","]
                                        : nil);
    DYLPostSettingsChanged(GAKey(key));
}
static void GAToggleFilter(const char *key, NSString *value, NSString *what) {
    if (!value.length) { DYLToast(@"未探测到内容"); return; }
    NSMutableArray *list = [GAList(key) mutableCopy];
    BOOL exists = [list containsObject:value];
    UIViewController *top = DYLTopVC();
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:[NSString stringWithFormat:@"过滤%@",
                                  what]
        message:value preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction
        actionWithTitle:exists ? @"取消过滤" : @"添加过滤"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            if (exists) [list removeObject:value]; else [list addObject:value];
            GASetList(key, list);
            DYLToast(exists ? @"已取消过滤" : @"已加入过滤名单(面板可复制)");
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [top presentViewController:a animated:YES completion:nil];
}
static void GAScheduleClose(double minutes) {
    [gCloseTimer invalidate]; gCloseTimer = nil;
    if (minutes <= 0) {
        DYLSetDouble(GAKey("timerFireAt"), 0);
        DYLToast(@"定时关闭已取消"); return;
    }
    DYLSetDouble(GAKey("timerFireAt"),
                 NSDate.date.timeIntervalSince1970 + minutes * 60);
    gCloseTimer = [NSTimer scheduledTimerWithTimeInterval:minutes * 60
        repeats:NO block:^(NSTimer *t) {
            DYLSetDouble(GAKey("timerFireAt"), 0);
            UIViewController *top = DYLTopVC();
            UIAlertController *a = [UIAlertController
                alertControllerWithTitle:@"定时关闭"
                message:@"定时关闭时间已到，是否关闭抖音？"
                preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:@"关闭"
                style:UIAlertActionStyleDestructive
                handler:^(UIAlertAction *x) { exit(0); }]];
            [a addAction:[UIAlertAction actionWithTitle:@"取消"
                style:UIAlertActionStyleCancel handler:nil]];
            [top presentViewController:a animated:YES completion:nil];
        }];
    DYLToast([NSString stringWithFormat:@"%.0f 分钟后提醒关闭", minutes]);
}
static void GAPromptTimer(void) {
    UIViewController *top = DYLTopVC();
    double fire = GANum("timerFireAt", 0);
    BOOL active = fire > NSDate.date.timeIntervalSince1970;
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:@"定时关闭"
        message:active ? [NSString stringWithFormat:@"还剩 %.0f 分钟",
                          (fire - NSDate.date.timeIntervalSince1970) / 60]
                       : @"输入分钟数"
        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.keyboardType = UIKeyboardTypeNumberPad; tf.placeholder = @"分钟";
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"确定"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            GAScheduleClose(a.textFields.firstObject.text.doubleValue);
        }]];
    if (active)
        [a addAction:[UIAlertAction actionWithTitle:@"取消定时"
            style:UIAlertActionStyleDestructive
            handler:^(UIAlertAction *x) { GAScheduleClose(0); }]];
    [a addAction:[UIAlertAction actionWithTitle:@"关闭"
        style:UIAlertActionStyleCancel handler:nil]];
    [top presentViewController:a animated:YES completion:nil];
}
static void GAApiDownload(id m) {
    NSString *tpl = GAStr("apiTemplate");
    NSString *link = GAShareLink(m);
    if (![tpl containsString:@"{url}"] || !link) {
        DYLToast(@"先在面板填接口模板(含{url})"); return;
    }
    NSString *enc = [link stringByAddingPercentEncodingWithAllowedCharacters:
        NSCharacterSet.URLQueryAllowedCharacterSet];
    NSURL *u = [NSURL URLWithString:
        [tpl stringByReplacingOccurrencesOfString:@"{url}" withString:enc]];
    if (!u) { DYLToast(@"接口模板无效"); return; }
    DYLToast(@"接口解析中…");
    NSURLSessionConfiguration *cfg =
        NSURLSessionConfiguration.ephemeralSessionConfiguration;
    cfg.HTTPCookieStorage = nil;
    cfg.HTTPCookieAcceptPolicy = NSHTTPCookieAcceptPolicyNever;
    [[[NSURLSession sessionWithConfiguration:cfg]
        dataTaskWithURL:u completionHandler:^(NSData *d, NSURLResponse *r,
                                              NSError *e) {
        NSString *body = d ? [[NSString alloc] initWithData:d
            encoding:NSUTF8StringEncoding] : nil;
        NSString *found = nil;
        if (body) {
            NSRegularExpression *re = [NSRegularExpression
                regularExpressionWithPattern:
                    @"https?://[^\"'\\\\ ]+\\.(mp4|mov|jpg|png|webp)[^\"'\\\\ ]*"
                options:0 error:nil];
            NSTextCheckingResult *hit = [re firstMatchInString:body options:0
                range:NSMakeRange(0, body.length)];
            if (hit) found = [body substringWithRange:hit.range];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!found) { DYLToast(@"接口未返回媒体地址"); return; }
            BOOL video = [found containsString:@".mp4"] ||
                         [found containsString:@".mov"];
            GASaveURL(found, video ? @"mp4" : @"jpg", video);
        });
    }] resume];
}
static void GASaveLive(id m, BOOL all) {
    NSArray *imgs = GAImageURLs(m);
    NSString *cover = imgs.firstObject ?: GACoverURL(m);
    NSString *video = GAVideoURL(m);
    if (!video || !cover) { DYLToast(@"未探测到实况视频/封面"); return; }
    // Best-effort paired save; without matching content identifiers the
    // system may reject pairing, then fall back to separate saves.
    GADownload(video, @"mov", ^(NSString *vp) {
        if (!vp) { DYLToast(@"实况视频下载失败"); return; }
        GADownload(cover, @"jpg", ^(NSString *ip) {
            if (!ip) { GASaveFile(vp, YES); return; }
            [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
                PHAssetCreationRequest *req =
                    [PHAssetCreationRequest creationRequestForAsset];
                [req addResourceWithType:PHAssetResourceTypePhoto
                    fileURL:[NSURL fileURLWithPath:ip] options:nil];
                [req addResourceWithType:PHAssetResourceTypePairedVideo
                    fileURL:[NSURL fileURLWithPath:vp] options:nil];
            } completionHandler:^(BOOL ok, NSError *e) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (ok) DYLToast(all ? @"实况已保存(全部需逐条长按)"
                                         : @"实况已保存");
                    else { GASaveFile(vp, YES); GASaveFile(ip, NO);
                           DYLToast(@"实况配对失败，已分别保存"); }
                });
            }];
        });
    });
}
static void GADoAction(NSString *action) {
    id m = GAModel();
    if ([action isEqualToString:@"saveVideo"])
        GASaveURL(GAVideoURL(m), @"mp4", YES);
    else if ([action isEqualToString:@"saveCover"])
        GASaveURL(GACoverURL(m), @"jpg", NO);
    else if ([action isEqualToString:@"saveAudio"])
        GADownload(GAAudioURL(m), @"m4a", ^(NSString *p) {
            if (p) GAShareFile(p); else DYLToast(@"未探测到音频");
        });
    else if ([action isEqualToString:@"currentImage"]) {
        NSArray *imgs = GAImageURLs(m);
        if (imgs.count) GASaveURL(imgs.firstObject, @"jpg", NO);
        else if (GALargestVisibleImage())
            UIImageWriteToSavedPhotosAlbum(GALargestVisibleImage(),
                                           nil, nil, nil),
            DYLToast(@"已保存当前图片");
        else DYLToast(@"未找到图片");
    } else if ([action isEqualToString:@"allImages"]) {
        NSArray *imgs = GAImageURLs(m);
        if (!imgs.count) { DYLToast(@"未探测到图片列表"); return; }
        for (NSString *u in imgs) GASaveURL(u, @"jpg", NO);
        DYLToast([NSString stringWithFormat:@"正在保存 %lu 张",
                  (unsigned long)imgs.count]);
    } else if ([action isEqualToString:@"livePhoto"]) GASaveLive(m, NO);
    else if ([action isEqualToString:@"createVideo"])
        GADownload(GAVideoURL(m), @"mp4", ^(NSString *p) {
            if (p) GAShareFile(p);
            else DYLToast(@"未探测到视频，无法制作");
        });
    else if ([action isEqualToString:@"copyText"]) {
        NSString *d = GADesc(m);
        if (d.length) { UIPasteboard.generalPasteboard.string = d;
                        DYLToast(@"文案已复制"); }
        else DYLToast(@"未探测到文案");
    } else if ([action isEqualToString:@"copyLink"]) {
        NSString *u = GAShareLink(m);
        if (u) { UIPasteboard.generalPasteboard.string = u;
                 DYLToast(@"链接已复制"); }
        else DYLToast(@"未探测到链接");
    } else if ([action isEqualToString:@"api"]) GAApiDownload(m);
    else if ([action isEqualToString:@"filterUser"])
        GAToggleFilter("filterUsers", GAAuthor(m), @"用户");
    else if ([action isEqualToString:@"filterTitle"]) {
        NSString *d = GADesc(m);
        GAToggleFilter("filterTitles",
            d.length > 20 ? [d substringToIndex:20] : d, @"文案");
    } else if ([action isEqualToString:@"timer"]) GAPromptTimer();
}
typedef struct { const char *key, *title, *action; } GAMenuItem;
static const GAMenuItem kLPItems[] = {
    {"lpSaveVideo", "保存视频", "saveVideo"},
    {"lpSaveCover", "保存封面", "saveCover"},
    {"lpSaveAudio", "保存音频", "saveAudio"},
    {"lpCurrentImage", "保存当前图片", "currentImage"},
    {"lpAllImages", "保存所有图片", "allImages"},
    {"lpLivePhoto", "保存实况", "livePhoto"},
    {"lpCreateVideo", "制作视频", "createVideo"},
    {"lpCopyText", "复制文案", "copyText"},
    {"lpCopyLink", "复制链接", "copyLink"},
    {"lpApiDownload", "接口保存", "api"},
    {"lpFilterUser", "过滤用户", "filterUser"},
    {"lpFilterTitle", "过滤文案", "filterTitle"},
    {"lpTimerClose", "定时关闭", "timer"},
};
static void GAShowMenu(BOOL doubleTap) {
    UIViewController *top = DYLTopVC();
    if (!top || [top isKindOfClass:[UIAlertController class]]) return;
    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    if (doubleTap) {
        if (GAOn("dmCreateVideo"))
            [items addObject:@{@"title": @"制作视频",
                               @"action": @"createVideo"}];
    } else {
        for (NSUInteger i = 0; i < sizeof(kLPItems) / sizeof(kLPItems[0]); i++)
            if (GAOn(kLPItems[i].key))
                [items addObject:@{@"title": @(kLPItems[i].title),
                                   @"action": @(kLPItems[i].action)}];
    }
    if (!items.count) {
        DYLToast(doubleTap ? @"双击菜单子项全关" : @"长按菜单子项全关");
        return;
    }
    if (!doubleTap && GAOn("modernPanel")) {
        // Own modern-style horizontal grid panel (host panel untouched).
        UIView *dim = [[UIView alloc] initWithFrame:top.view.bounds];
        dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
        dim.tag = kTagPanel;
        objc_setAssociatedObject(dim, &kOurs, @YES,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        NSUInteger cols = 4;
        CGFloat cell = 72;
        NSUInteger rows = (items.count + cols - 1) / cols;
        UIView *card = [[UIView alloc] initWithFrame:CGRectMake(
            16, top.view.bounds.size.height - rows * cell - 70,
            top.view.bounds.size.width - 32, rows * cell + 24)];
        card.backgroundColor = [UIColor colorWithWhite:0.12 alpha:0.92];
        card.layer.cornerRadius = 20;
        [dim addSubview:card];
        [items enumerateObjectsUsingBlock:^(NSDictionary *it, NSUInteger i,
                                            BOOL *stop) {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
            CGFloat w = card.bounds.size.width / cols;
            b.frame = CGRectMake((i % (NSUInteger)cols) * w,
                                 12 + (i / (NSUInteger)cols) * cell, w, cell);
            [b setTitle:it[@"title"] forState:UIControlStateNormal];
            b.titleLabel.font = [UIFont systemFontOfSize:13];
            b.titleLabel.numberOfLines = 2;
            b.titleLabel.textAlignment = NSTextAlignmentCenter;
            [b setTitleColor:UIColor.whiteColor
                    forState:UIControlStateNormal];
            b.accessibilityIdentifier = it[@"action"];
            [b addTarget:[DYLiteGapDYYYActionTarget shared]
                action:@selector(modernTap:)
                forControlEvents:UIControlEventTouchUpInside];
            [card addSubview:b];
        }];
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
            initWithTarget:[DYLiteGapDYYYActionTarget shared]
            action:@selector(modernDismiss:)];
        [dim addGestureRecognizer:tap];
        [top.view addSubview:dim];
        return;
    }
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:doubleTap ? @"双击菜单" : @"长按菜单"
        message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSDictionary *it in items) {
        NSString *act = it[@"action"];
        [a addAction:[UIAlertAction actionWithTitle:it[@"title"]
            style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *x) { GADoAction(act); }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = top.view;
    a.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetMidX(top.view.bounds),
                   CGRectGetMidY(top.view.bounds), 1, 1);
    [top presentViewController:a animated:YES completion:nil];
}

#pragma mark - Icons / element scale / clear / filter reminder

static NSString *GAIconDir(void) {
    NSString *dir = [NSSearchPathForDirectoriesInDomains(
        NSLibraryDirectory, NSUserDomainMask, YES).firstObject
        stringByAppendingPathComponent:@"DYLiteGapDYYYAction/icons"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir
        withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}
static UIImage *GAIconImage(const char *name) {
    return [UIImage imageWithContentsOfFile:[GAIconDir()
        stringByAppendingPathComponent:
            [NSString stringWithFormat:@"%s.png", name]]];
}
static void GARestoreView(UIView *v) {
    id img = objc_getAssociatedObject(v, &kOrigImage);
    if (img && [v isKindOfClass:[UIImageView class]])
        ((UIImageView *)v).image = img == [NSNull null] ? nil : img;
    objc_setAssociatedObject(v, &kOrigImage, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSValue *tr = objc_getAssociatedObject(v, &kOrigTransform);
    if (tr) v.transform = tr.CGAffineTransformValue;
    objc_setAssociatedObject(v, &kOrigTransform, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSNumber *hid = objc_getAssociatedObject(v, &kOrigHidden);
    if (hid) v.hidden = hid.boolValue;
    objc_setAssociatedObject(v, &kOrigHidden, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static BOOL GAAnyIcon(void) {
    for (int i = 0; i < 6; i++) if (GAIconImage(kIconNames[i])) return YES;
    return NO;
}
static void GAScan(void) {
    UIWindow *w = GAWindow();
    if (!w) return;
    CGFloat W = w.bounds.size.width, H = w.bounds.size.height;
    double scale = GANum("elementScale", 1);
    BOOL doScale = fabs(scale - 1) > 0.001;
    BOOL doIcons = GAAnyIcon();
    static NSString *lastFilterHit = nil;
    if (GAOn("lpFilterUser") || GAOn("lpFilterTitle")) {
        id m = GAModel();
        NSString *author = GAAuthor(m), *desc = GADesc(m);
        NSString *hit = nil;
        if (author.length && [GAList("filterUsers") containsObject:author])
            hit = [@"过滤用户: " stringByAppendingString:author];
        if (!hit) for (NSString *k in GAList("filterTitles"))
            if (k.length && [desc containsString:k]) {
                hit = [@"过滤文案: " stringByAppendingString:k]; break;
            }
        if (hit && ![hit isEqualToString:lastFilterHit]) {
            lastFilterHit = hit; DYLToast(hit);
        } else if (!hit) lastFilterHit = nil;
    }
    if (!doScale && !doIcons && !gClearActive) return;
    for (UIView *v in GAAllViews()) {
        if (GAIsOurs(v) || v == w) continue;
        CGRect f = [v convertRect:v.bounds toView:nil];
        BOOL rightRail = f.origin.x > W * 0.78 && f.origin.y > H * 0.25 &&
                         f.origin.y < H * 0.92 &&
                         v.bounds.size.width < 90;
        if (gClearActive && GAOn("floatClear")) {
            BOOL chrome = rightRail ||
                [v isKindOfClass:[UITabBar class]] ||
                (f.origin.y < 110 && [v isKindOfClass:[UILabel class]]);
            if (chrome && !v.hidden) {
                if (!objc_getAssociatedObject(v, &kOrigHidden))
                    objc_setAssociatedObject(v, &kOrigHidden, @(v.hidden),
                        OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                v.hidden = YES;
            }
            continue;
        }
        if (doScale && rightRail && [v isKindOfClass:[UIControl class]]) {
            if (!objc_getAssociatedObject(v, &kOrigTransform))
                objc_setAssociatedObject(v, &kOrigTransform,
                    [NSValue valueWithCGAffineTransform:v.transform],
                    OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CGFloat s = MIN(MAX(scale, 0.5), 2.0);
            v.transform = CGAffineTransformMakeScale(s, s);
        }
        if (doIcons && rightRail && [v isKindOfClass:[UIControl class]]) {
            NSString *a11y = v.accessibilityLabel ?: @"";
            const char *name = NULL;
            if ([a11y containsString:@"已点赞"] ||
                [a11y containsString:@"取消点赞"]) name = "likeAfter";
            else if ([a11y containsString:@"点赞"]) name = "likeBefore";
            else if ([a11y containsString:@"评论"]) name = "comment";
            else if ([a11y containsString:@"已收藏"] ||
                     [a11y containsString:@"取消收藏"]) name = "favorite";
            else if ([a11y containsString:@"收藏"]) name = "unfavorite";
            else if ([a11y containsString:@"分享"]) name = "share";
            UIImage *img = name ? GAIconImage(name) : nil;
            if (img) for (UIView *sub in v.subviews)
                if ([sub isKindOfClass:[UIImageView class]]) {
                    UIImageView *iv = (UIImageView *)sub;
                    if (!objc_getAssociatedObject(iv, &kOrigImage))
                        objc_setAssociatedObject(iv, &kOrigImage,
                            iv.image ?: (id)[NSNull null],
                            OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    iv.image = img;
                    break;
                }
        }
    }
}
static void GARestoreAll(void) {
    for (UIView *v in GAAllViews()) GARestoreView(v);
}

#pragma mark - Floating buttons / edge entrance / gestures

static NSArray<NSNumber *> *GASpeedList(void) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *s in [GAStr("floatSpeedList")
            componentsSeparatedByString:@","]) {
        double v = s.doubleValue;
        if (v > 0 && v <= 4) [out addObject:@(v)];
    }
    return out.count ? out : @[@1, @1.25, @1.5, @2];
}
static NSString *GASpeedTitle(double rate) {
    return GAOn("floatSpeedShowX")
        ? [NSString stringWithFormat:@"%.2gx", rate]
        : [NSString stringWithFormat:@"%.2g", rate];
}
@implementation DYLiteGapDYYYActionTarget
+ (instancetype)shared {
    static DYLiteGapDYYYActionTarget *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[self alloc] init]; });
    return s;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g
    shouldRecognizeSimultaneouslyWithGestureRecognizer:
        (UIGestureRecognizer *)o { return YES; }
- (void)modernTap:(UIButton *)b {
    [b.superview.superview removeFromSuperview];
    GADoAction(b.accessibilityIdentifier);
}
- (void)modernDismiss:(UITapGestureRecognizer *)g {
    CGPoint p = [g locationInView:g.view];
    if (!CGRectContainsPoint(g.view.subviews.firstObject.frame, p))
        [g.view removeFromSuperview];
}
- (void)longPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || !GAOn("lpMenu")) return;
    if (GAIsOurs([g.view hitTest:[g locationInView:g.view]
                        withEvent:nil])) return;
    static NSTimeInterval last = 0;
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    if (now - last < 1.0) return;
    last = now;
    GAShowMenu(NO);
}
- (void)doubleTap:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded || !GAOn("dmMenu")) return;
    if (GAIsOurs([g.view hitTest:[g locationInView:g.view]
                        withEvent:nil])) return;
    GAShowMenu(YES);
}
- (void)speedTap:(UIButton *)b {
    AVPlayer *p = GAPlayer();
    if (!p) { DYLToast(@"未找到播放器"); return; }
    float cur = p.rate > 0 ? p.rate : 1.0;
    double next = GASpeedList().firstObject.doubleValue;
    for (NSNumber *n in GASpeedList())
        if (n.doubleValue > cur + 0.01) { next = n.doubleValue; break; }
    p.rate = (float)next;
    [b setTitle:GASpeedTitle(next) forState:UIControlStateNormal];
}
- (void)clearTap:(UIButton *)b {
    gClearActive = !gClearActive;
    if (!GAIconImage("clear"))
        [b setTitle:gClearActive ? @"显示" : @"隐藏"
           forState:UIControlStateNormal];
    if (!gClearActive) GARestoreAll();
    GAScan();
}
- (void)edgeTap:(UIButton *)b { DYLiteGapDYYYActionPresentPanel(); }
- (void)drag:(UIPanGestureRecognizer *)g {
    UIView *v = g.view;
    const char *lock = v.tag == kTagSpeed ? "floatSpeedLocked"
                     : v.tag == kTagClear ? "floatClearLocked" : NULL;
    if (lock && DYLBool(GAKey(lock), NO)) return;
    UIWindow *w = v.window;
    CGPoint t = [g translationInView:v.superview];
    v.center = CGPointMake(
        MIN(MAX(v.center.x + t.x, 24), w.bounds.size.width - 24),
        MIN(MAX(v.center.y + t.y, 60), w.bounds.size.height - 60));
    [g setTranslation:CGPointZero inView:v.superview];
    if (g.state == UIGestureRecognizerStateEnded && w) {
        const char *px = v.tag == kTagSpeed ? "floatSpeedXPct"
                       : v.tag == kTagClear ? "floatClearXPct" : "edgeYPct";
        const char *py = v.tag == kTagSpeed ? "floatSpeedYPct"
                       : v.tag == kTagClear ? "floatClearYPct" : "edgeYPct";
        if (v.tag != kTagEdge)
            DYLSetDouble(GAKey(px), v.center.x / w.bounds.size.width);
        DYLSetDouble(GAKey(py), v.center.y / w.bounds.size.height);
    }
}
- (void)lock:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    const char *lock = g.view.tag == kTagSpeed ? "floatSpeedLocked"
                                                : "floatClearLocked";
    BOOL now = !DYLBool(GAKey(lock), NO);
    DYLSetBool(GAKey(lock), now);
    DYLToast(now ? @"按钮已锁定" : @"按钮已解锁");
}
@end

static UIButton *GAMakeFloat(UIWindow *w, NSInteger tag, CGFloat size,
                             NSString *title, SEL action,
                             const char *px, const char *py,
                             CGFloat defX, CGFloat defY) {
    UIButton *b = (UIButton *)[w viewWithTag:tag];
    if (!b) {
        b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = tag;
        objc_setAssociatedObject(b, &kOurs, @YES,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        b.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
        b.titleLabel.font = [UIFont boldSystemFontOfSize:13];
        [b setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        [b setTitle:title forState:UIControlStateNormal];
        [b addTarget:[DYLiteGapDYYYActionTarget shared] action:action
            forControlEvents:UIControlEventTouchUpInside];
        [b addGestureRecognizer:[[UIPanGestureRecognizer alloc]
            initWithTarget:[DYLiteGapDYYYActionTarget shared]
            action:@selector(drag:)]];
        if (tag != kTagEdge)
            [b addGestureRecognizer:[[UILongPressGestureRecognizer alloc]
                initWithTarget:[DYLiteGapDYYYActionTarget shared]
                action:@selector(lock:)]];
        double x = px ? GANum(px, 0) : 0, y = GANum(py, 0);
        b.center = CGPointMake(x > 0 ? x * w.bounds.size.width : defX,
                               y > 0 ? y * w.bounds.size.height : defY);
        [w addSubview:b];
    }
    b.bounds = CGRectMake(0, 0, size, size);
    b.layer.cornerRadius = size / 2;
    [w bringSubviewToFront:b];
    return b;
}
static void GASyncFloats(void) {
    UIWindow *w = GAWindow();
    if (!w) return;
    CGFloat W = w.bounds.size.width, H = w.bounds.size.height;
    if (GAOn("floatSpeed")) {
        CGFloat size = MIN(MAX(GANum("floatSpeedSize", 44), 20), 72);
        UIButton *b = GAMakeFloat(w, kTagSpeed, size,
            GASpeedTitle(GANum("floatDefaultSpeed", 1)),
            @selector(speedTap:), "floatSpeedXPct", "floatSpeedYPct",
            W - 40, H * 0.55);
        b.alpha = MIN(MAX(GANum("floatSpeedAlpha", 0.9), 0.2), 1);
        AVPlayer *p = GAPlayer();
        if (p && p.rate > 0)
            [b setTitle:GASpeedTitle(p.rate) forState:UIControlStateNormal];
        // Auto-restore default speed when the player item changes.
        static __weak AVPlayerItem *lastItem = nil;
        if (GAOn("floatSpeedAutoRestore") && p && p.currentItem &&
            p.currentItem != lastItem) {
            if (lastItem) p.rate = (float)GANum("floatDefaultSpeed", 1);
            lastItem = p.currentItem;
        }
    } else [[w viewWithTag:kTagSpeed] removeFromSuperview];
    if (GAOn("floatClear")) {
        CGFloat size = MIN(MAX(GANum("floatClearSize", 40), 20), 72);
        UIButton *b = GAMakeFloat(w, kTagClear, size,
            gClearActive ? @"显示" : @"隐藏", @selector(clearTap:),
            "floatClearXPct", "floatClearYPct", W - 40, H * 0.65);
        UIImage *icon = GAIconImage("clear");
        if (icon) { [b setImage:icon forState:UIControlStateNormal];
                    [b setTitle:nil forState:UIControlStateNormal]; }
    } else {
        [[w viewWithTag:kTagClear] removeFromSuperview];
        if (gClearActive) { gClearActive = NO; GARestoreAll(); }
    }
    if (GAOn("sidebarEntrance")) {
        UIButton *b = GAMakeFloat(w, kTagEdge, 36, @"›",
            @selector(edgeTap:), NULL, "edgeYPct", 18, H * 0.5);
        b.center = CGPointMake(18, b.center.y);
    } else [[w viewWithTag:kTagEdge] removeFromSuperview];
}
static void GASyncGestures(void) {
    UIWindow *w = GAWindow();
    if (!w) return;
    static __weak UIWindow *installedOn = nil;
    if (installedOn != w) {
        installedOn = w;
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc]
            initWithTarget:[DYLiteGapDYYYActionTarget shared]
            action:@selector(longPress:)];
        lp.minimumPressDuration = 0.55; lp.cancelsTouchesInView = NO;
        lp.delegate = [DYLiteGapDYYYActionTarget shared];
        lp.name = @"gap.dyyyaction.lp";
        [w addGestureRecognizer:lp];
        UITapGestureRecognizer *dt = [[UITapGestureRecognizer alloc]
            initWithTarget:[DYLiteGapDYYYActionTarget shared]
            action:@selector(doubleTap:)];
        dt.numberOfTapsRequired = 2; dt.cancelsTouchesInView = NO;
        dt.delegate = [DYLiteGapDYYYActionTarget shared];
        dt.name = @"gap.dyyyaction.dt";
        [w addGestureRecognizer:dt];
    }
    for (UIGestureRecognizer *g in w.gestureRecognizers) {
        if ([g.name isEqualToString:@"gap.dyyyaction.lp"])
            g.enabled = GAOn("lpMenu");
        else if ([g.name isEqualToString:@"gap.dyyyaction.dt"])
            g.enabled = GAOn("dmMenu");
        else if ([g isKindOfClass:[UILongPressGestureRecognizer class]] &&
                 ((UILongPressGestureRecognizer *)g)
                     .numberOfTouchesRequired == 2) {
            // Disable/restore other modules' two-finger entry gesture.
            if (GAOn("disableSettingsGesture")) {
                if (!objc_getAssociatedObject(g, &kGestureOrig))
                    objc_setAssociatedObject(g, &kGestureOrig, @(g.enabled),
                        OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                g.enabled = NO;
            } else {
                NSNumber *orig = objc_getAssociatedObject(g, &kGestureOrig);
                if (orig) { g.enabled = orig.boolValue;
                    objc_setAssociatedObject(g, &kGestureOrig, nil,
                        OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
            }
        }
    }
}
static BOOL GAAnyOn(void) {
    for (NSUInteger i = 0; i < kBoolCount; i++)
        if (GAOn(kBoolRows[i].key)) return YES;
    return fabs(GANum("elementScale", 1) - 1) > 0.001 || GAAnyIcon() ||
           GANum("timerFireAt", 0) > NSDate.date.timeIntervalSince1970;
}
static void GARefresh(void) {
    if (!gInstalled) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        GASyncGestures();
        GASyncFloats();
        BOOL any = GAAnyOn() || gClearActive;
        if (any && !gTimer)
            gTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                repeats:YES block:^(NSTimer *t) {
                    GASyncGestures(); GASyncFloats(); GAScan();
                }];
        else if (!any && gTimer) {
            [gTimer invalidate]; gTimer = nil; GARestoreAll();
        }
        if (any) GAScan();
        // Re-arm a persisted timer-close after relaunch.
        double fire = GANum("timerFireAt", 0);
        if (!gCloseTimer && fire > NSDate.date.timeIntervalSince1970)
            GAScheduleClose((fire - NSDate.date.timeIntervalSince1970) / 60);
    });
}

#pragma mark - Panel

@interface DYLiteGapDYYYActionPanelVC : UITableViewController
    <UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@property (nonatomic, strong) NSArray<NSDictionary *> *sections;
@property (nonatomic, assign) NSInteger iconIndex;
@end
@implementation DYLiteGapDYYYActionPanelVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"交互手势补齐";
    self.view.tag = kTagPanel;
    objc_setAssociatedObject(self.view, &kOurs, @YES,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(close)];
    NSMutableDictionary *groups = [NSMutableDictionary dictionary];
    NSMutableArray *order = [NSMutableArray array];
    void (^add)(NSString *, NSDictionary *) =
        ^(NSString *g, NSDictionary *row) {
            if (!groups[g]) { groups[g] = [NSMutableArray array];
                              [order addObject:g]; }
            [groups[g] addObject:row];
        };
    for (NSUInteger i = 0; i < kBoolCount; i++)
        add(@(kBoolRows[i].group),
            @{@"key": GAKey(kBoolRows[i].key),
              @"title": @(kBoolRows[i].title), @"kind": @"bool"});
    for (NSUInteger i = 0; i < kValCount; i++)
        add(@(kValRows[i].group),
            @{@"key": GAKey(kValRows[i].key),
              @"title": @(kValRows[i].title), @"kind": @(kValRows[i].kind),
              @"hint": @(kValRows[i].hint)});
    for (int i = 0; i < 7; i++)
        add(@"自定义图标", @{@"title": @(kIconTitles[i]),
                             @"kind": @"icon", @"index": @(i)});
    for (NSString *t in @[@"恢复默认图标", @"复制过滤名单",
                          @"清空过滤名单", @"取消定时关闭"])
        add(@"动作", @{@"title": t, @"kind": @"action", @"action": t});
    NSMutableArray *sections = [NSMutableArray array];
    for (NSString *g in order)
        [sections addObject:@{@"title": g, @"rows": groups[g]}];
    self.sections = sections;
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv {
    return self.sections.count;
}
- (NSString *)tableView:(UITableView *)tv
    titleForHeaderInSection:(NSInteger)s {
    return self.sections[s][@"title"];
}
- (NSInteger)tableView:(UITableView *)tv
    numberOfRowsInSection:(NSInteger)s {
    return [self.sections[s][@"rows"] count];
}
- (UITableViewCell *)tableView:(UITableView *)tv
    cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"c"] ?:
        [[UITableViewCell alloc] initWithStyle:
            UITableViewCellStyleValue1 reuseIdentifier:@"c"];
    NSDictionary *row = self.sections[ip.section][@"rows"][ip.row];
    c.textLabel.text = row[@"title"];
    c.textLabel.font = [UIFont systemFontOfSize:14];
    NSString *kind = row[@"kind"];
    if ([kind isEqualToString:@"bool"]) {
        UISwitch *sw = [[UISwitch alloc] init];
        sw.on = DYLBool(row[@"key"], NO);
        sw.accessibilityIdentifier = row[@"key"];
        [sw addTarget:self action:@selector(toggle:)
            forControlEvents:UIControlEventValueChanged];
        c.accessoryView = sw; c.detailTextLabel.text = nil;
    } else {
        c.accessoryView = nil;
        c.detailTextLabel.text =
            [kind isEqualToString:@"action"] ? @"›"
            : [kind isEqualToString:@"icon"]
                ? (GAIconImage(kIconNames[[row[@"index"] intValue]])
                       ? @"已设置 ›" : @"选图 ›")
                : ([DYLDefaults() objectForKey:row[@"key"]]
                       ? [NSString stringWithFormat:@"%@",
                          [DYLDefaults() objectForKey:row[@"key"]]]
                       : row[@"hint"]);
    }
    return c;
}
- (void)toggle:(UISwitch *)sw {
    DYLSetBool(sw.accessibilityIdentifier, sw.on);
    DYLPostSettingsChanged(sw.accessibilityIdentifier);
}
- (void)tableView:(UITableView *)tv
    didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *row = self.sections[ip.section][@"rows"][ip.row];
    NSString *kind = row[@"kind"];
    if ([kind isEqualToString:@"bool"]) return;
    if ([kind isEqualToString:@"icon"]) {
        self.iconIndex = [row[@"index"] integerValue];
        UIImagePickerController *p = [[UIImagePickerController alloc] init];
        p.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
        p.delegate = self;
        [self presentViewController:p animated:YES completion:nil];
        return;
    }
    if ([kind isEqualToString:@"action"]) {
        NSString *a = row[@"action"];
        if ([a isEqualToString:@"恢复默认图标"]) {
            for (int i = 0; i < 7; i++)
                [NSFileManager.defaultManager removeItemAtPath:
                    [GAIconDir() stringByAppendingPathComponent:
                        [NSString stringWithFormat:@"%s.png",
                            kIconNames[i]]] error:nil];
            GARestoreAll(); GARefresh(); DYLToast(@"图标已恢复默认");
        } else if ([a isEqualToString:@"复制过滤名单"]) {
            UIPasteboard.generalPasteboard.string = [NSString
                stringWithFormat:@"用户:%@\n文案:%@",
                    [GAList("filterUsers") componentsJoinedByString:@","],
                    [GAList("filterTitles") componentsJoinedByString:@","]];
            DYLToast(@"过滤名单已复制");
        } else if ([a isEqualToString:@"清空过滤名单"]) {
            GASetList("filterUsers", @[]); GASetList("filterTitles", @[]);
            DYLToast(@"过滤名单已清空");
        } else if ([a isEqualToString:@"取消定时关闭"]) GAScheduleClose(0);
        [self.tableView reloadData];
        return;
    }
    BOOL isNum = [kind isEqualToString:@"d"];
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:row[@"title"] message:row[@"hint"]
        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        id cur = [DYLDefaults() objectForKey:row[@"key"]];
        tf.text = cur ? [NSString stringWithFormat:@"%@", cur] : @"";
        tf.placeholder = row[@"hint"];
        if (isNum) tf.keyboardType = UIKeyboardTypeDecimalPad;
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"保存"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            NSString *v = a.textFields.firstObject.text ?: @"";
            if (isNum) DYLSetDouble(row[@"key"], v.doubleValue);
            else DYLSetString(row[@"key"], v.length ? v : nil);
            DYLPostSettingsChanged(row[@"key"]);
            [self.tableView reloadData];
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)imagePickerController:(UIImagePickerController *)p
    didFinishPickingMediaWithInfo:
        (NSDictionary<UIImagePickerControllerInfoKey, id> *)info {
    UIImage *img = info[UIImagePickerControllerOriginalImage];
    [p dismissViewControllerAnimated:YES completion:nil];
    if (!img) return;
    NSString *path = [GAIconDir() stringByAppendingPathComponent:
        [NSString stringWithFormat:@"%s.png", kIconNames[self.iconIndex]]];
    [UIImagePNGRepresentation(img) writeToFile:path atomically:YES];
    DYLPostSettingsChanged(GAKey("icon"));
    [self.tableView reloadData];
    DYLToast(@"图标已保存");
}
- (void)imagePickerControllerDidCancel:(UIImagePickerController *)p {
    [p dismissViewControllerAnimated:YES completion:nil];
}
@end

#pragma mark - Install / present

void DYLiteGapDYYYActionInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gInstalled = YES;
        [[NSNotificationCenter defaultCenter] addObserverForName:
            DYLiteSettingsChangedNotification object:nil
            queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *n) { GARefresh(); }];
        GARefresh();
    });
}
void DYLiteGapDYYYActionPresentPanel(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top ||
            [top isKindOfClass:[DYLiteGapDYYYActionPanelVC class]]) return;
        DYLiteGapDYYYActionPanelVC *panel =
            [[DYLiteGapDYYYActionPanelVC alloc]
                initWithStyle:UITableViewStyleInsetGrouped];
        UINavigationController *nav = [[UINavigationController alloc]
            initWithRootViewController:panel];
        [top presentViewController:nav animated:YES completion:nil];
    });
}
