// DYLiteGapWtrwx.h
// Wtrwx 版 DYYY 缺口补齐。自写实现，仅对照 Wtrwx/DYYY（MIT License，
// https://github.com/Wtrwx/DYYY ，fork 自 huami1314/DYYY）公开 README
// 功能亮点与根目录文件名所反映的功能清单，不复制其代码、素材、设置
// 键或文案；致谢 Wtrwx、huami1314 及各位贡献者的开源工作，MIT 许可
// 声明予以保留（见本文件与 .m 头部）。
//
// 对照范围：Wtrwx 版亮点（双指长按/设置入口、远程 JSON 批量配置、
// 多字段解析下载、登录兼容与登录后自动关闭、禁用浏览记录上传、
// 评论暂停、倍速定时收边、浮钮位置记忆/坐标/四边贴边/复位、隐藏
// 推荐应用下载/星光商城/头像加号与 AI 创作/评论收藏/直播伴侣提示、
// 推荐流朋友视频过滤、完整互动数、保存附带作者/链接/文案/发布时间）
// 及文件清单（CityManager、ABTestHook、CommentBlur/CommentPlayback、
// DownloadScheduler、ExactInteractionCount、FloatClear/Speed、
// Fullscreen、HideMessageAndMinePage、LoginBypass/Repair、
// PrivacyRecordUploadGuard、LongPressPanel、Keyword/Filter 等），
// 与 DYLite 全部现有模块（含 ExtraDYYY、GapDYYYAction、GapDYYYHide、
// GapKiller/Media/Playback/Social/Visual/Live/Cards）逐项比对。
//
// 已覆盖、不重复做：双指长按入口（ExtraDYYY，GapDYYYAction 可禁用）、
// 远程配置手动拉取 patch/replace（ExtraDYYY，仅其键）、多清晰度选择、
// 浏览记录/访客上传拦截（ExtraPlayback、GapPlayback）、评论毛玻璃、
// 下载队列（GapMedia）、全屏延伸（GapPlayback）、长按面板、关键词
// 过滤、头像加号隐藏/移除、应用下载锚点隐藏（GapKiller）、浮钮拖动/
// 锁定/位置记忆、配置备份、自定义图标、作品信息卡精确统计复制。
// 明确不做：登录绕过/修复类 hook、ABTest 下发屏蔽、城市定位伪装
// （CityManager 类）、远程配置覆盖宿主设置——只做登录成功后关闭
// 登录页、只管本模块自己的 gap.wtrwx.* 键。
//
// 仍缺失并在本模块补齐：共 13 项，全部默认关，键前缀 gap.wtrwx.：
//   1 commentPause      查看评论时暂停视频，关评论后按原倍速恢复
//   2 loginAutoClose    检测到登录成功提示后自动关闭登录页
//                       (+loginCloseDelay 秒，默认 0.8)
//   3 hideStarMall      隐藏消息页星光商城入口
//   4 hideMineAICreate  隐藏我的页 AI 创作入口
//   5 hideCommentCollect 隐藏评论区收藏入口（非收藏计数/确认）
//   6 hideLiveCompanion 隐藏直播伴侣提示
//   7 friendFilter      推荐流朋友视频过滤（模型关系探针，自动划走
//                       一次、可回看；探不到静默跳过）
//   8 exactCounts       右侧互动数显示完整数字（模型统计探针替换
//                       “x.x万”缩写标签，关时恢复原文）
//   9 saveSidecar       保存媒体附带信息：生成当前作品作者/链接/
//                       文案/发布时间的 .txt+.json 附带文件并分享
//  10 parseFields       解析接口多字段清单：粘贴/剪贴板 JSON 按
//                       video_list(带 level)/videos/video_url/video/
//                       url/cover/pics/music/music_url/images/img
//                       分类列出，点按复制、长按保存到相册
//  11 remoteAuto        远程配置启动/定时自动拉取（用户自填 https
//                       地址，patch/replace 仅 gap.wtrwx.* 键，
//                       +remoteURL/remoteHours/remoteReplace）
//  12 floatEdgeDock     倍速/清屏浮钮四边固定贴边 + 定时收边
//                       (+floatEdge 0右1左2上3下、floatDockSec)
//  13 floatCoordReset   浮钮坐标设置与位置复位（面板数值写入现有
//                       浮钮位置键并移动已存在的浮钮）
//
// 宿主元素一律类名/可见文案/模型 KVC 启发式识别，识别不到静默跳过、
// 不伪造生效；隐藏/改字/位移均存原值，关开关即恢复。仅依赖
// DYLiteCore API。ARC。Makefile wildcard 自动收录 .m；入口注册
// installer 留给主线，本模块不改其它文件。
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 安装扫描/定时器。幂等；全部开关关时不启动定时器、不改界面
/// （仅监听设置变更通知以便开启后生效）。由入口授权后调用。
#ifdef __cplusplus
extern "C" void DYLiteGapWtrwxInstall(void);
#else
void DYLiteGapWtrwxInstall(void);
#endif

/// 打开本模块设置面板（13 项开关 + 数值/文本 + 动作入口）。
/// 显式用户动作，全关时也可打开以便开启。
#ifdef __cplusplus
extern "C" void DYLiteGapWtrwxPresentPanel(void);
#else
void DYLiteGapWtrwxPresentPanel(void);
#endif

/// 立即按当前开关刷新一次（应用/恢复扫描效果、启停定时器）。
#ifdef __cplusplus
extern "C" void DYLiteGapWtrwxRefresh(void);
#else
void DYLiteGapWtrwxRefresh(void);
#endif

NS_ASSUME_NONNULL_END
