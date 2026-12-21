// DYLiteGapSocial.h
// Gap-fill module (agent 2/10, comment / chat / privacy): features that
// DY778 offers but DYLite / DYLiteExtraSocial did not cover, or covered
// only as a switch with no usable entry point. Written from scratch
// against DYLiteCore only; no DY778 code was copied. Host classes are
// never linked: visible view tree + KVC model reads, fail-soft, and a
// local-only result is never presented as a host/server verdict.
//
// Every toggle defaults to OFF. All keys use the "gap.social." prefix:
//
// Comment
// gap.social.comment.sortModes multi-mode read-only sort of loaded
// comments (likes / newest / replies /
// author-first); host list untouched
// gap.social.comment.bluePresets blue-text preset patterns (all /
// first / last / first+last / alternate)
// applied manually, never auto-sent
// gap.social.comment.blueMark NSString mark pair, e.g. "「」"
// (first/last char); required for presets
// gap.social.comment.symbolPairs NSString, up to 8 mark pairs separated
// by ";" e.g. "「」;"; prefix conflicts
// are rejected with a toast
// gap.social.comment.toolbar hide / reorder comment keyboard
// toolbar entries by visible title
// gap.social.comment.toolbarHide NSString, comma/newline titles to hide
// gap.social.comment.toolbarOrder NSString, comma/newline desired order
// gap.social.comment.visibilityCheck
// after posting, scan the loaded comment
// list for the posted text and report
// found / not-in-loaded-list (explicitly
// NOT a shadow-ban verdict)
// gap.social.comment.aiKeyEntry secure in-comment entry for the AI key
// (writes extra.social.comment.aiKey,
// whose settings row is commented out)
// gap.social.comment.aiModels fetch the endpoint's model list and
// pick one (writes
// extra.social.comment.aiModel)
// Chat
// gap.social.chat.retentionScope per-conversation local retention of
// visible messages (text + media kind)
// gap.social.chat.retentionList NSString, conversation titles to keep;
// empty = every conversation
// gap.social.chat.archiveSearch search recall archive + retention and
// locate/highlight the original cell
// gap.social.chat.editNotify toast on a newly seen edited version
// plus a latest-vs-previous compare view
// gap.social.chat.sparkCustom local spark days / lit-state display
// gap.social.chat.sparkDays double, 1...99999, display only
// gap.social.chat.sparkState NSString: "lit" / "unlit" / "" (keep)
// gap.social.chat.timeStyle message time label with configurable
// format / position / colour
// gap.social.chat.timeFormat NSString, default "HH:mm:ss"
// gap.social.chat.timePosition NSString: left / right / below
// gap.social.chat.timeColor NSString hex, default "#8A8A8A"
// gap.social.chat.foldedOwner toast when a folded group shows a
// group-owner message marker
// Social / privacy
// gap.social.social.specialWatch snapshot visible profile fields for
// listed accounts; record changes locally
// gap.social.social.specialList NSString, nicknames to watch
// gap.social.social.confirmCollect
// confirm before collect / uncollect /
// unfollow / unlike taps
//
// Data keys written (all gap.social.*): chat.retentionData,
// chat.editData, comment.visibilityLog, social.profileSnapshots,
// social.profileTimeline, log. The AI key itself is never logged.
//
// NOT covered here (needs host-internal or other-module changes):
// per-conversation gating of the existing chat.antirecall hook, media
// preview of recalled attachments, sort-button icon appearance, AI
// media analysis / balance query, receipt-level visibility verdicts.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Install hooks and the scan timer. Idempotent; safe from any thread.
/// Hooks chain onto any previously installed implementation and pass
/// straight through while their toggle is off. The caller must invoke
/// this (e.g. DYLRegisterFeatureInstaller) — the Makefile wildcard
/// compiles the file, but nothing calls it automatically.
#ifdef __cplusplus
extern "C" void DYLiteGapSocialInstall(void);
#else
void DYLiteGapSocialInstall(void);
#endif

NS_ASSUME_NONNULL_END
