// DYLiteSettings.h
// DYLite settings UI: cream liquid-glass pages in a conventional
// inset-grouped settings structure (opaque navigation bar, identity/auth
// header card, category sections, group subpages of switch / slider / text
// rows in joined glass cards). Pure UIKit, no host-private classes.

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
