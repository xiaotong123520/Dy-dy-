// DYLiteXuuZComment.h
// Module 6 (XuuZ comment colour), clean-room: written from scratch
// against the DYLiteCore API only. Only feature *names* were compared
// with the closed-source reference; no reference code was seen or
// copied. ARC required. Host classes are never linked or named: the
// comment input is found by scanning the visible view tree for a
// UITextView / UITextField, and anything unidentifiable is skipped.
//
// Relation to existing modules (not duplicated here):
//   * DYLiteExtraSocial already has a single-mark "蓝字" wrap button
//     (extra.social.comment.blueText / .blueMark) and comment text
//     colour (extra.social.comment.textColor).
//   * DYLiteGapSocial already has per-character blue patterns
//     (gap.social.comment.bluePresets / .blueMark / .symbolPairs).
//   This module only adds what those do not have: three *named* mark
//   pairs (link style / plain blue / AI style) applied to the current
//   selection or whole input from one panel, a live colour preview
//   panel, and a confirm-before-send reminder.
//
// Everything defaults OFF under the "xuuz." prefix:
//   xuuz.comment.enabled            master switch (default NO)
//   xuuz.comment.bluePresets        multi-type blue preset panel /
//                                   floating entry (default NO)
//   xuuz.comment.blueMarkLink       NSString mark pair, link style
//   xuuz.comment.blueMarkNormal     NSString mark pair, plain blue
//   xuuz.comment.blueMarkAI         NSString mark pair, AI style
//                                   Mark pair format: two characters
//                                   (first = open, last = close, e.g.
//                                   a bracket pair), or "open|close"
//                                   for multi-character marks. Empty
//                                   by default: no host trigger mark
//                                   is guessed, the user fills in the
//                                   pair that works for them.
//   xuuz.comment.colorPreview       live colour preview, incl. tinting
//                                   the current input locally
//                                   (default NO)
//   xuuz.comment.colorHex           NSString "#RRGGBB", last picked
//                                   preview colour
//   xuuz.comment.confirmBeforeSend  confirm reminder before a
//                                   recognised send tap (default NO)
//
// Hard limits, by design:
//   * Wrapping is manual only: it edits the text currently in the
//     input (selection if any, otherwise the whole text) and never
//     sends, submits, or taps anything. If no input is found the
//     user gets a toast and nothing changes.
//   * Colour is a local preview only. Picking a colour stores
//     xuuz.comment.colorHex and recolours the preview label (and,
//     while colorPreview is on, the input's own text colour). It
//     does not change the sent content and does not claim the other
//     side will see that colour.
//   * Confirm-before-send only intercepts a tap whose visible label
//     is a send word AND a non-empty text input is on screen; every
//     other tap passes straight through. Confirming replays the
//     original tap exactly once; cancelling swallows it.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Idempotent installer; safe to call more than once / off the main
/// thread. Chains onto UIControl sendAction:to:forEvent: (so other
/// modules' hooks keep working in either install order) and observes
/// the keyboard for the floating panel entry. While
/// xuuz.comment.enabled is off (the default) every hook passes
/// straight through and nothing is shown.
#ifdef __cplusplus
extern "C" void DYLiteXuuZCommentInstall(void);
#else
void DYLiteXuuZCommentInstall(void);
#endif

/// Present the comment-colour panel （多类型蓝字预设 / 字体颜色实时预览 /
/// 发送前确认提醒开关）. Explicit user action, so it opens even while
/// the master switch is still off -- that is how the user turns the
/// module on and edits the stored mark pairs / colour. The wrap,
/// input-tint and confirm actions themselves honour the switches.
#ifdef __cplusplus
extern "C" void DYLiteXuuZCommentPresentPanel(void);
#else
void DYLiteXuuZCommentPresentPanel(void);
#endif

NS_ASSUME_NONNULL_END
