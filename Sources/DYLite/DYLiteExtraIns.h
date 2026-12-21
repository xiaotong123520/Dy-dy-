// DYLiteExtraIns.h
// Module 9 gap-fill: Ins style zone + X style playback details.
//
// Clean-room note: written from scratch against the feature list in
// reverse/dyins/UI-TREE.md only (titles / groupings). No DYins code,
// assets or config keys are reused; every key below is DYLite's own.
//
// What DYLite already had before this module (coarse, single toggles):
//   visual.ins  profile stats glass bar + avatar gradient ring
//   visual.x    floating capsule behind the bottom tab bar
//   visual.glass / visual.glassLevel  one global liquid-glass level
// This module adds the missing per-item controls underneath those:
//   Ins: home top bar, playback top bar, like burst, repost effect,
//        repost count badge, independent avatar ring (style/width),
//        comment-area style, self/other profile style split,
//        comment & page liquid levels, settings hero text.
//   X:   bottom interaction liquid, icon style, custom SF-symbol icons,
//        action order / hide list, author-info hide level, audio-disc
//        position, verified-badge mode + custom symbol, avatar ring,
//        live-adjust values (capsule inset / icon scale / bottom offset).
//
// Deliberately NOT implemented: 神秘人/访客反查 (identifying anonymous
// viewers) and any built-in third-party parse service (e.g. TikHub).
// Nothing here makes network requests or reads account credentials.
//
// Every toggle defaults OFF. All keys use the "extra.ins." prefix:
//   extra.ins.homeTop        BOOL   Ins home top-channel glass pill
//   extra.ins.playbackTop    BOOL   Ins playback top gradient strip
//   extra.ins.likeFX         BOOL   double-tap heart burst overlay
//   extra.ins.repostFX       BOOL   tap share/repost -> arrows burst
//   extra.ins.repostCount    BOOL   badge mirroring visible share count
//   extra.ins.avatarRing     BOOL   avatar ring (independent of visual.ins)
//   extra.ins.ringStyle      double 0 gradient / 1 pink solid / 2 mono
//   extra.ins.ringWidth      double ring width pt, default 3 (1...6)
//   extra.ins.commentStyle   BOOL   rounded glass comment cells
//   extra.ins.profileSelf    BOOL   own-profile header gradient + grid radius
//   extra.ins.profileOther   BOOL   other-profile header gradient + grid radius
//   extra.ins.liquidComment  double 0 off / 1 standard / 2 clear (comment sheet)
//   extra.ins.liquidPage     double 0 off / 1 standard / 2 clear (presented page)
//   extra.ins.xBottomLiquid  double 0 off / 1 standard / 2 clear (X bottom row)
//   extra.ins.xIconStyle     double 0 default / 1 minimal tint / 2 accent tint
//   extra.ins.xCustomIcons   String "like=heart,comment=message,..." SF symbols
//   extra.ins.xActionOrder   String "like,comment,collect,share" bottom-row order
//   extra.ins.xActionHide    String comma list: like/comment/collect/share/music
//   extra.ins.xAuthorHide    double 0 show / 1 nickname / 2 +caption / 3 all info
//   extra.ins.xAudioPos      double 0 default / 1 near follow / 2 bottom-left / 3 hide
//   extra.ins.xVerified      double 0 default / 1 hide badge / 2 gold tint
//   extra.ins.xVerifiedSymbol String SF symbol replacing the verified badge
//   extra.ins.xAvatarRing    BOOL   Ins ring while X style is in use
//   extra.ins.xCapsuleInset  double X capsule horizontal inset, default 14
//   extra.ins.xIconScale     double X action icon scale, default 1 (0.7...1.4)
//   extra.ins.xBottomOffset  double X bottom row vertical offset pt, default 0
//   extra.ins.heroNickname   String settings hero nickname (panel preview)
//   extra.ins.heroDouyinID   String settings hero Douyin ID (panel preview)
//   extra.ins.heroBio        String settings hero bio (panel preview)
//
// Implementation limits (honest): host views are found by bounded scans
// using class-name / visible-text / geometry heuristics, like the other
// Extra modules. A view that cannot be identified is left untouched;
// originals are kept in associated objects and restored when a switch
// turns off. No method hooks are installed (the obvious hook points are
// already owned by DYLiteVisual/DYLitePlayback and DYLHook is first-wins).

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Install the scan/reconcile loop for whichever extra.ins.* switches are
/// on. Idempotent; re-reads config on every
/// DYLiteSettingsChangedNotification, so flipping a switch takes effect
/// without reinstalling. With everything off this installs no timer and
/// changes nothing. Safe to call from any thread. The caller (entry
/// module) registers this after authorization, like the other modules.
#ifdef __cplusplus
extern "C" void DYLiteExtraInsInstall(void);
#else
void DYLiteExtraInsInstall(void);
#endif

/// Present the Ins/X detail settings panel (switches, segmented modes,
/// text rows, hero preview). Explicit user action, so it works even
/// while every switch is still off -- that is how the user turns them on.
#ifdef __cplusplus
extern "C" void DYLiteExtraInsPresentPanel(void);
#else
void DYLiteExtraInsPresentPanel(void);
#endif

/// Force one scan/restore pass now. No-op before DYLiteExtraInsInstall.
#ifdef __cplusplus
extern "C" void DYLiteExtraInsRefresh(void);
#else
void DYLiteExtraInsRefresh(void);
#endif

NS_ASSUME_NONNULL_END
