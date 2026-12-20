// DYLiteVisual.h
// Visual customization module: skin / liquid glass / Ins style / X style /
// orbit dock / message bubble wall. All features default OFF; install is a
// no-op unless at least one visual.* switch is enabled.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Install hooks for whichever visual.* switches are currently on.
/// Safe to call repeatedly; each hook is installed at most once.
#ifdef __cplusplus
extern "C" void DYLiteVisualInstall(void);
#else
void DYLiteVisualInstall(void);
#endif

/// Present the DySkin settings page (wallpaper picker, gradient/blur/stars,
/// appearance, glass level, share-code import/export) from the top VC.
#ifdef __cplusplus
extern "C" void DYLiteVisualPresentSkinSettings(void);
#else
void DYLiteVisualPresentSkinSettings(void);
#endif

/// Re-apply skin + appearance + glass to all windows (after config change).
#ifdef __cplusplus
extern "C" void DYLiteVisualRefresh(void);
#else
void DYLiteVisualRefresh(void);
#endif

/// Export current skin settings as a "DYLiteSkin1:<base64 JSON>" share code.
NSString *DYLiteVisualExportShareCode(void);

/// Import a share code produced by DYLiteVisualExportShareCode.
/// Returns NO and fills `error` (if non-NULL) on malformed input.
#ifdef __cplusplus
extern "C" BOOL DYLiteVisualImportShareCode(NSString *code, NSError *_Nullable *_Nullable error);
#else
BOOL DYLiteVisualImportShareCode(NSString *code, NSError *_Nullable *_Nullable error);
#endif

NS_ASSUME_NONNULL_END
