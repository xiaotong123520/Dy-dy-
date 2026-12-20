#import "DYFollowAuth.h"
#import <objc/message.h>

// ============================================================
// TODO(作者): 在这里填 DYNext 作者自己的抖音 UID（可多个，全部关注才解锁）。
// 例: @[@"1234567890123456"]
// 留空 = 授权未配置，全部功能直接可用（方便开发/测试）。
// 不要填其他插件作者的 UID。
// ============================================================
static NSArray<NSString *> *DYNextAuthorUIDConstants(void) {
    return @[@"2648055469836979"]; // Tong, from share link from_user_id (verify on device)
}

static NSString *const DYFollowAuthDoneKey = @"DYNextFollowAuthDone_v1";
static BOOL DYFollowAuthCached;
static BOOL DYFollowAuthCacheLoaded;
static BOOL DYFollowAuthVerifying;
static NSTimeInterval DYFollowAuthLastVerify;
static NSInteger DYFollowAuthAccountRetries;

static id DYFollowRead(id object, NSString *key) {
    if (!object) return nil;
    @try { return [object valueForKey:key]; }
    @catch (__unused NSException *exception) { return nil; }
}

static BOOL DYFollowWrite(id object, NSString *key, id value) {
    if (!object) return NO;
    @try { [object setValue:value forKey:key]; return YES; }
    @catch (__unused NSException *exception) { return NO; }
}

static NSString *DYFollowUIDString(id value) {
    if ([value isKindOfClass:NSString.class] && [value length]) return value;
    if ([value isKindOfClass:NSNumber.class]) return [value stringValue];
    return nil;
}

static NSString *DYFollowCurrentUID(void) {
    Class cls = NSClassFromString(@"AWEUserService");
    SEL shared = NSSelectorFromString(@"sharedService");
    if (!cls || ![cls respondsToSelector:shared]) return nil;
    id service = ((id (*)(id, SEL))objc_msgSend)(cls, shared);
    id user = DYFollowRead(service, @"currentLoginUser");
    for (NSString *key in @[@"uid", @"userID", @"userId", @"id"]) {
        NSString *uid = DYFollowUIDString(DYFollowRead(user, key));
        if (uid.length) return uid;
    }
    return nil;
}

static void DYFollowSetAuthorized(BOOL authorized) {
    DYFollowAuthCached = authorized;
    DYFollowAuthCacheLoaded = YES;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults setBool:authorized forKey:DYFollowAuthDoneKey];
    [defaults synchronize];
    // Let the DY778 module installer rescan so unlocking takes effect
    // without an app restart.
    [NSNotificationCenter.defaultCenter
        postNotificationName:@"DY778PreferencesChanged" object:nil];
}

@interface DYFollowAuthViewController : UIViewController
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIStackView *stack;
@end

@implementation DYFollowAuth

+ (NSArray<NSString *> *)authorUIDs {
    return DYNextAuthorUIDConstants();
}

+ (BOOL)authConfigured {
    return self.authorUIDs.count > 0;
}

+ (BOOL)isAuthorSelf {
    NSString *uid = DYFollowCurrentUID();
    return uid.length && [self.authorUIDs containsObject:uid];
}

+ (BOOL)isAuthorized {
    if (!self.authConfigured) return YES;
    if (self.isAuthorSelf) return YES;
    if (!DYFollowAuthCacheLoaded) {
        DYFollowAuthCached = [NSUserDefaults.standardUserDefaults boolForKey:DYFollowAuthDoneKey];
        DYFollowAuthCacheLoaded = YES;
    }
    return DYFollowAuthCached;
}

+ (void)verifyWithCompletion:(void (^)(BOOL))completion {
    if (!self.authConfigured || self.isAuthorSelf) {
        if (self.authConfigured) DYFollowSetAuthorized(YES);
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(YES); });
        return;
    }
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    if (DYFollowAuthVerifying || now - DYFollowAuthLastVerify < 20) {
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(self.isAuthorized); });
        return;
    }
    if (!DYFollowCurrentUID().length) {
        if (DYFollowAuthAccountRetries < 8) {
            DYFollowAuthAccountRetries++;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{ [self verifyWithCompletion:completion]; });
        } else if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(self.isAuthorized); });
        }
        return;
    }
    DYFollowAuthAccountRetries = 0;
    DYFollowAuthVerifying = YES;
    DYFollowAuthLastVerify = now;
    NSArray<NSString *> *uids = self.authorUIDs;
    __block NSUInteger remaining = uids.count;
    __block BOOL allFollowed = YES;
    for (NSString *uid in uids) {
        [self fetchFollowedForUID:uid completion:^(BOOL followed, BOOL known) {
            if (!known || !followed) allFollowed = NO;
            if (--remaining == 0) {
                DYFollowAuthVerifying = NO;
                // Unfollow revokes: a fresh negative verdict overwrites the cache.
                DYFollowSetAuthorized(allFollowed);
                if (completion) completion(allFollowed);
            }
        }];
    }
}

+ (void)fetchFollowedForUID:(NSString *)uid completion:(void (^)(BOOL followed, BOOL known))completion {
    Class manager = NSClassFromString(@"AWEProfileDataManager");
    SEL selector = NSSelectorFromString(@"getUserProfileWithID:completion:");
    if (!manager || ![manager respondsToSelector:selector]) {
        completion(NO, NO);
        return;
    }
    void (^reply)(id, id) = ^(id profile, id error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            id user = DYFollowRead(profile, @"user") ?: profile;
            id status = DYFollowRead(user, @"followStatus")
                ?: DYFollowRead(DYFollowRead(user, @"followInfo"), @"followStatus");
            if ([status isKindOfClass:NSNumber.class]) {
                completion([status longLongValue] > 0, YES);
            } else {
                completion(NO, NO);
            }
        });
    };
    ((void (*)(id, SEL, id, id))objc_msgSend)(manager, selector, uid, reply);
}

+ (void)followAuthorUID:(NSString *)uid completion:(void (^)(BOOL))completion {
    // User tapped the button: fetch the author model, then ask the host
    // relation service to follow. No automatic following anywhere else.
    Class manager = NSClassFromString(@"AWEProfileDataManager");
    SEL selector = NSSelectorFromString(@"getUserProfileWithID:completion:");
    Class service = NSClassFromString(@"AWEConcernRelation");
    SEL follow = NSSelectorFromString(@"follow:completion:");
    if (!manager || !service || ![manager respondsToSelector:selector] ||
        ![service respondsToSelector:follow]) {
        if (completion) completion(self.isAuthorized);
        return;
    }
    void (^reply)(id, id) = ^(id profile, id error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            id user = DYFollowRead(profile, @"user") ?: profile;
            id context = [NSClassFromString(@"AWEUserRelationContext") new];
            if (!user || !context || !DYFollowWrite(context, @"user", user)) {
                if (completion) completion(self.isAuthorized);
                return;
            }
            DYFollowWrite(context, @"needFakeFollow", @NO);
            ((void (*)(id, SEL, id, id))objc_msgSend)(service, follow, context, ^{
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    DYFollowAuthLastVerify = 0; // bypass throttle after a tap
                    [self verifyWithCompletion:completion];
                });
            });
        });
    };
    ((void (*)(id, SEL, id, id))objc_msgSend)(manager, selector, uid, reply);
}

+ (UIViewController *)authViewController {
    return [DYFollowAuthViewController new];
}

@end

@implementation DYFollowAuthViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"DYNext 授权";
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                      target:self action:@selector(close)];

    UILabel *title = [UILabel new];
    title.text = @"关注作者，免费解锁全部功能";
    title.font = [UIFont boldSystemFontOfSize:20];
    title.numberOfLines = 0;
    UILabel *body = [UILabel new];
    body.text = @"关注关系由抖音提供、本机核验。取消关注后，下次核验授权失效。"
                @"不会上传 Cookie、Token 或设备信息，也不会自动关注——点下面按钮才会执行。";
    body.font = [UIFont systemFontOfSize:14];
    body.textColor = UIColor.secondaryLabelColor;
    body.numberOfLines = 0;
    self.statusLabel = [UILabel new];
    self.statusLabel.font = [UIFont systemFontOfSize:14];
    self.statusLabel.numberOfLines = 0;

    self.stack = [[UIStackView alloc] initWithArrangedSubviews:@[title, body, self.statusLabel]];
    self.stack.axis = UILayoutConstraintAxisVertical;
    self.stack.spacing = 16;
    self.stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.stack];
    [NSLayoutConstraint activateConstraints:@[
        [self.stack.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [self.stack.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [self.stack.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:32],
    ]];
    [self rebuildButtons];
    [self refresh];
}

- (void)rebuildButtons {
    for (UIView *view in self.stack.arrangedSubviews.copy) {
        if ([view isKindOfClass:UIButton.class]) {
            [self.stack removeArrangedSubview:view];
            [view removeFromSuperview];
        }
    }
    for (NSString *uid in DYFollowAuth.authorUIDs) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        [button setTitle:[NSString stringWithFormat:@"立即关注作者 %@", uid]
                forState:UIControlStateNormal];
        button.titleLabel.font = [UIFont boldSystemFontOfSize:16];
        button.accessibilityIdentifier = uid;
        [button addTarget:self action:@selector(followTapped:)
         forControlEvents:UIControlEventTouchUpInside];
        [self.stack addArrangedSubview:button];
    }
    UIButton *verify = [UIButton buttonWithType:UIButtonTypeSystem];
    [verify setTitle:@"我已关注，重新核验" forState:UIControlStateNormal];
    [verify addTarget:self action:@selector(refresh)
     forControlEvents:UIControlEventTouchUpInside];
    [self.stack addArrangedSubview:verify];
}

- (void)followTapped:(UIButton *)sender {
    sender.enabled = NO;
    self.statusLabel.text = @"关注中…";
    __weak typeof(self) weakSelf = self;
    [DYFollowAuth followAuthorUID:sender.accessibilityIdentifier completion:^(BOOL authorized) {
        sender.enabled = YES;
        [weakSelf showResult:authorized];
    }];
}

- (void)refresh {
    self.statusLabel.text = @"正在核验关注状态，请稍候…";
    __weak typeof(self) weakSelf = self;
    [DYFollowAuth verifyWithCompletion:^(BOOL authorized) {
        [weakSelf showResult:authorized];
    }];
}

- (void)showResult:(BOOL)authorized {
    self.statusLabel.text = authorized
        ? @"授权成功，已解锁全部功能。关掉本页重新打开设置即可。"
        : @"未关注作者，功能未解锁。请关注作者后再尝试。";
}

- (void)close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
