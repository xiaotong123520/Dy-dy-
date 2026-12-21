// DYLiteExtraLive.h
// DYLite 直播/粉丝补齐模块（模块3）。自写实现，仅对照功能清单补缺，
// 不复制任何第三方代码。ARC；只用 DYLiteCore API（DYLBool/DYLDouble/
// DYLString/DYLSetString/DYLSetDouble/DYLTopVC/DYLToast）。
//
// 设计约束：
//   * 全部开关默认关（键前缀 extra.live.）。
//   * 只做提醒 / 记录 / 本地显示 / 隐藏干扰元素；绝不自动抢福袋、红包，
//     也不自动点赞、签到、发弹幕、领取积分或参与任何活动——所有参与动作
//     都由用户本人在官方界面手动完成。
//   * 不 hook UILabel/UIView/UIViewController/AVPlayer 的既有选择器：
//     DYLiteLive 已占用 setText:/setAttributedText:/didMoveToWindow/
//     viewDidAppear:/play，而 DYLHook 对同一类/选择器二次调用是 no-op，
//     故本模块改用 1.5 秒轮询扫描 key window 视图树（有界 BFS），
//     与 DYLiteLive 互不干扰。全部开关关闭时轮询只读一次配置即返回。
//   * 目标视图靠类名关键词 + 可见文本启发式识别；识别不到时静默跳过。
//   * 幂等：重复调用只安装一次。需由入口在授权后调用（或经
//     DYLRegisterFeatureInstaller 注册）；本文件不改动其它模块。
//
// 配置键（BOOL 除注明外，全部默认 NO）：
//   extra.live.clock            观看时长胶囊（本次进入直播间起计时，可拖动）
//   extra.live.clockPrefix      NSString 胶囊前缀，默认「观看」
//   extra.live.clockScale       double   胶囊缩放，默认 1.0，钳制 0.75~1.5
//   extra.live.clockColor       NSString 胶囊文字颜色 hex，默认 "#FFFFFF"
//   extra.live.infoRecord       直播信息记录（在线/人气/点赞等可见文本快照）
//   extra.live.pkBar            PK 比分悬浮条（显示可见的 PK/领先/落后文本）
//   extra.live.hidePK           隐藏 PK 条
//   extra.live.hideSeat         隐藏连线席位区
//   extra.live.hideEnterBanner  隐藏进房/欢迎横幅
//   extra.live.hideLikeHeart    隐藏点赞飘心动画
//   extra.live.hideShopping     隐藏购物/小黄车入口
//   extra.live.hideFollowPrompt 隐藏关注引导
//   extra.live.hideDanmaku      隐藏弹幕层（类名含 Danmaku/Barrage）
//   extra.live.commentFilter    直播评论关键词屏蔽（隐藏命中的评论标签）
//   extra.live.commentKeywords  NSString 关键词，逗号/换行分隔
//   extra.live.drawReminder     福袋/红包开奖倒计时提醒（只提醒，不参与）
//   extra.live.drawWarnSeconds  double   提前提醒秒数，默认 30，钳制 5~300
//   extra.live.bagRecord        福袋/红包出现台账（计数+最近记录，不参与）
//   extra.live.superBagReminder 超级/团购福袋提醒（只提醒，不参与）
//   extra.live.pointsReminder   直播积分任务提醒（只提醒，不自动领取）
//   extra.live.giftRecord       礼物文本台账（最近 20 条可见送礼文本）
//   extra.live.audienceRecord   观众/贡献榜可见文本快照
//   extra.live.roomHistory      直播间历史（时间+信息行，最近 30 条）
//   extra.live.fansBadge        粉丝灯牌/等级文本高亮
//   extra.live.fansColor        NSString 高亮颜色 hex，默认 "#FFD60A"
//   extra.live.fansLibraryHit   主播库命中提醒（进入库内主播直播间时提示）
//   extra.live.fansLibrary      NSString 主播昵称列表，逗号/换行分隔（本地）
//   extra.live.fansCheckin      粉丝团签到提醒（每日一次，只提醒手动签到）
//   extra.live.dock             直播工具悬浮入口（点开本地数据面板，可拖动）
//
// 记录类键（本模块写入，供设置页/面板读取）：
//   extra.live.lastInfo / extra.live.lastPK / extra.live.bagLedger
//   extra.live.bagCount(double) / extra.live.giftLedger
//   extra.live.audienceSnapshot / extra.live.roomHistoryLog
//   extra.live.fansLastHit / extra.live.fansCheckinDoneDate
//   extra.live.clockX/clockY/dockX/dockY(double，悬浮位置，0=默认)

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" void DYLiteExtraLiveInstall(void);
#else
void DYLiteExtraLiveInstall(void);
#endif

NS_ASSUME_NONNULL_END
