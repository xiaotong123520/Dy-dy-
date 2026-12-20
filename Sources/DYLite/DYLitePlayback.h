// DYLitePlayback.h
// DYLite 播放 / 信息流模块（ObjC ARC，无 Substrate，ObjC runtime hook）。
//
// 授权与开关全部由 core 控制：core 决定是否调用 DYLitePlaybackInstall()，
// 各功能在 hook 运行时读取配置，默认全部关闭，改开关无需重新 install。
//
// 配置 key（经 DYLiteCore.h 的 DYLBool / DYLDouble / DYLString 读取）：
//   filter.ad          BOOL    过滤广告（isAds）
//   filter.live        BOOL    过滤直播（awemeType == 101）
//   filter.image       BOOL    过滤图文（awemeType == 68 / 150）
//   filter.keywordOn   BOOL    关键词过滤总开关
//   filter.keyword     String  关键词，逗号分隔（中英文逗号/分号/换行均可），
//                              匹配 descriptionString
//   visual.hideLike    BOOL    隐藏点赞按钮（accessibilityLabel 匹配）
//   visual.hideComment BOOL    隐藏评论按钮
//   visual.hideShare   BOOL    隐藏分享按钮
//   visual.hideCollect BOOL    隐藏收藏按钮
//   visual.hideMusic   BOOL    隐藏音乐转盘（AWEMusicCoverButton）
//   visual.hideAvatar  BOOL    隐藏头像（AWEPlayInteractionAvatarView）
//   visual.hideFollow  BOOL    隐藏关注提示（AWEPlayInteractionFollowPromptView）
//   visual.alpha       Double  互动层界面透明度，0 / >=1 视为关（不透明），
//                              有效范围钳制到 [0.1, 1.0)
//   tool.progress      BOOL    进度条常显（AWEFeedProgressSlider）
//   tool.speed         Double  倍速滑杆值，0 / 越界视为关，1.0 为原速，
//                              有效范围 [0.1, 5.0]
//   tool.clearscreen   BOOL    两指双击清屏 / 恢复（互动层上）
//   tool.download      BOOL    三指单击弹出下载菜单（视频/封面/音乐分享）；
//                              下方导出函数也可由 core 菜单直接调用，不受此开关限制
//   tool.autoplay      BOOL    自动连播：播放结束自动切到下一条
//   tool.background    BOOL    后台播放（AVAudioSession Playback 类别）
//   tool.qualityHint   BOOL    最高画质提示（亦兼容 tool.highQuality）
//
// 私有类一律 NSClassFromString 查找，类不存在则跳过对应 hook，不崩溃。

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#ifdef __cplusplus
extern "C" {
#endif

/// 安装全部 hook。幂等：重复调用只生效一次。是否调用由 core 的授权逻辑决定。
void DYLitePlaybackInstall(void);

/// 下载当前视频（优先无水印 playAddr / 最高码率档）并保存到相册。
void DYLitePlaybackDownloadCurrentVideo(void);

/// 下载当前视频封面并保存到相册。
void DYLitePlaybackSaveCurrentCover(void);

/// 分享当前背景音乐（能取到音频地址则下载后分享文件，否则分享标题/链接文本）。
void DYLitePlaybackShareCurrentMusic(void);

/// 弹出下载菜单（视频 / 封面 / 音乐分享），供 core 菜单或三指单击调用。
void DYLitePlaybackShowDownloadMenu(void);

/// 滑杆改值后立即把 tool.speed 应用到当前播放器（播放中才生效，不会误启动暂停的视频）。
void DYLitePlaybackApplySpeed(void);

/// 立即按当前开关刷新互动层（透明度、按钮隐藏、进度条常显），供 core 改开关后调用。
void DYLitePlaybackRefreshVisuals(void);

/// 切换清屏状态（隐藏 / 恢复互动层子视图），供 core 菜单调用。
void DYLitePlaybackToggleClearScreen(void);

#ifdef __cplusplus
}
#endif
