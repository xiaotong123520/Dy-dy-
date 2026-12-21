// DYLiteAuth.m
// See DYLiteAuth.h. Host classes are reached only via NSClassFromString,
// KVC and NSInvocation; nothing private is linked, no Cookie/Token is
// touched, and following only ever happens from an explicit user tap.

#import "DYLiteAuth.h"
#import "DYLiteCore.h"
#import <objc/message.h>
#import <objc/runtime.h>

static NSString * const kDYLAuthorUID = @"2648055469836979";
static NSString * const kDYLAuthAuthorizedKey = @"auth.authorized";
static NSString * const kDYLAuthLastCheckKey = @"auth.lastCheck";
static const NSTimeInterval kDYLAuthThrottleInterval = 20.0;
static const NSTimeInterval kDYLAuthCheckTimeout = 15.0;

typedef void (^DYLAuthCompletion)(BOOL authorized);

@interface DYLiteAuth ()
+ (void)checkForce:(BOOL)force completion:(DYLAuthCompletion _Nullable)completion;
+ (void)finishCheckWithGeneration:(NSUInteger)generation authorized:(BOOL)authorized;
+ (void)storeAuthorized:(BOOL)authorized;
@end

#pragma mark - Host access helpers

/// Guards against completion blocks whose first argument is actually a BOOL
/// (0/1) rather than an object: messaging such a "pointer" would crash.
static BOOL DYLIsObjectPointer(id value) {
    return value != nil && (uintptr_t)value > 0x10000;
}

static id _Nullable DYLSharedInstance(Class cls) {
    if (!cls) return nil;
    NSArray<NSString *> *factoryNames = @[
        @"sharedManager", @"sharedInstance", @"defaultManager",
        @"manager", @"sharedService", @"shared",
    ];
    for (NSString *name in factoryNames) {
        SEL sel = NSSelectorFromString(name);
        if ([cls respondsToSelector:sel]) {
            id instance = ((id (*)(id, SEL))objc_msgSend)(cls, sel);
            if (DYLIsObjectPointer(instance)) return instance;
        }
    }
    return nil;
}

/// Invokes `sel` on target with a user-ID first argument and, optionally, a
/// completion block second argument. The ID is passed as NSString or as an
/// integer depending on the method signature, so both host shapes work.
/// Returns NO when the target does not implement the selector.
static BOOL DYLInvokeWithUserID(id target, SEL sel, NSString *userID, id _Nullable completion) {
    if (!target || !sel || ![target respondsToSelector:sel]) return NO;

    NSMethodSignature *signature = [target methodSignatureForSelector:sel];
    if (!signature || signature.numberOfArguments < 3) return NO;

    NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
    invocation.target = target;
    invocation.selector = sel;

    const char *idType = [signature getArgumentTypeAtIndex:2];
    char kind = idType ? idType[0] : '@';
    if (kind == '@' || kind == '#') {
        NSString *arg = userID;
        [invocation setArgument:&arg atIndex:2];
    } else {
        long long arg = [userID longLongValue];
        [invocation setArgument:&arg atIndex:2];
    }

    if (completion && signature.numberOfArguments > 3) {
        id blockArg = completion;
        [invocation setArgument:&blockArg atIndex:3];
    }

    [invocation retainArguments];
    [invocation invoke];
    return YES;
}

#pragma mark - Profile inspection

/// Searches a profile object (and one or two levels of nested user /
/// profile / relation objects) for followStatus and self markers, purely
/// through KVC. Returns YES when a followStatus value was found.
static BOOL DYLInspectProfile(id object, NSInteger *followStatusOut, BOOL *isSelfOut, NSUInteger depth) {
    if (!DYLIsObjectPointer(object) || depth > 4) return NO;
    if ([object isKindOfClass:[NSError class]] ||
        [object isKindOfClass:[NSString class]] ||
        [object isKindOfClass:[NSNumber class]]) {
        return NO;
    }

    BOOL found = NO;

    if ([object isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = object;
        id status = dict[@"followStatus"];
        if ([status respondsToSelector:@selector(integerValue)]) {
            if (followStatusOut) *followStatusOut = [status integerValue];
            found = YES;
        }
        for (NSString *key in @[@"isSelf", @"isCurrentUser", @"isMe"]) {
            id flag = dict[key];
            if ([flag respondsToSelector:@selector(boolValue)] && [flag boolValue]) {
                if (isSelfOut) *isSelfOut = YES;
            }
        }
        for (NSString *key in @[@"user", @"profile", @"userModel", @"data", @"relation", @"followRelation"]) {
            if (DYLInspectProfile(dict[key], followStatusOut, isSelfOut, depth + 1)) found = YES;
        }
        return found;
    }

    @try {
        id status = [object valueForKey:@"followStatus"];
        if ([status respondsToSelector:@selector(integerValue)]) {
            if (followStatusOut) *followStatusOut = [status integerValue];
            found = YES;
        }
    } @catch (__unused NSException *exception) {
    }

    for (NSString *key in @[@"isSelf", @"isCurrentUser", @"isMe"]) {
        @try {
            id flag = [object valueForKey:key];
            if ([flag respondsToSelector:@selector(boolValue)] && [flag boolValue]) {
                if (isSelfOut) *isSelfOut = YES;
            }
        } @catch (__unused NSException *exception) {
        }
    }

    for (NSString *key in @[@"user", @"profile", @"userModel", @"data", @"relation", @"followRelation"]) {
        id nested = nil;
        @try {
            nested = [object valueForKey:key];
        } @catch (__unused NSException *exception) {
        }
        if (nested && nested != object &&
            DYLInspectProfile(nested, followStatusOut, isSelfOut, depth + 1)) {
            found = YES;
        }
    }
    return found;
}

/// Best-effort "is the logged-in user the author" probe through KVC on the
/// profile manager. Any failure simply means "not proven to be the author".
static BOOL DYLCurrentUserIsAuthor(id manager) {
    if (!manager) return NO;
    NSArray<NSString *> *keys = @[
        @"currentUserID", @"currentUserId", @"loginUserID", @"loginUserId",
        @"currentUID", @"uid",
    ];
    for (id target in @[manager, [manager class]]) {
        for (NSString *key in keys) {
            @try {
                id value = [target valueForKey:key];
                if (value && [[value description] isEqualToString:kDYLAuthorUID]) {
                    return YES;
                }
            } @catch (__unused NSException *exception) {
            }
        }
    }
    return NO;
}

#pragma mark - DYLiteAuth

@implementation DYLiteAuth

+ (NSString *)authorUID {
    return kDYLAuthorUID;
}

+ (BOOL)isAuthorized {
    return DYLBool(kDYLAuthAuthorizedKey, NO);
}

+ (NSString *)authRowTitle {
    return [self isAuthorized] ? @"已授权 · 已关注作者" : @"未授权 · 点击关注作者";
}

+ (void)storeAuthorized:(BOOL)authorized {
    DYLSetBool(kDYLAuthAuthorizedKey, authorized);
}

#pragma mark Checking

static NSMutableArray<DYLAuthCompletion> *DYLPendingCompletions = nil;
static BOOL DYLCheckInFlight = NO;
static NSUInteger DYLCheckGeneration = 0;

+ (void)checkWithCompletion:(void (^ _Nullable)(BOOL authorized))completion {
    [self checkForce:NO completion:completion];
}

+ (void)checkForce:(BOOL)force completion:(DYLAuthCompletion _Nullable)completion {
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    NSTimeInterval lastCheck = DYLDouble(kDYLAuthLastCheckKey, 0);
    BOOL hasCache = [DYLDefaults() objectForKey:kDYLAuthAuthorizedKey] != nil;

    NSUInteger generation = 0;
    @synchronized (self) {
        if (!DYLPendingCompletions) DYLPendingCompletions = [NSMutableArray array];
        if (DYLCheckInFlight) {
            if (completion) [DYLPendingCompletions addObject:[completion copy]];
            return;
        }
        if (!force && hasCache && lastCheck > 0 &&
            now - lastCheck < kDYLAuthThrottleInterval) {
            BOOL cached = [self isAuthorized];
            if (completion) {
                dispatch_async(dispatch_get_main_queue(), ^{ completion(cached); });
            }
            return;
        }
        DYLCheckInFlight = YES;
        generation = ++DYLCheckGeneration;
        if (completion) [DYLPendingCompletions addObject:[completion copy]];
    }
    DYLSetDouble(kDYLAuthLastCheckKey, now);

    // The host may never call back; do not wedge future checks.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(kDYLAuthCheckTimeout * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self finishCheckWithGeneration:generation authorized:[self isAuthorized]];
    });

    dispatch_async(dispatch_get_main_queue(), ^{
        Class managerClass = NSClassFromString(@"AWEProfileDataManager");
        id manager = DYLSharedInstance(managerClass);
        id target = nil;
        SEL sel = NSSelectorFromString(@"getUserProfileWithID:completion:");
        if (manager && [manager respondsToSelector:sel]) {
            target = manager;
        } else if (managerClass && [managerClass respondsToSelector:sel]) {
            target = managerClass;
        }
        if (!target) {
            [self finishCheckWithGeneration:generation authorized:[self isAuthorized]];
            return;
        }

        BOOL authorSelf = DYLCurrentUserIsAuthor(manager ?: target);
        // Argument order is (profile, error) in practice; both slots are
        // inspected so a swapped order still resolves correctly.
        void (^hostCompletion)(id, id) = ^(id first, id second) {
            NSInteger followStatus = 0;
            BOOL isSelf = authorSelf;
            BOOL found = DYLInspectProfile(first, &followStatus, &isSelf, 0);
            found = DYLInspectProfile(second, &followStatus, &isSelf, 0) || found;

            BOOL authorized;
            if (isSelf) {
                authorized = YES; // The author themself is always allowed.
                [self storeAuthorized:YES];
            } else if (found) {
                // 1 = following, 2 = mutual follow.
                authorized = (followStatus == 1 || followStatus == 2);
                [self storeAuthorized:authorized];
            } else {
                // Inconclusive (network error, unexpected payload): keep
                // the cached state rather than revoking on a hiccup.
                authorized = [self isAuthorized];
            }
            [self finishCheckWithGeneration:generation authorized:authorized];
        };

        if (!DYLInvokeWithUserID(target, sel, kDYLAuthorUID, hostCompletion)) {
            [self finishCheckWithGeneration:generation authorized:[self isAuthorized]];
        }
    });
}

+ (void)finishCheckWithGeneration:(NSUInteger)generation authorized:(BOOL)authorized {
    NSArray<DYLAuthCompletion> *completions = nil;
    @synchronized (self) {
        if (!DYLCheckInFlight || generation != DYLCheckGeneration) return;
        DYLCheckInFlight = NO;
        completions = [DYLPendingCompletions copy];
        [DYLPendingCompletions removeAllObjects];
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        for (DYLAuthCompletion completion in completions) {
            completion(authorized);
        }
    });
}

#pragma mark Following (explicit user tap only)

static id DYLRetainedRelationService = nil;

+ (void)followAuthorWithCompletion:(void (^ _Nullable)(BOOL success, NSError * _Nullable error))completion {
    dispatch_async(dispatch_get_main_queue(), ^{
        __block BOOL finished = NO;
        void (^finish)(BOOL, NSError *) = ^(BOOL success, NSError *error) {
            if (finished) return;
            finished = YES;
            DYLRetainedRelationService = nil;
            if (completion) completion(success, error);
        };
        void (^recheckThenFinish)(void) = ^{
            // Give the host a moment to settle, then verify via profile.
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                [self checkForce:YES completion:^(BOOL authorized) {
                    if (authorized) {
                        finish(YES, nil);
                        return;
                    }
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                                   dispatch_get_main_queue(), ^{
                        [self checkForce:YES completion:^(BOOL authorizedAgain) {
                            finish(authorizedAgain,
                                   authorizedAgain ? nil
                                       : [NSError errorWithDomain:@"DYLiteAuth" code:3
                                                         userInfo:@{NSLocalizedDescriptionKey: @"关注后校验未通过，请稍后重试"}]);
                        }];
                    });
                }];
            });
        };

        Class serviceClass = NSClassFromString(@"AWEConcernRelationServiceImpl");
        id service = DYLSharedInstance(serviceClass);
        if (!service && serviceClass) {
            service = [[serviceClass alloc] init];
        }
        if (!service) {
            finish(NO, [NSError errorWithDomain:@"DYLiteAuth" code:1
                                       userInfo:@{NSLocalizedDescriptionKey: @"宿主关注服务不可用"}]);
            return;
        }
        DYLRetainedRelationService = service;

        void (^hostCompletion)(id, id) = ^(id first, id second) {
            NSError *error = nil;
            if (DYLIsObjectPointer(first) && [first isKindOfClass:[NSError class]]) error = first;
            if (DYLIsObjectPointer(second) && [second isKindOfClass:[NSError class]]) error = second;
            if (error) {
                finish(NO, error);
            } else {
                recheckThenFinish();
            }
        };

        NSArray<NSString *> *withCompletion = @[
            @"followUserWithID:completion:",
            @"followUserID:completion:",
            @"followWithUserID:completion:",
            @"concernUserWithID:completion:",
            @"concernWithUserID:completion:",
            @"addConcernWithUserID:completion:",
        ];
        for (NSString *name in withCompletion) {
            if (DYLInvokeWithUserID(service, NSSelectorFromString(name),
                                    kDYLAuthorUID, hostCompletion)) {
                return;
            }
        }

        NSArray<NSString *> *withoutCompletion = @[
            @"followUserWithID:",
            @"followUserID:",
            @"followWithUserID:",
            @"concernUserWithID:",
            @"addConcernWithUserID:",
        ];
        for (NSString *name in withoutCompletion) {
            if (DYLInvokeWithUserID(service, NSSelectorFromString(name),
                                    kDYLAuthorUID, nil)) {
                recheckThenFinish();
                return;
            }
        }

        finish(NO, [NSError errorWithDomain:@"DYLiteAuth" code:2
                                   userInfo:@{NSLocalizedDescriptionKey: @"未找到可用的关注接口"}]);
    });
}

@end
