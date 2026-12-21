// DYLiteGapVexCove.h
// VexCove 版 DYYY 缺口补齐。自写实现，仅对照 VexCove/DYYY
// (https://github.com/vexcove/dyyy ，MIT，fork 自 huami1314/DYYY)
// 公开 README、根目录文件清单与设置标题，不复制其代码、素材、
// 设置键或城市数据；致谢 VexCove、huami1314 及各位贡献者，MIT
// 许可声明予以保留（见本文件与 .m 头部）。
//
// 对照范围：VexCove 设置清单（基本/界面/隐藏/顶栏移除/面板/
// 功能/悬浮按钮，含直播真实人数、默认直播画质、提高视频画质、
// 文案标签样式、复制评论移除昵称、过滤词/拍同款名单、评论
// 动图转换、批量保存、评论语音保存、图标选项、清除插件设置）
// 及文件清单（CityManager、ABTestHook、FloatClear/Speed、
// LongPressPanel、Keyword/Filter、IconOptions、BackupPicker 等），
// 与 DYLite 全部现有模块（含 ExtraDYYY、GapDYYYAction、
// GapDYYYHide、GapWtrwx、GapKiller/Media/Playback/Social/Visual/
// Live/Cards）逐项比对。
//
// 已覆盖、不重复做：双指长按/设置入口、隐藏矩阵与顶栏移除、
// 推荐过滤（直播/热点/图文/文字/音乐/AI/低赞/用户/文案/HDR/
// 时限）、弹幕改色/彩虹、视频背景、进度时长、自动/后台播放、
// 倍速与悬浮倍速/清屏（含子项）、时间属地胶囊、评论毛玻璃/
// 具体时间、关注/收藏二次确认、青少年/更新弹窗隐藏、长按/
// 双击面板全部子项、接口解析与多清晰度选择、评论图片/实况/
// 表情保存、头像保存、自动勾选原图、资料默认作品、下载震动、
// 远程配置（仅本模块键，GapWtrwx 自动拉取）、配置备份/恢复、
// 缓存清理、自定义图标与恢复默认、完整互动数（GapWtrwx）。
// 明确不做：ABTest 禁止下发/远程覆写宿主配置、忽略投屏 VPN
// 检测、屏蔽直播 PCDN、GeoNames 第三方属地解析、城市定位
// 伪装（CityManager 类）、清除抖音（宿主）设置——只管本模块
// 自己的 gap.vexcove.* 键，清除也只清本模块键。
//
// 仍缺失并在本模块补齐：共 12 项，全部默认关，键前缀
// gap.vexcove.：
//   1 liveExactAudience 直播真实人数（模型探针替换“x.x万”
//                       缩写，探不到精确值不改、不估算）
//   2 liveQuality       默认直播画质自动选择（+liveQualityLevel
//                       文本，默认“蓝光”，无此档选低一档；
//                       仅在画质选择面板出现时点按）
//   3 videoQuality      提高视频画质（画质面板出现时自动选
//                       最高档，同一面板只点一次）
//   4 copyStripName     复制评论移除昵称（剪贴板“昵称：正文”
//                       自动只留正文，链接不处理）
//   5 captionTagMode    文案标签样式三档（double：0 显示 /
//                       1 隐藏 / 2 禁止跳转，默认 0）
//   6 keywordEditor     过滤词列表编辑器（增/删/查，同步到
//                       已有 filter.keyword）
//   7 propFilterList    拍同款名单过滤（+propList 名单，命中
//                       可见文案时划走一次、可回看）
//   8 heicToGif         动图 HEIC 转 GIF（选文件，多帧导出
//                       GIF 分享；单帧如实提示）
//   9 batchAll          一键批量保存全部资源（剪贴板中全部
//                       图片/视频直链逐个存相册并汇报）
//  10 commentVoiceSave  保存评论区语音（可见语音评论模型探针
//                       取音频直链下载分享，探不到明示）
//  11 clearOwnSettings  清除本模块设置（确认后只删
//                       gap.vexcove.*，不碰宿主/其它模块）
//  12 iconOptions       图标选项单项清除（逐个清除已选的
//                       自定义图标文件，区别于全部恢复默认）
//
// 宿主元素一律类名/可见文案/模型 KVC 启发式识别，识别不到
// 静默跳过、不伪造生效；隐藏/改字/透明均存原值，关开关即
// 恢复。仅依赖 DYLiteCore API。ARC。Makefile wildcard 自动
// 收录 .m；入口注册 installer 留给主线，本模块不改其它文件。
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 安装扫描/监听。幂等；全部开关关时不启动定时器、不改界面
/// （仅监听设置变更通知以便开启后生效）。由入口授权后调用。
#ifdef __cplusplus
extern "C" void DYLiteGapVexCoveInstall(void);
#else
void DYLiteGapVexCoveInstall(void);
#endif

/// 打开本模块设置面板（12 项开关/数值/文本 + 动作入口）。
/// 显式用户动作，全关时也可打开以便开启。
#ifdef __cplusplus
extern "C" void DYLiteGapVexCovePresentPanel(void);
#else
void DYLiteGapVexCovePresentPanel(void);
#endif

/// 立即按当前开关刷新一次（应用/恢复扫描效果、启停定时器）。
#ifdef __cplusplus
extern "C" void DYLiteGapVexCoveRefresh(void);
#else
void DYLiteGapVexCoveRefresh(void);
#endif

NS_ASSUME_NONNULL_END
