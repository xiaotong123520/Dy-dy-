// DYLiteSettings.h
// DYLite settings UI: self-drawn "liquid glass" pages (gradient background,
// translucent blurred hero card, inset-grouped switch / slider / text rows).
// Pure UIKit, no host-private classes.

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface DYLiteSettingsViewController : UIViewController

/// Presents the settings page modally from the given view controller.
/// Pass nil to present from the current topmost view controller.
/// Presenting twice is a no-op while a settings page is already on screen.
+ (void)presentFromViewController:(UIViewController * _Nullable)presenter;

/// Convenience for +presentFromViewController:nil (gesture / floating
/// button entry points).
+ (void)present;

@end

NS_ASSUME_NONNULL_END
