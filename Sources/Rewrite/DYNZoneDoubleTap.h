// DYNext clean-room rewrite (batch B). Own implementation.
#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
typedef NS_ENUM(NSInteger, DYNZoneAction) {
    DYNZoneActionNone = 0, DYNZoneActionComment, DYNZoneActionSave,
    DYNZoneActionCopyLink, DYNZoneActionPanel, DYNZoneActionSettings,
};
typedef NS_ENUM(NSInteger, DYNZone) {
    DYNZoneTop, DYNZoneBottom, DYNZoneLeft, DYNZoneRight, DYNZoneCenter,
};
/// Zone-based double-tap: each screen zone maps to a user-chosen action.
/// Settings keys DYNext.Zone.Top/Bottom/Left/Right/Center (action raw).
@interface DYNZoneDoubleTap : NSObject
@property (nonatomic, copy, nullable) void (^onAction)(DYNZoneAction action, DYNZone zone);
+ (instancetype)shared;
+ (DYNZoneAction)actionForZone:(DYNZone)zone;
- (void)attachToView:(UIView *)view;   // idempotent per view
@end
/// Quick-action panel shown for DYNZoneActionPanel.
@interface DYNDoubleTapPanelVC : UIViewController
@property (nonatomic, copy, nullable) void (^onAction)(DYNZoneAction action);
@end
NS_ASSUME_NONNULL_END
