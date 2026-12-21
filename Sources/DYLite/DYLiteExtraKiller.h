// DYLiteExtraKiller.h
// 模块8：DYKiller（MIT）功能清单对照后的缺失补齐，自写实现。
// 只对照了功能清单（src/Features 目录名 + DKKeys.h 键名/注释），
// 未复制 DYKiller 任何代码。明确不做：FLEX、调试/Inspector、
// ABTest、远程配置（任务要求），也不做音频可视化（需音频 tap，
// 假波形不做）、长按菜单宫格/禁面板、双列沉浸、发布触摸重映射。
//
// 对照结论（详见交付报告）：DYLite 已有全屏/连播/倍速滑杆/进度常显/
// 广告·直播·图文·关键词过滤/低赞·疑似广告·已看过滤/隐藏互动按钮/
// 底栏文字·红点·透明/分享栏管理/图文·实况·头像保存/评论复制·时间·
// 模糊/聊天防撤回等/液态玻璃（全局）/备份·设置搜索等，本模块只补：
//
// 净化隐藏（扫描启发式，关开关即恢复原 hidden/alpha/transform/颜色）：
//   extra.killer.commentSurvey     评论「氛围是否满意」评价卡
//   extra.killer.commentBottomBar  Double 评论回复底栏 0关/1隐形可点/2移除
//   extra.killer.searchClean       搜索页历史/猜你想搜/热榜区块
//   extra.killer.searchCamera      搜索页相机入口（无障碍标签/类名）
//   extra.killer.friendRecommend   朋友页「朋友推荐」卡 + 限时日常胶囊
//   extra.killer.messageClean      消息页互动消息/限时日常入口行
//   extra.killer.profileGuide      主页发布引导横幅
//   extra.killer.profileService    主页观看历史/全部功能服务行
//   extra.killer.profileTabs       String 主页要隐藏的分页名，逗号分隔
//   extra.killer.playbackAnchors   播放页锚点/话题贴纸（类名+文案）
//   extra.killer.anchorTexts       String 额外锚点文案，逗号分隔
//   extra.killer.playbackBottom    相关搜索/相关视频/合集等底部栏目
//   extra.killer.doubleColumnAI    双列流 AI/Copilot 按钮
//   extra.killer.topChannels       String 顶栏要隐藏的频道名，逗号分隔
//   extra.killer.topBadge          顶栏红点   extra.killer.sideBadge 侧栏红点
//   extra.killer.topBarAlpha       Double 顶栏透明度%（0/>=100=关）
//   extra.killer.hidePlus          底栏拍摄键隐形（仍可点）
//   extra.killer.avatarRing        头像外环装饰隐藏
//   extra.killer.chatTopClean      聊天顶栏在线/火花文案隐藏
//   extra.killer.chatInputClean    聊天表情建议/相册入口隐藏
//   extra.killer.noteTopClean      图文详情顶部分段控件隐藏
//   extra.killer.detailClean       详情页底栏/搜索入口隐藏
//   extra.killer.menuHideTexts     String 长按菜单要隐藏的菜单项文案
//   extra.killer.splashSkip        开屏广告「跳过」自动点（仅开屏类名/文案）
//   extra.killer.categorySkip      特殊卡片类作品自动跳过（下滑可回看）
//   extra.killer.categoryWords     String 类别词，逗号分隔（默认内置词表）
//
// 外观/信息：
//   extra.killer.interactionOffsetY Double 右侧互动列上移 pt（0=关）
//   extra.killer.infoOffsetY        Double 昵称/文案上移 pt
//   extra.killer.progressOffsetY    Double 进度条上移 pt
//   extra.killer.nicknameAlpha      Double 昵称透明度%（0/>=100=关）
//   extra.killer.captionAlpha       Double 文案透明度%
//   extra.killer.danmakuColor       弹幕改色（固定色）
//   extra.killer.danmakuHex         String "#RRGGBB"，默认 #FFD60A
//   extra.killer.danmakuRainbow     弹幕彩虹（每条按文本哈希取色）
//   extra.killer.publishInfo        发布时间/地区悬浮一行（模型探测，
//                                   探不到就不显示，不伪造）
//   extra.killer.progressTime       已播/总时长悬浮标签（读 AVPlayer）
//   extra.killer.glassSurfaces      评论/分享/聊天输入/图文/听抖音面板
//                                   加毛玻璃背板（全局 glass 之外）
//   extra.killer.iconStyle          Double 互动图标 0关/1描边SF/2填充SF
//   extra.killer.plusStyle          Double 拍摄键图标 0关/1相机SF/2加号SF
//   extra.killer.cardFit            视频层 AspectFit（不裁切）
//
// 交互/工具：
//   extra.killer.doubleTapComment   双击打开评论（同时可能触发点赞，慎开）
//   extra.killer.longPressCopy      长按昵称/文案复制
//   extra.killer.commentCopyStrip   复制评论去掉开头「@用户名:」
//   extra.killer.speedFloat         倍速悬浮按钮（可拖动，点按循环档位）
//   extra.killer.speedFloatList     String 档位，逗号分隔，默认 1,1.5,2,3
//   extra.killer.speedFloatAlpha    Double 按钮透明度%（0=默认85）
//   extra.killer.speedSticky        倍速持续（扫描重申当前档位到新视频）
//   extra.killer.stickerSave        允许面板保存当前表情/评论图到相册
//   extra.killer.saveHaptic         保存成功震动反馈
//
// 全部默认关。实现：有界视图树扫描（仅任一开关开启时 1.2s 巡检）+
// UIPasteboard.setString: 一个未被占用的系统 hook；不碰其它模块已
// 占用的 selector（DYLHook 同类/同 selector 二次调用为 no-op）。
// 宿主元素靠类名关键词+可见文案+几何位置启发式识别，识别不到静默
// 跳过；所有改动存原值于关联对象，关开关/恢复时还原。

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 安装巡检与粘贴板 hook。幂等；全部开关关着时不启动定时器、
/// hook 直通。由入口在授权后调用（本模块不改其它文件）。
#ifdef __cplusplus
extern "C" void DYLiteExtraKillerInstall(void);
#else
void DYLiteExtraKillerInstall(void);
#endif

/// 立即按当前开关刷新一次（启停巡检、应用/恢复净化状态）。
#ifdef __cplusplus
extern "C" void DYLiteExtraKillerRefresh(void);
#else
void DYLiteExtraKillerRefresh(void);
#endif

/// 弹出本模块设置面板（开关 + 数值/文本编辑 + 保存表情图入口）。
/// 显式用户动作，全部关着时也能打开——这是打开开关的入口。
#ifdef __cplusplus
extern "C" void DYLiteExtraKillerPresentPanel(void);
#else
void DYLiteExtraKillerPresentPanel(void);
#endif

NS_ASSUME_NONNULL_END
