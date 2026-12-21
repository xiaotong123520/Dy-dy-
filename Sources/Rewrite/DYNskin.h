#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Clean-room skin module written from the DySkin feature list
/// (~/workspace/reverse/dyins/DYSKIN.md). Original implementation:
/// master switch, appearance mode, wallpaper slots with blur, glass
/// material tiers, star particles, dock label/badge customization,
/// message/chat/profile decoration toggles, preset share codes.
@interface DYNskin : NSObject
+ (void)install;
+ (UIViewController *)settingsViewController;
@end

NS_ASSUME_NONNULL_END
