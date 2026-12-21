// DYLiteExtraDYYY.h
// Module 7: DYYY 全量对照补齐。自写实现，仅对照 DYYY（MIT，Copyright
// (c) 2024 huami，致谢其功能清单/设置标题）与 DYLite 现有模块的功能
// 清单，不复制 DYYY 代码。ARC；只用 DYLiteCore API（DYLBool/DYLDouble/
// DYLString/DYLSetBool/DYLSetDouble/DYLSetString/DYLHook/DYLGet/
// DYLTopVC/DYLToast/DYLiteSettingsChangedNotification）。
//
// 对照结论（详见交付报告）：DYYY 设置页共 274 项。DYLite 原有模块 +
// ExtraLive/Media/Playback/Social/Tools/Visual 已覆盖约 1/3（下载/封面/
// 音乐/解析、广告·直播·图文·关键词过滤、隐藏点赞等五键、进度常显、
// 倍速、清屏、自动连播、后台播放、评论时间/复制/毛玻璃、直播弹幕色、
// 底栏透明/改名/红点、右侧栏·昵称·文案缩放、双列入口、备份/缓存、
// 头像保存、资料页默认作品等）。本模块补其余缺口，全部默认关，
// 键前缀 extra.dyyy.：
//
//  界面隐藏矩阵 extra.dyyy.hide.*   ~90 个单项开关（底栏商城/消息/朋友/
//      加号/我的、头像加号/光圈/直播提示、点赞等数值、遮罩、返回、
//      侧栏、消息页、朋友页、搜索、弹幕/静音按钮、热点/推荐提示、
//      锚点/定位/贴纸/标签/合集、评论视图、滑条/章节/上次看到、
//      分享私信、键盘AI、直播间各按钮/特效/弹幕、长按面板与评论
//      长按菜单子项等），类名关键词 + 可见文本启发式，关时恢复原值
//  频道移除     extra.dyyy.channel.* 推荐/朋友/关注/精选/商城/同城/
//      团购/直播/热点/经验/短剧/看剧/少儿/游戏/长视频（顶栏文本）
//  推荐过滤扩展 extra.dyyy.filter.* 热点/文字图文/音乐/拍同款/HDR/
//      AI互动/全部直播/最近N天/过滤用户列表（模型探针 + 自动划走，
//      每条只跳一次可回看；低赞/关键词/图文/直播已由旧模块覆盖）
//  IP属地       extra.dyyy.ip.*     时间+属地胶囊（模型 ipLocation/
//      createTime 探针）、样式 0素/1胶囊/2描边、颜色 hex、随机渐变、
//      纵向偏移；模型无属地且 geoUser 非空时兜底查当前出口 IP 属地：
//      geoUser 以 http 开头 = 用户自备解析接口 URL（原样请求，解析
//      JSON 的 country/region/city/location）；否则 = 国外解析账号名，
//      仅在胶囊本地标注、绝不外发，出口属地查 ip-api 公开接口
//      （免费版 HTTPS 不可用，失败自动切 ipapi.co HTTPS 接口）。
//      10 分钟缓存、失败静默、异步请求不阻塞扫描、结果回主线程。
//  弹幕/背景    extra.dyyy.danmu.*  视频弹幕改色（hex/random）、
//      旋转彩虹、视频背景颜色
//  进度         extra.dyyy.progress.* 进度时长标签（样式/颜色/纵轴）、
//      隐藏视频进度（常显已由 tool.progress 覆盖）
//  悬浮按钮     extra.dyyy.float.*  快捷倍速钮（点按循环倍速、拖动、
//      长按锁定、位置记忆）、一键清屏钮 + 清屏子项（弹幕/进度隐藏
//      或移除/滑条/章节/底栏/倍速钮）
//  双击/长按    extra.dyyy.gesture.* 双击菜单（子项开关矩阵：保存
//      视频·图片/音频/接口保存/复制文案·链接/打开评论/点赞/分享/
//      长按面板）、双击打开评论、禁用双击点赞（停用宿主双击手势）、
//      长按上下滑调倍速、横屏手势（左右滑快进退/竖滑音量亮度）、
//      禁用首页重按刷新、禁止侧滑边栏、查看评论保持弹幕、长按面板
//      精简/按名隐藏、评论填充文案、长按复制简介/文案、音乐名复制、
//      自动勾选原图、摇一摇导出视图树、定时关闭
//  图标         extra.dyyy.icon.*   底栏五位自定义图标（相册选图存
//      本地文件）、图标缩放、恢复默认
//  缩放/透明    extra.dyyy.layout.* 头像缩放、顶栏缩放、昵称/文案纵移、
//      底栏高度增量、顶栏透明度、头像透明度、通知圆角/毛玻璃、
//      保存面板/长按面板毛玻璃与深色、顶栏频道改名映射
//  确认/屏蔽    extra.dyyy.guard.*  关注/收藏二次确认（仅 UIButton
//      路径，宿主自定义控件可能绕过，见 .m 说明）、青少年弹窗隐藏、
//      更新弹窗隐藏、评论实况/图片去水印保存入口、保存评论图片/
//      语音提示/表情（可见图保存）、下载完成震动、接口多清晰度选择
//  配置         extra.dyyy.config.* 本模块远程配置（用户自填 URL，
//      patch/replace，仅 extra.dyyy.* 键）、导出/导入/清除本模块配置
//
// 明确不做（报告中列明）：屏蔽宿主 ABTest 下发、忽略投屏 VPN 检测、
// 屏蔽直播 PCDN、远程配置覆盖宿主设置——这些要改宿主配置/网络行为，
// 本模块只管自己的 extra.dyyy.* 键。识别不到宿主元素时静默跳过，
// 不伪造生效。无新占常用 hook：UIView/VC/UILabel/AVPlayer 等选择器
// 已被旧模块占用且 DYLHook 首胜，故用 1s 有界扫描（任一开关开才跑）
// + 窗口手势 + 两个未占用 hook（UIWindow motionEnded、UIButton
// sendActionsForControlEvents:）。

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 安装扫描/手势/悬浮钮。幂等；全关时不启动定时器、不改界面。
/// 由入口在授权后调用（Makefile wildcard 自动收录本 .m）。
#ifdef __cplusplus
extern "C" void DYLiteExtraDYYYInstall(void);
#else
void DYLiteExtraDYYYInstall(void);
#endif

/// 打开本模块设置面板（全部开关分组列表 + 数值/文本编辑 + 动作）。
/// 显式用户动作，全关时也可打开以便开启。
#ifdef __cplusplus
extern "C" void DYLiteExtraDYYYPresentPanel(void);
#else
void DYLiteExtraDYYYPresentPanel(void);
#endif

/// 立即按当前开关刷新一次（应用/恢复隐藏、悬浮钮、胶囊等）。
#ifdef __cplusplus
extern "C" void DYLiteExtraDYYYRefresh(void);
#else
void DYLiteExtraDYYYRefresh(void);
#endif

NS_ASSUME_NONNULL_END
