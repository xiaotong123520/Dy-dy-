#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Clean-room 自有实现：插件与服务（反馈 / 建议 / 更新日志 / 配置备份）的共享配置。
/// 服务端地址为可配置占位：默认空字符串，集成时填入自己的域名，或在
/// NSUserDefaults 键 com.luotong.dynext.service.baseURL 写入覆盖值。
/// 地址为空时所有页面仍可打开，提交会走失败提示，不会崩溃或假装成功。
@interface DYNextServiceConfig : NSObject

/// 插件版本号（与 control 文件保持一致，集成时同步修改）。
+ (NSString *)pluginVersion;
/// 宿主 App（抖音）版本号，读不到时返回 @"未知"。
+ (NSString *)hostAppVersion;
/// 设备型号展示名，如 @"iPhone 17 Pro Max (iPhone18,2)"。
+ (NSString *)deviceModelDisplayName;
/// 系统版本展示名，如 @"iOS 26.2"。
+ (NSString *)systemVersionDisplayName;

/// 服务端基础地址（无尾部斜杠）。未配置时返回空字符串。
+ (NSString *)serviceBaseURL;
+ (BOOL)isServiceConfigured;

/// 屏蔽插件更新开关（com.luotong.dynext.service.blockUpdate，默认关）。
+ (BOOL)updateBlocked;
+ (void)setUpdateBlocked:(BOOL)blocked;

/// 当前已开启的功能开关快照（白名单前缀下的布尔键），供反馈自动附带。
/// 只包含开关状态，不包含任何账号、令牌或聊天内容。
+ (NSDictionary<NSString *, NSNumber *> *)enabledSwitchSnapshot;

/// DYNext 自身配置白名单键（备份 / 恢复只处理这些键）。
+ (NSArray<NSString *> *)backupWhitelistKeys;
/// 导出当前白名单配置为字典（仅 plist 安全类型）。
+ (NSDictionary<NSString *, id> *)exportedConfiguration;
/// 用字典恢复白名单配置，返回实际写入的键数；非白名单键一律忽略。
+ (NSUInteger)restoreConfiguration:(NSDictionary<NSString *, id> *)configuration;

/// 本地提交记录（反馈 / 建议各一份），kind 取 @"feedback" 或 @"suggestion"。
+ (NSArray<NSDictionary<NSString *, id> *> *)recordsForKind:(NSString *)kind;
+ (void)appendRecord:(NSDictionary<NSString *, id> *)record forKind:(NSString *)kind;

+ (NSUserDefaults *)preferences;

@end

NS_ASSUME_NONNULL_END
