// DYLiteXuuZChat.h
// Module 8 (XuuZ chat utilities), clean-room: written from scratch against
// the DYLiteCore API only. Only feature *names* were compared with the
// closed-source reference; no reference code was seen or copied.
//
// Everything defaults OFF under the "xuuz." prefix:
//   xuuz.chat.enabled        master switch for this module (default NO)
//   xuuz.chat.dice.face      last locally chosen dice face, 1-6 (string)
//   xuuz.chat.rps.choice     last locally chosen 猜拳 type (string)
//   xuuz.chat.card.title     quick-edit card title
//   xuuz.chat.card.subtitle  quick-edit card subtitle
//   xuuz.chat.card.link      quick-edit card link text
// Shared with the existing settings page (not owned by this module):
//   chat.sparkTargets        续火花名单, edited here as a quick entry;
//                            the actual auto-message switches/text live
//                            on the settings page (chat.autospark /
//                            chat.sparkText).
//
// Hard limits, by design:
//   * 骰子/猜拳 is a purely local selector: the user picks (or locally
//     randomises) a face/type and copies a plain-text line to the
//     pasteboard to paste and send manually. It never hooks, reads, or
//     alters the host's own dice / 猜拳 result -- that is the deliberate
//     difference from any "control the outcome" feature, and the panel
//     says so in plain words.
//   * 卡片 is likewise generated text copied to the pasteboard; no host
//     card message is forged or sent.
//   * 自动消息 here is only a quick config entry for the spark-target
//     list; nothing is sent automatically by this module.
// ARC required. No hooks at all.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Idempotent installer; safe to call more than once / off the main
/// thread. Installs no hooks and nothing visible: while
/// xuuz.chat.enabled is off (the default) this module is inert, and
/// flipping the switch only unlocks the panel actions below.
#ifdef __cplusplus
extern "C" void DYLiteXuuZChatInstall(void);
#else
void DYLiteXuuZChatInstall(void);
#endif

/// Present the chat-utilities panel （骰子/猜拳本地选择器 / 快速编辑卡片 /
/// 自动消息快速配置）. Explicit user action, so it opens even while the
/// master switch is still off -- that is how the user turns it on and
/// edits the stored config. The copy/generate actions themselves still
/// honour xuuz.chat.enabled.
#ifdef __cplusplus
extern "C" void DYLiteXuuZChatPresentPanel(void);
#else
void DYLiteXuuZChatPresentPanel(void);
#endif

NS_ASSUME_NONNULL_END
