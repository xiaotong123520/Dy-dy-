// DYLiteXuuZEntry.h
// Module 1 (XuuZ entry gestures), clean-room: written from scratch against
// the DYLiteCore API only. Only feature *names* were compared with the
// closed-source reference's public changelog; no reference code was seen
// or copied.
//
// Everything defaults OFF under the "xuuz.entry." prefix:
//   xuuz.entry.longPressVideo     long-press the video area -> settings
//   xuuz.entry.chatPlus           long-press "+" on a chat page -> quick
//                                 panel (open settings / text-to-speech
//                                 placeholder entry)
//   xuuz.entry.longPressMessageTab long-press bottom "消息" tab ->
//                                 keyword-reply config panel (placeholder)
//   xuuz.entry.longPressMeTab     long-press bottom "我" tab -> settings
//
// Implementation is scan-based only: a periodic walk of the key window's
// view tree attaches marked UILongPressGestureRecognizers (gesture.name =
// the config key) to candidate views. No host selector is hooked, so this
// module cannot collide with other modules' hooks. Turning a switch off
// removes its gestures on the next refresh and the handler also re-checks
// the switch at fire time. ARC required.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Idempotent installer; safe to call more than once / off the main
/// thread. While every xuuz.entry.* switch is off (the default) nothing
/// is attached and no timer runs. Re-reads config on every
/// DYLiteSettingsChangedNotification, so flipping a switch takes effect
/// without reinstalling.
#ifdef __cplusplus
extern "C" void DYLiteXuuZEntryInstall(void);
#else
void DYLiteXuuZEntryInstall(void);
#endif

NS_ASSUME_NONNULL_END
