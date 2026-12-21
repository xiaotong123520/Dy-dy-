// DYLiteGapLive.h
// 直播/粉丝/批量清理缺口补齐（对照功能清单自写，不复制第三方代码）。
// DYLite 已有：福袋/红包提醒、观看时钟、PK 文本条、礼物/观众文本台账、
// 隐藏干扰元素、粉丝签到提醒、主播库命中、batch.clear 通用清理。
// 本模块补以下 20 项缺失（全部只做提醒/记录/本地计划，键 gap.live.*，
// 默认关；绝不自动抢福袋/红包、不自动点赞/发弹幕/签到/领积分/续灯，
// 不冒充游客身份，不执行取关/删除——参与与清理都由用户手动确认）：
//  1 cardInfo        直播卡片信息台账（直播中/在线文本）
//  2 audienceTrend   在线人数趋势（采样/峰值/谷值/变化）
//  3 giftTally       礼物结构化统计（按可见送礼文本计数汇总）
//  4 pkDiff          PK 数值分差解析与记录
//  5 seatCounts      连线/席位各方人数快照
//  6 bagFilter       福袋条件过滤提醒（关键词命中才提醒+清单）
//  7 bagResult       开奖结果台账（中奖/未中奖，普通/超级分开）
//  8 drawSchedule    跨房间开奖时刻表提醒（手动录入 HH:mm 名称）
//  9 likeCounter     点赞数增量计数与里程碑提醒（不自动点赞）
// 10 lightboard      灯牌到期/续灯提醒（不自动消费续灯）
// 11 pointsChecklist 直播积分任务每日清单状态（不自动领取）
// 12 fansRoster      粉丝团签到名册与今日待签清单
// 13 fansLevelLog    粉丝灯牌等级变化记录
// 14 libraryLog      主播库命中次数/最近命中（条目可带备注）
// 15 entryDim        直播入口半透明（购物/关注引导/礼物入口，可恢复）
// 16 panel           悬浮入口（标题/透明度/贴边可调，点开本地面板）
// 17 danmakuPresets  定时弹幕预设稿（面板轮换复制，手动发送）
// 18 batchPlan       批量清理计划（候选/排除/分批/导出预览，不执行）
// 19 presets         直播工具预设档（数据/清爽/提醒，面板手动套用）
// 20 roomReturn      最近直播间回访提示（面板展示，不自动跳转）
//
// 未实现（自动化/消费/身份类，刻意不做）：游客身份进房、自动点赞执行、
// 定时弹幕自动发送、福袋/超级福袋自动参与、未中奖自动关闭、自动续灯、
// 后台自动签到/自动领积分、批量取关/删作品的实际执行。
//
// 配置键（BOOL 默认 NO）：gap.live.<上列英文名>；字符串/数值键：
//   bagKeywords 逗号/换行分隔；drawScheduleList 每行「HH:mm 名称」；
//   drawWarnMinutes double 默认5(1~60)；fansRosterList 主播名列表；
//   fansCheckinHour double 默认9(0~23)；libraryList 每行「名称|备注」；
//   panelTitle 默认「直播」；panelOpacity double 默认0.9(0.3~1)；
//   panelEdge double 0=右 1=左；danmakuPresetList 每行一条预设稿；
//   batchCandidates/batchExclude 逗号/换行分隔；batchType 默认「关注」；
//   batchChunk double 默认20(1~200)。
// 数据键（本模块写入）：gap.live.*Log / *Data / *Status 等，见 .m。

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 幂等安装；2 秒轮询扫描可见视图树，全部开关关时只读配置即返回。
#ifdef __cplusplus
extern "C" void DYLiteGapLiveInstall(void);
#else
void DYLiteGapLiveInstall(void);
#endif

NS_ASSUME_NONNULL_END
