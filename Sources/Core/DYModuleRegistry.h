#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
@interface DYModuleRegistry : NSObject
+ (instancetype)shared;
- (void)startEnabledModules;
@end
NS_ASSUME_NONNULL_END
