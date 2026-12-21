#import "DYNextSpecialFollow.h"
#import "DYNextSettingsCatalog.h"
static NSString *const kKey = @"com.luotong.dynext.specialFollow.entries";
@interface DYNextSpecialFollow ()
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *lastStates;
@end
@implementation DYNextSpecialFollow
+ (instancetype)shared { static id s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [self new]; }); return s; }
- (NSArray<NSDictionary *> *)entries {
    return [DYNextSettingsCatalog.defaults arrayForKey:kKey] ?: @[];
}
- (void)save:(NSArray *)entries { [DYNextSettingsCatalog.defaults setObject:entries forKey:kKey]; }
- (void)addUID:(NSString *)uid nickname:(NSString *)nickname {
    if (!uid.length) return;
    NSMutableArray *list = [self.entries mutableCopy];
    [list filterUsingPredicate:[NSPredicate predicateWithFormat:@"uid != %@", uid]];
    [list addObject:@{@"uid": uid, @"nickname": nickname ?: @""}];
    [self save:list];
}
- (void)removeUID:(NSString *)uid {
    NSMutableArray *list = [self.entries mutableCopy];
    [list filterUsingPredicate:[NSPredicate predicateWithFormat:@"uid != %@", uid]];
    [self save:list];
}
- (void)startPollingInterval:(NSTimeInterval)interval checker:(id)checker onLive:(void (^)(NSDictionary *))onLive {
    [self stopPolling];
    self.lastStates = [NSMutableDictionary dictionary];
    __weak typeof(self) weak = self;
    void (^tick)(void) = ^{
        NSArray<NSDictionary *> *entries = weak.entries;
        if (!entries.count || !checker) return;
        NSArray<NSString *> *uids = [entries valueForKey:@"uid"];
        ((void (^)(NSArray *, void (^)(NSDictionary *)))checker)(uids, ^(NSDictionary *states) {
            for (NSDictionary *e in entries) {
                BOOL now = [states[e[@"uid"]] boolValue];
                BOOL before = [weak.lastStates[e[@"uid"]] boolValue];
                if (now && !before && onLive) onLive(e);
                weak.lastStates[e[@"uid"]] = @(now);
            }
        });
    };
    tick();
    self.timer = [NSTimer scheduledTimerWithTimeInterval:MAX(interval, 60) repeats:YES
                                                   block:^(NSTimer *t) { tick(); }];
}
- (void)stopPolling { [self.timer invalidate]; self.timer = nil; }
@end
