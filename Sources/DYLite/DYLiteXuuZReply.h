// DYLiteXuuZReply.h
// 模块4：关键词自动回复配置（对照 XuuZ 的同名功能名 clean-room 自写，
// 未复制其闭源代码；宿主类不链接，只扫可见视图树 + KVC 读模型）。
//
// 与 XuuZ「自动回复」的关键差异（刻意为之）：
//   XuuZ 命中关键词后会自动把回复发出去；本模块绝不自动发送——
//   不调用任何发送接口、不模拟点击发送按钮、不往输入框填字。
//   命中时只把回复草稿复制到剪贴板并 toast 提示，由用户自己粘贴、
//   检查后再手动发送。这样避免自动化发送带来的账号风控/封号风险，
//   也避免误发。功能名沿用「关键词回复」，行为是「草稿助手」。
//
// 配置键（全部 xuuz. 前缀，默认关）：
//   xuuz.reply.enabled  BOOL，默认 NO；关时扫描直接返回，不读聊天内容
//   xuuz.reply.rules    NSString，多行规则，每行「关键词=回复」
//                       （也接受全角「＝」；关键词可用「|」写多个
//                       备选，如「价格|多少钱=私聊我」；空行与
//                       「#」开头行忽略；回复里可用占位符
//                       {keyword} {message} {conv}）
//   xuuz.reply.log      NSString，本模块写入的命中日志（JSON 数组，
//                       最多 200 条，面板里可查看/清空）
//
// 扫描方式：聊天页可见消息 cell 的文本（优先 KVC 模型 text/content，
// 无模型时取最长可见标签），新出现的对方消息命中关键词才触发；
// 进入会话时已存在的历史消息只建基线不触发（模型时间在 90 秒内
// 的除外），自己发的消息（模型标记或气泡靠右）不触发，滚动加载
// 的旧消息（时间过旧或不在列表底部区域）不触发。
//
// 仅依赖 DYLiteCore API。ARC。

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 安装扫描定时器（幂等，可任意线程调用）。调用方应在授权成功后
/// 调用（例如 DYLRegisterFeatureInstaller）；Makefile 通配会编译
/// 本文件，但不会自动调用。开关关时定时器只读配置即返回。
#ifdef __cplusplus
extern "C" void DYLiteXuuZReplyInstall(void);
#else
void DYLiteXuuZReplyInstall(void);
#endif

/// 打开规则管理面板（启用开关 / 规则编辑 / 测试匹配 / 命中日志）。
/// 面板本身不安装扫描，安装仍走 DYLiteXuuZReplyInstall。
#ifdef __cplusplus
extern "C" void DYLiteXuuZReplyPresentPanel(void);
#else
void DYLiteXuuZReplyPresentPanel(void);
#endif

NS_ASSUME_NONNULL_END
