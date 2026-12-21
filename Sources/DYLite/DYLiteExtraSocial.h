// DYLiteExtraSocial.h
// Module 2 supplement: comment / chat / social features that DYLiteSocial
// does not cover yet. Written from scratch against DYLiteCore only
// (DYLBool / DYLHook / DYLGet plus the string/double config accessors).
// Host classes are never linked: everything is found by scanning the
// visible view tree and reading model objects through DYLGet (KVC).
// When a host element or model cannot be identified the feature simply
// does nothing (or writes a local log line) -- it never fakes a host
// result such as a sent message, a mute, or a check-in.
//
// Every toggle defaults to OFF, including every automatic behaviour.
// All keys use the "extra.social." prefix:
//
// Comment
// extra.social.comment.expand auto-tap "展开" on long comments
// extra.social.comment.keywordFilter dim comments matching keywords
// extra.social.comment.keywords NSString, comma/newline separated
// extra.social.comment.textStyle custom comment font size / colour
// extra.social.comment.fontSize double, default 15 (10...24)
// extra.social.comment.textColor NSString hex, e.g. "#333333"
// extra.social.comment.sortList manual button: loaded comments
// sorted by like count (read-only)
// extra.social.comment.confirmLike confirm before comment like/dislike
// extra.social.comment.blueText manual "蓝字" wrap button for the
// comment input (never auto-sends)
// extra.social.comment.blueMark NSString pair, default ""
// extra.social.comment.ai manual AI draft button; result is
// inserted into the input, not sent
// extra.social.comment.aiEndpoint NSString, OpenAI-compatible base
// URL or full /chat/completions URL
// extra.social.comment.aiKey NSString, user's own API key
// extra.social.comment.aiModel NSString, model name
// extra.social.comment.aiPersona NSString, optional persona prompt
// extra.social.comment.draft keep an unsent comment draft
// extra.social.comment.visibility after posting, remind to check
// visibility manually (no verdict)
// Chat
// extra.social.chat.timeLabel precise time label on messages
// extra.social.chat.recallNotify toast when a new recalled-message
// archive entry appears (uses the
// existing chat.recallArchive data)
// extra.social.chat.recallArchiveUI button in chat to read that archive
// extra.social.chat.editHistory keep earlier versions of edited
// visible messages, locally
// extra.social.chat.retention archive visible message text
// locally (capped, newest first)
// extra.social.chat.bubbleColor tint message bubbles
// extra.social.chat.bubbleHex NSString hex, default "#DCEBFF"
// extra.social.chat.sparkRename rename the spark label locally
// extra.social.chat.sparkOldName NSString, default "火花"
// extra.social.chat.sparkNewName NSString, replacement text
// extra.social.chat.newGroupMute auto-enable mute switch when a
// join notice + mute switch are seen
// extra.social.chat.foldedNotify toast when "[有人@我]" appears
// extra.social.chat.hideCreateGroup hide "建群并发送" in share sheet
// Social / profile / fans
// extra.social.social.confirmFollow confirm before following
// extra.social.social.profilePrivacy block profile-visit record uploads
// (matching URL tasks are not resumed)
// extra.social.social.profileWorks open profile on the 作品 tab
// extra.social.social.profileCopy tap profile numbers to copy them
// extra.social.social.fansBadge badge with fan-club level found on
// screen (nothing shown if not found)
// extra.social.fans.checkin auto-tap a visible 签到 button once
// a day at/after the configured hour;
// otherwise only a reminder toast
// extra.social.fans.checkinHour double, default 9 (0...23)
// extra.social.fans.followClear enables the local follow-clear
// preview helper below (no host
// unfollow is performed here)
// extra.social.fans.followExclude NSString, mutual/special accounts
// to exclude, comma/newline separated
//
// Data keys written by this module (all extra.social.*):
// comment.draftText, comment.visibilityLog, chat.editHistoryData,
// chat.retentionData, fans.checkinLastDay, fans.followClearStatus,
// log (append-only local log, capped)
//
// Deliberately NOT implemented: 神秘人/访客反查 (identifying anonymous
// visitors), AI auto-posting, background fan-club check-in without a
// visible host button, and any server-side visibility verdict.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Install hooks and the scan timer. Idempotent; safe from any thread.
/// Hooks pass straight through while their toggle is off. The caller
/// (entry module) is responsible for invoking this after authorization,
/// exactly like DYLiteSocialInstall.
#ifdef __cplusplus
extern "C" void DYLiteExtraSocialInstall(void);
#else
void DYLiteExtraSocialInstall(void);
#endif

/// Local follow-clear preview: filters `candidates` against the
/// extra.social.fans.followExclude list and stores a JSON status in
/// extra.social.fans.followClearStatus. Returns the number that would
/// remain, or -1 while extra.social.fans.followClear is off. This only
/// plans; it never unfollows anyone.
#ifdef __cplusplus
extern "C" NSInteger DYLiteExtraSocialFollowClearPreview(NSArray<NSString *> *candidates);
#else
NSInteger DYLiteExtraSocialFollowClearPreview(NSArray<NSString *> *candidates);
#endif

NS_ASSUME_NONNULL_END
