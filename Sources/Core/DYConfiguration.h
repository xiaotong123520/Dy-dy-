#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
@interface DYConfiguration : NSObject
+ (void)registerDefaults;
+ (BOOL)boolForKey:(NSString *)key;
+ (nullable NSString *)stringForKey:(NSString *)key;
@end
NS_ASSUME_NONNULL_END
