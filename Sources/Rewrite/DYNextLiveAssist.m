#import "DYNextLiveAssist.h"
#import "DYNextSettingsCatalog.h"
@interface DYNextLiveAssist ()
@property (nonatomic, strong) NSTimer *sleepTimer;
@property (nonatomic, strong) NSTimer *danmakuTimer;
@end
@implementation DYNextLiveAssist
+ (instancetype)shared { static id s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [self new]; }); return s; }
- (BOOL)sleepTimerActive { return self.sleepTimer.isValid; }
- (BOOL)autoExitEnabled { return [DYNextSettingsCatalog boolForKey:@"com.luotong.dynext.live.autoExit"]; }
- (void)startSleepTimerMinutes:(NSInteger)minutes onFire:(void (^)(void))onFire {
    [self cancelSleepTimer];
    if (minutes <= 0) return;
    __weak typeof(self) weak = self;
    self.sleepTimer = [NSTimer scheduledTimerWithTimeInterval:minutes * 60 repeats:NO block:^(NSTimer *t) {
        [weak cancelSleepTimer];
        if (onFire) onFire();
    }];
}
- (void)cancelSleepTimer { [self.sleepTimer invalidate]; self.sleepTimer = nil; }
- (void)startDanmakuReminderInterval:(NSTimeInterval)interval message:(NSString *)message
                              onFire:(void (^)(NSString *))onFire {
    [self cancelDanmakuReminder];
    if (interval < 10 || !message.length) return; // 下限 10s，防刷屏
    self.danmakuTimer = [NSTimer scheduledTimerWithTimeInterval:interval repeats:YES block:^(NSTimer *t) {
        if (onFire) onFire(message);
    }];
}
- (void)cancelDanmakuReminder { [self.danmakuTimer invalidate]; self.danmakuTimer = nil; }
@end
