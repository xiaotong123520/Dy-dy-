#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// DYNext own implementations for features not covered by the DY778/DYYY
/// ports (clean-room, written from the DYins feature list only):
/// grouped settings home, diagnostics export, music search/playback via
/// public Meting mirrors, and user-configured parse-URL media saving.
@interface DYExtraTools : NSObject
+ (UIViewController *)homeViewController;
@end

NS_ASSUME_NONNULL_END
