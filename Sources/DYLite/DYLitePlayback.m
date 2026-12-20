// DYLitePlayback.m
// ObjC ARC，无 Substrate。全部 hook 经 core 的 DYLHook（ObjC runtime）安装，
// 私有类一律 NSClassFromString，取不到就跳过。模型字段一律经 core 的
// DYLGet（KVC 安全取值）读取，字段名按常见命名多路兜底。

#import "DYLitePlayback.h"
#import "DYLiteCore.h"

#import <AVFoundation/AVFoundation.h>
#import <Photos/Photos.h>
#import <objc/message.h>
#import <objc/runtime.h>

#pragma mark - 原始 IMP

static id   (*origAwemeInit)(id, SEL, id, NSError **);
static void (*origFeedButtonLayout)(id, SEL);
static void (*origFeedButtonSetLabel)(id, SEL, NSString *);
static void (*origMusicLayout)(id, SEL);
static void (*origAvatarLayout)(id, SEL);
static void (*origFollowLayout)(id, SEL);
static void (*origProgressSetAlpha)(id, SEL, CGFloat);
static void (*origProgressSetHidden)(id, SEL, BOOL);
static void (*origPlayerSetRate)(id, SEL, float);
static void (*origPlayerPlay)(id, SEL);
static void (*origInteractionViewDidLoad)(id, SEL);
static void (*origInteractionViewWillAppear)(id, SEL, BOOL);
static void (*origInteractionViewDidLayout)(id, SEL);
static void (*origInteractionSetAwemeModel)(id, SEL, id);
static void (*origInteractionSetModel)(id, SEL, id);

#pragma mark - 当前播放状态（弱引用，不持有宿主对象）

static __weak id               gCurrentModel;
static __weak UIViewController *gInteractionVC;
static __weak UIView           *gInteractionView;
static __weak AVPlayer         *gCurrentPlayer;
static BOOL                     gCleared;            // 清屏中
static BOOL                     gWasPlaying;         // 进后台前是否在播
static NSString                *gLastQualityKey;     // 画质提示去重

static char kHiddenByUsKey;       // 被本模块隐藏的视图标记（恢复时只还原这些）
static char kHiddenByClearKey;    // 被清屏隐藏的子视图标记
static char kGesturesInstalledKey;

#pragma mark - 配置读取

static BOOL DYLOn(NSString *key) { return DYLBool(key, NO); }

/// 倍速滑杆值：0 / 越界 = 关；1.0 = 原速（等同关，但允许滑杆停在 1.0）。
static double DYLSpeedRate(void) {
    double r = DYLDouble(@"tool.speed", 0);
    if (r < 0.1 || r > 5.0) return 0;
    return r;
}

/// 界面透明度：0（默认/关）与 >=1 都按不透明处理，避免默认 0 把界面全隐掉。
static double DYLVisualAlpha(void) {
    double a = DYLDouble(@"visual.alpha", 1.0);
    if (a <= 0.05 || a >= 1.0) return 1.0;
    return MAX(0.1, a);
}

#pragma mark - KVC 多路兜底取值

static id DYLValueForKeys(id obj, NSArray<NSString *> *keys) {
    if (!obj) return nil;
    for (NSString *key in keys) {
        id v = DYLGet(obj, key);
        if (v && v != [NSNull null]) return v;
    }
    return nil;
}

static double DYLNumberValue(id v) {
    if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v doubleValue];
    if ([v isKindOfClass:[NSString class]]) return [(NSString *)v doubleValue];
    return 0;
}

static BOOL DYLBoolValue(id v) {
    if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v boolValue];
    if ([v isKindOfClass:[NSString class]]) return [(NSString *)v boolValue];
    return NO;
}

static NSString *DYLTextValue(id v) {
    if ([v isKindOfClass:[NSString class]] && [(NSString *)v length] > 0) return v;
    if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v stringValue];
    return nil;
}

static BOOL DYLIsHTTPURLString(NSString *s) {
    return [s hasPrefix:@"http://"] || [s hasPrefix:@"https://"];
}

/// 从任意形态的字段里挖出第一个 http(s) URL 字符串：
/// NSString / NSURL / NSArray（urlList）/ NSDictionary / 带 urlList 等字段的模型对象。
static NSString *DYLURLStringFromObject(id obj, NSInteger depth) {
    if (!obj || obj == [NSNull null] || depth > 6) return nil;
    if ([obj isKindOfClass:[NSString class]]) {
        return DYLIsHTTPURLString(obj) ? obj : nil;
    }
    if ([obj isKindOfClass:[NSURL class]]) {
        NSString *s = [(NSURL *)obj absoluteString];
        return DYLIsHTTPURLString(s) ? s : nil;
    }
    if ([obj isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)obj) {
            NSString *s = DYLURLStringFromObject(item, depth + 1);
            if (s) return s;
        }
        return nil;
    }
    // NSDictionary 与模型对象统一走 KVC 字段兜底。
    id nested = DYLValueForKeys(obj, @[@"urlList", @"url_list", @"url", @"uri",
                                       @"playAddr", @"play_addr",
                                       @"playUrl", @"play_url", @"playURL"]);
    if (nested && nested != obj) return DYLURLStringFromObject(nested, depth + 1);
    return nil;
}

#pragma mark - 当前模型与媒体地址提取

/// 优先从互动 VC 现取（滑动切视频时 VC 复用、model 更换），取不到再用缓存。
static id DYLCurrentModel(void) {
    if (gInteractionVC) {
        id m = DYLValueForKeys(gInteractionVC,
                               @[@"awemeModel", @"currentAwemeModel", @"model",
                                 @"aweme", @"itemModel", @"currentModel"]);
        if (m) {
            gCurrentModel = m;
            return m;
        }
    }
    return gCurrentModel;
}

static id DYLVideoObject(id model) {
    return DYLValueForKeys(model, @[@"video", @"videoInfo"]);
}

/// 最高码率档条目（bitRateList 里 bitRate 最大者），没有则 nil。
static id DYLBestBitRateEntry(id video) {
    id list = DYLValueForKeys(video, @[@"bitRateList", @"bit_rate", @"bitRateListArray"]);
    if (![list isKindOfClass:[NSArray class]]) return nil;
    id best = nil;
    double bestRate = -1;
    for (id entry in (NSArray *)list) {
        double rate = DYLNumberValue(DYLValueForKeys(entry, @[@"bitRate", @"bit_rate", @"bitrate"]));
        if (rate > bestRate) {
            bestRate = rate;
            best = entry;
        }
    }
    return best;
}

/// 当前视频下载地址：最高码率档 playAddr > video.playAddr > model.playAddr
/// > downloadAddr（可能带水印，最后兜底）。playAddr 一般为无水印地址。
static NSString *DYLVideoURLString(id model) {
    id video = DYLVideoObject(model);
    id best = video ? DYLBestBitRateEntry(video) : nil;
    if (best) {
        NSString *s = DYLURLStringFromObject(
            DYLValueForKeys(best, @[@"playAddr", @"play_addr", @"urlList", @"url_list"]) ?: best, 0);
        if (s) return s;
    }
    NSArray *candidates = @[
        DYLValueForKeys(video, @[@"playAddr", @"play_addr"]) ?: [NSNull null],
        DYLValueForKeys(model, @[@"playAddr", @"play_addr", @"videoURL", @"videoUrl"]) ?: [NSNull null],
        DYLValueForKeys(video, @[@"urlList", @"url_list"]) ?: [NSNull null],
        DYLValueForKeys(video, @[@"downloadAddr", @"download_addr"]) ?: [NSNull null],
        DYLValueForKeys(model, @[@"downloadAddr", @"download_addr"]) ?: [NSNull null],
    ];
    for (id c in candidates) {
        NSString *s = DYLURLStringFromObject(c, 0);
        if (s) return s;
    }
    return nil;
}

static NSString *DYLCoverURLString(id model) {
    id video = DYLVideoObject(model);
    NSArray *candidates = @[
        DYLValueForKeys(model, @[@"cover", @"videoCover", @"coverURL", @"coverUrl"]) ?: [NSNull null],
        DYLValueForKeys(video, @[@"originCover", @"origin_cover"]) ?: [NSNull null],
        DYLValueForKeys(video, @[@"cover"]) ?: [NSNull null],
        DYLValueForKeys(video, @[@"dynamicCover", @"dynamic_cover"]) ?: [NSNull null],
        DYLValueForKeys(model, @[@"animatedCover", @"shareCover"]) ?: [NSNull null],
    ];
    for (id c in candidates) {
        NSString *s = DYLURLStringFromObject(c, 0);
        if (s) return s;
    }
    return nil;
}

static id DYLMusicObject(id model) {
    return DYLValueForKeys(model, @[@"music", @"musicInfo", @"audio"]);
}

static NSString *DYLMusicURLString(id model) {
    id music = DYLMusicObject(model);
    NSArray *candidates = @[
        DYLValueForKeys(music, @[@"playUrl", @"play_url", @"playURL"]) ?: [NSNull null],
        DYLValueForKeys(music, @[@"urlList", @"url_list", @"url"]) ?: [NSNull null],
        DYLValueForKeys(model, @[@"musicPlayUrl", @"musicURL", @"musicUrl"]) ?: [NSNull null],
    ];
    for (id c in candidates) {
        NSString *s = DYLURLStringFromObject(c, 0);
        if (s) return s;
    }
    return nil;
}

#pragma mark - 隐藏 / 透明度应用

/// accessibilityLabel -> 对应隐藏开关 key；不匹配返回 nil。
static NSString *DYLHideKeyForLabel(NSString *label) {
    if (label.length == 0) return nil;
    NSString *s = label.lowercaseString;
    if ([s containsString:@"评论"] || [s containsString:@"comment"]) return @"visual.hideComment";
    if ([s containsString:@"收藏"] || [s containsString:@"collect"] ||
        [s containsString:@"favorite"] || [s containsString:@"favourite"]) return @"visual.hideCollect";
    if ([s containsString:@"分享"] || [s containsString:@"share"]) return @"visual.hideShare";
    if ([s containsString:@"点赞"] || [s containsString:@"喜欢"] ||
        [s containsString:@"like"]) return @"visual.hideLike";
    return nil;
}

/// 类名 -> 对应隐藏开关 key（音乐/头像/关注按类隐藏）。
static NSString *DYLHideKeyForClassName(NSString *name) {
    if ([name isEqualToString:@"AWEMusicCoverButton"]) return @"visual.hideMusic";
    if ([name isEqualToString:@"AWEPlayInteractionAvatarView"]) return @"visual.hideAvatar";
    if ([name isEqualToString:@"AWEPlayInteractionFollowPromptView"]) return @"visual.hideFollow";
    return nil;
}

/// 隐藏/还原视图：只还原自己隐藏过的，不动宿主原本隐藏的视图。
static void DYLApplyHidden(UIView *view, BOOL hide) {
    if (!view) return;
    BOOL ours = [objc_getAssociatedObject(view, &kHiddenByUsKey) boolValue];
    if (hide) {
        if (!view.hidden) {
            view.hidden = YES;
            objc_setAssociatedObject(view, &kHiddenByUsKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    } else if (ours) {
        view.hidden = NO;
        objc_setAssociatedObject(view, &kHiddenByUsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

/// 互动层透明度：作用于直接子视图（控件层），不碰互动层本身，
/// 免得视频画面跟着变透、也与清屏的隐藏逻辑互不干扰。
static double gLastAppliedAlpha = 1.0;
static void DYLApplyVisualAlpha(UIView *interactionView) {
    if (!interactionView) return;
    double alpha = DYLVisualAlpha();
    if (alpha >= 1.0 && gLastAppliedAlpha >= 1.0) return; // 没改过就不动宿主 alpha
    for (UIView *sub in interactionView.subviews) {
        sub.alpha = (CGFloat)alpha;
    }
    gLastAppliedAlpha = alpha;
}

/// 清屏状态下把新出现的子视图也藏起来（只藏当前可见的，并打标记便于恢复）。
static void DYLApplyClearState(UIView *interactionView) {
    if (!interactionView || !gCleared) return;
    for (UIView *sub in interactionView.subviews) {
        if (!sub.hidden) {
            sub.hidden = YES;
            objc_setAssociatedObject(sub, &kHiddenByClearKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
}

/// 递归刷新一棵视图树（core 改开关后手动刷新用；日常靠各 layoutSubviews hook）。
static void DYLRefreshViewTree(UIView *view, NSInteger depth) {
    if (!view || depth > 14) return;
    NSString *className = NSStringFromClass([view class]);
    NSString *classKey = DYLHideKeyForClassName(className);
    if (classKey) {
        DYLApplyHidden(view, DYLOn(classKey));
    } else if ([className isEqualToString:@"AWEFeedVideoButton"]) {
        NSString *key = DYLHideKeyForLabel(view.accessibilityLabel);
        if (key) DYLApplyHidden(view, DYLOn(key));
    } else if ([className isEqualToString:@"AWEFeedProgressSlider"] && DYLOn(@"tool.progress")) {
        view.hidden = NO;
        view.alpha = 1.0;
    }
    for (UIView *sub in view.subviews) DYLRefreshViewTree(sub, depth + 1);
}

#pragma mark - 后台播放音频会话

static void DYLConfigureBackgroundAudio(BOOL activate) {
    if (!DYLOn(@"tool.background")) return;
    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategoryPlayback
                    mode:AVAudioSessionModeMoviePlayback
                 options:0
                   error:nil];
    if (activate) [session setActive:YES error:nil];
}

#pragma mark - 辅助对象（手势 / 下载 / 弹窗 / 通知）

@interface DYLitePlaybackHelper : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)installGesturesOnView:(UIView *)view;
- (void)toggleClearScreen;
- (void)showDownloadMenu;
- (void)downloadCurrentVideo;
- (void)saveCurrentCover;
- (void)shareCurrentMusic;
- (void)showQualityHintForModel:(id)model;
- (void)registerObservers;
@end

@implementation DYLitePlaybackHelper

+ (instancetype)shared {
    static DYLitePlaybackHelper *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [[DYLitePlaybackHelper alloc] init]; });
    return instance;
}

#pragma mark 弹窗 / Toast / 分享

- (UIViewController *)presenter {
    UIViewController *top = DYLTopVC();
    // 顶层已是弹窗时改用其 presenting VC，避免叠加呈现失败。
    if ([top isKindOfClass:[UIAlertController class]] && top.presentingViewController) {
        return top.presentingViewController;
    }
    return top;
}

- (void)showAlertWithTitle:(NSString *)title message:(NSString *)message {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *presenter = [self presenter];
        if (!presenter) return;
        UIAlertController *alert =
            [UIAlertController alertControllerWithTitle:title
                                                message:message
                                         preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"好"
                                                  style:UIAlertActionStyleDefault
                                                handler:nil]];
        [presenter presentViewController:alert animated:YES completion:nil];
    });
}

- (void)showToast:(NSString *)text {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIView *host = DYLTopVC().view ?: [UIApplication sharedApplication].keyWindow;
        if (!host) return;
        const NSInteger toastTag = 0x44594C; // "DYL"
        [[host viewWithTag:toastTag] removeFromSuperview];

        UILabel *label = [[UILabel alloc] init];
        label.tag = toastTag;
        label.text = text;
        label.font = [UIFont systemFontOfSize:13];
        label.textColor = [UIColor whiteColor];
        label.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.65];
        label.textAlignment = NSTextAlignmentCenter;
        label.layer.cornerRadius = 8;
        label.layer.masksToBounds = YES;
        [label sizeToFit];
        CGRect frame = label.frame;
        frame.size.width += 24;
        frame.size.height += 12;
        frame.origin.x = (host.bounds.size.width - frame.size.width) / 2.0;
        frame.origin.y = host.safeAreaInsets.top + 56;
        label.frame = frame;
        label.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin |
                                 UIViewAutoresizingFlexibleRightMargin;
        [host addSubview:label];

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [UIView animateWithDuration:0.3 animations:^{
                label.alpha = 0;
            } completion:^(BOOL finished) {
                [label removeFromSuperview];
            }];
        });
    });
}

- (void)shareItems:(NSArray *)items cleanupFile:(NSURL *)fileURL {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *presenter = [self presenter];
        if (!presenter || items.count == 0) {
            if (fileURL) [[NSFileManager defaultManager] removeItemAtURL:fileURL error:nil];
            [self showAlertWithTitle:@"分享失败" message:@"没有可分享的内容。"];
            return;
        }
        UIActivityViewController *activity =
            [[UIActivityViewController alloc] initWithActivityItems:items
                                              applicationActivities:nil];
        // iPad 上 action sheet / activity 需要 popover 锚点。
        activity.popoverPresentationController.sourceView = presenter.view;
        activity.popoverPresentationController.sourceRect =
            CGRectMake(CGRectGetMidX(presenter.view.bounds),
                       CGRectGetMidY(presenter.view.bounds), 1, 1);
        if (fileURL) {
            activity.completionWithItemsHandler =
                ^(UIActivityType activityType, BOOL completed, NSArray *returnedItems, NSError *error) {
                    [[NSFileManager defaultManager] removeItemAtURL:fileURL error:nil];
                };
        }
        [presenter presentViewController:activity animated:YES completion:nil];
    });
}

#pragma mark 手势（清屏 / 下载菜单）

- (void)installGesturesOnView:(UIView *)view {
    if (!view) return;
    if ([objc_getAssociatedObject(view, &kGesturesInstalledKey) boolValue]) return;
    objc_setAssociatedObject(view, &kGesturesInstalledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    // 两指双击清屏。手势挂在互动层本身，清屏只藏子视图、不藏互动层，
    // 这样再次两指双击还能收到手势恢复。
    UITapGestureRecognizer *clearTap =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleClearTap:)];
    clearTap.numberOfTouchesRequired = 2;
    clearTap.numberOfTapsRequired = 2;
    clearTap.cancelsTouchesInView = NO;
    clearTap.delegate = self;
    [view addGestureRecognizer:clearTap];

    // 三指单击下载菜单。
    UITapGestureRecognizer *downloadTap =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleDownloadTap:)];
    downloadTap.numberOfTouchesRequired = 3;
    downloadTap.numberOfTapsRequired = 1;
    downloadTap.cancelsTouchesInView = NO;
    downloadTap.delegate = self;
    [view addGestureRecognizer:downloadTap];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES; // 不与宿主的点赞/滑动等手势互斥
}

- (void)handleClearTap:(UITapGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateEnded) return;
    if (!DYLOn(@"tool.clearscreen")) return;
    [self toggleClearScreen];
}

- (void)handleDownloadTap:(UITapGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateEnded) return;
    if (!DYLOn(@"tool.download")) return;
    [self showDownloadMenu];
}

- (void)toggleClearScreen {
    UIView *view = gInteractionView;
    if (!view) return;
    gCleared = !gCleared;
    if (gCleared) {
        DYLApplyClearState(view);
    } else {
        for (UIView *sub in view.subviews) {
            if ([objc_getAssociatedObject(sub, &kHiddenByClearKey) boolValue]) {
                sub.hidden = NO;
                objc_setAssociatedObject(sub, &kHiddenByClearKey, nil,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        DYLApplyVisualAlpha(view);
    }
}

#pragma mark 下载菜单与动作

- (void)showDownloadMenu {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *presenter = [self presenter];
        if (!presenter) return;
        UIAlertController *sheet =
            [UIAlertController alertControllerWithTitle:@"下载当前视频"
                                                message:nil
                                         preferredStyle:UIAlertControllerStyleActionSheet];
        __weak __typeof(self) weakSelf = self;
        [sheet addAction:[UIAlertAction actionWithTitle:@"保存视频到相册（无水印）"
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
                                                    [weakSelf downloadCurrentVideo];
                                                }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"保存封面到相册"
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
                                                    [weakSelf saveCurrentCover];
                                                }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"分享背景音乐"
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
                                                    [weakSelf shareCurrentMusic];
                                                }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"取消"
                                                  style:UIAlertActionStyleCancel
                                                handler:nil]];
        sheet.popoverPresentationController.sourceView = presenter.view;
        sheet.popoverPresentationController.sourceRect =
            CGRectMake(CGRectGetMidX(presenter.view.bounds),
                       CGRectGetMidY(presenter.view.bounds), 1, 1);
        [presenter presentViewController:sheet animated:YES completion:nil];
    });
}

- (void)downloadCurrentVideo {
    id model = DYLCurrentModel();
    NSString *url = model ? DYLVideoURLString(model) : nil;
    if (!url) {
        [self showAlertWithTitle:@"下载失败"
                         message:model ? @"没有取到当前视频的播放地址。"
                                       : @"还没有记录到当前视频，先播放一条再试。"];
        return;
    }
    [self downloadURLString:url kind:@"video" displayName:@"视频"];
}

- (void)saveCurrentCover {
    id model = DYLCurrentModel();
    NSString *url = model ? DYLCoverURLString(model) : nil;
    if (!url) {
        [self showAlertWithTitle:@"保存失败"
                         message:model ? @"没有取到当前视频的封面地址。"
                                       : @"还没有记录到当前视频，先播放一条再试。"];
        return;
    }
    [self downloadURLString:url kind:@"image" displayName:@"封面"];
}

- (void)shareCurrentMusic {
    id model = DYLCurrentModel();
    if (!model) {
        [self showAlertWithTitle:@"分享失败" message:@"还没有记录到当前视频，先播放一条再试。"];
        return;
    }
    NSString *url = DYLMusicURLString(model);
    if (url) {
        [self downloadURLString:url kind:@"music" displayName:@"音乐"];
        return;
    }
    // 取不到音频地址时退回分享文本（标题 - 作者 / 分享链接）。
    id music = DYLMusicObject(model);
    NSString *title = DYLTextValue(DYLValueForKeys(music, @[@"title", @"musicName", @"name"]));
    NSString *author = DYLTextValue(DYLValueForKeys(music, @[@"author", @"authorName",
                                                             @"ownerNickname", @"artist"]));
    NSString *link = DYLURLStringFromObject(
        DYLValueForKeys(music, @[@"shareUrl", @"share_url", @"webUrl", @"schema"]), 0);
    NSMutableString *text = [NSMutableString string];
    if (title) [text appendString:title];
    if (author) [text appendFormat:@" - %@", author];
    if (link) [text appendFormat:@"\n%@", link];
    if (text.length == 0) {
        [self showAlertWithTitle:@"分享失败" message:@"没有取到当前视频的音乐信息。"];
        return;
    }
    [self shareItems:@[text] cleanupFile:nil];
}

#pragma mark 下载与保存到相册

/// kind: video / image 存相册；music 下载后走系统分享。
- (void)downloadURLString:(NSString *)urlString
                     kind:(NSString *)kind
              displayName:(NSString *)displayName {
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) {
        [self showAlertWithTitle:@"下载失败" message:@"地址无效。"];
        return;
    }

    // 下载中提示（无按钮，完成后自动消失再报结果）。
    // 在主线程时同步呈现，避免极快失败时结果弹窗先于进度弹窗出现、进度弹窗反而卡住。
    __block UIAlertController *progressAlert = nil;
    void (^presentProgress)(void) = ^{
        UIViewController *presenter = [self presenter];
        if (!presenter) return;
        progressAlert = [UIAlertController
            alertControllerWithTitle:[NSString stringWithFormat:@"正在下载%@…", displayName]
                             message:nil
                      preferredStyle:UIAlertControllerStyleAlert];
        [presenter presentViewController:progressAlert animated:YES completion:nil];
    };
    if ([NSThread isMainThread]) {
        presentProgress();
    } else {
        dispatch_async(dispatch_get_main_queue(), presentProgress);
    }

    __weak __typeof(self) weakSelf = self;
    NSURLSessionDownloadTask *task = [[NSURLSession sharedSession]
        downloadTaskWithURL:url
          completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
              __strong __typeof(weakSelf) strongSelf = weakSelf;
              if (!strongSelf) return;

              NSString *failMessage = nil;
              NSURL *fileURL = nil;
              if (error || !location) {
                  failMessage = error.localizedDescription ?: @"网络请求失败。";
              } else if ([response isKindOfClass:[NSHTTPURLResponse class]] &&
                         ([(NSHTTPURLResponse *)response statusCode] < 200 ||
                          [(NSHTTPURLResponse *)response statusCode] >= 300)) {
                  failMessage = [NSString stringWithFormat:@"服务器返回 %ld。",
                                 (long)[(NSHTTPURLResponse *)response statusCode]];
              } else {
                  // 临时文件在回调返回后即被系统删除，必须同步搬走。
                  NSString *ext = url.pathExtension.lowercaseString;
                  if (ext.length == 0 || ext.length > 5) {
                      ext = [kind isEqualToString:@"video"] ? @"mp4"
                          : [kind isEqualToString:@"music"] ? @"m4a" : @"jpg";
                  }
                  NSString *name = [NSString stringWithFormat:@"DYLite-%@.%@",
                                    [NSUUID UUID].UUIDString, ext];
                  fileURL = [NSURL fileURLWithPath:
                               [NSTemporaryDirectory() stringByAppendingPathComponent:name]];
                  NSError *moveError = nil;
                  if (![[NSFileManager defaultManager] moveItemAtURL:location
                                                               toURL:fileURL
                                                               error:&moveError]) {
                      failMessage = moveError.localizedDescription ?: @"保存临时文件失败。";
                      fileURL = nil;
                  } else {
                      NSDictionary *attrs = [[NSFileManager defaultManager]
                          attributesOfItemAtPath:fileURL.path error:nil];
                      if ([attrs fileSize] == 0) {
                          failMessage = @"下载到的文件为空。";
                          [[NSFileManager defaultManager] removeItemAtURL:fileURL error:nil];
                          fileURL = nil;
                      }
                  }
              }

              dispatch_async(dispatch_get_main_queue(), ^{
                  void (^proceed)(void) = ^{
                      if (failMessage || !fileURL) {
                          [strongSelf showAlertWithTitle:@"下载失败"
                                                 message:failMessage ?: @"未知错误。"];
                      } else if ([kind isEqualToString:@"music"]) {
                          [strongSelf shareItems:@[fileURL] cleanupFile:fileURL];
                      } else {
                          [strongSelf saveFileToPhotos:fileURL
                                                  kind:kind
                                           displayName:displayName];
                      }
                  };
                  if (progressAlert.presentingViewController) {
                      [progressAlert dismissViewControllerAnimated:YES completion:proceed];
                  } else {
                      proceed();
                  }
              });
          }];
    [task resume];
}

- (void)saveFileToPhotos:(NSURL *)fileURL
                    kind:(NSString *)kind
             displayName:(NSString *)displayName {
    void (^doSave)(void) = ^{
        [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
            if ([kind isEqualToString:@"video"]) {
                [PHAssetCreationRequest creationRequestForAssetFromVideoAtFileURL:fileURL];
            } else {
                UIImage *image = [UIImage imageWithContentsOfFile:fileURL.path];
                if (image) {
                    [PHAssetCreationRequest creationRequestForAssetFromImage:image];
                } else {
                    [PHAssetCreationRequest creationRequestForAssetFromImageAtFileURL:fileURL];
                }
            }
        } completionHandler:^(BOOL success, NSError *error) {
            [[NSFileManager defaultManager] removeItemAtURL:fileURL error:nil];
            if (success) {
                [self showAlertWithTitle:@"已保存"
                                 message:[NSString stringWithFormat:@"%@已存入相册。", displayName]];
            } else {
                [self showAlertWithTitle:@"保存失败"
                                 message:error.localizedDescription ?: @"写入相册失败。"];
            }
        }];
    };

    if (@available(iOS 14.0, *)) {
        PHAuthorizationStatus status =
            [PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelAddOnly];
        if (status == PHAuthorizationStatusAuthorized ||
            status == PHAuthorizationStatusLimited) {
            doSave();
        } else if (status == PHAuthorizationStatusNotDetermined) {
            [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly
                                                       handler:^(PHAuthorizationStatus newStatus) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (newStatus == PHAuthorizationStatusAuthorized ||
                        newStatus == PHAuthorizationStatusLimited) {
                        doSave();
                    } else {
                        [[NSFileManager defaultManager] removeItemAtURL:fileURL error:nil];
                        [self showAlertWithTitle:@"保存失败"
                                         message:@"没有相册写入权限，请在系统设置里允许。"];
                    }
                });
            }];
        } else {
            [[NSFileManager defaultManager] removeItemAtURL:fileURL error:nil];
            [self showAlertWithTitle:@"保存失败"
                             message:@"没有相册写入权限，请在系统设置里允许。"];
        }
    } else {
        [PHPhotoLibrary requestAuthorization:^(PHAuthorizationStatus status) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (status == PHAuthorizationStatusAuthorized) {
                    doSave();
                } else {
                    [[NSFileManager defaultManager] removeItemAtURL:fileURL error:nil];
                    [self showAlertWithTitle:@"保存失败"
                                     message:@"没有相册写入权限，请在系统设置里允许。"];
                }
            });
        }];
    }
}

#pragma mark 最高画质提示

- (void)showQualityHintForModel:(id)model {
    if (!model) return;
    if (!DYLOn(@"tool.qualityHint") && !DYLOn(@"tool.highQuality")) return;

    // 同一条视频只提示一次。
    NSString *key = DYLTextValue(DYLValueForKeys(model, @[@"awemeId", @"aweme_id",
                                                          @"itemId", @"item_id", @"id"]));
    if (!key) key = [NSString stringWithFormat:@"%p", model];
    if ([key isEqualToString:gLastQualityKey]) return;
    gLastQualityKey = key;

    id video = DYLVideoObject(model);
    id best = video ? DYLBestBitRateEntry(video) : nil;
    double width = DYLNumberValue(DYLValueForKeys(best, @[@"width", @"playWidth"]));
    double height = DYLNumberValue(DYLValueForKeys(best, @[@"height", @"playHeight"]));
    double bitRate = DYLNumberValue(DYLValueForKeys(best, @[@"bitRate", @"bit_rate", @"bitrate"]));
    if (width <= 0) width = DYLNumberValue(DYLValueForKeys(video, @[@"width", @"playWidth"]));
    if (height <= 0) height = DYLNumberValue(DYLValueForKeys(video, @[@"height", @"playHeight"]));
    if (bitRate <= 0) bitRate = DYLNumberValue(DYLValueForKeys(video, @[@"bitRate", @"bit_rate"]));

    NSMutableString *text = [NSMutableString stringWithString:@"最高画质"];
    if (width > 0 && height > 0) {
        [text appendFormat:@" %.0f×%.0f", width, height];
    }
    if (bitRate > 0) {
        // bitRate 常见为 bps；数值很小时按 kbps 理解。
        double mbps = bitRate > 10000 ? bitRate / 1000000.0 : bitRate / 1000.0;
        [text appendFormat:@" · %.1f Mbps", mbps];
    }
    if ([text isEqualToString:@"最高画质"]) return; // 什么都没取到就不打扰
    [self showToast:text];
}

#pragma mark 通知（自动连播 / 后台播放）

- (void)registerObservers {
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
               selector:@selector(playerItemDidPlayToEnd:)
                   name:AVPlayerItemDidPlayToEndTimeNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(appWillResignActive:)
                   name:UIApplicationWillResignActiveNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(appDidEnterBackground:)
                   name:UIApplicationDidEnterBackgroundNotification
                 object:nil];
}

- (void)playerItemDidPlayToEnd:(NSNotification *)note {
    if (!DYLOn(@"tool.autoplay")) return;
    // 只响应当前播放器的条目，免得音乐等其它播放器误触发切条。
    AVPlayerItem *item = note.object;
    if (gCurrentPlayer && gCurrentPlayer.currentItem != item) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self advanceToNextVideo];
    });
}

/// 自动连播切下一条：先试互动 VC 及其父链上的常见“下一条”方法，
/// 没有就找信息流的 collection/scroll view 按一页高度滚动。
- (void)advanceToNextVideo {
    NSArray<NSString *> *selectors = @[@"playNextVideo", @"scrollToNextVideo",
                                       @"nextVideo", @"playNext", @"scrollToNext"];
    UIViewController *vc = gInteractionVC;
    while (vc) {
        for (NSString *name in selectors) {
            SEL sel = NSSelectorFromString(name);
            if ([vc respondsToSelector:sel]) {
                ((void (*)(id, SEL))objc_msgSend)(vc, sel);
                return;
            }
        }
        vc = vc.parentViewController;
    }

    UIScrollView *scrollView = [self findFeedScrollViewInView:DYLTopVC().view depth:0];
    if (!scrollView) return;
    CGFloat page = scrollView.bounds.size.height;
    if (page <= 0) return;
    CGFloat maxY = scrollView.contentSize.height - page;
    CGFloat targetY = MIN(scrollView.contentOffset.y + page, maxY);
    if (targetY <= scrollView.contentOffset.y + 1) return; // 已到末尾
    [scrollView setContentOffset:CGPointMake(scrollView.contentOffset.x, targetY)
                        animated:YES];
}

- (UIScrollView *)findFeedScrollViewInView:(UIView *)view depth:(NSInteger)depth {
    if (!view || depth > 12) return nil;
    if ([view isKindOfClass:[UIScrollView class]]) {
        UIScrollView *scrollView = (UIScrollView *)view;
        if (scrollView.bounds.size.height > 200 &&
            scrollView.contentSize.height > scrollView.bounds.size.height + 10) {
            return scrollView;
        }
    }
    for (UIView *sub in view.subviews) {
        UIScrollView *found = [self findFeedScrollViewInView:sub depth:depth + 1];
        if (found) return found;
    }
    return nil;
}

- (void)appWillResignActive:(NSNotification *)note {
    gWasPlaying = gCurrentPlayer && gCurrentPlayer.rate > 0;
    DYLConfigureBackgroundAudio(NO);
}

- (void)appDidEnterBackground:(NSNotification *)note {
    if (!DYLOn(@"tool.background")) return;
    DYLConfigureBackgroundAudio(YES);
    // 宿主进后台常主动暂停；进后台前在播才恢复，不打扰用户手动暂停。
    // 注：真正的后台音频还需宿主 Info.plist 声明 audio 后台模式，tweak 无法代加。
    if (gWasPlaying && gCurrentPlayer && gCurrentPlayer.rate == 0) {
        if (origPlayerPlay) {
            origPlayerPlay(gCurrentPlayer, @selector(play));
        } else {
            [gCurrentPlayer play];
        }
        double rate = DYLSpeedRate();
        if (rate > 0 && origPlayerSetRate) {
            origPlayerSetRate(gCurrentPlayer, @selector(setRate:), (float)rate);
        }
    }
}

@end

#pragma mark - 信息流过滤

/// 是否应丢弃该模型（任一过滤命中即丢）。
static BOOL DYLShouldFilterModel(id model) {
    if (!model) return NO;

    if (DYLOn(@"filter.ad")) {
        if (DYLBoolValue(DYLValueForKeys(model, @[@"isAds", @"isAd", @"is_ads"]))) return YES;
    }

    NSInteger awemeType =
        (NSInteger)DYLNumberValue(DYLValueForKeys(model, @[@"awemeType", @"aweme_type"]));
    if (DYLOn(@"filter.live") && awemeType == 101) return YES;
    if (DYLOn(@"filter.image") && (awemeType == 68 || awemeType == 150)) return YES;

    if (DYLOn(@"filter.keywordOn")) {
        NSString *raw = DYLString(@"filter.keyword");
        NSString *desc = DYLTextValue(DYLValueForKeys(model, @[@"descriptionString", @"desc"]));
        if (raw.length > 0 && desc.length > 0) {
            NSCharacterSet *separators =
                [NSCharacterSet characterSetWithCharactersInString:@",，;；、\n"];
            for (NSString *piece in [raw componentsSeparatedByCharactersInSet:separators]) {
                NSString *keyword =
                    [piece stringByTrimmingCharactersInSet:
                               [NSCharacterSet whitespaceAndNewlineCharacterSet]];
                if (keyword.length > 0 &&
                    [desc rangeOfString:keyword
                                options:NSCaseInsensitiveSearch].location != NSNotFound) {
                    return YES;
                }
            }
        }
    }
    return NO;
}

/// Hook AWEAwemeModel initWithDictionary:error: —— 先走原初始化拿到完整模型，
/// 命中过滤则释放并返回 nil，宿主按“这条不存在”丢弃。
static id DYLAwemeInit(id self, SEL _cmd, id dictionary, NSError **error) {
    id model = origAwemeInit ? origAwemeInit(self, _cmd, dictionary, error) : nil;
    if (model && DYLShouldFilterModel(model)) {
        // init 返回 +1 引用；本函数是普通 C 函数（非 init 家族），
        // ARC 不会代为释放，丢弃前手动平衡，避免每条被过滤的模型泄漏一份。
        CFRelease((__bridge CFTypeRef)model);
        return nil;
    }
    return model;
}

#pragma mark - 按钮隐藏

static void DYLEvaluateFeedButton(UIView *button) {
    NSString *key = DYLHideKeyForLabel(button.accessibilityLabel);
    if (key) DYLApplyHidden(button, DYLOn(key));
}

static void DYLFeedButtonLayout(id self, SEL _cmd) {
    if (origFeedButtonLayout) origFeedButtonLayout(self, _cmd);
    DYLEvaluateFeedButton((UIView *)self);
}

static void DYLFeedButtonSetLabel(id self, SEL _cmd, NSString *label) {
    if (origFeedButtonSetLabel) origFeedButtonSetLabel(self, _cmd, label);
    DYLEvaluateFeedButton((UIView *)self); // label 后设置时也能及时隐藏
}

static void DYLMusicLayout(id self, SEL _cmd) {
    if (origMusicLayout) origMusicLayout(self, _cmd);
    DYLApplyHidden((UIView *)self, DYLOn(@"visual.hideMusic"));
}

static void DYLAvatarLayout(id self, SEL _cmd) {
    if (origAvatarLayout) origAvatarLayout(self, _cmd);
    DYLApplyHidden((UIView *)self, DYLOn(@"visual.hideAvatar"));
}

static void DYLFollowLayout(id self, SEL _cmd) {
    if (origFollowLayout) origFollowLayout(self, _cmd);
    DYLApplyHidden((UIView *)self, DYLOn(@"visual.hideFollow"));
}

#pragma mark - 进度条常显

static void DYLProgressSetAlpha(id self, SEL _cmd, CGFloat alpha) {
    if (DYLOn(@"tool.progress")) alpha = 1.0;
    if (origProgressSetAlpha) origProgressSetAlpha(self, _cmd, alpha);
}

static void DYLProgressSetHidden(id self, SEL _cmd, BOOL hidden) {
    if (DYLOn(@"tool.progress")) hidden = NO;
    if (origProgressSetHidden) origProgressSetHidden(self, _cmd, hidden);
}

#pragma mark - 倍速 / 后台播放（AVPlayer）

static void DYLPlayerSetRate(id self, SEL _cmd, float rate) {
    gCurrentPlayer = (AVPlayer *)self;
    double desired = DYLSpeedRate();
    // rate == 0 是暂停，不改；其余一律换成滑杆值。
    if (desired > 0 && rate != 0) rate = (float)desired;
    if (origPlayerSetRate) origPlayerSetRate(self, _cmd, rate);
}

static void DYLPlayerPlay(id self, SEL _cmd) {
    gCurrentPlayer = (AVPlayer *)self;
    DYLConfigureBackgroundAudio(YES);
    if (origPlayerPlay) origPlayerPlay(self, _cmd);
    double desired = DYLSpeedRate();
    AVPlayer *player = (AVPlayer *)self;
    if (desired > 0 && player.rate != 0) {
        if (origPlayerSetRate) {
            origPlayerSetRate(self, @selector(setRate:), (float)desired);
        } else {
            [player setRate:(float)desired];
        }
    }
}

#pragma mark - 互动层（记录 model/view、透明度、清屏手势、画质提示）

static void DYLRecordInteraction(UIViewController *vc) {
    if (!vc) return;
    gInteractionVC = vc;
    if (!vc.isViewLoaded) return; // 别为记录而提前触发 view 加载
    gInteractionView = vc.view;

    id model = DYLValueForKeys(vc, @[@"awemeModel", @"currentAwemeModel", @"model",
                                     @"aweme", @"itemModel", @"currentModel"]);
    if (model) {
        BOOL changed = (model != gCurrentModel);
        gCurrentModel = model;
        if (changed) {
            [[DYLitePlaybackHelper shared] showQualityHintForModel:model];
        }
    }

    [[DYLitePlaybackHelper shared] installGesturesOnView:vc.view];
    DYLApplyVisualAlpha(vc.view);
    DYLApplyClearState(vc.view);
}

static void DYLInteractionViewDidLoad(id self, SEL _cmd) {
    if (origInteractionViewDidLoad) origInteractionViewDidLoad(self, _cmd);
    DYLRecordInteraction((UIViewController *)self);
}

static void DYLInteractionViewWillAppear(id self, SEL _cmd, BOOL animated) {
    if (origInteractionViewWillAppear) origInteractionViewWillAppear(self, _cmd, animated);
    DYLRecordInteraction((UIViewController *)self);
}

static void DYLInteractionViewDidLayout(id self, SEL _cmd) {
    if (origInteractionViewDidLayout) origInteractionViewDidLayout(self, _cmd);
    // 滑动切条时互动层复用、model 更换，靠 layout 时机刷新记录与新子视图状态。
    DYLRecordInteraction((UIViewController *)self);
}

static void DYLInteractionSetAwemeModel(id self, SEL _cmd, id model) {
    if (origInteractionSetAwemeModel) origInteractionSetAwemeModel(self, _cmd, model);
    if (model) gCurrentModel = model;
    DYLRecordInteraction((UIViewController *)self);
}

static void DYLInteractionSetModel(id self, SEL _cmd, id model) {
    if (origInteractionSetModel) origInteractionSetModel(self, _cmd, model);
    if (model) gCurrentModel = model;
    DYLRecordInteraction((UIViewController *)self);
}

#pragma mark - 安装

/// 类存在且响应 selector 才 hook；私有类不存在直接跳过。
static void DYLHookIfPresent(Class cls, SEL sel, IMP replacement, IMP *original) {
    if (!cls || !sel || !replacement) return;
    if (![cls instancesRespondToSelector:sel]) return;
    DYLHook(cls, sel, replacement, original);
}

void DYLitePlaybackInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // 信息流过滤
        DYLHookIfPresent(NSClassFromString(@"AWEAwemeModel"),
                         @selector(initWithDictionary:error:),
                         (IMP)DYLAwemeInit, (IMP *)&origAwemeInit);

        // 点赞/评论/分享/收藏按 accessibilityLabel 隐藏
        Class feedButton = NSClassFromString(@"AWEFeedVideoButton");
        DYLHookIfPresent(feedButton, @selector(layoutSubviews),
                         (IMP)DYLFeedButtonLayout, (IMP *)&origFeedButtonLayout);
        DYLHookIfPresent(feedButton, @selector(setAccessibilityLabel:),
                         (IMP)DYLFeedButtonSetLabel, (IMP *)&origFeedButtonSetLabel);

        // 音乐/头像/关注按类隐藏
        DYLHookIfPresent(NSClassFromString(@"AWEMusicCoverButton"),
                         @selector(layoutSubviews),
                         (IMP)DYLMusicLayout, (IMP *)&origMusicLayout);
        DYLHookIfPresent(NSClassFromString(@"AWEPlayInteractionAvatarView"),
                         @selector(layoutSubviews),
                         (IMP)DYLAvatarLayout, (IMP *)&origAvatarLayout);
        DYLHookIfPresent(NSClassFromString(@"AWEPlayInteractionFollowPromptView"),
                         @selector(layoutSubviews),
                         (IMP)DYLFollowLayout, (IMP *)&origFollowLayout);

        // 进度条常显
        Class progress = NSClassFromString(@"AWEFeedProgressSlider");
        DYLHookIfPresent(progress, @selector(setAlpha:),
                         (IMP)DYLProgressSetAlpha, (IMP *)&origProgressSetAlpha);
        DYLHookIfPresent(progress, @selector(setHidden:),
                         (IMP)DYLProgressSetHidden, (IMP *)&origProgressSetHidden);

        // 倍速 / 后台播放
        DYLHookIfPresent([AVPlayer class], @selector(setRate:),
                         (IMP)DYLPlayerSetRate, (IMP *)&origPlayerSetRate);
        DYLHookIfPresent([AVPlayer class], @selector(play),
                         (IMP)DYLPlayerPlay, (IMP *)&origPlayerPlay);

        // 互动层：记录 model/view、透明度、清屏与下载手势
        Class interaction = NSClassFromString(@"AWEPlayInteractionViewController");
        DYLHookIfPresent(interaction, @selector(viewDidLoad),
                         (IMP)DYLInteractionViewDidLoad,
                         (IMP *)&origInteractionViewDidLoad);
        DYLHookIfPresent(interaction, @selector(viewWillAppear:),
                         (IMP)DYLInteractionViewWillAppear,
                         (IMP *)&origInteractionViewWillAppear);
        DYLHookIfPresent(interaction, @selector(viewDidLayoutSubviews),
                         (IMP)DYLInteractionViewDidLayout,
                         (IMP *)&origInteractionViewDidLayout);
        // model 的 setter 名不确定，有哪个 hook 哪个（都没有就靠生命周期里 KVC 现取）。
        DYLHookIfPresent(interaction, NSSelectorFromString(@"setAwemeModel:"),
                         (IMP)DYLInteractionSetAwemeModel,
                         (IMP *)&origInteractionSetAwemeModel);
        DYLHookIfPresent(interaction, NSSelectorFromString(@"setModel:"),
                         (IMP)DYLInteractionSetModel,
                         (IMP *)&origInteractionSetModel);

        // 自动连播 / 后台播放通知
        [[DYLitePlaybackHelper shared] registerObservers];
        DYLConfigureBackgroundAudio(NO);
    });
}

#pragma mark - 导出动作（供 core 菜单调用）

void DYLitePlaybackDownloadCurrentVideo(void) {
    [[DYLitePlaybackHelper shared] downloadCurrentVideo];
}

void DYLitePlaybackSaveCurrentCover(void) {
    [[DYLitePlaybackHelper shared] saveCurrentCover];
}

void DYLitePlaybackShareCurrentMusic(void) {
    [[DYLitePlaybackHelper shared] shareCurrentMusic];
}

void DYLitePlaybackShowDownloadMenu(void) {
    [[DYLitePlaybackHelper shared] showDownloadMenu];
}

void DYLitePlaybackApplySpeed(void) {
    AVPlayer *player = gCurrentPlayer;
    if (!player || player.rate == 0) return; // 暂停中不打扰
    double rate = DYLSpeedRate();
    if (rate <= 0) rate = 1.0; // 滑杆关掉时恢复原速
    if (origPlayerSetRate) {
        origPlayerSetRate(player, @selector(setRate:), (float)rate);
    } else {
        [player setRate:(float)rate];
    }
}

void DYLitePlaybackRefreshVisuals(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gInteractionView) {
            DYLApplyVisualAlpha(gInteractionView);
            DYLApplyClearState(gInteractionView);
            DYLRefreshViewTree(gInteractionView, 0);
        }
        UIView *topView = DYLTopVC().view;
        if (topView && topView != gInteractionView) {
            DYLRefreshViewTree(topView, 0);
        }
    });
}

void DYLitePlaybackToggleClearScreen(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[DYLitePlaybackHelper shared] toggleClearScreen];
    });
}
