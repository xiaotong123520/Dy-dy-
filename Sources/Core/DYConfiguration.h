#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
@interface DYConfiguration : NSObject
+ (void)registerDefaults;
+ (BOOL)boolForKey:(NSString *)key;
@end
NS_ASSUME_NONNULL_END
