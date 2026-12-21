// DYLiteGapKiller.h
// 10 代理对照 7/10：DYKiller（MIT，只看功能清单/键名，不复制代码）
// vs DYLite 现有全部模块（含 DYLiteExtraKiller 已补部分）后的剩余缺口。
// 自写实现，键前缀 gap.killer.，全部默认关。
//
// 明确不做：FLEX / Debug Inspector、ABTest、VPN/代理规避、
// 音频可视化（无音频 tap 不做假波形）、GeoNames 第三方查询、
// 评论图/实况去水印（无可靠本地路径，不伪造）。
//
// 本文件补齐（面板内逐项开关/数值/文本，扫描启发式识别宿主元素，
// 识别不到静默跳过；每轮先恢复原值再应用，关开关即还原）：
//  聊天：返回/通话/菜单/未读/一起看入口隐藏、群聊区不自动展开、
//        顶栏标题居中、顶栏毛玻璃、输入框毛玻璃
//  评论：分页/顶部标签按名隐藏、分页与目录改名映射、属地隐藏、
//        评论媒体底栏隐藏、评论/长按菜单列数（宫格）、长按菜单去面板
//  朋友/消息/主页/搜索/顶栏：逐项入口隐藏（快回/关注标签/关系标签/
//        故事标签/头像入口/发消息、消息加号/搜索/侧栏/好友头像、
//        主页加好友/头像加号/胶囊/编辑/搜索/侧栏/数据/切号/访客、
//        搜索语音/榜单页脚、顶栏搜索/侧栏、详情返回、聊天视频底栏）
//  播放锚点逐项隐藏：风险提示/付费/道具/快回/共创/剪映/下载/店铺/
//        精选/幻灯标签/图文标签/游戏/热点/定位/音乐锚点/好友分享/
//        他人推荐/话题贴纸/章节亮点；播放底栏透明
//  外观数值：头像/昵称/文案/音乐/互动列透明与缩放、互动数值透明、
//        关注按钮透明、内推通知圆角、玻璃底栏胶囊高/长/拍摄键大小、
//        顶栏玻璃高/长、进度距底、相关栏/故事指示器偏移
//  玻璃面：内推通知/提示/听抖音/图文详情毛玻璃、顶栏频道胶囊、
//        玻璃底栏滚动收起（收起时隐藏红点可选）
//  弹幕渐变色表、发布时间/属地颜色与渐变、底栏图标 SF 自定义、
//        拍摄键/倍速钮 SF 自定义、倍速钮缩放、倍速强制保持、
//        进度仅已播段强调、未读徽标改圆点、双列沉浸、
//        分享栏按名隐藏、分享图版（当前画面加边框存相册）、
//        直播闲置自动下一条、自己作品播完自动下一条、
//        设置锁（PIN 保护本面板）、配置快照与撤销恢复。
//
// 入口需由父级在 DYLiteEntry 注册（本任务不改其它文件）；
// Makefile 通配 Sources/DYLite/*.m 会自动纳入编译。

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 安装巡检（幂等）。全部开关关着时不启动定时器、不改宿主界面。
#ifdef __cplusplus
extern "C" void DYLiteGapKillerInstall(void);
#else
void DYLiteGapKillerInstall(void);
#endif

/// 按当前开关立即刷新一次（启停巡检、应用/恢复）。
#ifdef __cplusplus
extern "C" void DYLiteGapKillerRefresh(void);
#else
void DYLiteGapKillerRefresh(void);
#endif

/// 弹出本模块设置面板（打开开关的入口；settingsLock 开启时先验 PIN）。
#ifdef __cplusplus
extern "C" void DYLiteGapKillerPresentPanel(void);
#else
void DYLiteGapKillerPresentPanel(void);
#endif

NS_ASSUME_NONNULL_END
