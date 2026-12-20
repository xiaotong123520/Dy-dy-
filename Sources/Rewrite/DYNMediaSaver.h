// DYNext clean-room rewrite (batch B). Own implementation.
#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
typedef void (^DYNMediaProgress)(double fraction);
typedef void (^DYNMediaDone)(BOOL ok, NSError *_Nullable error);
/// Downloads a media URL and saves it to the photo library.
/// Works for video (mp4/mov) and images; one retry on failure.
@interface DYNMediaSaver : NSObject
+ (void)saveURL:(NSURL *)url
       progress:(nullable DYNMediaProgress)progress
           done:(DYNMediaDone)done;
/// Pick the best URL string from a host model via KVC key paths,
/// e.g. @[@"video.playAddr.urlList.firstObject"]. Returns nil if none.
+ (nullable NSURL *)urlFromModel:(id)model keyPaths:(NSArray<NSString *> *)keyPaths;
@end
NS_ASSUME_NONNULL_END
