// DYLiteXuuZSecret.h
// 模块2 密友 (XuuZ 抖音助手公开功能名对照, clean-room 自写; 未参考其源码).
//
// 纯本地 UI 遮挡: 开启后扫描消息列表, 把名单内好友所在行隐藏
// (alpha=0 + hidden=YES + 不可点, 关闭/名单变更/cell 复用时按保存的
// 原状态恢复). 不删任何数据, 不联网, 不改宿主模型; 行高不动, 因此
// 被隐藏行会留一格空白 (刻意不做行高近0, 避免与宿主布局打架).
// 匹配方式: cell 内 UILabel 文案与名单条目去空白后精确相等
// (含 accessibilityLabel), 故名单须填列表里显示的昵称原文; 消息预览
// 里偶然出现名字不会误隐藏. 仅在识别到消息页上下文 (消息/私信标题,
// 或 Message/Inbox/Conversation 类 VC) 时隐藏任意 cell; 无上下文时
// 只隐藏类名带会话特征的 cell, 避免误伤设置页/关注列表等其它页面.
//
// 键 (前缀 xuuz., 全部默认关/空):
//   xuuz.secret.enabled   BOOL, 默认 NO. 开启后才扫描隐藏.
//   xuuz.secret.names     NSString, 名单, 逗号分隔 (亦容忍 ，、;；换行).
//   xuuz.secret.password  NSString, 解锁密码, 由设置页文本行填写,
//                         管理器里也可改. 消息页搜索框输入与密码
//                         精确一致的文本即快速关闭密友并恢复显示;
//                         密友开启且已设密码时, 打开管理器也需先输密码.
//
// 安全说明: 密码以明文存于本地 defaults (DYLite suite), 名单同样明文.
// 这只是本地遮挡 (防随手翻看), 不是加密, 也挡不住能读 defaults /
// 能进设置页改密码的人. 请勿复用重要密码.
//
// 接线 (本模块只新增本 .h/.m, 不改其它文件; Makefile 通配自动编译):
// 入口模块需在授权后调用 DYLiteXuuZSecretInstall(), 设置页需提供
// 上述三键的行, 并以 DYLiteXuuZSecretPresentManager() 作为管理器入口.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 安装扫描定时器与设置变更监听. 幂等, 可任意线程调用.
/// 未开启 (xuuz.secret.enabled=NO) 时扫描直接返回, 不碰任何视图.
#ifdef __cplusplus
extern "C" void DYLiteXuuZSecretInstall(void);
#else
void DYLiteXuuZSecretInstall(void);
#endif

/// 打开密友管理器 (增删名单 / 改密码 / 开关 / 立即恢复显示).
/// 密友开启且已设密码时先弹密码验证, 输对才进管理器;
/// 未开启或未设密码时直接打开. 忘记密码可在设置页改
/// xuuz.secret.password 后再进 (明文遮挡, 见头文件安全说明).
#ifdef __cplusplus
extern "C" void DYLiteXuuZSecretPresentManager(void);
#else
void DYLiteXuuZSecretPresentManager(void);
#endif

NS_ASSUME_NONNULL_END
