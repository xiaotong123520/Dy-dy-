// DYLiteXuuZMedia.m
// 见 DYLiteXuuZMedia.h。Clean-room 自写：只用 DYLiteCore API + 系统
// Photos / UIKit。无 hook、无定时器；开关关着时不扫描、不写文件、
// 不请求权限。绝不处理仅看一次（view-once / ephemeral）媒体：扫描
// 遇到类名带此类标记的视图子树直接跳过。

#import "DYLiteXuuZMedia.h"
#import "DYLiteCore.h"

#import <ImageIO/ImageIO.h>
#import <Photos/Photos.h>

#pragma mark - 配置与常量

static NSString *const kDYLXKeyBatchImages = @"xuuz.media.batchImages";

static const NSUInteger kDYLXMaxCandidates   = 80;   // 单次扫描上限
static const NSUInteger kDYLXMaxScanNodes    = 8000; // 视图遍历上限
static const NSUInteger kDYLXMaxFailures     = 100;  // 失败队列上限
static const CGFloat    kDYLXMinDisplaySide  = 100;  // 显示尺寸下限（pt）
static const CGFloat    kDYLXMinVisibleSide  = 80;   // 与窗口交集下限（pt）
static const CGFloat    kDYLXMinPixelSide    = 240;  // 像素短边下限
static const CGFloat    kDYLXMinPixelArea    = 480 * 480;

static BOOL DYLXEnabled(void) {
    return DYLBool(kDYLXKeyBatchImages, NO); // 默认关
}

#pragma mark - 本地目录与失败队列清单
//
// Application Support/DYLiteXuuZMedia/
//   failures.json   失败记录清单（数组）
//   failures/       失败记录的图片（及实况配对视频）文件
//   staging/        批量保存前的暂存文件，成功即删、失败移入 failures/
// 记录字段：id / kind(image|live) / imageFile / videoFile(可空) /
//           createdAt(epoch) / attempts / lastError / pixelWidth / pixelHeight
// 实况记录即 imageFile + videoFile 配对，任何模块按此格式写入清单
// 都能被本面板重试；本模块自身的批量失败会自动入队。

static NSString *DYLXBaseDir(void) {
    NSString *support = [NSSearchPathForDirectoriesInDomains(
        NSApplicationSupportDirectory, NSUserDomainMask, YES) firstObject];
    if (!support.length) support = NSTemporaryDirectory();
    return [support stringByAppendingPathComponent:@"DYLiteXuuZMedia"];
}

static NSString *DYLXSubDir(NSString *name) {
    NSString *dir = [DYLXBaseDir() stringByAppendingPathComponent:name];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    return dir;
}

static NSString *DYLXManifestPath(void) {
    return [DYLXBaseDir() stringByAppendingPathComponent:@"failures.json"];
}

static BOOL DYLXFileExists(NSString *path) {
    BOOL isDir = NO;
    return path.length &&
           [[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&isDir] &&
           !isDir;
}

static void DYLXSaveFailures(NSArray<NSDictionary *> *records) {
    DYLXSubDir(@"failures"); // 顺带确保基础目录存在
    NSData *data = [NSJSONSerialization dataWithJSONObject:records ?: @[]
                                                   options:0
                                                     error:nil];
    if (data) [data writeToFile:DYLXManifestPath() atomically:YES];
}

/// 读取失败清单（主线程调用）。文件已消失的记录直接丢弃并回写清单，
/// 避免面板里留着永远重试不成的条目。
static NSMutableArray<NSMutableDictionary *> *DYLXLoadFailures(void) {
    NSMutableArray<NSMutableDictionary *> *records = [NSMutableArray array];
    NSData *data = [NSData dataWithContentsOfFile:DYLXManifestPath()];
    id json = data.length
        ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil]
        : nil;
    if (![json isKindOfClass:[NSArray class]]) return records;

    NSString *dir = [DYLXBaseDir() stringByAppendingPathComponent:@"failures"];
    BOOL pruned = NO;
    for (id item in (NSArray *)json) {
        if (![item isKindOfClass:[NSDictionary class]]) { pruned = YES; continue; }
        NSMutableDictionary *record = [(NSDictionary *)item mutableCopy];
        NSString *imageFile = record[@"imageFile"];
        NSString *videoFile = record[@"videoFile"];
        BOOL isLive = [record[@"kind"] isEqualToString:@"live"];
        BOOL ok = [imageFile isKindOfClass:[NSString class]] &&
                  DYLXFileExists([dir stringByAppendingPathComponent:imageFile]) &&
                  (!isLive || ([videoFile isKindOfClass:[NSString class]] &&
                               DYLXFileExists([dir stringByAppendingPathComponent:videoFile])));
        if (!ok || ![record[@"id"] isKindOfClass:[NSString class]]) {
            pruned = YES;
            continue;
        }
        [records addObject:record];
    }
    if (pruned) DYLXSaveFailures(records);
    return records;
}

static void DYLXDeleteRecordFiles(NSDictionary *record) {
    NSString *dir = [DYLXBaseDir() stringByAppendingPathComponent:@"failures"];
    for (NSString *key in @[@"imageFile", @"videoFile"]) {
        NSString *name = record[key];
        if ([name isKindOfClass:[NSString class]] && name.length) {
            [[NSFileManager defaultManager]
                removeItemAtPath:[dir stringByAppendingPathComponent:name]
                           error:nil];
        }
    }
}

/// 把一份暂存文件移入 failures/ 并登记为失败记录。返回记录 id，失败返回 nil。
static NSString *DYLXEnqueueFailure(NSString *kind,
                                    NSString *imagePath,
                                    NSString *videoPath,
                                    CGSize pixelSize,
                                    NSString *errorText) {
    if (!DYLXFileExists(imagePath)) return nil;
    BOOL isLive = [kind isEqualToString:@"live"] && DYLXFileExists(videoPath);
    NSString *dir = DYLXSubDir(@"failures");
    NSString *recordID = [NSUUID UUID].UUIDString;
    NSFileManager *fm = [NSFileManager defaultManager];

    NSString *imageName = [recordID stringByAppendingPathExtension:
                           imagePath.pathExtension.length ? imagePath.pathExtension : @"jpg"];
    if (![fm moveItemAtPath:imagePath
                     toPath:[dir stringByAppendingPathComponent:imageName]
                      error:nil]) {
        return nil;
    }
    NSString *videoName = nil;
    if (isLive) {
        videoName = [recordID stringByAppendingPathExtension:
                     videoPath.pathExtension.length ? videoPath.pathExtension : @"mov"];
        if (![fm moveItemAtPath:videoPath
                         toPath:[dir stringByAppendingPathComponent:videoName]
                          error:nil]) {
            // 配对视频搬不过来就只按图片入队，不丢图。
            isLive = NO;
            videoName = nil;
        }
    }

    NSMutableDictionary *record = [@{
        @"id": recordID,
        @"kind": isLive ? @"live" : @"image",
        @"imageFile": imageName,
        @"createdAt": @([[NSDate date] timeIntervalSince1970]),
        @"attempts": @0,
        @"lastError": errorText ?: @"",
        @"pixelWidth": @((NSInteger)pixelSize.width),
        @"pixelHeight": @((NSInteger)pixelSize.height),
    } mutableCopy];
    if (videoName) record[@"videoFile"] = videoName;

    NSMutableArray<NSMutableDictionary *> *records = DYLXLoadFailures();
    [records addObject:record];
    while (records.count > kDYLXMaxFailures) {
        DYLXDeleteRecordFiles(records.firstObject);
        [records removeObjectAtIndex:0];
    }
    DYLXSaveFailures(records);
    return recordID;
}

#pragma mark - 当前页面大图扫描

/// 仅看一次 / 阅后即焚类视图的类名标记：整棵子树跳过，绝不下载。
static BOOL DYLXIsEphemeralClassName(NSString *className) {
    NSString *name = className.lowercaseString;
    for (NSString *mark in @[@"viewonce", @"view_once", @"ephemeral",
                             @"burnafter", @"selfdestruct", @"阅后"]) {
        if ([name rangeOfString:mark].location != NSNotFound) return YES;
    }
    return NO;
}

/// 32×32 缩略指纹（FNV-1a）：同一张图在页面上出现多次时去重，
/// 不必对原图做整图哈希。
static NSString *DYLXFingerprint(UIImage *image) {
    CGImageRef cgImage = image.CGImage;
    if (!cgImage) {
        return [NSString stringWithFormat:@"ptr-%p", (__bridge void *)image];
    }
    const size_t side = 32;
    uint8_t *buffer = calloc(side * side * 4, 1);
    if (!buffer) return [NSString stringWithFormat:@"ptr-%p", (__bridge void *)image];
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(
        buffer, side, side, 8, side * 4, space,
        (CGBitmapInfo)kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    NSString *result = nil;
    if (context) {
        CGContextDrawImage(context, CGRectMake(0, 0, side, side), cgImage);
        uint64_t hash = 1469598103934665603ULL;
        for (size_t i = 0; i < side * side * 4; i++) {
            hash ^= buffer[i];
            hash *= 1099511628211ULL;
        }
        result = [NSString stringWithFormat:@"fp-%llx", (unsigned long long)hash];
        CGContextRelease(context);
    }
    free(buffer);
    return result ?: [NSString stringWithFormat:@"ptr-%p", (__bridge void *)image];
}

/// 有限探测图片视图（及三层父视图）旁是否有实况配对视频文件。
/// 只接受已存在于本机的 mov/mp4/m4v 文件，不发网络请求、不猜模型。
static NSString *DYLXPairedVideoPath(UIView *imageView) {
    static NSArray<NSString *> *keys = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        keys = @[@"pairedVideoFileURL", @"pairedVideoURL", @"liveVideoURL",
                 @"livePhotoVideoURL", @"videoFileURL", @"movURL"];
    });
    UIView *view = imageView;
    for (NSInteger depth = 0; view && depth < 4; depth++) {
        for (NSString *key in keys) {
            id value = DYLGet(view, key);
            NSString *path = nil;
            if ([value isKindOfClass:[NSURL class]] && [(NSURL *)value isFileURL]) {
                path = [(NSURL *)value path];
            } else if ([value isKindOfClass:[NSString class]] &&
                       [(NSString *)value hasPrefix:@"/"]) {
                path = (NSString *)value;
            }
            NSString *ext = path.pathExtension.lowercaseString;
            if (path.length && DYLXFileExists(path) &&
                ([ext isEqualToString:@"mov"] || [ext isEqualToString:@"mp4"] ||
                 [ext isEqualToString:@"m4v"])) {
                return path;
            }
        }
        view = view.superview;
    }
    return nil;
}

static void DYLXScanView(UIView *view, UIView *excludeRoot, BOOL ancestorsVisible,
                         NSMutableDictionary<NSString *, NSMutableDictionary *> *byPrint,
                         NSUInteger *nodeCount) {
    if (!view || view == excludeRoot || *nodeCount >= kDYLXMaxScanNodes) return;
    (*nodeCount)++;
    if (DYLXIsEphemeralClassName(NSStringFromClass([view class]))) return;

    BOOL visible = ancestorsVisible && !view.hidden && view.alpha > 0.05;

    if (visible && [view isKindOfClass:[UIImageView class]]) {
        UIImageView *imageView = (UIImageView *)view;
        UIImage *image = imageView.image;
        UIWindow *window = view.window;
        if (image && window &&
            view.bounds.size.width >= kDYLXMinDisplaySide &&
            view.bounds.size.height >= kDYLXMinDisplaySide) {
            CGFloat pixelWidth = image.size.width * image.scale;
            CGFloat pixelHeight = image.size.height * image.scale;
            CGRect inWindow = [view convertRect:view.bounds toView:nil];
            CGRect intersection = CGRectIntersection(inWindow, window.bounds);
            if (MIN(pixelWidth, pixelHeight) >= kDYLXMinPixelSide &&
                pixelWidth * pixelHeight >= kDYLXMinPixelArea &&
                intersection.size.width >= kDYLXMinVisibleSide &&
                intersection.size.height >= kDYLXMinVisibleSide) {
                NSString *fingerprint = DYLXFingerprint(image);
                NSMutableDictionary *existing = byPrint[fingerprint];
                CGFloat existingArea = [existing[@"pixelWidth"] doubleValue] *
                                       [existing[@"pixelHeight"] doubleValue];
                // 同图多处出现只留像素最大的一份。
                if (!existing || pixelWidth * pixelHeight > existingArea) {
                    NSMutableDictionary *candidate = [@{
                        @"image": image,
                        @"pixelWidth": @(pixelWidth),
                        @"pixelHeight": @(pixelHeight),
                        @"displayWidth": @(view.bounds.size.width),
                        @"displayHeight": @(view.bounds.size.height),
                        @"originX": @(inWindow.origin.x),
                        @"originY": @(inWindow.origin.y),
                        @"selected": @YES,
                    } mutableCopy];
                    NSString *paired = DYLXPairedVideoPath(imageView);
                    if (paired) candidate[@"pairedVideoPath"] = paired;
                    // 面板行里只放缩略图，避免原图撑爆 cell。
                    UIGraphicsImageRenderer *renderer =
                        [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(56, 56)];
                    candidate[@"thumb"] = [renderer imageWithActions:
                        ^(UIGraphicsImageRendererContext *context) {
                            CGFloat scale = MAX(56 / image.size.width,
                                                56 / image.size.height);
                            CGSize drawSize = CGSizeMake(image.size.width * scale,
                                                         image.size.height * scale);
                            [image drawInRect:CGRectMake((56 - drawSize.width) / 2,
                                                         (56 - drawSize.height) / 2,
                                                         drawSize.width, drawSize.height)];
                        }];
                    byPrint[fingerprint] = candidate;
                }
            }
        }
    }

    for (UIView *subview in view.subviews) {
        DYLXScanView(subview, excludeRoot, visible, byPrint, nodeCount);
        if (*nodeCount >= kDYLXMaxScanNodes) return;
    }
}

/// 扫描当前页面（普通层级窗口）的大图，去重后按屏幕阅读顺序返回。
/// excludeRoot 为面板自身视图（重新扫描时排除，避免扫到缩略图）。
static NSArray<NSMutableDictionary *> *DYLXScanCurrentPage(UIView *excludeRoot) {
    NSMutableDictionary<NSString *, NSMutableDictionary *> *byPrint =
        [NSMutableDictionary dictionary];
    NSUInteger nodeCount = 0;
    NSMutableArray<UIWindow *> *windows = [NSMutableArray array];
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        [windows addObjectsFromArray:[(UIWindowScene *)scene windows]];
    }
    if (!windows.count) {
        [windows addObjectsFromArray:[UIApplication sharedApplication].windows];
    }
    for (UIWindow *window in windows) {
        if (window.hidden || window.windowLevel != UIWindowLevelNormal) continue;
        DYLXScanView(window, excludeRoot, YES, byPrint, &nodeCount);
    }
    NSArray<NSMutableDictionary *> *sorted =
        [byPrint.allValues sortedArrayUsingComparator:
         ^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
             double ay = [a[@"originY"] doubleValue], by = [b[@"originY"] doubleValue];
             if (fabs(ay - by) > 8) return ay < by ? NSOrderedAscending : NSOrderedDescending;
             double ax = [a[@"originX"] doubleValue], bx = [b[@"originX"] doubleValue];
             return ax < bx ? NSOrderedAscending
                            : (ax > bx ? NSOrderedDescending : NSOrderedSame);
         }];
    if (sorted.count > kDYLXMaxCandidates) {
        sorted = [sorted subarrayWithRange:NSMakeRange(0, kDYLXMaxCandidates)];
    }
    return sorted;
}

#pragma mark - 相册权限

/// 请求读写相册权限（保存后校验需要能把刚写入的资产读回来）。
/// completion 在主线程回调：granted=可保存，limited=有限访问。
static void DYLXRequestPhotos(void (^completion)(BOOL granted, BOOL limited)) {
    void (^handle)(PHAuthorizationStatus) = ^(PHAuthorizationStatus status) {
        BOOL limited = NO;
        if (@available(iOS 14.0, *)) {
            limited = (status == PHAuthorizationStatusLimited);
        }
        BOOL granted = limited || status == PHAuthorizationStatusAuthorized;
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(granted, limited);
        });
    };
    if (@available(iOS 14.0, *)) {
        PHAuthorizationStatus status =
            [PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelReadWrite];
        if (status == PHAuthorizationStatusNotDetermined) {
            [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelReadWrite
                                                       handler:handle];
        } else {
            handle(status);
        }
    } else {
        PHAuthorizationStatus status = [PHPhotoLibrary authorizationStatus];
        if (status == PHAuthorizationStatusNotDetermined) {
            [PHPhotoLibrary requestAuthorization:handle];
        } else {
            handle(status);
        }
    }
}

#pragma mark - 保存引擎（批量保存与失败重试共用）
//
// job 字段：kind(image|live) / imagePath / videoPath(可空) /
//           failureID(重试时有，批量暂存时无) / pixelWidth / pixelHeight
// 逐个 performChanges：单项成败分明，且能拿到 placeholder 的
// localIdentifier 做保存后校验。引擎是单例，面板关掉也继续跑完
// 并 toast 结果；取消只影响尚未开始的项。

@interface DYLiteXuuZMediaEngine : NSObject
@property (nonatomic, readonly) BOOL running;
@property (nonatomic, copy, nullable) void (^progress)(NSString *text);
+ (instancetype)sharedEngine;
- (void)runJobs:(NSArray<NSDictionary *> *)jobs
          label:(NSString *)label
     completion:(void (^)(void))completion;
- (void)cancel;
@end

@interface DYLiteXuuZMediaEngine ()
@property (nonatomic, strong) NSArray<NSDictionary *> *jobs;
@property (nonatomic, copy) NSString *label;
@property (nonatomic, copy) void (^finishBlock)(void);
@property (nonatomic) NSUInteger index;
@property (nonatomic) NSUInteger saved;
@property (nonatomic) NSUInteger verified;
@property (nonatomic) NSUInteger unverified;
@property (nonatomic) NSUInteger failed;
@property (nonatomic) NSUInteger cancelled;
@property (nonatomic) BOOL cancelRequested;
@property (nonatomic, readwrite) BOOL running;
@end

@implementation DYLiteXuuZMediaEngine

+ (instancetype)sharedEngine {
    static DYLiteXuuZMediaEngine *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ shared = [[DYLiteXuuZMediaEngine alloc] init]; });
    return shared;
}

- (void)runJobs:(NSArray<NSDictionary *> *)jobs
          label:(NSString *)label
     completion:(void (^)(void))completion {
    if (self.running || !jobs.count) {
        if (completion) completion();
        return;
    }
    self.jobs = jobs;
    self.label = label;
    self.finishBlock = completion;
    self.index = 0;
    self.saved = self.verified = self.unverified = 0;
    self.failed = self.cancelled = 0;
    self.cancelRequested = NO;
    self.running = YES;
    [self runNext];
}

- (void)cancel {
    self.cancelRequested = YES;
}

- (void)reportProgress {
    if (self.progress) {
        self.progress([NSString stringWithFormat:@"%@中… %lu/%lu",
                       self.label,
                       (unsigned long)MIN(self.index + 1, self.jobs.count),
                       (unsigned long)self.jobs.count]);
    }
}

/// 保存后校验：按 localIdentifier 把资产读回来，查存在性、尺寸，
/// 实况还要查 Live 子类型。读不回来（有限权限等）记为未校验，
/// 不算失败、更不入队重试，避免重复保存。
- (BOOL)verifyAssetWithLocalIdentifier:(NSString *)localIdentifier isLive:(BOOL)isLive {
    if (!localIdentifier.length) return NO;
    PHFetchResult<PHAsset *> *result =
        [PHAsset fetchAssetsWithLocalIdentifiers:@[localIdentifier] options:nil];
    PHAsset *asset = result.firstObject;
    if (!asset || asset.mediaType != PHAssetMediaTypeImage ||
        asset.pixelWidth <= 0 || asset.pixelHeight <= 0) {
        return NO;
    }
    if (isLive && !(asset.mediaSubtypes & PHAssetMediaSubtypePhotoLive)) {
        return NO;
    }
    return YES;
}

- (void)saveJob:(NSDictionary *)job
     completion:(void (^)(BOOL saved, BOOL verified, NSString *errorText))completion {
    NSString *imagePath = job[@"imagePath"];
    NSString *videoPath = job[@"videoPath"];
    BOOL isLive = [job[@"kind"] isEqualToString:@"live"] && DYLXFileExists(videoPath);

    // 先用 ImageIO 探一下文件头，坏文件直接判失败，不进相册事务。
    CGImageSourceRef source = DYLXFileExists(imagePath)
        ? CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:imagePath], NULL)
        : NULL;
    BOOL headerOK = source && CGImageSourceGetCount(source) > 0;
    if (source) CFRelease(source);
    if (!headerOK) {
        completion(NO, NO, @"图片文件已损坏或不存在");
        return;
    }

    __block NSString *localIdentifier = nil;
    __block BOOL requestCreated = NO;
    NSURL *imageURL = [NSURL fileURLWithPath:imagePath];
    NSURL *videoURL = isLive ? [NSURL fileURLWithPath:videoPath] : nil;
    [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
        PHAssetCreationRequest *request =
            [PHAssetCreationRequest creationRequestForAssetFromImageAtFileURL:imageURL];
        if (!request) return;
        requestCreated = YES;
        if (videoURL) {
            [request addResourceWithType:PHAssetResourceTypePairedVideo
                                 fileURL:videoURL
                                 options:nil];
        }
        localIdentifier = request.placeholderForCreatedAsset.localIdentifier;
    } completionHandler:^(BOOL success, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!success || !requestCreated) {
                completion(NO, NO,
                           error.localizedDescription
                               ?: @"系统相册拒绝了这次保存");
                return;
            }
            BOOL verified = [self verifyAssetWithLocalIdentifier:localIdentifier
                                                          isLive:isLive];
            completion(YES, verified, nil);
        });
    }];
}

- (void)runNext {
    if (self.index >= self.jobs.count) {
        [self finish];
        return;
    }
    NSDictionary *job = self.jobs[self.index];
    if (self.cancelRequested) {
        // 未开始的项：批量暂存文件删掉；重试记录原样保留在队列里。
        if (!job[@"failureID"]) {
            [[NSFileManager defaultManager] removeItemAtPath:job[@"imagePath"] error:nil];
            if (job[@"videoPath"]) {
                [[NSFileManager defaultManager] removeItemAtPath:job[@"videoPath"] error:nil];
            }
        }
        self.cancelled++;
        self.index++;
        [self runNext];
        return;
    }

    [self reportProgress];
    __weak typeof(self) weakSelf = self;
    [self saveJob:job completion:^(BOOL saved, BOOL verified, NSString *errorText) {
        DYLiteXuuZMediaEngine *engine = weakSelf;
        if (!engine) return;
        NSString *failureID = job[@"failureID"];
        if (saved) {
            engine.saved++;
            if (verified) engine.verified++; else engine.unverified++;
            if (failureID) {
                NSMutableArray<NSMutableDictionary *> *records = DYLXLoadFailures();
                for (NSMutableDictionary *record in [records copy]) {
                    if ([record[@"id"] isEqualToString:failureID]) {
                        DYLXDeleteRecordFiles(record);
                        [records removeObject:record];
                    }
                }
                DYLXSaveFailures(records);
            } else {
                [[NSFileManager defaultManager] removeItemAtPath:job[@"imagePath"] error:nil];
                if (job[@"videoPath"]) {
                    [[NSFileManager defaultManager] removeItemAtPath:job[@"videoPath"] error:nil];
                }
            }
        } else {
            engine.failed++;
            if (failureID) {
                NSMutableArray<NSMutableDictionary *> *records = DYLXLoadFailures();
                for (NSMutableDictionary *record in records) {
                    if ([record[@"id"] isEqualToString:failureID]) {
                        record[@"attempts"] = @([record[@"attempts"] integerValue] + 1);
                        record[@"lastError"] = errorText ?: @"";
                    }
                }
                DYLXSaveFailures(records);
            } else {
                CGSize pixelSize = CGSizeMake([job[@"pixelWidth"] doubleValue],
                                              [job[@"pixelHeight"] doubleValue]);
                DYLXEnqueueFailure(job[@"kind"] ?: @"image",
                                   job[@"imagePath"], job[@"videoPath"],
                                   pixelSize, errorText);
            }
        }
        engine.index++;
        [engine runNext];
    }];
}

- (void)finish {
    self.running = NO;
    NSMutableString *message = [NSMutableString stringWithFormat:
        @"%@完成：已保存 %lu 张（校验通过 %lu，未校验 %lu）",
        self.label, (unsigned long)self.saved,
        (unsigned long)self.verified, (unsigned long)self.unverified];
    if (self.failed) {
        [message appendFormat:@"，失败 %lu 张已加入重试队列",
         (unsigned long)self.failed];
    }
    if (self.cancelled) {
        [message appendFormat:@"，取消 %lu 张", (unsigned long)self.cancelled];
    }
    if (self.unverified && !self.failed) {
        [message appendString:@"。未校验多为有限相册权限，图片已在相册中"];
    }
    DYLToast(message);
    void (^finishBlock)(void) = self.finishBlock;
    self.finishBlock = nil;
    self.jobs = nil;
    if (finishBlock) finishBlock();
}

@end

#pragma mark - 面板

@interface DYLiteXuuZMediaPanel : UITableViewController
@property (nonatomic, strong) NSArray<NSMutableDictionary *> *candidates;
@property (nonatomic, strong) NSArray<NSMutableDictionary *> *failures;
@property (nonatomic, copy) NSString *statusText;
@property (nonatomic) BOOL preparing;
- (instancetype)initWithCandidates:(NSArray<NSMutableDictionary *> *)candidates;
- (void)rescan;
@end

@implementation DYLiteXuuZMediaPanel

- (instancetype)initWithCandidates:(NSArray<NSMutableDictionary *> *)candidates {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _candidates = candidates ?: @[];
        _failures = @[];
        self.title = @"媒体批量";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"关闭"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(closePanel)];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"重新扫描"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(rescan)];
    __weak typeof(self) weakSelf = self;
    [DYLiteXuuZMediaEngine sharedEngine].progress = ^(NSString *text) {
        weakSelf.statusText = text;
        [weakSelf.tableView reloadSections:[NSIndexSet indexSetWithIndex:0]
                          withRowAnimation:UITableViewRowAnimationNone];
    };
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadFailures];
}

- (void)closePanel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)reloadFailures {
    self.failures = DYLXEnabled() ? DYLXLoadFailures() : @[];
    [self.tableView reloadData];
}

- (void)rescan {
    if (!DYLXEnabled()) {
        DYLToast(@"媒体批量未开启（xuuz.media.batchImages）");
        return;
    }
    if ([DYLiteXuuZMediaEngine sharedEngine].running || self.preparing) {
        DYLToast(@"正在保存，完成后再重新扫描");
        return;
    }
    UIView *exclude = self.navigationController.view ?: self.view;
    self.candidates = DYLXScanCurrentPage(exclude);
    self.statusText = nil;
    [self reloadFailures];
    if (!self.candidates.count) {
        DYLToast(@"当前页面没扫到大图。先打开图文/图片页再重新扫描");
    }
}

- (NSUInteger)selectedCount {
    NSUInteger count = 0;
    for (NSDictionary *candidate in self.candidates) {
        if ([candidate[@"selected"] boolValue]) count++;
    }
    return count;
}

#pragma mark 面板动作

- (void)toggleSwitch:(UISwitch *)sender {
    DYLSetBool(kDYLXKeyBatchImages, sender.on);
    DYLPostSettingsChanged(kDYLXKeyBatchImages);
    if (sender.on) {
        [self rescan];
    } else {
        self.statusText = nil;
        [self reloadFailures];
    }
}

/// 一键下载全部（选中）图片：先把已加载大图编码到暂存目录，
/// 再查相册权限，逐张写入并校验；失败自动入重试队列。
- (void)saveSelected {
    if (!DYLXEnabled()) {
        DYLToast(@"媒体批量未开启（xuuz.media.batchImages）");
        return;
    }
    DYLiteXuuZMediaEngine *engine = [DYLiteXuuZMediaEngine sharedEngine];
    if (engine.running) {
        [engine cancel];
        self.statusText = @"正在取消…";
        [self.tableView reloadData];
        return;
    }
    if (self.preparing) return;

    NSMutableArray<NSDictionary *> *selected = [NSMutableArray array];
    for (NSDictionary *candidate in self.candidates) {
        if ([candidate[@"selected"] boolValue]) [selected addObject:candidate];
    }
    if (!selected.count) {
        DYLToast(self.candidates.count
                 ? @"没有选中的图片，点一行即可勾选"
                 : @"当前页面没扫到大图，先打开图文/图片页再重新扫描");
        return;
    }

    self.preparing = YES;
    self.statusText = @"正在准备图片…";
    [self.tableView reloadData];

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *staging = DYLXSubDir(@"staging");
        NSMutableArray<NSDictionary *> *jobs = [NSMutableArray array];
        NSUInteger encodeFailed = 0;
        for (NSDictionary *candidate in selected) {
            UIImage *image = candidate[@"image"];
            CGImageAlphaInfo alpha = image.CGImage
                ? CGImageGetAlphaInfo(image.CGImage)
                : kCGImageAlphaNone;
            BOOL hasAlpha = alpha != kCGImageAlphaNone &&
                            alpha != kCGImageAlphaNoneSkipFirst &&
                            alpha != kCGImageAlphaNoneSkipLast;
            NSData *data = hasAlpha ? UIImagePNGRepresentation(image)
                                    : UIImageJPEGRepresentation(image, 0.95);
            if (!data.length) { encodeFailed++; continue; }
            NSString *base = [NSUUID UUID].UUIDString;
            NSString *imagePath = [staging stringByAppendingPathComponent:
                [base stringByAppendingPathExtension:hasAlpha ? @"png" : @"jpg"]];
            if (![data writeToFile:imagePath atomically:YES]) {
                encodeFailed++;
                continue;
            }
            NSMutableDictionary *job = [@{
                @"kind": @"image",
                @"imagePath": imagePath,
                @"pixelWidth": candidate[@"pixelWidth"] ?: @0,
                @"pixelHeight": candidate[@"pixelHeight"] ?: @0,
            } mutableCopy];
            NSString *paired = candidate[@"pairedVideoPath"];
            if (paired.length && DYLXFileExists(paired)) {
                NSString *videoPath = [staging stringByAppendingPathComponent:
                    [base stringByAppendingPathExtension:
                     paired.pathExtension.length ? paired.pathExtension : @"mov"]];
                if ([[NSFileManager defaultManager] copyItemAtPath:paired
                                                            toPath:videoPath
                                                             error:nil]) {
                    job[@"kind"] = @"live";
                    job[@"videoPath"] = videoPath;
                }
            }
            [jobs addObject:job];
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            self.preparing = NO;
            if (!jobs.count) {
                self.statusText = nil;
                [self.tableView reloadData];
                DYLToast(@"图片准备失败，没能生成可保存的文件");
                return;
            }
            if (encodeFailed) {
                self.statusText = [NSString stringWithFormat:
                                   @"有 %lu 张编码失败，其余继续保存…",
                                   (unsigned long)encodeFailed];
                [self.tableView reloadData];
            }
            DYLXRequestPhotos(^(BOOL granted, BOOL limited) {
                if (!granted) {
                    // 没权限也别丢图：全部入队，授权后在面板里重试。
                    for (NSDictionary *job in jobs) {
                        CGSize pixelSize = CGSizeMake([job[@"pixelWidth"] doubleValue],
                                                      [job[@"pixelHeight"] doubleValue]);
                        DYLXEnqueueFailure(job[@"kind"], job[@"imagePath"],
                                           job[@"videoPath"], pixelSize,
                                           @"没有相册权限");
                    }
                    self.statusText = nil;
                    [self reloadFailures];
                    DYLToast(@"没有相册权限，图片已加入重试队列。"
                             @"请在系统「设置 → 隐私与安全性 → 照片」允许后回来重试");
                    return;
                }
                __weak typeof(self) weakSelf = self;
                [engine runJobs:jobs label:@"批量保存" completion:^{
                    weakSelf.statusText = nil;
                    [weakSelf reloadFailures];
                }];
                [self.tableView reloadData];
            });
        });
    });
}

/// 重试失败队列（records 为 nil 表示全部）。
- (void)retryFailures:(NSArray<NSDictionary *> *)records {
    if (!DYLXEnabled()) {
        DYLToast(@"媒体批量未开启（xuuz.media.batchImages）");
        return;
    }
    DYLiteXuuZMediaEngine *engine = [DYLiteXuuZMediaEngine sharedEngine];
    if (engine.running || self.preparing) {
        DYLToast(@"正在保存，完成后再重试");
        return;
    }
    NSArray<NSDictionary *> *targets = records ?: self.failures;
    if (!targets.count) {
        DYLToast(@"失败队列是空的");
        return;
    }
    NSString *dir = [DYLXBaseDir() stringByAppendingPathComponent:@"failures"];
    NSMutableArray<NSDictionary *> *jobs = [NSMutableArray array];
    for (NSDictionary *record in targets) {
        NSMutableDictionary *job = [@{
            @"kind": record[@"kind"] ?: @"image",
            @"imagePath": [dir stringByAppendingPathComponent:record[@"imageFile"] ?: @""],
            @"failureID": record[@"id"] ?: @"",
            @"pixelWidth": record[@"pixelWidth"] ?: @0,
            @"pixelHeight": record[@"pixelHeight"] ?: @0,
        } mutableCopy];
        if ([record[@"videoFile"] isKindOfClass:[NSString class]]) {
            job[@"videoPath"] =
                [dir stringByAppendingPathComponent:record[@"videoFile"]];
        }
        [jobs addObject:job];
    }
    DYLXRequestPhotos(^(BOOL granted, BOOL limited) {
        if (!granted) {
            DYLToast(@"没有相册权限，队列已保留。"
                     @"请在系统「设置 → 隐私与安全性 → 照片」允许后重试");
            return;
        }
        __weak typeof(self) weakSelf = self;
        [engine runJobs:jobs label:@"重试保存" completion:^{
            weakSelf.statusText = nil;
            [weakSelf reloadFailures];
        }];
        [self.tableView reloadData];
    });
}

- (void)clearFailures {
    if (!self.failures.count) {
        DYLToast(@"失败队列是空的");
        return;
    }
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:@"清空失败队列"
                                            message:[NSString stringWithFormat:
                                                     @"将删除 %lu 条失败记录及其本地文件，"
                                                     @"无法恢复。",
                                                     (unsigned long)self.failures.count]
                                     preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消"
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"清空"
                                              style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction *action) {
        for (NSDictionary *record in DYLXLoadFailures()) {
            DYLXDeleteRecordFiles(record);
        }
        DYLXSaveFailures(@[]);
        [weakSelf reloadFailures];
        DYLToast(@"失败队列已清空");
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark 表格

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 3;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return 5;
        case 1: return (NSInteger)self.candidates.count;
        default: return (NSInteger)self.failures.count;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 0: return @"一键下载全部图片";
        case 1: return [NSString stringWithFormat:@"当前页面大图（%lu，已选 %lu）",
                        (unsigned long)self.candidates.count,
                        (unsigned long)[self selectedCount]];
        default: return [NSString stringWithFormat:@"保存失败重试队列（%lu）",
                         (unsigned long)self.failures.count];
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    switch (section) {
        case 0:
            return @"扫描的是当前页面已加载的大图（非网络原图），去重后批量存入相册，"
                   @"保存后逐张校验写入结果。仅看一次媒体不会被扫描或下载。";
        case 2:
            return self.failures.count
                ? @"点一条重试该项，左滑删除；重试成功自动移出队列。"
                : @"保存失败的图片/实况会出现在这里，可随时重试。";
        default:
            return nil;
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *const reuseID = @"DYLiteXuuZMediaCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:reuseID];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                      reuseIdentifier:reuseID];
    }
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.accessoryView = nil;
    cell.imageView.image = nil;
    cell.textLabel.textAlignment = NSTextAlignmentLeft;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    BOOL running = [DYLiteXuuZMediaEngine sharedEngine].running;

    if (indexPath.section == 0) {
        switch (indexPath.row) {
            case 0: {
                cell.textLabel.text = @"媒体批量";
                cell.detailTextLabel.text = @"xuuz.media.batchImages（默认关）";
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                UISwitch *toggle = [[UISwitch alloc] init];
                toggle.on = DYLXEnabled();
                [toggle addTarget:self
                           action:@selector(toggleSwitch:)
                 forControlEvents:UIControlEventValueChanged];
                cell.accessoryView = toggle;
                break;
            }
            case 1:
                cell.textLabel.text = self.statusText
                    ?: (DYLXEnabled()
                        ? [NSString stringWithFormat:@"已扫描到 %lu 张大图（已去重）",
                           (unsigned long)self.candidates.count]
                        : @"开关未开启，打开后自动扫描当前页面");
                cell.detailTextLabel.text = @"点「重新扫描」刷新；保存的是页面已加载的大图";
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                break;
            case 2:
                cell.textLabel.textAlignment = NSTextAlignmentCenter;
                cell.textLabel.text = running
                    ? @"取消保存"
                    : [NSString stringWithFormat:@"一键保存选中图片到相册（%lu）",
                       (unsigned long)[self selectedCount]];
                cell.detailTextLabel.text = nil;
                break;
            case 3:
                cell.textLabel.textAlignment = NSTextAlignmentCenter;
                cell.textLabel.text = [NSString stringWithFormat:@"重试全部失败项（%lu）",
                                       (unsigned long)self.failures.count];
                cell.detailTextLabel.text = nil;
                break;
            default:
                cell.textLabel.textAlignment = NSTextAlignmentCenter;
                cell.textLabel.text = @"清空失败队列";
                cell.detailTextLabel.text = nil;
                break;
        }
        return cell;
    }

    if (indexPath.section == 1) {
        NSDictionary *candidate = self.candidates[(NSUInteger)indexPath.row];
        cell.imageView.image = candidate[@"thumb"] ?: candidate[@"image"];
        cell.imageView.contentMode = UIViewContentModeScaleAspectFill;
        cell.imageView.clipsToBounds = YES;
        BOOL isLive = [candidate[@"pairedVideoPath"] length] > 0;
        cell.textLabel.text = [NSString stringWithFormat:@"%ld×%ld%@",
                               (long)[candidate[@"pixelWidth"] integerValue],
                               (long)[candidate[@"pixelHeight"] integerValue],
                               isLive ? @" · 实况配对" : @""];
        cell.detailTextLabel.text = [NSString stringWithFormat:@"页面显示 %.0f×%.0f pt",
                                     [candidate[@"displayWidth"] doubleValue],
                                     [candidate[@"displayHeight"] doubleValue]];
        cell.accessoryType = [candidate[@"selected"] boolValue]
            ? UITableViewCellAccessoryCheckmark
            : UITableViewCellAccessoryNone;
        return cell;
    }

    NSDictionary *record = self.failures[(NSUInteger)indexPath.row];
    BOOL isLive = [record[@"kind"] isEqualToString:@"live"];
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:
                    [record[@"createdAt"] doubleValue]];
    static NSDateFormatter *formatter = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSDateFormatter alloc] init];
        formatter.dateFormat = @"MM-dd HH:mm";
    });
    cell.textLabel.text = [NSString stringWithFormat:@"%@ %@ · %ld×%ld · 已试 %ld 次",
                           isLive ? @"实况" : @"图片",
                           [formatter stringFromDate:date],
                           (long)[record[@"pixelWidth"] integerValue],
                           (long)[record[@"pixelHeight"] integerValue],
                           (long)[record[@"attempts"] integerValue]];
    NSString *errorText = record[@"lastError"];
    cell.detailTextLabel.text = [errorText isKindOfClass:[NSString class]] && errorText.length
        ? errorText
        : @"点按重试";
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        switch (indexPath.row) {
            case 2: [self saveSelected]; break;
            case 3: [self retryFailures:nil]; break;
            case 4: [self clearFailures]; break;
            default: break;
        }
        return;
    }
    if (indexPath.section == 1) {
        NSMutableDictionary *candidate = self.candidates[(NSUInteger)indexPath.row];
        candidate[@"selected"] = @(![candidate[@"selected"] boolValue]);
        [tableView reloadData];
        return;
    }
    [self retryFailures:@[self.failures[(NSUInteger)indexPath.row]]];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == 2 &&
           ![DYLiteXuuZMediaEngine sharedEngine].running;
}

- (void)tableView:(UITableView *)tableView
    commitEditingStyle:(UITableViewCellEditingStyle)editingStyle
     forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete ||
        indexPath.section != 2) {
        return;
    }
    NSDictionary *target = self.failures[(NSUInteger)indexPath.row];
    NSMutableArray<NSMutableDictionary *> *records = DYLXLoadFailures();
    for (NSMutableDictionary *record in [records copy]) {
        if ([record[@"id"] isEqualToString:target[@"id"]]) {
            DYLXDeleteRecordFiles(record);
            [records removeObject:record];
        }
    }
    DYLXSaveFailures(records);
    [self reloadFailures];
}

@end

#pragma mark - 安装与入口

static BOOL _DYLXInstalled = NO;

void DYLiteXuuZMediaInstall(void) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ DYLiteXuuZMediaInstall(); });
        return;
    }
    if (_DYLXInstalled) return;
    _DYLXInstalled = YES;
    // 无 hook、无定时器：只在开关被打开时校验一次失败队列清单。
    [[NSNotificationCenter defaultCenter]
        addObserverForName:DYLiteSettingsChangedNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
                    NSString *key = note.userInfo[@"key"];
                    if ((!key || [key isEqualToString:kDYLXKeyBatchImages]) &&
                        DYLXEnabled()) {
                        DYLXLoadFailures();
                    }
                }];
    if (DYLXEnabled()) DYLXLoadFailures();
}

void DYLiteXuuZMediaPresentPanel(void) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ DYLiteXuuZMediaPresentPanel(); });
        return;
    }
    UIViewController *top = DYLTopVC();
    if (!top) {
        DYLToast(@"当前没有可用的页面，无法打开媒体批量面板");
        return;
    }
    if ([top isKindOfClass:[DYLiteXuuZMediaPanel class]]) {
        [(DYLiteXuuZMediaPanel *)top rescan];
        return;
    }
    if ([top isKindOfClass:[UIAlertController class]]) {
        DYLToast(@"请先关闭当前弹窗再打开媒体批量面板");
        return;
    }
    // 先扫描再呈现，面板不会挡住要扫的页面；关着时不扫描。
    NSArray<NSMutableDictionary *> *candidates =
        DYLXEnabled() ? DYLXScanCurrentPage(nil) : @[];
    DYLiteXuuZMediaPanel *panel =
        [[DYLiteXuuZMediaPanel alloc] initWithCandidates:candidates];
    UINavigationController *nav =
        [[UINavigationController alloc] initWithRootViewController:panel];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    [top presentViewController:nav animated:YES completion:nil];
}
