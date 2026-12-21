// DYLiteXuuZVoice.h
// Module 3 (XuuZ feature-name parity, clean-room): text-to-speech +
// phrase pack ("语音包"), written from scratch against DYLiteCore only.
// Only the feature *names* were compared; no XuuZ code was seen or copied.
// Speech is AVSpeechSynthesizer (AVFoundation already linked); phrases
// below are original generic lines written for this module.
//
// Everything defaults OFF; all keys are prefixed "xuuz.voice.":
//   xuuz.voice.random          BOOL  periodic random phrase (built-in +
//                                    custom pool, never twice in a row)
//   xuuz.voice.randomInterval  double seconds between random phrases
//                                    (default 60, clamped 15..3600)
//   xuuz.voice.liveDanmaku     BOOL  live-room voice danmaku: scans the
//                                    view tree for danmaku / live-chat
//                                    label text and reads NEW lines aloud
//   xuuz.voice.liveInterval    double min seconds between danmaku reads
//                                    (default 4, clamped 2..30)
//   xuuz.voice.rate            double speech rate (default 0.5,
//                                    clamped 0.30..0.70)
//   xuuz.voice.pitch           double pitch multiplier (default 1.0,
//                                    clamped 0.5..2.0)
//   xuuz.voice.volume          double volume (default 1.0, 0.1..1.0)
//   xuuz.voice.customPhrases   string custom phrase pack, one per line
//   xuuz.voice.lastText        string last panel input (restored on open)
//
// Live danmaku behaviour, by design:
//   * The first scan after entering a live room only records a baseline
//     (nothing is read), so enabling it never reads the backlog.
//   * Identical lines are de-duplicated (bounded seen-set), system lines
//     (join / follow / gift notices) are filtered, the "昵称：" prefix is
//     stripped, at most one line is queued per scan and only if the
//     minimum interval has elapsed; the pending queue is capped, so a
//     busy room can never build up a minutes-long backlog.
//   * Read-only view-tree scan: nothing is sent, posted, or tapped.

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Install the speech engine + timers for whichever xuuz.voice.* switches
/// are on. Idempotent; re-reads config on every
/// DYLiteSettingsChangedNotification, so flipping a switch takes effect
/// without reinstalling. With every switch off this installs no timers
/// and scans nothing. Safe to call from any thread.
#ifdef __cplusplus
extern "C" void DYLiteXuuZVoiceInstall(void);
#else
void DYLiteXuuZVoiceInstall(void);
#endif

/// Present the voice panel: text input + speak/stop, rate/pitch/volume
/// sliders, random + live-danmaku switches, built-in phrase pack
/// (tap to read) and custom phrases (add / swipe-delete, persisted).
/// Explicit user action, so it works while every switch is still off --
/// that is how the user turns them on. Panel speak / phrase taps are
/// explicit taps and read immediately; only the *automatic* behaviours
/// (periodic random, live danmaku) honour their switches.
#ifdef __cplusplus
extern "C" void DYLiteXuuZVoicePresentPanel(void);
#else
void DYLiteXuuZVoicePresentPanel(void);
#endif

NS_ASSUME_NONNULL_END
