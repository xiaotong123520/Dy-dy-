// DYLiteGapVisual.h
// Gap-fill 8/10: visual / skin / Ins / X / orbit fine-grained items.
//
// Clean-room note: scope chosen only from the feature *list* in
// reverse/dyins/UI-TREE.md (titles/groupings, sections 01-Skin-DySkin and
// the visual rows of 02-Playback-Feed) minus what DYLite already ships:
//   DYLiteVisual      visual.skin/glass/ins/x/orbit/bubbleWall coarse
//                     toggles, wallpaper gradient/blur/stars, appearance,
//                     glass level, skin share code
//   DYLiteExtraVisual tab-bar style/labels/badges, accent, scales
//   DYLiteExtraIns    Ins home/playback top, like/repost FX, avatar ring,
//                     comment style, profile split, liquid comment/page,
//                     X bottom liquid/icons/order/hide/author/audio/
//                     verified/live-adjust, settings hero text
//   DYLiteExtraKiller glass surfaces, plus style, top-bar alpha, danmaku
//                     colour, publish info, progress offset/time, etc.
// No DYins code, assets or config keys are reused; keys are DYLite's own.
//
// Everything defaults OFF. All keys use the "gap.visual." prefix:
//  DySkin fine grain
//   separateWallpaper BOOL   per-page tinted wallpaper wash (hue by page)
//   wallpaperBlur     double wash blur strength 0...1 (default 0.22)
//   commentWallpaper  BOOL   tinted wash behind comment sheet
//   commentBlur       double comment wash strength 0...1 (default 0)
//   msgListStyle      double 0 default / 1 rounded cards / 2 compact rows
//   msgHeaderMode     double 0 show / 1 compact / 2 hide message top card
//   chatBubbleStyle   double 0 default / 1 large radius / 2 pill bubbles
//   dockIconPreset    double 0 default / 1 line tint / 2 solid tint /
//                            3 rounded backdrop / 4 capsule backdrop
//   dockCustomIcons   String "home=house,msg=message,..." SF symbols
//   dockScale         double bottom-bar scale 0.7...1.25 (1 = off)
//   dockLength        double bottom-bar horizontal inset pt (0 = off)
//   dockMarquee       BOOL   bottom-bar labels scroll (marquee)
//   dockAutoCollapse  BOOL   bottom bar shrinks after idle seconds
//   dockCollapseSec   double idle seconds before collapse (default 8)
//   dockGlow          BOOL   glow shadow under bottom bar
//   fabButton         BOOL   independent floating button (tap: scroll top)
//   fabSide           double 0 right / 1 left
//   homeRail          BOOL   glass capsule behind right action column
//   homeRailOffsetY   double rail vertical offset pt
//   homeRailAlpha     double rail backdrop alpha 0...1 (default 0.35)
//   channelPill       BOOL   frosted pill behind top channel row
//   featherMist       BOOL   soft gradient mist at top/bottom edges
//  Liquid Glass per-surface
//   liquidSurfaces    double 0 off / 1 standard / 2 clear; applies to
//                            nav bar, bottom input, share panel, toast
//  Orbit （环绕收纳）
//   orbitArc          BOOL   arc button; tap fans out 4 shortcut buttons
//   orbitGlowHex      String "#RRGGBB" arc glow colour
//   orbitIdleHover    BOOL   arc button gently bobs while idle
//   orbitPressDim     BOOL   long-press arc button dims background
//   orbitLinkDim      String comma list of areas dimmed with orbit on:
//                            bottomTab,topBar,progress,leftInfo,statusBar
//  Ins / style fine grain
//   insLogoText       String replaces top-left home title text
//   insTagColorHex    String "#RRGGBB" tint for top channel tags
//   insFeedChip       BOOL   date/city chip over playback info area
//   insFeedCity       String city text shown in the chip
//   rightStackAlpha   double right column alpha (1 = off)
//   rightStackOffsetX double right column x offset pt
//   rightStackOffsetY double right column y offset pt
//   rightStackScale   double right column scale (1 = off)
//   interactionAlpha  double right-column icon alpha (1 = off)
//   descAlpha         double caption/description alpha (1 = off)
//   nicknameColorHex  String "#RRGGBB" nickname colour (empty = off)
//   captionColorHex   String "#RRGGBB" caption colour (empty = off)
//   progressStyle     double 0 default / 1 thin / 2 glow / 3 hidden
//   topBarAlpha       double top channel bar alpha (1 = off)
//   tabHaptic         BOOL   haptic tick when selected tab changes
//   toastCenter       BOOL   move toast-like banners toward screen centre
//   numberUnitStyle   double 0 default / 1 万->w 千->k / 2 strip unit
//   startupTab        double -1 off / 0...4 select tab once after install
//
// Honest limits: host views are found by bounded scans (class-name /
// visible-text / geometry heuristics) like the other Extra modules; no
// method hooks are installed (hook points are owned by DYLiteVisual /
// DYLitePlayback and DYLHook is first-wins). Unidentified views are left
// untouched; originals are kept in associated objects and restored when
// a switch turns off. Editor-style DYins items (card workshop, drag
// reorder UI, pet/galaxy orbit artwork, per-slot icon picker UI) are
// represented only by the config values above, not visual editors.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Start the scan/reconcile loop for whichever gap.visual.* switches are
/// on. Idempotent; re-reads config on DYLiteSettingsChangedNotification.
/// With everything off this installs no timer and changes nothing.
/// NOTE: the entry module must register this installer (not done here,
/// per task scope); the Makefile wildcard already picks up the .m file.
#ifdef __cplusplus
extern "C" void DYLiteGapVisualInstall(void);
#else
void DYLiteGapVisualInstall(void);
#endif

/// Present the gap-visual settings panel. Explicit user action, so it
/// works even while every switch is off.
#ifdef __cplusplus
extern "C" void DYLiteGapVisualPresentPanel(void);
#else
void DYLiteGapVisualPresentPanel(void);
#endif

/// Force one scan/restore pass now. No-op before install.
#ifdef __cplusplus
extern "C" void DYLiteGapVisualRefresh(void);
#else
void DYLiteGapVisualRefresh(void);
#endif

NS_ASSUME_NONNULL_END
