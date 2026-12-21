#import "DYNMediaSaver.h"
#import <Photos/Photos.h>
@implementation DYNMediaSaver
+ (NSURL *)urlFromModel:(id)model keyPaths:(NSArray<NSString *> *)keyPaths {
    for (NSString *kp in keyPaths) {
        id v = nil;
        @try { v = [model valueForKeyPath:kp]; } @catch (__unused NSException *e) {}
        if ([v isKindOfClass:[NSString class]] && [(NSString *)v hasPrefix:@"http"])
            return [NSURL URLWithString:v];
        if ([v isKindOfClass:[NSURL class]]) return v;
    }
    return nil;
}
+ (void)saveURL:(NSURL *)url progress:(DYNMediaProgress)progress done:(DYNMediaDone)done {
    [self attempt:url retries:1 progress:progress done:done];
}
+ (void)attempt:(NSURL *)url retries:(NSInteger)retries
       progress:(DYNMediaProgress)progress done:(DYNMediaDone)done {
    NSURLSessionDownloadTask *task =
    [[NSURLSession sharedSession] downloadTaskWithURL:url
        completionHandler:^(NSURL *tmp, NSURLResponse *resp, NSError *err) {
        if (err || !tmp) {
            if (retries > 0) { [self attempt:url retries:retries - 1 progress:progress done:done]; }
            else if (done) done(NO, err);
            return;
        }
        NSString *ext = url.pathExtension.lowercaseString;
        BOOL isVideo = [@[@"mp4", @"mov", @"m4v"] containsObject:ext];
        NSURL *dest = [NSURL fileURLWithPath:
            [NSTemporaryDirectory() stringByAppendingPathComponent:
             [NSString stringWithFormat:@"dynext-%@.%@", NSUUID.UUID.UUIDString,
              ext.length ? ext : (isVideo ? @"mp4" : @"jpg")]]];
        [[NSFileManager defaultManager] moveItemAtURL:tmp toURL:dest error:nil];
        [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly
            handler:^(PHAuthorizationStatus st) {
            if (st != PHAuthorizationStatusAuthorized && st != PHAuthorizationStatusLimited) {
                if (done) done(NO, [NSError errorWithDomain:@"DYNext" code:1 userInfo:
                    @{NSLocalizedDescriptionKey: @"相册权限未授权"}]);
                return;
            }
            [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
                if (isVideo) [PHAssetChangeRequest creationRequestForAssetFromVideoAtFileURL:dest];
                else [PHAssetChangeRequest creationRequestForAssetFromImageAtFileURL:dest];
            } completionHandler:^(BOOL ok, NSError *e) {
                [[NSFileManager defaultManager] removeItemAtURL:dest error:nil];
                if (done) done(ok, e);
            }];
        }];
    }];
    if (progress) progress(0.05);
    [task resume];
}
@end
