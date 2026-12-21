#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
/// Skin preset share-code + comment wallpaper + glass card (clean-room).
/// Config keys (DYConfiguration style, suite com.luotong.dynext):
///  skin.preset.enabled / skin.wallpaper.comment.enabled / skin.wallpaper.comment.blur (0-1)
///  skin.glass.card.enabled / skin.glass.card.alpha (0-1)
@interface DYSkinPreset : NSObject
+ (void)install;
/// Export whitelisted skin keys as "DYNEXT-SKIN1:<base64 json>" to pasteboard. Returns code or nil.
+ (nullable NSString *)exportShareCodeToPasteboard;
/// Import a share code string; only whitelisted keys applied. Returns applied count, -1 on invalid.
+ (NSInteger)importShareCode:(NSString *)code;
+ (NSArray<NSString *> *)whitelistedKeys;
@end
NS_ASSUME_NONNULL_END
