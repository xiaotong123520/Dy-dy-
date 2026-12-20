#import "DYNextServiceConfig.h"
#import <UIKit/UIKit.h>
#import <sys/utsname.h>

static NSString *const DYServiceSuiteName = @"com.luotong.dynext";
static NSString *const DYServiceKeyPrefix = @"com.luotong.dynext.";
static NSString *const DYServiceBaseURLKey = @"com.luotong.dynext.service.baseURL";
static NSString *const DYServiceBlockUpdateKey = @"com.luotong.dynext.service.blockUpdate";

// 集成时把占位换成自己的服务端地址，例如 @"https://api.example.com/dynext"。
// 留空表示未配置：页面可打开，提交走失败提示。
static NSString *const DYServiceDefaultBaseURL = @"";

@implementation DYNextServiceConfig

+ (NSUserDefaults *)preferences {
    return [[NSUserDefaults alloc] initWithSuiteName:DYServiceSuiteName];
}

+ (NSString *)pluginVersion {
    return @"0.4.0";
}

+ (NSString *)hostAppVersion {
    NSString *version = NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"];
    return [version isKindOfClass:NSString.class] && version.length ? version : @"未知";
}

+ (NSString *)deviceModelDisplayName {
    struct utsname info;
    uname(&info);
    NSString *machine = [NSString stringWithUTF8String:info.machine] ?: @"未知设备";
    NSDictionary<NSString *, NSString *> *names = @{
        @"iPhone18,2": @"iPhone 17 Pro Max",
        @"iPhone18,1": @"iPhone 17 Pro",
        @"iPhone18,3": @"iPhone 17",
        @"iPhone18,4": @"iPhone Air",
        @"iPhone17,2": @"iPhone 16 Pro Max",
        @"iPhone17,1": @"iPhone 16 Pro",
        @"iPhone17,3": @"iPhone 16",
        @"iPhone17,4": @"iPhone 16 Plus",
        @"iPhone16,2": @"iPhone 15 Pro Max",
        @"iPhone16,1": @"iPhone 15 Pro",
        @"iPhone15,5": @"iPhone 15 Plus",
        @"iPhone15,4": @"iPhone 15",
        @"iPhone15,3": @"iPhone 14 Pro Max",
        @"iPhone15,2": @"iPhone 14 Pro",
        @"iPhone14,8": @"iPhone 14 Plus",
        @"iPhone14,7": @"iPhone 14",
        @"iPhone14,3": @"iPhone 13 Pro Max",
        @"iPhone14,2": @"iPhone 13 Pro",
        @"iPhone14,5": @"iPhone 13",
        @"iPhone14,4": @"iPhone 13 mini",
    };
    NSString *name = names[machine];
    if ([machine hasPrefix:@"iPad"]) name = name ?: @"iPad";
    return name ? [NSString stringWithFormat:@"%@ (%@)", name, machine] : machine;
}

+ (NSString *)systemVersionDisplayName {
    UIDevice *device = UIDevice.currentDevice;
    return [NSString stringWithFormat:@"%@ %@", device.systemName, device.systemVersion];
}

+ (NSString *)serviceBaseURL {
    NSString *override = [[self preferences] stringForKey:DYServiceBaseURLKey];
    NSString *base = override.length ? override : DYServiceDefaultBaseURL;
    while ([base hasSuffix:@"/"]) base = [base substringToIndex:base.length - 1];
    return base ?: @"";
}

+ (BOOL)isServiceConfigured {
    return [self serviceBaseURL].length > 0;
}

+ (BOOL)updateBlocked {
    return [[self preferences] boolForKey:DYServiceBlockUpdateKey];
}

+ (void)setUpdateBlocked:(BOOL)blocked {
    [[self preferences] setBool:blocked forKey:DYServiceBlockUpdateKey];
}

+ (NSDictionary<NSString *, NSNumber *> *)enabledSwitchSnapshot {
    NSMutableDictionary<NSString *, NSNumber *> *snapshot = [NSMutableDictionary dictionary];
    NSDictionary<NSString *, id> *all = [[self preferences] dictionaryRepresentation];
    for (NSString *key in all) {
        if (![key hasPrefix:DYServiceKeyPrefix]) continue;
        id value = all[key];
        if ([value isKindOfClass:NSNumber.class]) snapshot[key] = value;
    }
    return [snapshot copy];
}

+ (NSArray<NSString *> *)backupWhitelistKeys {
    NSMutableArray<NSString *> *keys = [NSMutableArray array];
    for (NSString *key in [[self preferences] dictionaryRepresentation]) {
        if ([key hasPrefix:DYServiceKeyPrefix]) [keys addObject:key];
    }
    [keys sortUsingSelector:@selector(compare:)];
    return [keys copy];
}

+ (BOOL)isPlistSafeValue:(id)value {
    if ([value isKindOfClass:NSString.class] || [value isKindOfClass:NSNumber.class] ||
        [value isKindOfClass:NSData.class] || [value isKindOfClass:NSDate.class]) {
        return YES;
    }
    if ([value isKindOfClass:NSArray.class]) {
        for (id item in (NSArray *)value) if (![self isPlistSafeValue:item]) return NO;
        return YES;
    }
    if ([value isKindOfClass:NSDictionary.class]) {
        for (id item in [(NSDictionary *)value allValues]) if (![self isPlistSafeValue:item]) return NO;
        return YES;
    }
    return NO;
}

+ (NSDictionary<NSString *, id> *)exportedConfiguration {
    NSMutableDictionary<NSString *, id> *exported = [NSMutableDictionary dictionary];
    NSUserDefaults *defaults = [self preferences];
    for (NSString *key in [self backupWhitelistKeys]) {
        id value = [defaults objectForKey:key];
        if (value && [self isPlistSafeValue:value]) exported[key] = value;
    }
    return [exported copy];
}

+ (NSUInteger)restoreConfiguration:(NSDictionary<NSString *, id> *)configuration {
    NSUserDefaults *defaults = [self preferences];
    NSUInteger written = 0;
    for (NSString *key in configuration) {
        if (![key hasPrefix:DYServiceKeyPrefix]) continue;
        id value = configuration[key];
        if (![self isPlistSafeValue:value]) continue;
        [defaults setObject:value forKey:key];
        written++;
    }
    return written;
}

+ (NSString *)recordsKeyForKind:(NSString *)kind {
    return [NSString stringWithFormat:@"com.luotong.dynext.service.records.%@", kind];
}

+ (NSArray<NSDictionary<NSString *, id> *> *)recordsForKind:(NSString *)kind {
    id value = [[self preferences] objectForKey:[self recordsKeyForKind:kind]];
    if (![value isKindOfClass:NSArray.class]) return @[];
    NSMutableArray *records = [NSMutableArray array];
    for (id item in (NSArray *)value) {
        if ([item isKindOfClass:NSDictionary.class]) [records addObject:item];
    }
    return [records copy];
}

+ (void)appendRecord:(NSDictionary<NSString *, id> *)record forKind:(NSString *)kind {
    NSMutableArray *records = [[self recordsForKind:kind] mutableCopy];
    [records insertObject:record atIndex:0];
    while (records.count > 50) [records removeLastObject];
    [[self preferences] setObject:[records copy] forKey:[self recordsKeyForKind:kind]];
}

@end
