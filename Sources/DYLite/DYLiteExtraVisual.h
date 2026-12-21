// DYLiteExtraVisual.h
// Module 5 (visual / skin / homepage) gap-fill, written from scratch
// against the DYLiteCore API only. Feature scope was chosen by comparing
// feature *lists* (DY778 file names / settings rows, MIT) with what
// DYLite already ships in DYLiteVisual.m (DySkin wallpaper/gradient/blur/
// stars, liquid glass, Ins data-bar + avatar ring, X capsule, orbit dock,
// message bubble wall, light/dark appearance, skin share code) and
// DYLitePlayback.m (hide like/comment/share/collect/music/avatar/follow,
// interaction-layer alpha). No DY778 code was copied.
//
// What this module adds (everything defaults OFF, keys prefixed
// "extra.visual."):
//   extra.visual.tabBarStyle       double 0 default / 1 transparent /
//                                  2 frosted bottom-bar background.
//                                  Skipped while visual.glass / visual.x
//                                  is on (DYLiteVisual owns the bar then).
//   extra.visual.tabLabelsHide     hide bottom-bar text (still tappable)
//   extra.visual.tabLabelsRename   "首页=主页,消息=私信" per-item rename
//   extra.visual.tabBadgesHide     hide bottom-bar red dots / count badges
//                                  (view only; unread state untouched)
//   extra.visual.accent            apply a global accent (tint) colour
//   extra.visual.accentColor       "#RRGGBB" used when accent is on
//   extra.visual.profileDefaultWorks
//                                  entering a profile page taps its 作品
//                                  tab once (per page instance)
//   extra.visual.quietShare        hide the share panel's 建群并发送 entry
//   extra.visual.scaleNickname     double, 1.0 = off (0.5...2.0)
//   extra.visual.scaleCaption      double, 1.0 = off
//   extra.visual.scaleRight        double, 1.0 = off (right button column)
//
// Implementation notes / hard limits:
//   * No new method hooks: DYLiteVisual already hooks
//     UIViewController.viewWillAppear:, UITabBar/UINavigationBar/
//     UIImageView.layoutSubviews and DYLiteLive hooks UILabel.setText:,
//     UIView.didMoveToWindow, UIViewController.viewDidAppear: -- and
//     DYLHook makes a second hook of the same class/selector a no-op.
//     This module therefore works by bounded view-tree scans driven by
//     DYLiteSettingsChangedNotification + a 1.2s timer that only runs
//     while at least one extra.visual.* switch is on.
//   * Host views are found heuristically (class-name contains TabBar /
//     Badge, label text, on-screen geometry), never by private API.
//     Every change stores the original value in an associated object
//     and is restored when its switch turns off.
//   * Not covered here (other modules / needs host data hooks):
//     comment colour & sort-button artwork, message bubble colours,
//     fans level-badge styling, live-room appearance, toast category
//     preferences, profile visit/view upload blocking, display-stats
//     counting, share-avatar saving.

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Start scanning/applying for whichever extra.visual.* switches are on.
/// Idempotent; re-reads config on every DYLiteSettingsChangedNotification,
/// so flipping a switch takes effect without reinstalling. With every
/// switch off this installs no timer and changes nothing. Safe to call
/// from any thread.
#ifdef __cplusplus
extern "C" void DYLiteExtraVisualInstall(void);
#else
void DYLiteExtraVisualInstall(void);
#endif

/// Present the extra-visual settings panel (toggles + style/rename/
/// accent/scale controls). Explicit user action, so it works even while
/// every switch is still off -- that is how the user turns them on.
#ifdef __cplusplus
extern "C" void DYLiteExtraVisualPresentPanel(void);
#else
void DYLiteExtraVisualPresentPanel(void);
#endif

/// Force one scan/apply pass now (also restores everything whose switch
/// is off). No-op before DYLiteExtraVisualInstall.
#ifdef __cplusplus
extern "C" void DYLiteExtraVisualRefresh(void);
#else
void DYLiteExtraVisualRefresh(void);
#endif

NS_ASSUME_NONNULL_END
