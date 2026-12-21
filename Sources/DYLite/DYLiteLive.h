#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// DYLite 直播模块（ObjC runtime hook，无 Substrate）。
///
/// 配置键（全部默认关，依赖 DYLiteCore 的 DYLBool/DYLDouble/DYLString）：
///   live.bag            福袋提醒：直播间视图文本探测到「福袋」关键词时弹窗提醒（不自动抢）
///   live.redpacket      红包提醒：同上，关键词「红包」（不自动抢）
///   live.sleep          睡眠定时开关
///   live.sleepMinutes   睡眠定时分钟数（滑杆，double，默认 30）；到时暂停已探测到的 AVPlayer
///   live.danmaku        弹幕颜色/透明度开关（类名含 Danmaku/Barrage 的 UILabel）
///   live.danmakuColor   弹幕颜色 hex 字符串，如 "#FFD60A"（默认该值）
///   live.danmakuAlpha   弹幕透明度（double，默认 0.85，钳制 0.05~1.0）
///   live.hideGift       隐藏礼物特效（类名关键词）
///   live.hideRank       隐藏排行榜入口（类名关键词）
///   tool.liveRecord     直播录制开关（ReplayKit 采集，停止后存相册）
///   live.lightboard     灯牌提醒占位：探测到「灯牌」文本时记录到 live.lightboardLastSeen，不弹窗
///
/// 目标类不存在 / hook 失败时静默跳过，不影响宿主。
/// 幂等：重复调用只安装一次。
#ifdef __cplusplus
extern "C" void DYLiteLiveInstall(void);
#else
void DYLiteLiveInstall(void);
#endif

NS_ASSUME_NONNULL_END
