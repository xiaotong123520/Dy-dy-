#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
/// Playback extras not covered by DY778 port (clean-room):
///  - search-page purification (hide history/guess/rank/voice entries by view-class scan)
///  - status-bar hide always / on clean-screen
///  - description alpha & scale, progress-bar always-visible styling
/// Config: playback.search.clean / playback.statusbar.hide / playback.desc.alpha / playback.desc.scale
@interface DYPlaybackExtra : NSObject
+ (void)install;
@end
NS_ASSUME_NONNULL_END
