// DYLiteXuuZPlayback.h
// XuuZ 对照模块 7/10：播放 / 页面拦截（clean-room）。
//
// XuuZ 为闭源插件，本模块只对照其功能名称与用户可见行为自写实现，
// 不复制任何 XuuZ 代码。全部开关以 xuuz.play. 为前缀，经
// DYLiteCore.h 的 DYLBool 读取，默认全部关闭（缺省 NO）。
//
// 实现方式：纯周期扫描（任一开关开启时 0.5s 一次，全关即停表），
// 不 hook 任何 selector，因此与 DYLitePlayback / DYLiteExtraPlayback /
// DYLiteGapPlayback 已占用的入口互不冲突，install 顺序无关。
// 扫描式隐藏可恢复：只动本模块标记过的视图，记录其原始 hidden /
// userInteractionEnabled；开关关闭、离开对应页面或特征消失后，
// 下一次扫描即恢复原状，不误伤宿主自己隐藏的视图。
// 私有类一律类名 / 文案启发式匹配，找不到就跳过，不崩溃，
// 也不假装功能已生效。
//
// 键名与功能对照：
//   xuuz.play.noAutoLive     禁止自动进直播间提示拦截：扫描到直播卡
//                            自动跳转特征（即将/自动进入直播文案、
//                            AutoEnter/LiveEnterTip 类倒计时提示）时
//                            隐藏该提示并禁用其内「进入直播」入口按钮，
//                            轻量 toast 提醒一次（同提示不重复弹，
//                            20s 冷却）。直播卡本身不隐藏、不禁用，
//                            手动点击仍可进房。
//   xuuz.play.noProfileShop  禁止进资料页自动橱窗：仅在资料页上下文
//                            （Profile/UserPage 等 VC）扫描，隐藏
//                            「橱窗」tab / 入口按钮（含其高亮容器）。
//                            只隐藏入口，不代点切回「作品」tab——
//                            若宿主已自动切到橱窗页，需手动切回。
//   xuuz.play.hideLiveClose  隐藏直播间右上关闭按钮：仅直播间上下文
//                            （LiveRoom/LiveAudience 等 VC，非主播端），
//                            匹配右上小尺寸且带 Close/Exit/关闭信号的
//                            按钮。退出直播间改用手势/返回。
//   xuuz.play.hideClearExit  隐藏清屏时退出清屏按钮：匹配「退出清屏」
//                            文案或 ClearScreen/CleanScreen 类退出
//                            按钮并隐藏。退出清屏改用宿主原手势
//                            （再次长按/点按）。
//   xuuz.play.hqSaveHint     保存视频更高画质提示：扫描到保存/下载/
//                            画质选择界面（保存视频、保存到相册、
//                            选择画质、原画等）出现时 toast 提醒
//                            选最高画质。同界面只提醒一次（界面消失
//                            后重置，15s 冷却）。仅提示，不代点、
//                            不改画质、不拦截下载。
//
// toast 说明：不用 Core 的 DYLToast（模态 UIAlertController，会打断
// 播放/保存面板），改用本模块自有非交互浮层，2.2s 自动消失。
//
// 重叠提醒：noAutoLive 与 extra.play.noAutoLive /
// gap.playback.noAutoLiveStrict / extra.play.hideLiveEnter 作用于同一
// 提示视图，同一功能只开一个实现，避免互相恢复对方的隐藏。

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#ifdef __cplusplus
extern "C" {
#endif

/// 安装本模块：注册设置变更通知，并按当前开关决定是否启动扫描。
/// 幂等：重复调用只真正安装一次。是否调用由 core 授权决定。
/// 改开关经 DYLiteSettingsChangedNotification 即时生效（启停扫描、
/// 恢复已隐藏视图），无需重新 install。
void DYLiteXuuZPlaybackInstall(void);

#ifdef __cplusplus
}
#endif
