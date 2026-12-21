// DYLiteGapDYYYHide.h
// Gap-fill (agent 5/10): DYYY 界面隐藏/净化 vs DYLite 对照后仍缺的 8 项。
// 自写实现，仅对照 DYYY（MIT，huami）功能清单/设置标题，不复制其代码。
//
// 对照范围：DYYY 两份设置清单中 Hide*/RemoveEntry/EnablePure/NoAds/
// SimplifyLongPressPanel/DisableAutoHideLive 共 151 个标识（含「隐藏设置」
// 分类项本身）。DYLite 现有 visual.hide*、filter.ad、extra.dyyy.hide.*
// (~110 条)、extra.dyyy.channel.*、extra.killer.*、extra.play.* 等已覆盖
// 其余项；以下 8 项无对应开关，本模块补齐，全部默认关：
//
//   gap.dyyyhide.pureHome            首页净化（feed VC pureMode 探针，
//                                    关时写回 NO；探不到静默跳过）
//   gap.dyyyhide.editTags            隐藏图文标签（类名启发式）
//   gap.dyyyhide.bottomTopic         隐藏底部话题（类名启发式）
//   gap.dyyyhide.removeFullscreen    移除全屏观看（整块隐藏且不可点，
//                                    区别于 extra.dyyy.hide.fullscreenEntry）
//   gap.dyyyhide.removeAvatarPlus    移除头像加号（整块隐藏且不可点，
//                                    区别于只变透明的 avatarPlus 隐藏）
//   gap.dyyyhide.doubleColumnArrow   只隐藏双列箭头（不隐藏双列入口本身，
//                                    区别于 extra.play.singleColumn）
//   gap.dyyyhide.liveTagNoShrink     禁止直播标签收缩（巡检重申可见/
//                                    不透明/无缩放；勿与隐藏直播提示同开）
//   gap.dyyyhide.globalAlpha         全局透明开关，配合
//   gap.dyyyhide.globalAlphaValue    透明度 0.2~1.0（默认 1.0=不透明；
//                                    作用于顶/底栏与右侧互动容器，
//                                    区别于只管互动层的 visual.alpha）
//
// 实现：1.2s 有界扫描（任一开关开才跑），类名关键词启发式，命中视图的
// 原 hidden/alpha/userInteractionEnabled/transform 存关联对象，关开关
// 即恢复。无新 hook（常用选择器已被旧模块占用，DYLHook 首胜）。
// Makefile wildcard 自动收录 .m；入口需注册 installer 调用下方 Install
// （本文件不改其它文件，注册由整合方完成）。

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 安装扫描与设置变更监听。幂等；全关时不启动定时器、不改界面。
#ifdef __cplusplus
extern "C" void DYLiteGapDYYYHideInstall(void);
#else
void DYLiteGapDYYYHideInstall(void);
#endif

/// 打开本模块设置面板（8 个开关 + 全局透明度数值）。显式用户动作。
#ifdef __cplusplus
extern "C" void DYLiteGapDYYYHidePresentPanel(void);
#else
void DYLiteGapDYYYHidePresentPanel(void);
#endif

/// 立即按当前开关刷新一次（应用/恢复）。
#ifdef __cplusplus
extern "C" void DYLiteGapDYYYHideRefresh(void);
#else
void DYLiteGapDYYYHideRefresh(void);
#endif

NS_ASSUME_NONNULL_END
