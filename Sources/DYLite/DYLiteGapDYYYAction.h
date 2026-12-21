// DYLiteGapDYYYAction.h
// DYYY 交互/手势/悬浮/图标缺口补齐（6/10）。只对照 DYYY（MIT）功能
// 清单/设置标题自写实现，不复制其代码、素材或配置键。
//
// 对照结论：DYLite 已有（ExtraDYYY/ExtraKiller/ExtraPlayback/Download/
// Entry 等）双击菜单 8 项、双击打开评论、禁用双击点赞、长按上下滑调
// 倍速、横屏手势、禁用首页刷新、禁止侧滑边栏、精简长按面板、长按
// 复制简介/文案、摇一摇导出、悬浮倍速/清屏钮（拖动/锁定/位置记忆/
// 清屏子项）、底栏五位自定义图标与图标缩放、互动图标 SF 样式等。
// 本模块补以下 29 项缺失，键 gap.dyyyaction.*，全部默认关：
//
//  长按面板注入项（自有长按菜单，逐项开关；宿主面板无法注入时用此菜单）
//   1 lpSaveVideo      长按保存当前视频      2 lpSaveCover   长按保存封面
//   3 lpSaveAudio      长按保存视频音乐      4 lpCurrentImage 长按保存当前图片
//   5 lpAllImages      长按保存所有图片      6 lpLivePhoto   长按保存实况(当前/全部)
//   7 lpCreateVideo    长按制作视频(导出副本) 8 lpCopyText    长按复制文案
//   9 lpCopyLink       长按复制分享链接     10 lpApiDownload 长按接口保存(自填模板)
//  11 lpFilterUser     长按过滤用户(名单)   12 lpFilterTitle 长按过滤文案(关键词)
//  13 lpTimerClose     长按定时关闭(交互设时/取消)
//  双击/面板/入口手势
//  14 dmCreateVideo    双击菜单·制作视频    15 modernPanel  新版长按面板样式(横向网格)
//  16 disableSettingsGesture 禁用双指长按入口
//  17 sidebarEntrance  左侧边栏快捷入口(贴边手柄)
//  18 elementScale     右侧栏缩放度(double，默认 1)
//  悬浮按钮子项（自有倍速/清屏钮，勿与 ExtraDYYY 浮钮同时开）
//  19 floatSpeedAutoRestore 自动恢复默认倍速(换条时)
//  20 floatSpeedShowX  倍速按钮显示 x 后缀  21 floatSpeedList 快捷倍速数值设置
//  22 floatClearSize   清屏按钮大小(double) 23 floatClearIcon 清屏按钮自定义图标
//  右侧互动自定义图标（相册选图；已有仅 SF 样式/底栏五位）
//  24 iconLikeBefore 未点赞 25 iconLikeAfter 已点赞 26 iconComment 评论
//  27 iconUnfavorite 未收藏 28 iconFavorite  已收藏 29 iconShare   分享
//
// 载体开关（不计入 29）：lpMenu 自有长按菜单总开关、dmMenu 自有双击
// 菜单总开关、floatSpeed/floatClear 自有悬浮钮总开关。数值/文本键：
// floatSpeedSize(44)、floatSpeedAlpha(0.9)、floatDefaultSpeed(1)、
// apiTemplate(含 {url}，空=未配置，不内置接口)、filterUsers/filterTitles
// (名单存储)、timerFireAt(定时存储)、各浮钮位置百分比/锁定键。
//
// 诚实边界：宿主元素靠类名/无障碍文案/几何启发式识别，识别不到静默
// 跳过不伪造；过滤名单只做匹配提醒（不自动划走，可在面板复制名单到
// 已有过滤模块）；实况配对失败时降级为视频+封面分别保存并明示；
// 制作视频为导出副本到系统分享表（选保存/编辑 App），不冒充宿主编辑器。

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 幂等安装手势/悬浮钮/扫描。全部开关关时不启动定时器、不改界面
/// （仅监听设置变更通知以便开启后生效）。由入口授权后调用；
/// Makefile wildcard 自动收录本 .m，无需改其它文件。
#ifdef __cplusplus
extern "C" void DYLiteGapDYYYActionInstall(void);
#else
void DYLiteGapDYYYActionInstall(void);
#endif

/// 打开本模块设置面板（29 项开关 + 数值/文本 + 图标选图 + 名单）。
/// 显式用户动作，全关时也可打开以便开启。
#ifdef __cplusplus
extern "C" void DYLiteGapDYYYActionPresentPanel(void);
#else
void DYLiteGapDYYYActionPresentPanel(void);
#endif

NS_ASSUME_NONNULL_END
