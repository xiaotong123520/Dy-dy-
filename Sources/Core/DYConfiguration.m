#import "DYConfiguration.h"
#import "DYLicenseManager.h"
static NSString * const DYPreferencesDomain = @"com.luotong.dynext";
@implementation DYConfiguration
+ (NSUserDefaults *)preferences {
    return [[NSUserDefaults alloc] initWithSuiteName:DYPreferencesDomain];
}
+ (void)registerDefaults {
    [[self preferences] registerDefaults:@{
        @"com.luotong.dynext.enabled": @YES,
        @"com.luotong.dynext.networkAudit.enabled": @NO,
        @"com.luotong.dynext.theme.enabled": @NO,
        @"com.luotong.dynext.theme.accent": @"5B7CFA",
        @"com.luotong.dynext.appearance.enabled": @NO,
        @"com.luotong.dynext.material.navigation": @NO,
        @"com.luotong.dynext.material.tabbar": @NO,
        @"com.luotong.dynext.comment.copyClean": @NO,
        @"com.luotong.dynext.filter.sponsored": @NO,
        @"com.luotong.dynext.filter.commerce": @NO
    }];
}
+ (BOOL)boolForKey:(NSString *)key {
    if (![[DYLicenseManager shared] isLicensed]) return NO;
    return [[self preferences] boolForKey:key];
}
+ (NSString *)stringForKey:(NSString *)key {
    id value = [[self preferences] objectForKey:key];
    return [value isKindOfClass:NSString.class] ? value : nil;
}
@end
