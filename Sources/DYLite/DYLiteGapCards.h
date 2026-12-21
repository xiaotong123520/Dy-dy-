// DYLiteGapCards.h
// Agent 9/10 gap-fill: DYins 工具 / 卡片 / 音乐 / 消息装扮 vs DYLite.
//
// 对照方法: 只看 reverse/dyins/UI-TREE.md 的 04-Chat-IM(消息装扮部分) /
// 08-Music-Audio / 09-Cards-Widgets / 14-Diagnostics-Toolbox 及 DySkin
// Msg* 键, 与 DYLite 现有全部源码逐项比对。已覆盖的不重复做, 例如:
// 音乐搜索/收藏/最近/歌词/悬浮胶囊(DYLiteMusic)、背景音乐保存与自定义
// 解析(DYLiteDownload)、屏蔽灵动岛/NowPlaying(extra.media.hideNowPlaying)、
// 推荐音乐过滤(extra.dyyy.filter.*)、特殊卡片跳过(extra.killer.categorySkip)、
// 朋友推荐卡隐藏(extra.killer.friendRecommend)、缓存清理(extra.tool.cache /
// extra.media.cache*)、悬浮快捷按钮/三指双击面板(extra.tool.quick*)、
// 双击菜单(extra.dyyy.gesture.*)、气泡墙(visual.bubbleWall)、全局壁纸/
// 模糊/星光/分享码(DYLiteVisual)、消息页互动/日常行隐藏
// (extra.killer.messageClean, 只有隐藏一档)、聊天顶栏/输入精简
// (extra.killer.chatTopClean/chatInputClean)、气泡颜色
// (extra.social.chat.bubbleColor)。
//
// 缺失并在本模块补齐: 共 32 项 (全部默认关, 键前缀 gap.cards.):
//  卡片  1 消息看板卡片 board            2 倒计时件 piece.countdown(+Title/Date)
//        3 情侣天数件 piece.couple(+Names/Date)  4 每日一句件 piece.daily
//        5 天气件 piece.weather(+Text, 手填, 不联网不定位)
//        6 便签件 piece.note(+Text)      7 卡片工坊+方案分享码(导出/导入)
//        8 Bento 翻转 board.flip(+backText)
//        9 卡片材质 board.style/blur/tone (CardMat Mode/Blur/Tone)
//       10 消息列表独立卡片 railSeparate  11 频道卡片玻璃 channelCard(+Blur)
//       12 消息列表样式 listStyle (0经典/1分组卡片/2极简)
//  工具 13 工具箱列数 toolbox.cols       14 工具箱材质/外观 toolbox.material
//       15 工具箱图标光晕 toolbox.halo   16 工具箱自选/底栏 toolbox.selected/footer
//       17 触摸可视化 touchViz           18 触摸标记自定义 touchVizSymbol/Color
//       19 分区双击动作 zoneTap(+actions, 四角+中心五区)
//       20 字体外观 fontScale/fontName (标签字号缩放/指定字体名)
//  音乐 21 音频律动 musicViz(+style/pos; 装饰律动, 随 NowPlaying 播放状态
//          启停, 不是真实频谱采样)       22 音乐信息卡 musicCard(+music.alpha/scale)
//       23 音乐转盘 musicDisc(+pos)      24 本地变声 voice.enabled/pitch/rate/preset
//       25 已保存音频列表 voice.saved (录制/变声试听/分享, 用户手动发送)
//  消息 26 消息头卡 msgHeader(+title/icon)
//       27 消息/聊天分页面独立壁纸 msgWallpaper/chatWallpaper(+wallpaper.blur)
//       28 气泡圆角/重力 bubble.radius/bubble.gravity
//       29 聊天头像形状 avatarShape (0默认/1圆形/2圆角方/3方形)
//       30 分享卡片玻璃/圆角 shareCard.glass/shareCard.radius
//       31 消息页入口模式 entry.daily/interact/plus/search/sidebar/slot
//          (每项 0显示/1隐藏/2弱化; 对应 Message*Mode)
//       32 跑马灯 marquee(+text, 聊天页顶部滚动字幕)
//
// 明确不做: 神秘人/访客反查、TikHub 或任何第三方解析接口内置、
// 天气联网/定位、自动发送变声语音、改宿主未读状态。宿主元素一律
// 类名/可见文案启发式扫描, 识别不到静默跳过, 关时恢复原值; 不占用
// 常用 hook (DYLHook 首胜, 旧模块已占), 用有界扫描 + 窗口手势。
// 仅依赖 DYLiteCore API。ARC。

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 安装扫描/覆盖层/手势。幂等; 全关时不启动定时器、不改界面。
/// 由入口在授权后调用 (本模块不改其它文件, 注册留给主线)。
#ifdef __cplusplus
extern "C" void DYLiteGapCardsInstall(void);
#else
void DYLiteGapCardsInstall(void);
#endif

/// 打开本模块设置面板 (32 项分组开关/选择/文本/数值 + 动作入口)。
/// 显式用户动作, 全关时也可打开以便开启。
#ifdef __cplusplus
extern "C" void DYLiteGapCardsPresentPanel(void);
extern "C" void DYLiteGapCardsPresentCardStudio(void);
extern "C" void DYLiteGapCardsPresentToolbox(void);
extern "C" void DYLiteGapCardsPresentVoiceChanger(void);
/// 立即按当前开关刷新一次 (应用/恢复覆盖层与扫描效果)。
extern "C" void DYLiteGapCardsRefresh(void);
#else
void DYLiteGapCardsPresentPanel(void);
void DYLiteGapCardsPresentCardStudio(void);
void DYLiteGapCardsPresentToolbox(void);
void DYLiteGapCardsPresentVoiceChanger(void);
void DYLiteGapCardsRefresh(void);
#endif

NS_ASSUME_NONNULL_END
