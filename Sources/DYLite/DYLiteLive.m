#import "DYLiteLive.h"
#import "DYLiteCore.h"

#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <ReplayKit/ReplayKit.h>
#import <Photos/Photos.h>
#import <AudioToolbox/AudioToolbox.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <objc/runtime.h>

// ---------------------------------------------------------------------------
// 设置缓存：hook 在高频路径上（setText:/didMoveToWindow），配置读数做 1 秒 TTL
// 缓存，轮询定时器每 2 秒也会刷新。全部默认关。
// ---------------------------------------------------------------------------

typedef struct {
    BOOL bag;
    BOOL redpacket;
    BOOL sleep;
    double sleepMinutes;
    BOOL danmaku;
    double danmakuAlpha;
    BOOL hideGift;
    BOOL hideRank;
    BOOL liveRecord;
    BOOL lightboard;
} DYLSettings;

static DYLSettings gSettings;
static CFAbsoluteTime gSettingsAt = 0;

static DYLSettings DYLCurrentSettings(void) {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - gSettingsAt < 1.0) {
        return gSettings;
    }
    gSettingsAt = now;
    gSettings.bag = DYLBool(@"live.bag", NO);
    gSettings.redpacket = DYLBool(@"live.redpacket", NO);
    gSettings.sleep = DYLBool(@"live.sleep", NO);
    gSettings.sleepMinutes = DYLDouble(@"live.sleepMinutes", 30.0);
    gSettings.danmaku = DYLBool(@"live.danmaku", NO);
    gSettings.danmakuAlpha = DYLDouble(@"live.danmakuAlpha", 0.85);
    gSettings.hideGift = DYLBool(@"live.hideGift", NO);
    gSettings.hideRank = DYLBool(@"live.hideRank", NO);
    gSettings.liveRecord = DYLBool(@"tool.liveRecord", NO);
    gSettings.lightboard = DYLBool(@"live.lightboard", NO);
    return gSettings;
}

static BOOL DYLDetectionEnabled(DYLSettings s) {
    return s.bag || s.redpacket || s.lightboard;
}

// ---------------------------------------------------------------------------
// 通用小工具
// ---------------------------------------------------------------------------

static BOOL DYLContainsCI(NSString *haystack, NSString *needle) {
    if (haystack.length == 0 || needle.length == 0) return NO;
    return [haystack rangeOfString:needle
                            options:NSCaseInsensitiveSearch].location != NSNotFound;
}

static BOOL DYLContainsAnyCI(NSString *haystack, NSArray<NSString *> *needles) {
    for (NSString *needle in needles) {
        if (DYLContainsCI(haystack, needle)) return YES;
    }
    return NO;
}

static NSString *DYLTruncate(NSString *text, NSUInteger maxLen) {
    if (text.length <= maxLen) return text ?: @"";
    return [[text substringToIndex:maxLen] stringByAppendingString:@"…"];
}

/// 弹窗提醒。只在 App 前台、顶层 VC 未在呈现其它控制器时弹出，避免打断宿主流程。
static void DYLShowAlert(NSString *title, NSString *message) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([UIApplication sharedApplication].applicationState != UIApplicationStateActive) return;
        UIViewController *top = DYLTopVC();
        if (!top || top.presentedViewController) return;
        if ([top isKindOfClass:[UIAlertController class]]) return;
        UIAlertController *alert =
            [UIAlertController alertControllerWithTitle:title
                                                message:message
                                         preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"知道了"
                                                   style:UIAlertActionStyleDefault
                                                 handler:nil]];
        [top presentViewController:alert animated:YES completion:nil];
    });
}

// ---------------------------------------------------------------------------
// 文本探测：福袋 / 红包弹窗提醒（只提醒，绝不自动点击/抢），灯牌只记录。
// 每类提醒 90 秒冷却，避免同一横幅反复弹窗。
// ---------------------------------------------------------------------------

static NSMutableDictionary<NSString *, NSDate *> *DYLLastAlertTimes(void) {
    static NSMutableDictionary *dict = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ dict = [NSMutableDictionary dictionary]; });
    return dict;
}

static BOOL DYLCooldownPassed(NSString *key, NSTimeInterval cooldown) {
    @synchronized (DYLLastAlertTimes()) {
        NSDate *last = DYLLastAlertTimes()[key];
        if (last && [[NSDate date] timeIntervalSinceDate:last] < cooldown) return NO;
        DYLLastAlertTimes()[key] = [NSDate date];
        return YES;
    }
}

static void DYLInspectText(NSString *text) {
    if (text.length == 0) return;
    DYLSettings s = DYLCurrentSettings();
    if (!DYLDetectionEnabled(s)) return;

    if (s.bag && DYLContainsAnyCI(text, @[ @"福袋" ])) {
        if (DYLCooldownPassed(@"bag", 90)) {
            DYLShowAlert(@"福袋提醒",
                         [NSString stringWithFormat:@"直播间出现福袋：%@",
                                                    DYLTruncate(text, 120)]);
        }
    }
    if (s.redpacket && DYLContainsAnyCI(text, @[ @"红包" ])) {
        if (DYLCooldownPassed(@"redpacket", 90)) {
            DYLShowAlert(@"红包提醒",
                         [NSString stringWithFormat:@"直播间出现红包：%@",
                                                    DYLTruncate(text, 120)]);
        }
    }
    if (s.lightboard && DYLContainsAnyCI(text, @[ @"灯牌" ])) {
        // 占位实现：只记录最近一次探测到的灯牌文本与时间，不弹窗、不做任何操作。
        if (DYLCooldownPassed(@"lightboard", 30)) {
            NSString *record = [NSString stringWithFormat:@"%.0f %@",
                                [NSDate date].timeIntervalSince1970,
                                DYLTruncate(text, 120)];
            DYLSetString(@"live.lightboardLastSeen", record);
            NSLog(@"[DYLiteLive] lightboard seen: %@", record);
        }
    }
}

/// 有界 BFS 扫描视图子树里的可见文本（UILabel / UIButton 标题）。
static void DYLScanViewTree(UIView *root) {
    if (!root) return;
    DYLSettings s = DYLCurrentSettings();
    if (!DYLDetectionEnabled(s)) return;

    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:root];
    NSUInteger visited = 0;
    while (queue.count > 0 && visited < 600) {
        UIView *view = queue.firstObject;
        [queue removeObjectAtIndex:0];
        visited++;
        if (view.hidden || view.alpha < 0.01) continue;
        if ([view isKindOfClass:[UILabel class]]) {
            DYLInspectText(((UILabel *)view).text);
        } else if ([view isKindOfClass:[UIButton class]]) {
            DYLInspectText(((UIButton *)view).currentTitle);
        }
        [queue addObjectsFromArray:view.subviews];
    }
}

/// 直播间视图出现时延迟扫描（内容多为异步加载），全局 5 秒节流。
static void DYLScheduleScan(UIView *view) {
    if (!view) return;
    static CFAbsoluteTime lastScanAt = 0;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - lastScanAt < 5.0) return;
    lastScanAt = now;
    __weak UIView *weakView = view;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       DYLScanViewTree(weakView);
                   });
}

static BOOL DYLIsLiveClassName(NSString *className) {
    return DYLContainsAnyCI(className, @[ @"Live", @"Audience" ]) ||
           (DYLContainsCI(className, @"Room") && DYLContainsCI(className, @"Live"));
}

// ---------------------------------------------------------------------------
// 弹幕颜色 / 透明度：只作用于类名含 Danmaku/Barrage 的 UILabel。
// 首次修改前保存原始 textColor/alpha，关掉开关后由轮询恢复。
// ---------------------------------------------------------------------------

static char kDYLDanmakuOrigColorKey;
static char kDYLDanmakuOrigAlphaKey;
static char kDYLDanmakuAppliedKey;
static char kDYLHiddenByLiveKey;

static NSHashTable<UILabel *> *DYLModifiedLabels(void) {
    static NSHashTable *table = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ table = [NSHashTable weakObjectsHashTable]; });
    return table;
}

static NSHashTable<UIView *> *DYLHiddenViews(void) {
    static NSHashTable *table = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ table = [NSHashTable weakObjectsHashTable]; });
    return table;
}

static BOOL DYLIsDanmakuLabel(UILabel *label) {
    NSString *className = NSStringFromClass([label class]);
    return DYLContainsAnyCI(className, @[ @"Danmaku", @"Barrage" ]);
}

static UIColor *DYLDanmakuColor(void) {
    NSString *hex = DYLString(@"live.danmakuColor");
    if (hex.length == 0) hex = @"#FFD60A";
    NSString *digits = [hex stringByTrimmingCharactersInSet:
                            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([digits hasPrefix:@"#"]) digits = [digits substringFromIndex:1];
    unsigned int value = 0;
    if (![[NSScanner scannerWithString:digits] scanHexInt:&value]) {
        return [UIColor systemYellowColor];
    }
    if (digits.length == 8) { // RRGGBBAA
        return [UIColor colorWithRed:((value >> 24) & 0xFF) / 255.0
                               green:((value >> 16) & 0xFF) / 255.0
                                blue:((value >> 8) & 0xFF) / 255.0
                               alpha:(value & 0xFF) / 255.0];
    }
    if (digits.length == 6) { // RRGGBB
        return [UIColor colorWithRed:((value >> 16) & 0xFF) / 255.0
                               green:((value >> 8) & 0xFF) / 255.0
                                blue:(value & 0xFF) / 255.0
                               alpha:1.0];
    }
    return [UIColor systemYellowColor];
}

static void DYLApplyDanmakuStyle(UILabel *label) {
    DYLSettings s = DYLCurrentSettings();
    if (!s.danmaku) return;
    if (![NSThread isMainThread]) {
        __weak UILabel *weakLabel = label;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (weakLabel) DYLApplyDanmakuStyle(weakLabel);
        });
        return;
    }
    if (!objc_getAssociatedObject(label, &kDYLDanmakuAppliedKey)) {
        objc_setAssociatedObject(label, &kDYLDanmakuOrigColorKey,
                                 label.textColor ?: [NSNull null],
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(label, &kDYLDanmakuOrigAlphaKey,
                                 @(label.alpha),
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(label, &kDYLDanmakuAppliedKey, @YES,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        @synchronized (DYLModifiedLabels()) {
            [DYLModifiedLabels() addObject:label];
        }
    }
    label.textColor = DYLDanmakuColor();
    label.alpha = MIN(1.0, MAX(0.05, s.danmakuAlpha));
}

static void DYLRestoreDanmakuStyle(UILabel *label) {
    if (!objc_getAssociatedObject(label, &kDYLDanmakuAppliedKey)) return;
    id origColor = objc_getAssociatedObject(label, &kDYLDanmakuOrigColorKey);
    NSNumber *origAlpha = objc_getAssociatedObject(label, &kDYLDanmakuOrigAlphaKey);
    if ([origColor isKindOfClass:[UIColor class]]) label.textColor = origColor;
    if (origAlpha) label.alpha = origAlpha.doubleValue;
    objc_setAssociatedObject(label, &kDYLDanmakuAppliedKey, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(label, &kDYLDanmakuOrigColorKey, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(label, &kDYLDanmakuOrigAlphaKey, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// ---------------------------------------------------------------------------
// 隐藏礼物特效 / 排行榜入口：类名关键词匹配。只隐藏自己标记过的视图，
// 开关关掉后可恢复，不误伤宿主自己隐藏的视图。
// ---------------------------------------------------------------------------

static BOOL DYLShouldHideView(NSString *className, DYLSettings s) {
    if (s.hideGift) {
        BOOL isGift = DYLContainsCI(className, @"Gift") ||
                      DYLContainsCI(className, @"Present");
        BOOL isEffect = DYLContainsAnyCI(className, @[
            @"Effect", @"Animation", @"Anim", @"Banner", @"Toast",
            @"Combo", @"Float", @"Layer", @"Reward"
        ]);
        if (isGift && isEffect) return YES;
        if (DYLContainsAnyCI(className, @[ @"GiftEffect", @"LiveGift" ])) return YES;
    }
    if (s.hideRank) {
        if (DYLContainsAnyCI(className, @[ @"Rank", @"Leaderboard" ])) return YES;
    }
    return NO;
}

static void DYLApplyHideRule(UIView *view, NSString *className) {
    DYLSettings s = DYLCurrentSettings();
    BOOL marked = objc_getAssociatedObject(view, &kDYLHiddenByLiveKey) != nil;
    if (DYLShouldHideView(className, s)) {
        if (!marked) {
            objc_setAssociatedObject(view, &kDYLHiddenByLiveKey, @YES,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            @synchronized (DYLHiddenViews()) {
                [DYLHiddenViews() addObject:view];
            }
        }
        view.hidden = YES;
    } else if (marked) {
        view.hidden = NO;
        objc_setAssociatedObject(view, &kDYLHiddenByLiveKey, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

// ---------------------------------------------------------------------------
// 直播录制：ReplayKit 采集屏幕 + App 音频，AVAssetWriter 写 MP4，停止后存相册。
// 由 tool.liveRecord 开关经轮询驱动（开=开始，关=停止并保存）。
// 系统会弹录屏授权，用户取消后本轮开关周期内不再重试，避免弹窗循环。
// ---------------------------------------------------------------------------

@interface DYLRecorder : NSObject
@property (nonatomic, readonly) BOOL isActive; // starting / recording / stopping 任一
- (void)start;
- (void)stop;
@end

@implementation DYLRecorder {
    dispatch_queue_t _queue; // 串行化 writer 访问
    AVAssetWriter *_writer;
    AVAssetWriterInput *_videoInput;
    AVAssetWriterInput *_audioInput;
    NSURL *_outputURL;
    BOOL _starting;
    BOOL _recording;
    BOOL _stopping;
    BOOL _stopRequested;
    BOOL _acceptingSamples;
    BOOL _writerFailed;
    BOOL _sessionStarted;
    CMTime _sessionStart;
}

+ (instancetype)shared {
    static DYLRecorder *instance = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [[DYLRecorder alloc] init]; });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _queue = dispatch_queue_create("com.dylite.live.recorder",
                                       DISPATCH_QUEUE_SERIAL);
        _sessionStart = kCMTimeInvalid;
    }
    return self;
}

- (BOOL)isActive {
    return _starting || _recording || _stopping;
}

- (void)start {
    if ([self isActive]) return;
    RPScreenRecorder *recorder = [RPScreenRecorder sharedRecorder];
    if (!recorder.available || recorder.recording) {
        NSLog(@"[DYLiteLive] recorder unavailable or already recording");
        return;
    }
    NSString *name = [NSString stringWithFormat:@"DYLiteLiveRecord-%.0f.mp4",
                      [NSDate date].timeIntervalSince1970];
    _outputURL = [NSURL fileURLWithPath:
                      [NSTemporaryDirectory() stringByAppendingPathComponent:name]];
    [[NSFileManager defaultManager] removeItemAtURL:_outputURL error:nil];
    _writer = nil;
    _videoInput = nil;
    _audioInput = nil;
    _writerFailed = NO;
    _sessionStarted = NO;
    _sessionStart = kCMTimeInvalid;
    _acceptingSamples = YES;
    _stopRequested = NO;
    _starting = YES;

    __weak typeof(self) weakSelf = self;
    dispatch_queue_t queue = _queue;
    [recorder startCaptureWithHandler:^(CMSampleBufferRef sampleBuffer,
                                        RPSampleBufferType bufferType,
                                        NSError *error) {
        if (error || !sampleBuffer) return;
        // sampleBuffer 仅在回调期间有效，保留后投递到串行队列处理。
        CFRetain(sampleBuffer);
        dispatch_async(queue, ^{
            [weakSelf handleSampleBuffer:sampleBuffer type:bufferType];
            CFRelease(sampleBuffer);
        });
    } completionHandler:^(NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            strongSelf->_starting = NO;
            if (error) {
                strongSelf->_recording = NO;
                strongSelf->_stopRequested = NO;
                strongSelf->_acceptingSamples = NO;
                NSLog(@"[DYLiteLive] startCapture failed: %@", error);
                DYLShowAlert(@"录制未开始",
                             error.localizedDescription ?: @"ReplayKit 采集启动失败");
                return;
            }
            strongSelf->_recording = YES;
            if (strongSelf->_stopRequested) {
                strongSelf->_stopRequested = NO;
                [strongSelf stop];
            }
        });
    }];
}

- (void)stop {
    if (_starting) { // 授权弹窗还没结果，等启动完成后再停
        _stopRequested = YES;
        return;
    }
    if (!_recording || _stopping) return;
    _stopping = YES;
    __weak typeof(self) weakSelf = self;
    [[RPScreenRecorder sharedRecorder] stopCaptureWithHandler:^(NSError *error) {
        if (error) NSLog(@"[DYLiteLive] stopCapture error: %@", error);
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        dispatch_async(strongSelf->_queue, ^{
            [strongSelf finishWritingAndSave];
        });
        dispatch_async(dispatch_get_main_queue(), ^{
            strongSelf->_recording = NO;
            strongSelf->_stopping = NO;
        });
    }];
}

/// 在 _queue 上调用。首帧视频到达时才建 writer（此时才知道分辨率）。
- (BOOL)ensureWriterWithVideoSample:(CMSampleBufferRef)sampleBuffer {
    if (_writer) return !_writerFailed;
    CVPixelBufferRef pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer);
    if (!pixelBuffer) return NO;
    NSUInteger width = CVPixelBufferGetWidth(pixelBuffer) & ~1u;
    NSUInteger height = CVPixelBufferGetHeight(pixelBuffer) & ~1u;
    if (width == 0 || height == 0) return NO;

    NSError *error = nil;
    _writer = [[AVAssetWriter alloc] initWithURL:_outputURL
                                        fileType:AVFileTypeMPEG4
                                           error:&error];
    if (!_writer) {
        NSLog(@"[DYLiteLive] AVAssetWriter init failed: %@", error);
        _writerFailed = YES;
        return NO;
    }

    NSUInteger bitrate = MIN(16000000, MAX(2000000, width * height * 4));
    NSDictionary *videoSettings = @{
        AVVideoCodecKey : AVVideoCodecTypeH264,
        AVVideoWidthKey : @(width),
        AVVideoHeightKey : @(height),
        AVVideoCompressionPropertiesKey : @{
            AVVideoAverageBitRateKey : @(bitrate),
            AVVideoProfileLevelKey : AVVideoProfileLevelH264HighAutoLevel,
        },
    };
    _videoInput = [[AVAssetWriterInput alloc] initWithMediaType:AVMediaTypeVideo
                                                 outputSettings:videoSettings];
    _videoInput.expectsMediaDataInRealTime = YES;

    NSDictionary *audioSettings = @{
        AVFormatIDKey : @(kAudioFormatMPEG4AAC),
        AVSampleRateKey : @44100,
        AVNumberOfChannelsKey : @2,
        AVEncoderBitRateKey : @128000,
    };
    _audioInput = [[AVAssetWriterInput alloc] initWithMediaType:AVMediaTypeAudio
                                                 outputSettings:audioSettings];
    _audioInput.expectsMediaDataInRealTime = YES;

    if ([_writer canAddInput:_videoInput]) [_writer addInput:_videoInput];
    if ([_writer canAddInput:_audioInput]) {
        [_writer addInput:_audioInput];
    } else {
        _audioInput = nil; // 无音频轨也能录视频
    }
    if (![_writer startWriting]) {
        NSLog(@"[DYLiteLive] startWriting failed: %@", _writer.error);
        _writerFailed = YES;
        return NO;
    }
    _sessionStart = CMSampleBufferGetPresentationTimeStamp(sampleBuffer);
    [_writer startSessionAtSourceTime:_sessionStart];
    _sessionStarted = YES;
    return YES;
}

/// 在 _queue 上调用。
- (void)handleSampleBuffer:(CMSampleBufferRef)sampleBuffer
                      type:(RPSampleBufferType)bufferType {
    if (!_acceptingSamples || _writerFailed) return;
    if (!CMSampleBufferDataIsReady(sampleBuffer)) return;

    if (bufferType == RPSampleBufferTypeVideo) {
        if (![self ensureWriterWithVideoSample:sampleBuffer]) return;
        if (_videoInput.readyForMoreMediaData) {
            [_videoInput appendSampleBuffer:sampleBuffer];
        }
    } else if (bufferType == RPSampleBufferTypeAudioApp) {
        // 麦克风音频不混入，只录 App 声音；writer 未建/会话未开始时丢弃。
        if (!_sessionStarted || !_audioInput) return;
        CMTime pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer);
        if (CMTIME_COMPARE_INLINE(pts, <, _sessionStart)) return;
        if (_audioInput.readyForMoreMediaData) {
            [_audioInput appendSampleBuffer:sampleBuffer];
        }
    }
}

/// 在 _queue 上调用：收尾 writer，成功后存入相册并清理临时文件。
- (void)finishWritingAndSave {
    _acceptingSamples = NO;
    NSURL *url = _outputURL;
    if (!_writer || !_sessionStarted) {
        NSLog(@"[DYLiteLive] nothing recorded, skip save");
        if (url) [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
        _writer = nil;
        return;
    }
    [_videoInput markAsFinished];
    [_audioInput markAsFinished];
    AVAssetWriter *writer = _writer;
    _writer = nil;
    _videoInput = nil;
    _audioInput = nil;
    _sessionStarted = NO;

    [writer finishWritingWithCompletionHandler:^{
        if (writer.status != AVAssetWriterStatusCompleted) {
            NSLog(@"[DYLiteLive] finishWriting failed: %@", writer.error);
            DYLShowAlert(@"录制保存失败",
                         writer.error.localizedDescription ?: @"视频写入失败");
            [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
            return;
        }
        [DYLRecorder saveVideoToPhotos:url];
    }];
}

+ (void)saveVideoToPhotos:(NSURL *)url {
    void (^save)(void) = ^{
        [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
            [PHAssetCreationRequest creationRequestForAssetFromVideoAtFileURL:url];
        } completionHandler:^(BOOL success, NSError *error) {
            [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
            if (success) {
                DYLShowAlert(@"录制已保存", @"直播录制已存入相册");
            } else {
                NSLog(@"[DYLiteLive] save to Photos failed: %@", error);
                DYLShowAlert(@"存相册失败",
                             error.localizedDescription ?: @"请检查相册权限");
            }
        }];
    };
    if (@available(iOS 14.0, *)) {
        [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly
                                                   handler:^(PHAuthorizationStatus status) {
            if (status == PHAuthorizationStatusAuthorized ||
                status == PHAuthorizationStatusLimited) {
                save();
            } else {
                [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
                DYLShowAlert(@"存相册失败", @"没有相册写入权限");
            }
        }];
    } else {
        [PHPhotoLibrary requestAuthorization:^(PHAuthorizationStatus status) {
            if (status == PHAuthorizationStatusAuthorized) {
                save();
            } else {
                [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
                DYLShowAlert(@"存相册失败", @"没有相册写入权限");
            }
        }];
    }
}

@end

// ---------------------------------------------------------------------------
// 睡眠定时：live.sleep + live.sleepMinutes（滑杆）。
// 开关打开（或分钟数变化）时起算，到时暂停所有已探测到的 AVPlayer。
// 触发后本轮不再重复暂停，直到开关关掉再打开或分钟数变化。
// ---------------------------------------------------------------------------

static NSHashTable<AVPlayer *> *DYLKnownPlayers(void) {
    static NSHashTable *table = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ table = [NSHashTable weakObjectsHashTable]; });
    return table;
}

static NSDate *gSleepDeadline = nil;
static double gSleepArmedMinutes = -1;
static BOOL gSleepFired = NO;

static void DYLPauseKnownPlayers(void) {
    NSArray<AVPlayer *> *players = nil;
    @synchronized (DYLKnownPlayers()) {
        players = DYLKnownPlayers().allObjects;
    }
    for (AVPlayer *player in players) {
        [player pause];
    }
    NSLog(@"[DYLiteLive] sleep timer fired, paused %lu player(s)",
          (unsigned long)players.count);
    DYLSetString(@"live.sleepLastFired",
                 [NSString stringWithFormat:@"%.0f",
                  [NSDate date].timeIntervalSince1970]);
}

static void DYLCheckSleepTimer(DYLSettings s) {
    if (!s.sleep || s.sleepMinutes <= 0) {
        gSleepDeadline = nil;
        gSleepArmedMinutes = -1;
        gSleepFired = NO;
        return;
    }
    double minutes = MIN(720.0, s.sleepMinutes);
    if (!gSleepDeadline || fabs(minutes - gSleepArmedMinutes) > 0.01) {
        gSleepArmedMinutes = minutes;
        gSleepDeadline = [NSDate dateWithTimeIntervalSinceNow:minutes * 60.0];
        gSleepFired = NO;
        NSLog(@"[DYLiteLive] sleep timer armed: %.1f min", minutes);
        return;
    }
    if (!gSleepFired && [[NSDate date] compare:gSleepDeadline] != NSOrderedAscending) {
        gSleepFired = YES;
        DYLPauseKnownPlayers();
    }
}

// ---------------------------------------------------------------------------
// 轮询（主队列，每 2 秒）：驱动睡眠定时、录制开关，并恢复被关掉的样式/隐藏。
// ---------------------------------------------------------------------------

static BOOL gRecordAttempted = NO; // 本轮 tool.liveRecord 打开周期内是否已尝试启动

static void DYLPollTick(void) {
    // 强制刷新设置缓存，保证开关变化最迟 2 秒内生效。
    gSettingsAt = 0;
    DYLSettings s = DYLCurrentSettings();

    DYLCheckSleepTimer(s);

    DYLRecorder *recorder = [DYLRecorder shared];
    if (s.liveRecord) {
        if (!gRecordAttempted && !recorder.isActive) {
            gRecordAttempted = YES;
            [recorder start];
        }
    } else {
        gRecordAttempted = NO;
        if (recorder.isActive) [recorder stop];
    }

    if (!s.danmaku) {
        NSArray<UILabel *> *labels = nil;
        @synchronized (DYLModifiedLabels()) {
            labels = DYLModifiedLabels().allObjects;
            [DYLModifiedLabels() removeAllObjects];
        }
        for (UILabel *label in labels) DYLRestoreDanmakuStyle(label);
    }

    if (!s.hideGift && !s.hideRank) {
        NSArray<UIView *> *views = nil;
        @synchronized (DYLHiddenViews()) {
            views = DYLHiddenViews().allObjects;
            [DYLHiddenViews() removeAllObjects];
        }
        for (UIView *view in views) {
            view.hidden = NO;
            objc_setAssociatedObject(view, &kDYLHiddenByLiveKey, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
}

static void DYLStartPolling(void) {
    static dispatch_source_t timer = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
                                       dispatch_get_main_queue());
        dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, 0),
                                  2 * NSEC_PER_SEC,
                                  (uint64_t)(0.5 * NSEC_PER_SEC));
        dispatch_source_set_event_handler(timer, ^{ DYLPollTick(); });
        dispatch_resume(timer);
    });
}

// ---------------------------------------------------------------------------
// Hooks（ObjC runtime，经 DYLHook 安装；原 IMP 全部保留并先行调用）
// ---------------------------------------------------------------------------

static void (*orig_UILabel_setText)(id, SEL, NSString *) = NULL;
static void DYLHookedSetText(UILabel *self, SEL _cmd, NSString *text) {
    if (orig_UILabel_setText) orig_UILabel_setText(self, _cmd, text);
    DYLSettings s = DYLCurrentSettings();
    if (!s.danmaku && !DYLDetectionEnabled(s)) return;
    if (s.danmaku && DYLIsDanmakuLabel(self)) DYLApplyDanmakuStyle(self);
    if (DYLDetectionEnabled(s)) DYLInspectText(text);
}

static void (*orig_UILabel_setAttributedText)(id, SEL, NSAttributedString *) = NULL;
static void DYLHookedSetAttributedText(UILabel *self, SEL _cmd,
                                       NSAttributedString *text) {
    if (orig_UILabel_setAttributedText) {
        orig_UILabel_setAttributedText(self, _cmd, text);
    }
    DYLSettings s = DYLCurrentSettings();
    if (!s.danmaku && !DYLDetectionEnabled(s)) return;
    if (s.danmaku && DYLIsDanmakuLabel(self)) DYLApplyDanmakuStyle(self);
    if (DYLDetectionEnabled(s)) DYLInspectText(text.string);
}

static void (*orig_UIView_didMoveToWindow)(id, SEL) = NULL;
static void DYLHookedDidMoveToWindow(UIView *self, SEL _cmd) {
    if (orig_UIView_didMoveToWindow) orig_UIView_didMoveToWindow(self, _cmd);
    if (!self.window) return;
    DYLSettings s = DYLCurrentSettings();
    BOOL marked = objc_getAssociatedObject(self, &kDYLHiddenByLiveKey) != nil;
    if (!s.hideGift && !s.hideRank && !s.danmaku &&
        !DYLDetectionEnabled(s) && !marked) {
        return;
    }
    NSString *className = NSStringFromClass([self class]);
    if (s.hideGift || s.hideRank || marked) {
        DYLApplyHideRule(self, className);
    }
    if (s.danmaku && [self isKindOfClass:[UILabel class]] &&
        DYLIsDanmakuLabel((UILabel *)self)) {
        DYLApplyDanmakuStyle((UILabel *)self);
    }
    if (DYLDetectionEnabled(s) && DYLIsLiveClassName(className)) {
        DYLScheduleScan(self);
    }
}

static void (*orig_UIViewController_viewDidAppear)(id, SEL, BOOL) = NULL;
static void DYLHookedViewDidAppear(UIViewController *self, SEL _cmd, BOOL animated) {
    if (orig_UIViewController_viewDidAppear) {
        orig_UIViewController_viewDidAppear(self, _cmd, animated);
    }
    DYLSettings s = DYLCurrentSettings();
    if (!DYLDetectionEnabled(s)) return;
    NSString *className = NSStringFromClass([self class]);
    if (DYLIsLiveClassName(className)) {
        DYLScheduleScan(self.view);
    }
}

static void (*orig_AVPlayer_play)(id, SEL) = NULL;
static void DYLHookedPlayerPlay(AVPlayer *self, SEL _cmd) {
    if (orig_AVPlayer_play) orig_AVPlayer_play(self, _cmd);
    @synchronized (DYLKnownPlayers()) {
        [DYLKnownPlayers() addObject:self];
    }
}

// ---------------------------------------------------------------------------
// 安装：幂等；类不存在 / hook 失败静默跳过。
// ---------------------------------------------------------------------------

void DYLiteLiveInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class labelClass = objc_getClass("UILabel");
        if (labelClass) {
            DYLHook(labelClass, @selector(setText:),
                    (IMP)DYLHookedSetText, (IMP *)&orig_UILabel_setText);
            DYLHook(labelClass, @selector(setAttributedText:),
                    (IMP)DYLHookedSetAttributedText,
                    (IMP *)&orig_UILabel_setAttributedText);
        }
        Class viewClass = objc_getClass("UIView");
        if (viewClass) {
            DYLHook(viewClass, @selector(didMoveToWindow),
                    (IMP)DYLHookedDidMoveToWindow,
                    (IMP *)&orig_UIView_didMoveToWindow);
        }
        Class vcClass = objc_getClass("UIViewController");
        if (vcClass) {
            DYLHook(vcClass, @selector(viewDidAppear:),
                    (IMP)DYLHookedViewDidAppear,
                    (IMP *)&orig_UIViewController_viewDidAppear);
        }
        Class playerClass = objc_getClass("AVPlayer");
        if (playerClass) {
            DYLHook(playerClass, @selector(play),
                    (IMP)DYLHookedPlayerPlay, (IMP *)&orig_AVPlayer_play);
        }
        // 轮询驱动睡眠定时与录制开关；全部默认关时仅每 2 秒读一次配置。
        dispatch_async(dispatch_get_main_queue(), ^{ DYLStartPolling(); });
        NSLog(@"[DYLiteLive] installed");
    });
}
