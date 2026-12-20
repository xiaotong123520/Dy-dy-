// DYLiteVisual.h
// Visual customization module: skin / liquid glass / Ins style / X style /
// orbit dock / message bubble wall. All features default OFF; install is a
// no-op unless at least one visual.* switch is enabled.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Install hooks for whichever visual.* switches are currently on.
/// Safe to call repeatedly; each hook is installed at most once.
void DYLiteVisualInstall(void);

/// Present the DySkin settings page (wallpaper picker, gradient/blur/stars,
/// appearance, glass level, share-code import/export) from the top VC.
void DYLiteVisualPresentSkinSettings(void);

/// Re-apply skin + appearance + glass to all windows (after config change).
void DYLiteVisualRefresh(void);

/// Export current skin settings as a "DYLiteSkin1:<base64 JSON>" share code.
NSString *DYLiteVisualExportShareCode(void);

/// Import a share code produced by DYLiteVisualExportShareCode.
/// Returns NO and fills `error` (if non-NULL) on malformed input.
BOOL DYLiteVisualImportShareCode(NSString *code, NSError *_Nullable *_Nullable error);

NS_ASSUME_NONNULL_END
