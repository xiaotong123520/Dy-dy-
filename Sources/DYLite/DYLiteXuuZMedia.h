// DYLiteXuuZMedia.h
// Module 9 (XuuZ media batch), clean-room: written from scratch against
// the DYLiteCore API only. Only feature *names* were compared with the
// closed-source reference; no reference code was seen or copied.
//
// What this module adds (single image / video download already exists in
// DYLiteDownload and is not repeated here):
//   1. 一键下载全部图片面板: scan the current page's UIImageViews for
//      large, on-screen images, de-duplicate them, let the user tick a
//      subset, and batch-save the selection to the photo album (Photos)
//      with permission handling and progress.
//   2. 图片 / 实况保存失败重试队列: every failed save is recorded
//      locally (manifest + the image file, or the image+paired-video
//      pair for a Live Photo) and can be retried from the panel, one by
//      one or all at once, across app restarts.
//   3. 保存后校验: after each album write the created asset is fetched
//      back by its local identifier and checked (exists, dimensions,
//      Live subtype for pairs); the final toast reports saved /
//      verified / unverified / failed counts separately.
//
// Everything defaults OFF under the "xuuz." prefix:
//   xuuz.media.batchImages   master switch for this module (default NO)
//
// Honest limits, by design:
//   * The scan sees only images the host has already loaded into
//     UIImageViews on the current page, at the resolution the host
//     loaded them. It does not fetch originals over the network and
//     does not guess private model fields beyond a bounded probe for a
//     paired Live Photo video file next to an image view.
//   * Ephemeral / view-once ("仅看一次") media is deliberately NOT
//     handled: nothing here intercepts, caches, or downloads media the
//     sender marked as view-once. Only ordinary, already-displayed
//     large images in the normal view hierarchy are scanned.
//   * A save that Photos accepts but that cannot be fetched back for
//     verification (e.g. limited album access) is reported as
//     "已保存、未校验" and is NOT queued for retry, so retrying can
//     never silently create duplicates of an already-saved image.
// ARC required. No hooks at all; the Makefile wildcard picks up the .m,
// and Photos is already in DYLite_FRAMEWORKS.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Idempotent installer; safe to call more than once / off the main
/// thread. Installs no hooks, timers, or anything visible: while
/// xuuz.media.batchImages is off (the default) this module is inert
/// apart from listening for the switch to be turned on, at which point
/// the local failure queue is validated (records whose files vanished
/// are dropped). The entry module must register this installer.
#ifdef __cplusplus
extern "C" void DYLiteXuuZMediaInstall(void);
#else
void DYLiteXuuZMediaInstall(void);
#endif

/// Present the media-batch panel （一键下载全部图片 / 失败重试队列）.
/// The current page is scanned before the panel covers it. Explicit
/// user action, so it opens even while the master switch is still off
/// -- that is how the user turns it on; the scan/save/retry actions
/// themselves still honour xuuz.media.batchImages.
#ifdef __cplusplus
extern "C" void DYLiteXuuZMediaPresentPanel(void);
#else
void DYLiteXuuZMediaPresentPanel(void);
#endif

NS_ASSUME_NONNULL_END
