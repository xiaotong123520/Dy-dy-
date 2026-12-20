#import <Foundation/Foundation.h>
#import "Core/DYConfiguration.h"
#import "Core/DYModuleRegistry.h"
#import "Core/DYFollowAuth.h"

%ctor {
    @autoreleasepool {
        NSString *bundleID = NSBundle.mainBundle.bundleIdentifier ?: @"";
        if (![bundleID isEqualToString:@"com.ss.iphone.ugc.Aweme"]) return;
        [DYConfiguration registerDefaults];
        dispatch_async(dispatch_get_main_queue(), ^{
            [DYFollowAuth verifyWithCompletion:^(BOOL authorized) {
                if (authorized) [[DYModuleRegistry shared] startEnabledModules];
            }];
            if ([DYFollowAuth isAuthorized]) [[DYModuleRegistry shared] startEnabledModules];
        });
    }
}
