// DYLiteGapDylix.h
// Dylix-iOS 功能对照缺口补齐（自写实现，只看功能清单，不复制代码）。
//
// 对照对象：GitHub yangokok886/Dylix-iOS（公开仓库，README 功能五项：
// AI 会话 / 项目与代码 / iOS 插件开发编译打包 / iSH Alpine 终端 /
// Git 工作流；根目录另有 Diagnostics、ShareExtension、FileProvider、
// Plugins/FLEX 等）。许可证：仓库标注 GPL-3.0，LICENSE.Dylix 与
// LICENSE.OpenMinis 均为 GNU GPL v3 全文（非闭源）。本模块未复制其
// 任何代码/素材/配置键；GPL 代码若被复制进 DYLite 会带来 copyleft
// 传染，故此处为 clean-room 自写，键名全部为 DYLite 自己的。
//
// 形态差异（重要）：Dylix-iOS 是独立 App，DYLite 是注入抖音的 tweak。
// 独立 App 才能做的事在宿主沙盒内做不到，本模块不伪造：
//   * 真 iSH/Alpine Linux 终端（需自带模拟器与 rootfs）——只做沙盒内
//     本地命令台（内建 ls/cat/grep 等，不 exec 任何外部程序）；
//   * 真 Theos/Xcode 编译打包 .dylib/.deb（宿主进程无工具链）——只做
//     构建前检查（结构/plist/JSON 校验/统计）+ 源码 ZIP 打包导出；
//   * Git clone/fetch/push 网络协议与凭据——只读解析已有 .git 的
//     分支/远程/最近提交，版本管理用本地快照（提交/差异/恢复）；
//   * ShareExtension / FileProvider 扩展——tweak 无扩展进程，用系统
//     文档选择器导入、分享面板导出替代；
//   * FLEX 调试插件——DYLite 既有模块已明确不做，此处同样不做。
//
// DYLite 已有（不重复）：AI 评论草稿（extra.tool.aiComment /
// extra.social.comment.ai，仅单次草稿）、设置搜索/备份/诊断
// （DYLiteServices / extra.tool.*）、配置 ZIP 备份
// （gap.media.backupZip）。以下 12 项为缺失，本模块补齐，全部默认关，
// 键前缀 gap.dylix.：
//   1 workbench   工作台总开关（悬浮钮 DX，拖动/位置记忆）
//   2 aiChat      AI 多轮会话（自备 OpenAI 兼容接口，历史本地保存）
//   3 aiCode      AI 代码助手（解释/修复/续写，确认后才插入编辑器）
//   4 projects    项目管理（新建/导入文件夹/重命名/删除/切换）
//   5 editor      代码编辑器（行号/语法高亮/查找替换/字号/保存）
//   6 fileTree    文件树（新建文件·文件夹/导入/删除/分享导出）
//   7 search      全项目搜索 + 符号大纲 + TODO 清单
//   8 terminal    本地命令台（沙盒内建命令，非 iSH，不执行外部程序）
//   9 buildCheck  构建前检查与日志（不执行编译，日志可导出）
//  10 package     项目源码打包 ZIP 导出（自写 stored ZIP）
//  11 gitInfo     .git 只读信息（分支/远程/最近提交，不联网）
//  12 snapshots   本地快照版本（提交/差异清单/恢复/删除）
//
// 配置键（字符串/数值，默认空/0）：
//   gap.dylix.aiEndpoint  OpenAI 兼容 base URL 或完整 /chat/completions
//   gap.dylix.aiModel     模型名
//   gap.dylix.aiKey       用户自备 API Key（不导出、不写日志）
//   gap.dylix.aiSystem    系统提示词（空 = 内置开发助手提示）
//   gap.dylix.aiTemp      采样温度（默认 0.7）
//   gap.dylix.editorFont  编辑器字号（默认 13）
// 数据键（本模块写入）：gap.dylix.currentProject / chatHistory /
//   termCwd / termHistory / fabX / fabY。项目文件存宿主沙盒
//   Documents/DYLiteDylix/{Projects,Snapshots,Exports}，路径一律
//   钳制在该目录内，拒绝 .. 与绝对路径逃逸。

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Install the Dylix gap module: observes settings changes and shows the
/// floating workbench button only while gap.dylix.workbench is on.
/// Idempotent; with everything off it installs no UI and no timer.
/// NOTE: the entry module must register this installer (not done here,
/// per task scope); the Makefile wildcard already picks up the .m file.
#ifdef __cplusplus
extern "C" void DYLiteGapDylixInstall(void);
#else
void DYLiteGapDylixInstall(void);
#endif

/// Present the gap.dylix settings panel (12 switches + AI config).
/// Explicit user action, so it works even while every switch is off.
#ifdef __cplusplus
extern "C" void DYLiteGapDylixPresentPanel(void);
#else
void DYLiteGapDylixPresentPanel(void);
#endif

/// Present the workbench directly (projects / AI / terminal / versions).
#ifdef __cplusplus
extern "C" void DYLiteGapDylixPresentWorkbench(void);
#else
void DYLiteGapDylixPresentWorkbench(void);
#endif

/// Reconcile the floating button with current config. No-op before install.
#ifdef __cplusplus
extern "C" void DYLiteGapDylixRefresh(void);
#else
void DYLiteGapDylixRefresh(void);
#endif

NS_ASSUME_NONNULL_END
