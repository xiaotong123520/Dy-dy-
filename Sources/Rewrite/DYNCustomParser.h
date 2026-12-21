// DYNext clean-room rewrite (batch B). Own implementation.
#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// User-configured parse endpoint. DEFAULT OFF. The user fills a URL
/// template containing {url}; response JSON is scanned for the first
/// http(s) media link. No built-in third-party key, no cookie upload.
@interface DYNCustomParser : NSObject
+ (BOOL)isEnabled;   // DYNext.Parse.Enabled, default NO
+ (nullable NSString *)endpointTemplate;
+ (void)resolveShareURL:(NSString *)shareURL
                   done:(void (^)(NSURL *_Nullable mediaURL, NSError *_Nullable error))done;
@end
NS_ASSUME_NONNULL_END
