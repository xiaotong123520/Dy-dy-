// DYLiteExtraPlayback.h
// DYLite 播放 / 信息流补充模块（自写，ObjC ARC，无 Substrate）。
//
// 背景：对照 DY778 的功能清单 / 设置标题后，补齐 DYLitePlayback 尚未覆盖的
// 播放、Feed、手势与净化类功能。实现全部为本模块自写，只借鉴功能名称与
// 用户可见行为，不复制 DY778 代码。
//
// 与 DYLitePlayback 的分工（重要）：
//   core 的 DYLHook 对同一 class/selector 只生效一次，DYLitePlayback 已占用
//   AWEAwemeModel initWithDictionary:error:、AVPlayer play/setRate:、
//   AWEPlayInteractionViewController 的 viewDidLoad/viewWillAppear/
//   viewDidLayoutSubviews/setAwemeModel:/setModel: 等入口。本模块刻意不碰
//   这些 selector，改用：
//     * 周期扫描（仅任一开关开启时运行）发现当前模型 / 播放器 / 视图；
//     * 未被占用的系统类 hook（MPNowPlayingInfoCenter、NSURLSession）；
//     * 附加手势识别器（长按倍速、捏合锁定、半屏左滑）。
//   因此两个模块的 install 顺序互不影响。
//
// 配置键：全部以 extra.play. 为前缀，经 DYLiteCore.h 的
// DYLBool / DYLDouble / DYLString 读取，默认全部关闭
// （BOOL 缺省 NO，Double 缺省 0 表示关 / 未设置，String 缺省空）。
// 改开关经 DYLiteSettingsChangedNotification 即时生效，无需重新 install；
// 即使通知没发，周期扫描也会在数秒内读到新值（扫描本身由开关决定启停，
// 从全关到开第一个开关时依赖通知或下一次 install 唤醒）。
//
// 键名与设置标题对照（标题取 DY778 设置页同名项）：
//   extra.play.lowLikes        BOOL   推荐低赞过滤（自动跳过，可下滑回看）
//   extra.play.lowLikesMin     Double 最低点赞数（<=0 时按 1000）
//   extra.play.suspectedAd     BOOL   跳过疑似广告（文案/商业标记启发式，
//                                     自动跳过一次，可下滑回看）
//   extra.play.seenFilter      BOOL   不再推荐看过的视频（本机记录作品 ID，
//                                     仅跳过本次启动前已记录的）
//   extra.play.seenIds         String 状态：已看作品 ID，逗号分隔（模块写入，
//                                     上限 2000 条；清空此键即清空记录）
//   extra.play.pauseAtEnd      BOOL   播完自动暂停（与 tool.autoplay /
//                                     分页面连播同时开时以连播优先）
//   extra.play.autoNextRecommend BOOL 自动播放·推荐页（播完切下一条）
//   extra.play.autoNextSearch  BOOL   自动播放·搜索页
//   extra.play.autoNextProfile BOOL   自动播放·个人主页
//   extra.play.liveCardStay    Double 直播卡片停留时间（秒，0=关，
//                                     钳制 3~15；停留后自动切下一条）
//   extra.play.skipAdChapter   BOOL   自动跳过广告章节（模型章节数据中
//                                     标题含“广告”的章节）
//   extra.play.longPressSpeedOn BOOL  自定义长按倍速总开关
//   extra.play.longPressSpeed  Double 长按速度（1~3，<=0 按 2.0；
//                                     tool.speed 已设置时以 tool.speed 为准）
//   extra.play.volumeBoost     Double 播放音量增强（百分比，0/<=100=关，
//                                     钳制 101~300；经音频处理 tap 放大 PCM）
//   extra.play.backgroundMix   BOOL   后台音频共播（混音，不打断其他 App）
//   extra.play.hideNowPlaying  BOOL   屏蔽灵动岛播放信息（锁屏同步隐藏）
//   extra.play.tagNoJump       BOOL   文案标签禁止跳转搜索
//   extra.play.homeRetapKeep   BOOL   首页重按保留作品
//   extra.play.disablePullRefresh BOOL 禁用下拉刷新推荐频道
//   extra.play.singleColumn    BOOL   首页保持单列（隐藏双列入口）
//   extra.play.noAutoLive      BOOL   禁止自动进入直播（禁用进房提示点击，
//                                     尽力而为，见 .m 说明）
//   extra.play.hideLiveEnter   BOOL   隐藏进入直播（隐藏进房提示文案）
//   extra.play.pinchLock       BOOL   放大浏览时锁定作品（捏合放大期间
//                                     禁止上下滑切条）
//   extra.play.swipeTopMode    Double 上半屏左滑（0=关，1=切换导航栏，
//                                     2=进入作者主页）
//   extra.play.swipeBottomMode Double 下半屏左滑（同上）
//   extra.play.fullscreen      BOOL   启用全屏播放（隐藏底栏使画面延伸至
//                                     屏幕底部；关闭恢复底栏）
//   extra.play.tabBarClear     BOOL   底栏背景透明
//   extra.play.hideTabBadge    BOOL   隐藏底栏红点
//   extra.play.tabTextHide     BOOL   底栏文字隐身（仍可点击）
//   extra.play.tabTextRename   String 底栏文字改名，格式“首页=主页,消息=私信”
//   extra.play.scaleOn         BOOL   启用播放界面比例（总开关）
//   extra.play.scaleRight      Double 右侧栏比例（百分比，0/100=原始，
//                                     钳制 50~150）
//   extra.play.scaleNick       Double 昵称比例（同上）
//   extra.play.scaleDesc       Double 文案比例（同上）
//   extra.play.blockViewHistory BOOL  阻止上传浏览记录（拦截 URL 路径含
//                                     浏览历史关键词的 NSURLSession 请求，
//                                     尽力而为）
//   extra.play.blockVisitor    BOOL   禁止上传访客记录（同上，访客关键词）
//
// 私有类一律 NSClassFromString / 类名启发式查找，找不到就跳过，不崩溃，
// 也不假装功能已生效（无模型/无播放器时静默等待下一次扫描）。

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#ifdef __cplusplus
extern "C" {
#endif

/// 安装补充模块：注册通知与未占用 selector 的 hook，并按当前开关决定是否
/// 启动周期扫描。幂等：重复调用只真正安装一次。是否调用由 core 授权决定。
void DYLiteExtraPlaybackInstall(void);

/// 立即按当前开关刷新一次（启停扫描、应用净化/比例/底栏状态），
/// 供设置页改开关后直接调用；不依赖通知时也能即时生效。
void DYLiteExtraPlaybackRefresh(void);

/// 清空“不再推荐看过的视频”的本机记录（extra.play.seenIds）。
void DYLiteExtraPlaybackClearSeenHistory(void);

#ifdef __cplusplus
}
#endif
