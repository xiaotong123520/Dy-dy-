#import "DYNAutoSpark.h"
static NSString *const kEnabled = @"DYNext.AutoSpark.Enabled";
static NSString *const kTargets = @"DYNext.AutoSpark.Targets";
static NSString *const kText    = @"DYNext.AutoSpark.Text";
static NSString *const kStart   = @"DYNext.AutoSpark.StartMin"; // minutes of day
static NSString *const kEnd     = @"DYNext.AutoSpark.EndMin";
static NSString *const kDoneDay = @"DYNext.AutoSpark.DoneDay";  // uid -> yyyy-MM-dd
@interface DYNAutoSpark () @property (nonatomic, strong) NSTimer *timer; @end
@implementation DYNAutoSpark
+ (instancetype)shared { static DYNAutoSpark *s; static dispatch_once_t t;
    dispatch_once(&t, ^{ s = [self new]; }); return s; }
+ (BOOL)isEnabled { return [[NSUserDefaults standardUserDefaults] boolForKey:kEnabled]; }
- (NSArray<NSString *> *)targets {
    return [[NSUserDefaults standardUserDefaults] stringArrayForKey:kTargets] ?: @[]; }
- (NSString *)messageText {
    NSString *t = [[NSUserDefaults standardUserDefaults] stringForKey:kText];
    return t.length ? t : @"🔥"; }
- (BOOL)isWithinTimeWindow:(NSDate *)date {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    NSInteger start = [d objectForKey:kStart] ? [d integerForKey:kStart] : 8 * 60;
    NSInteger end   = [d objectForKey:kEnd]   ? [d integerForKey:kEnd]   : 23 * 60;
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSInteger mins = [cal component:NSCalendarUnitHour fromDate:date] * 60
                   + [cal component:NSCalendarUnitMinute fromDate:date];
    return start <= end ? (mins >= start && mins <= end)
                        : (mins >= start || mins <= end);
}
- (NSString *)todayKey {
    NSDateFormatter *f = [NSDateFormatter new]; f.dateFormat = @"yyyy-MM-dd";
    return [f stringFromDate:[NSDate date]]; }
- (void)runOnce {
    if (![DYNAutoSpark isEnabled] || !self.sendBlock) return;
    if (![self isWithinTimeWindow:[NSDate date]]) return;
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary *done = [[d dictionaryForKey:kDoneDay] mutableCopy]
                                ?: [NSMutableDictionary dictionary];
    NSString *today = [self todayKey];
    for (NSString *uid in [self targets]) {
        if ([done[uid] isEqualToString:today]) continue;
        __weak typeof(self) weak = self;
        self.sendBlock(uid, [self messageText], ^(BOOL ok) {
            if (!ok) return;
            NSMutableDictionary *m = [[d dictionaryForKey:kDoneDay] mutableCopy]
                                     ?: [NSMutableDictionary dictionary];
            m[uid] = [weak todayKey];
            [d setObject:m forKey:kDoneDay];
        });
    }
}
- (void)startIfEnabled {
    [self stop];
    if (![DYNAutoSpark isEnabled]) return;
    [self runOnce];
    self.timer = [NSTimer scheduledTimerWithTimeInterval:1800 target:self
        selector:@selector(runOnce) userInfo:nil repeats:YES];
}
- (void)stop { [self.timer invalidate]; self.timer = nil; }
@end
