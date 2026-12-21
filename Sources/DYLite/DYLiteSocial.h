// DYLiteSocial.h
// Social / interaction module for DYLite.
//
// Plain Objective-C (ARC), no Substrate. All private host classes are
// resolved at runtime with NSClassFromString / class-list scans and KVC;
// when a class or selector cannot be found the feature silently skips
// (and, where relevant, only writes a local log line -- it never fakes
// a successful host action).
//
// Every feature is OFF by default. Toggle keys (BOOL, default NO):
//   comment.copy    long-press a comment cell to copy its text
//   comment.time    show the comment's precise createTime in the cell
//   comment.sort    highlight the host's comment-sort entry as a hint
//   comment.blur    frosted-glass layer behind comment cells
//   chat.antirecall block recall setters, archive recalled messages
//   chat.autospark  periodic "spark" message to configured targets
//   live.bag        alert when a lucky-bag / red-packet appears live
//   live.sleep      pause the player after a configured delay
//   fans.special    poll a local special-follow list for coming online
//   batch.clear     planned, cancellable batch clearing via host service
//
// Extra config keys:
//   comment.timeFormat   NSString, default "yyyy-MM-dd HH:mm:ss"
//   comment.blurAlpha    double,   default 0.85 (clamped 0.1...1.0)
//   chat.recallArchive   NSString, JSON array written by this module
//                        (newest first, capped at 500) for the settings
//                        page to read through the core config accessors
//   chat.sparkTargets    NSString, comma / newline separated targets
//   chat.sparkText       NSString, default "续火花"
//   chat.sparkLastRun    NSString, epoch seconds of the last patrol
//   chat.sparkLog        NSString, append-only local log (capped)
//   live.sleepMinutes    double,   minutes until the player is paused
//   fans.specialList     NSString, comma / newline separated accounts
//                        (fans.specialTargets is read as a fallback)
//   batch.clearItems     NSString, comma / newline separated item ids
//   batch.clearType      NSString, default "history"
//   batch.clearInterval  double,   seconds between actions, min 1
//   batch.clearLimit     double,   max actions per run, 0 = no limit
//   batch.clearStatus    NSString, JSON status written by this module
//   batch.clearLog       NSString, append-only local log (capped)
//
// Depends on DYLiteCore.h for config storage and the runtime hook helper:
//   BOOL DYLBool(NSString *, BOOL);
//   double DYLDouble(NSString *, double);
//   NSString *DYLString(NSString *);
//   void DYLSetString(NSString *, NSString *);
//   BOOL DYLHook(Class, SEL, IMP, IMP *);
//   id DYLGet(id, NSString *);
//   UIViewController *DYLTopVC(void);

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Install hooks and start the config watcher. Idempotent.
/// Safe to call from any thread; UI/timer work is moved to the main queue.
/// Hooks are installed regardless of the toggles, but every hook checks
/// its toggle first and passes straight through while the feature is off.
#ifdef __cplusplus
extern "C" void DYLiteSocialInstall(void);
#else
void DYLiteSocialInstall(void);
#endif

/// Re-read config now: start/stop patrol timers, (re)schedule the live
/// sleep timer, rescan for newly loaded message model classes.
/// Called automatically every 15 seconds after install; the settings
/// page may call it right after flipping a toggle for instant effect.
#ifdef __cplusplus
extern "C" void DYLiteSocialRefreshConfig(void);
#else
void DYLiteSocialRefreshConfig(void);
#endif

/// Parsed chat.recallArchive (newest first). Each entry is a dictionary
/// with string values: time, epoch, class, text, sender, conversationId,
/// messageId, createTime, via. Empty array when nothing is archived.
NSArray<NSDictionary<NSString *, NSString *> *> *DYLiteSocialRecallArchive(void);

/// Run one spark patrol immediately (still honours the toggle, the
/// 08:00-23:00 window and the target list). Normally driven by the
/// 30-minute patrol; exposed for a "check now" button in settings.
#ifdef __cplusplus
extern "C" void DYLiteSocialSparkCheckNow(void);
#else
void DYLiteSocialSparkCheckNow(void);
#endif

/// Poll the special-follow list once immediately (honours the toggle).
/// Normally driven by the 60-second poll.
#ifdef __cplusplus
extern "C" void DYLiteSocialFansCheckNow(void);
#else
void DYLiteSocialFansCheckNow(void);
#endif

/// Restart the live sleep countdown from live.sleepMinutes.
/// Call this when the minutes slider changes so the new value applies
/// from now instead of from the previous schedule.
#ifdef __cplusplus
extern "C" void DYLiteSocialLiveSleepRestart(void);
#else
void DYLiteSocialLiveSleepRestart(void);
#endif

/// Batch-clear preview: number of items that would be acted on.
/// Counts batch.clearItems when configured, otherwise asks a probed
/// host service for a count. Returns -1 when the count is unknown
/// (no items configured and no host count selector found).
/// Also stores the result in batch.clearPreviewCount for settings UI.
/// Call on the main thread, and show the result to the user for
/// confirmation before calling DYLiteSocialBatchClearStart().
#ifdef __cplusplus
extern "C" NSInteger DYLiteSocialBatchClearPreviewCount(void);
#else
NSInteger DYLiteSocialBatchClearPreviewCount(void);
#endif

/// Start the batch-clear plan. Returns NO (and only logs) when the
/// batch.clear toggle is off, a run is already in progress, or no host
/// clearing service could be found -- it never pretends to have cleared
/// anything. Actions run one per batch.clearInterval seconds (>= 1).
#ifdef __cplusplus
extern "C" BOOL DYLiteSocialBatchClearStart(void);
#else
BOOL DYLiteSocialBatchClearStart(void);
#endif

/// Cancel a running batch-clear plan. No-op when nothing is running.
#ifdef __cplusplus
extern "C" void DYLiteSocialBatchClearCancel(void);
#else
void DYLiteSocialBatchClearCancel(void);
#endif

/// Current batch-clear status: running / done / failed / total /
/// totalKnown / cancelled / type / lastMessage.
NSDictionary<NSString *, id> *DYLiteSocialBatchClearStatus(void);

NS_ASSUME_NONNULL_END
