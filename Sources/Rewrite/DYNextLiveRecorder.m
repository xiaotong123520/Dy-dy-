#import "DYNextLiveRecorder.h"
#import <ReplayKit/ReplayKit.h>
#import <UIKit/UIKit.h>
@implementation DYNextLiveRecorder
+ (instancetype)shared { static id s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [self new]; }); return s; }
- (BOOL)recording { return RPScreenRecorder.sharedRecorder.isRecording; }
- (void)startWithCompletion:(void (^)(NSError *))completion {
    RPScreenRecorder *rec = RPScreenRecorder.sharedRecorder;
    if (!rec.isAvailable) {
        if (completion) completion([NSError errorWithDomain:@"DYNextLiveRecorder" code:1
            userInfo:@{NSLocalizedDescriptionKey: @"当前设备不支持录屏"}]);
        return;
    }
    rec.microphoneEnabled = NO;
    [rec startRecordingWithHandler:^(NSError *error) { if (completion) completion(error); }];
}
- (void)stopAndPresentFrom:(UIViewController *)vc completion:(void (^)(NSError *))completion {
    [RPScreenRecorder.sharedRecorder stopRecordingWithHandler:^(RPPreviewViewController *preview, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (preview && vc) [vc presentViewController:preview animated:YES completion:nil];
            if (completion) completion(error);
        });
    }];
}
@end
