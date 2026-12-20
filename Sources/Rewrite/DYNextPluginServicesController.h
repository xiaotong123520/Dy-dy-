#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 「插件与服务」分组页（自有实现）：配置备份与恢复、反馈 Bug、功能建议、
/// 更新日志、屏蔽插件更新开关。集成时把本页作为设置页一个分组 push 进来，
/// 或用 +serviceRows 提供的行模型自行组装。
@interface DYNextPluginServicesController : UIViewController

/// 检查更新（尊重「屏蔽插件更新」开关）：有新版时在 presenter 上弹窗，
/// 无新版 / 未配置服务端时静默（manual=YES 时给出提示）。
+ (void)checkForUpdatesFromViewController:(UIViewController *)presenter manual:(BOOL)manual;

@end

NS_ASSUME_NONNULL_END
