// DYLiteAuth.h
// DYLite authorization: the user unlocks features by following the author.
//
// Rules baked into this module:
//   * Authorization is decided by asking the host app for the author's
//     profile (AWEProfileDataManager -getUserProfileWithID:completion:,
//     reached via NSClassFromString) and reading followStatus; 1 and 2
//     count as following. The author themself is always allowed.
//   * Following happens ONLY from an explicit user tap on the auth row,
//     through the host's AWEConcernRelationServiceImpl. Nothing here ever
//     follows automatically, and no Cookie / Token is read or uploaded.
//   * The result is cached in the DYLite defaults suite and network checks
//     are throttled to at most one per 20 seconds.
//   * While unauthorized, feature hooks are not installed, but the
//     settings page can still be opened.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface DYLiteAuth : NSObject

/// The author's Douyin UID that must be followed.
+ (NSString *)authorUID;

/// Cached authorization state. Cheap and synchronous; refresh it with
/// +checkWithCompletion:. Defaults to NO before the first successful check.
+ (BOOL)isAuthorized;

/// Refreshes authorization from the host profile service (throttled to one
/// real check per 20 seconds; concurrent calls are coalesced). The
/// completion is always called on the main queue with the resulting state.
/// A failed / inconclusive check keeps the previously cached state instead
/// of revoking access on a network hiccup.
+ (void)checkWithCompletion:(void (^ _Nullable)(BOOL authorized))completion;

/// Title for the authorization row in settings, e.g.
/// @"已授权 · 已关注作者" or @"未授权 · 点击关注作者".
+ (NSString *)authRowTitle;

/// Follows the author through the host relation service and then re-checks
/// authorization. Call this ONLY from an explicit user action (the auth
/// row tap); never call it automatically. Completion runs on the main
/// queue. If the host service or a usable follow selector is unavailable,
/// completion receives NO and an NSError describing the failure.
+ (void)followAuthorWithCompletion:(void (^ _Nullable)(BOOL success, NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
