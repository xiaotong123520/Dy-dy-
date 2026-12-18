#import "DYModuleRegistry.h"
#import "DYConfiguration.h"
#import "../Modules/DYNetworkAudit.h"
@implementation DYModuleRegistry
+ (instancetype)shared {
    static DYModuleRegistry *registry;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ registry = [DYModuleRegistry new]; });
    return registry;
}
- (void)startEnabledModules {
    if (![DYConfiguration boolForKey:@"com.luotong.dynext.enabled"]) return;
    if ([DYConfiguration boolForKey:@"com.luotong.dynext.networkAudit.enabled"]) {
        [[DYNetworkAudit shared] start];
    }
}
@end
