// DYLiteFixCopyDesc.h
// extra.dyyy.gesture.copyDesc — 长按文案复制文案.
//
// Scan-based, no method hooks at all (in particular no hook on common
// selectors such as layoutSubviews / didMoveToWindow / setText:).
// While the switch is on, a 1-second timer scans the visible UILabels
// of every window and attaches a long-press recognizer to labels that
// look like a video description / caption:
//   * class name (label or a near ancestor) contains
//     Desc / Caption / Title / Content / Aweme, or
//   * a multi-line label sitting in the lower half of the screen.
// Bio / introduction / signature labels are explicitly excluded so
// this never fights extra.dyyy.gesture.copyBio, as are nickname,
// music, count and comment labels. Long-press copies the label's
// current text to the pasteboard and shows a toast; the callback
// re-checks the switch (and re-validates the label) at press time,
// so turning the switch off takes effect immediately.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Install the copy-desc scan loop. Idempotent; safe to call from any
/// thread. With the switch off this installs no timer and touches no
/// views — it only listens for DYLiteSettingsChangedNotification so
/// flipping extra.dyyy.gesture.copyDesc on starts the 1s scan (and
/// flipping it off stops the scan and removes attached recognizers)
/// without reinstalling.
#ifdef __cplusplus
extern "C" void DYLiteFixCopyDescInstall(void);
#else
void DYLiteFixCopyDescInstall(void);
#endif

NS_ASSUME_NONNULL_END
