#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// 直播录制：ReplayKit 本机录屏，停止后预览保存到相册。仅录自己屏幕。
@interface DYNextLiveRecorder : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) BOOL recording;
- (void)startWithCompletion:(void (^)(NSError *_Nullable error))completion;
- (void)stopAndPresentFrom:(id)viewController completion:(void (^)(NSError *_Nullable error))completion;
@end
NS_ASSUME_NONNULL_END
