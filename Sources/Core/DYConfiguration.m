#import "DYConfiguration.h"
@implementation DYConfiguration
+ (void)registerDefaults {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{
        @"com.luotong.dynext.enabled": @YES,
        @"com.luotong.dynext.networkAudit.enabled": @NO,
        @"com.luotong.dynext.ui.enabled": @NO,
        @"com.luotong.dynext.media.enabled": @NO
    }];
}
+ (BOOL)boolForKey:(NSString *)key {
    return [[NSUserDefaults standardUserDefaults] boolForKey:key];
}
@end
