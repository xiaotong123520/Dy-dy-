#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Follow-based authorization, same mechanism shape as DYins:
/// host profile service reports the real follow relation, verification is
/// event-triggered with throttling, the result is one local boolean, and
/// unfollowing revokes authorization on the next verification.
/// No cookies/tokens leave the device; following only happens when the
/// user taps the follow button on the auth page.
@interface DYFollowAuth : NSObject

/// Author account UIDs that must all be followed. Configurable constant:
/// fill in the DYNext author's own Douyin UIDs in DYFollowAuth.m.
/// Empty list = authorization not yet configured, everything unlocked.
+ (NSArray<NSString *> *)authorUIDs;
+ (BOOL)authConfigured;

/// Cached local verdict (author-self always passes). No networking.
+ (BOOL)isAuthorized;
+ (BOOL)isAuthorSelf;

/// Event-triggered verification (20s throttle, 5s x8 retry while the
/// current account is unavailable). Completion on main queue.
+ (void)verifyWithCompletion:(nullable void (^)(BOOL authorized))completion;

/// User-initiated follow of one author via the host relation service,
/// then re-verify. Only call from an explicit button tap.
+ (void)followAuthorUID:(NSString *)uid completion:(void (^)(BOOL authorized))completion;

/// Auth page shown instead of feature settings while unauthorized.
+ (UIViewController *)authViewController;

@end

NS_ASSUME_NONNULL_END
