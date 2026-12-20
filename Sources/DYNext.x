#import <Foundation/Foundation.h>
#import "Core/DYConfiguration.h"
#import "Core/DYModuleRegistry.h"
#import "Core/DYFollowAuth.h"
#import "Rewrite/DYSkinPreset.h"
#import "Rewrite/DYPlaybackExtra.h"
#import "Rewrite/DYCommentExtra.h"
#import "Rewrite/DYNZoneDoubleTap.h"
#import "Rewrite/DYNRecallArchive.h"
#import "Rewrite/DYNskin.h"

static void DYStartRewriteModules(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [DYSkinPreset install];
        [DYPlaybackExtra install];
        [DYCommentExtra install];
        (void)[DYNZoneDoubleTap shared];
        (void)[DYNRecallArchive shared];
        [DYNskin install];
    });
}

%ctor {
    @autoreleasepool {
        NSString *bundleID = NSBundle.mainBundle.bundleIdentifier ?: @"";
        NSString *executable = NSBundle.mainBundle.executablePath.lastPathComponent ?: @"";
        if (![bundleID hasPrefix:@"com.ss.iphone.ugc.Aweme"] &&
            ![bundleID isEqualToString:@"com.ss.iphone.ugc.aweme.lite"] &&
            ![executable isEqualToString:@"Aweme"] &&
            ![executable isEqualToString:@"AwemeHM"]) return;
        [DYConfiguration registerDefaults];
        dispatch_async(dispatch_get_main_queue(), ^{
            [DYFollowAuth verifyWithCompletion:^(BOOL authorized) {
                if (authorized) { [[DYModuleRegistry shared] startEnabledModules]; DYStartRewriteModules(); }
            }];
            if ([DYFollowAuth isAuthorized]) { [[DYModuleRegistry shared] startEnabledModules]; DYStartRewriteModules(); }
        });
    }
}
