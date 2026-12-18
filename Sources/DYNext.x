#import <Foundation/Foundation.h>
#import "Core/DYConfiguration.h"
#import "Core/DYModuleRegistry.h"

%ctor {
    @autoreleasepool {
        NSString *bundleID = NSBundle.mainBundle.bundleIdentifier ?: @"";
        if (![bundleID isEqualToString:@"com.ss.iphone.ugc.Aweme"]) return;
        [DYConfiguration registerDefaults];
        dispatch_async(dispatch_get_main_queue(), ^{
            [[DYModuleRegistry shared] startEnabledModules];
        });
    }
}
