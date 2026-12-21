// DYLiteGapPlayback.h
// Gap-fill 1/10: playback purification / filtering.
// Clean-room: scope from DY778 feature list / setting key names only
// (MIT), minus what DYLite already ships (DYLitePlayback filter.* /
// tool.*, DYLiteExtraPlayback extra.play.*, DYLiteExtraDYYY filter.*,
// DYLiteExtraMedia/Visual audio/tab items). No DY778 code copied.
// All keys "gap.playback.", default OFF (BOOL NO / double 0).
//
// Gaps filled (existing DYLite behaviour in brackets):
//  defaultRateOn/defaultRate  video-only default rate 1-3x, long-press
//                             rate wins while held [tool.speed hits every
//                             AVPlayer incl. live/image and suppresses
//                             long-press; no enable switch]
//  autoMaster/autoRecommend/autoSearch/autoProfile/pauseAtEnd
//                             master gate, per-scope, pause mutually
//                             exclusive, comment sheet open => stay
//                             [no master, advances over open comments]
//  lowLikes/lowLikesMin       recommend-only, min up to 1e9
//                             [slider capped 10000, all scopes]
//  seenPerAccount/seenReset   seen-skip per account, recommend-only
//                             [one global list, all scopes]
//  pinchLockHold              scroll stays locked while zoomed, unlock
//                             on un-zoom/model change [unlocks at pinch end]
//  tagKeepExpand              only hashtag views lose interaction; caption
//                             expand/@ stay usable [whole caption disabled]
//  blockViewHistory/blockVisitor
//                             also upload/download/URL tasks
//                             [dataTaskWithRequest: only]
//  adChapterTyped             chapters flagged by type/isAd fields and
//                             sponsor titles [title contains ad-word only]
//  swipeOn/swipeTopMode/swipeBottomMode (0 off/1 tabs/2 profile)
//                             master switch, right-edge & control &
//                             image-note touches ignored [no master/guard]
//  fullscreenExtend           hide tab bar AND extend feed frame to
//                             bottom, restore on off [bar hidden only]
//  backgroundMixScoped        mix only foreground video/non-interactive
//                             live; restore in camera/edit/draft/call
//  boostScoped (percent)      volume boost with same scope guard
//  hideNowPlayingStrict       KVO-immediate clear [hook slot already taken
//                             by ExtraMedia; 0.7s poll left flicker]
//  pullRefreshOff             feed bounces+refreshControl off, recommend
//                             [refreshControl only; custom pull survives]
//  noAutoLiveStrict           disable auto-enter tip/countdown views only,
//                             card itself stays tappable
//  singleColumnForce          tap the single-column toggle once when a
//                             double-column entry is present
// State keys (module-written): gap.playback.seen.<accountHash>
// Note: do not enable together with the overlapping extra.play.* twin
// (tagNoJump/fullscreen/noAutoLive/lowLikes/seenFilter/autoNext*) —
// pick one implementation per feature. tool.speed, when set, rewrites
// every setRate: and therefore overrides defaultRateOn.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#ifdef __cplusplus
extern "C" {
#endif
void DYLiteGapPlaybackInstall(void);
void DYLiteGapPlaybackRefresh(void);
#ifdef __cplusplus
}
#endif
