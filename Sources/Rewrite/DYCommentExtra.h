#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
/// Comment extras (clean-room): exact-time label helper, copy-without-name,
/// double-tap-to-open-comment gesture, saved voice-comment list (local files only).
/// Config: comment.exactTime / comment.copyWithoutName / comment.doubleTapOpen / comment.saveVoice
@interface DYCommentExtra : NSObject
+ (void)install;
+ (NSString *)exactTimeStringForTimestamp:(NSTimeInterval)ts;
+ (NSString *)stripAuthorPrefix:(NSString *)text;
+ (NSArray<NSURL *> *)savedVoiceFiles;
+ (BOOL)saveVoiceData:(NSData *)data suggestedName:(NSString *)name;
@end
NS_ASSUME_NONNULL_END
