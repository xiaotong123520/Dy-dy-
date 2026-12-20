#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// 直播辅助（自有实现）：睡眠定时、定时弹幕提醒、结束自动退出开关状态。
/// 只做本机提醒/退出，不自动发送弹幕、不自动点赞。
@interface DYNextLiveAssist : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) BOOL sleepTimerActive;
- (void)startSleepTimerMinutes:(NSInteger)minutes onFire:(void (^)(void))onFire;
- (void)cancelSleepTimer;
/// 定时弹幕提醒：到时回调，由 UI 弹确认，用户点确认才走宿主发送入口。
- (void)startDanmakuReminderInterval:(NSTimeInterval)interval
                             message:(NSString *)message
                              onFire:(void (^)(NSString *message))onFire;
- (void)cancelDanmakuReminder;
@property (nonatomic, readonly) BOOL autoExitEnabled;
@end
NS_ASSUME_NONNULL_END
