// DYLiteExtraMedia.h
// DYLite 补齐模块（模块4：下载 / 媒体 / 音乐）。
//
// 对照 DY778 功能清单后，DYLite 已有：无水印视频（最高码率）/ 封面 /
// 背景音乐导出 / 自定义解析 {url} / 长按与三指下载菜单（DYLiteDownload、
// DYLitePlayback），在线音乐搜索·收藏·最近·歌词·悬浮胶囊（DYLiteMusic），
// 后台播放类别（DYLitePlayback tool.background）、直播录制（DYLiteLive）。
// 本模块只补缺失项，不重复上述功能：
//
//   图文批量保存      extra.media.images          BOOL  默认关
//   实况配对保存      extra.media.livePhoto       BOOL  默认关
//   作者头像原图      extra.media.avatar          BOOL  默认关
//   作品解析信息卡    extra.media.infoCard        BOOL  默认关
//                     （作者/文案/发布时间/IP/六项统计点按复制，
//                       媒体与音乐 URL 复制，视频大小·帧率显示）
//   分享栏按钮管理    extra.media.shareMenu       BOOL  默认关
//                     extra.media.shareHidden     String 逗号分隔的按钮名
//                     extra.media.shareOrder      String 逗号分隔的期望顺序
//   分享防误建群      extra.media.hideCreateGroup BOOL  默认关
//   声音增强          extra.media.audioBoost      BOOL  默认关
//                     extra.media.audioBoostPercent Double 30–300（+30%…+300%）
//   后台音频共播      extra.media.backgroundMix   BOOL  默认关（MixWithOthers）
//   屏蔽灵动岛/锁屏   extra.media.hideNowPlaying  BOOL  默认关
//   缓存管理          extra.media.cacheAuto       BOOL  默认关（按容量/时间整理）
//                     extra.media.cacheOnLaunch   BOOL  默认关（启动时清理）
//                     extra.media.cacheOnReturn   BOOL  默认关（回前台清理）
//                     extra.media.cacheMaxMB      Double 0=不限
//                     extra.media.cacheMaxAgeHours Double 0=不按时间
//   延长拍摄          extra.media.recordLong      BOOL  默认关（上限探针 99999 秒）
//   音乐睡眠定时      extra.media.musicSleep      BOOL  默认关
//                     extra.media.musicSleepMinutes Double 默认 0（不启动）
//
// 全部键前缀 extra.media.，缺省一律关 / 0 / 空。手动入口（Present / Save*）
// 同样先查对应开关，关着只 toast 提示、不做网络请求。私有模型一律经
// DYLGet 做 KVC 探测，探不到就弹窗说明，不假设私有类名/字段一定存在，
// 也不伪造成功。下载走 ephemeral 会话、不带 Cookie；不内置任何解析接口。
//
// 依赖 DYLiteCore.h：DYLBool/DYLDouble/DYLString/DYLSetString/DYLHook/
// DYLGet/DYLTopVC/DYLToast 与 DYLiteSettingsChangedNotification。
// 需链接框架（Makefile 已含）：AVFoundation / AudioToolbox / MediaPlayer /
// Photos / UIKit / Foundation。ARC。

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 安装被动 hook 与巡检（NowPlaying 屏蔽、分享栏扫描、声音增强巡检、
/// 缓存自动整理、睡眠定时、延长拍摄探针）。幂等；hook 运行时查开关，
/// 全部关着时直通宿主原逻辑。由 core 在授权后调用（与其它模块一致，
/// 需在入口注册 installer，本模块不改其它文件）。
#ifdef __cplusplus
extern "C" void DYLiteExtraMediaInstall(void);
#else
void DYLiteExtraMediaInstall(void);
#endif

/// 开关变更后立即重读配置：启停巡检、重应用共播/声音增强、重启睡眠定时。
/// 已自动监听 DYLiteSettingsChangedNotification，设置页也可主动调用。
#ifdef __cplusplus
extern "C" void DYLiteExtraMediaRefresh(void);
#else
void DYLiteExtraMediaRefresh(void);
#endif

/// 弹出作品解析信息卡（extra.media.infoCard）。卡内含保存图片/实况/
/// 头像、复制媒体与音乐 URL 等入口，各自再查对应开关。
#ifdef __cplusplus
extern "C" void DYLiteExtraMediaPresent(void);
#else
void DYLiteExtraMediaPresent(void);
#endif

/// 批量保存当前图文的全部图片到相册（extra.media.images），带进度与取消。
/// 实况配对图在 extra.media.livePhoto 开启时尝试配对保存，失败回退为
/// 分别保存图片与配对视频并在结果里说明。
#ifdef __cplusplus
extern "C" void DYLiteExtraMediaSaveImages(void);
#else
void DYLiteExtraMediaSaveImages(void);
#endif

/// 保存当前作者头像原图到相册并 toast 实际像素尺寸（extra.media.avatar）。
#ifdef __cplusplus
extern "C" void DYLiteExtraMediaSaveAvatar(void);
#else
void DYLiteExtraMediaSaveAvatar(void);
#endif

/// 复制当前作品媒体 URL（视频优先，其次首图）到剪贴板（extra.media.infoCard）。
#ifdef __cplusplus
extern "C" void DYLiteExtraMediaCopyMediaURL(void);
#else
void DYLiteExtraMediaCopyMediaURL(void);
#endif

/// 弹出缓存管理（用量统计 / 清理全部 / 按规则整理）。手动清理是显式操作，
/// 不受 cacheAuto 限制，但执行前二次确认；插件配置类文件一律保留。
#ifdef __cplusplus
extern "C" void DYLiteExtraMediaPresentCache(void);
#else
void DYLiteExtraMediaPresentCache(void);
#endif

/// 缓存用量快照（异步统计完成后回调，主线程）：bytes / files / text。
void DYLiteExtraMediaCacheStatistics(void (^completion)(NSDictionary<NSString *, id> *statistics));

/// 以指定分钟数启动音乐睡眠定时（到时暂停巡检到的 AVPlayer 并 toast）。
/// minutes <= 0 取消。extra.media.musicSleep 关着时不启动。
#ifdef __cplusplus
extern "C" void DYLiteExtraMediaStartMusicSleep(double minutes);
#else
void DYLiteExtraMediaStartMusicSleep(double minutes);
#endif

NS_ASSUME_NONNULL_END
