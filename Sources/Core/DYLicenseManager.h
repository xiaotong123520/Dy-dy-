#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
@interface DYLicenseManager : NSObject
+ (instancetype)shared;
- (BOOL)isLicensed;
- (BOOL)activateLicense:(NSString *)license error:(NSString * _Nullable * _Nullable)error;
- (BOOL)activateMobileConfigData:(NSData *)data error:(NSString * _Nullable * _Nullable)error;
- (void)clearLocalLicense;
- (NSString *)statusText;
@end
NS_ASSUME_NONNULL_END
