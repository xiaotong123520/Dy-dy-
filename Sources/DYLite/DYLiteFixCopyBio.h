// DYLiteFixCopyBio.h
// extra.dyyy.gesture.copyBio — 长按简介复制简介.
// While the switch is on, a 1s scan of the visible windows tags likely
// profile-bio UILabel/UITextView with a long-press recognizer; a long
// press copies the (current) text to the pasteboard and toasts.
// Scan-based only: no hook on UIView/UILabel or any other selector
// already owned by another DYLite module. ARC.
#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif
/// Idempotent installer; safe to call more than once / off the main thread.
/// Does nothing visible while the switch is off (no timer runs then).
void DYLiteFixCopyBioInstall(void);
#ifdef __cplusplus
}
#endif
