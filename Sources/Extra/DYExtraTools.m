#import "DYExtraTools.h"
#import "DYFollowAuth.h"
#import "DYNextSettingsHome.h"
#import <AVFoundation/AVFoundation.h>
#import <Photos/Photos.h>
#import <objc/message.h>

extern UIViewController *DY778SettingsController(void) __attribute__((weak_import));

static void DYExtraAlert(UIViewController *from, NSString *title, NSString *message) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
        message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [from presentViewController:alert animated:YES completion:nil];
}

static void DYExtraFetchJSON(NSString *urlString, void (^done)(id json, NSError *error)) {
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) { done(nil, [NSError errorWithDomain:@"DYNext" code:-1 userInfo:nil]); return; }
    [[NSURLSession.sharedSession dataTaskWithURL:url
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
            dispatch_async(dispatch_get_main_queue(), ^{ done(json, error); });
        }] resume];
}

// ---------- Diagnostics ----------
static NSString *DYExtraDiagnosticsText(void) {
    NSMutableString *text = [NSMutableString string];
    [text appendFormat:@"DYNext diagnostics %@\n", NSDate.date];
    [text appendFormat:@"Device: %@ iOS %@\n", UIDevice.currentDevice.model,
        UIDevice.currentDevice.systemVersion];
    [text appendFormat:@"Host: %@ %@\n", NSBundle.mainBundle.bundleIdentifier,
        [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"]];
    [text appendFormat:@"Auth configured: %d authorized: %d\n",
        DYFollowAuth.authConfigured, DYFollowAuth.isAuthorized];
    for (UIWindowScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in scene.windows) {
            [text appendFormat:@"Window %@ key=%d root=%@\n", NSStringFromCGRect(window.frame),
                window.isKeyWindow, NSStringFromClass(window.rootViewController.class)];
            UIViewController *top = window.rootViewController;
            while (top.presentedViewController) top = top.presentedViewController;
            [text appendFormat:@"Top VC: %@\n", NSStringFromClass(top.class)];
        }
    }
    return text;
}

// ---------- Music (public Meting mirrors) ----------
@interface DYExtraMusicController : UITableViewController <UISearchBarDelegate>
@property (nonatomic, strong) NSArray<NSDictionary *> *results;
@property (nonatomic, strong) AVPlayer *player;
@end

@implementation DYExtraMusicController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"音乐搜索";
    UISearchBar *bar = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 52)];
    bar.placeholder = @"歌名 / 歌手";
    bar.delegate = self;
    self.tableView.tableHeaderView = bar;
}
- (void)searchBarSearchButtonClicked:(UISearchBar *)bar {
    [bar resignFirstResponder];
    NSString *keyword = [bar.text stringByAddingPercentEncodingWithAllowedCharacters:
        NSCharacterSet.URLQueryAllowedCharacterSet];
    NSArray<NSString *> *mirrors = @[
        @"https://api.i-meto.com/meting/api?server=netease&type=search&id=%@",
        @"https://api.qijieya.cn/meting/?server=netease&type=search&id=%@",
        @"https://meting.mikus.ink/api?server=netease&type=search&id=%@",
    ];
    __weak typeof(self) weakSelf = self;
    __block NSUInteger index = 0;
    __block void (^tryNext)(void);
    tryNext = ^{
        if (index >= mirrors.count) {
            DYExtraAlert(weakSelf, @"搜索失败", @"音乐源暂时不可用，稍后再试。");
            return;
        }
        DYExtraFetchJSON([NSString stringWithFormat:mirrors[index++], keyword],
            ^(id json, NSError *error) {
                if ([json isKindOfClass:NSArray.class] && [json count]) {
                    weakSelf.results = json;
                    [weakSelf.tableView reloadData];
                } else {
                    tryNext();
                }
            });
    };
    tryNext();
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.results.count;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"music"]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"music"];
    NSDictionary *item = self.results[indexPath.row];
    cell.textLabel.text = item[@"name"] ?: item[@"title"] ?: @"未知歌曲";
    cell.detailTextLabel.text = item[@"artist"] ?: item[@"author"] ?: @"";
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *item = self.results[indexPath.row];
    NSString *urlString = item[@"url"];
    if (![urlString isKindOfClass:NSString.class] || !urlString.length) return;
    self.player = [AVPlayer playerWithURL:[NSURL URLWithString:urlString]];
    [self.player play];
}
@end

// ---------- Custom parse URL ----------
@interface DYExtraParseController : UIViewController
@property (nonatomic, strong) UITextField *linkField;
@property (nonatomic, strong) UITextField *apiField;
@property (nonatomic, strong) UILabel *statusLabel;
@end

@implementation DYExtraParseController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"自定义解析";
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.apiField = [self fieldWithPlaceholder:@"解析接口地址（{url} 占位或自动拼接）"
        text:[NSUserDefaults.standardUserDefaults stringForKey:@"DYNextCustomParseURL"]];
    self.linkField = [self fieldWithPlaceholder:@"粘贴抖音分享链接" text:nil];
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:@"解析并保存" forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont boldSystemFontOfSize:16];
    [button addTarget:self action:@selector(parse) forControlEvents:UIControlEventTouchUpInside];
    self.statusLabel = [UILabel new];
    self.statusLabel.numberOfLines = 0;
    self.statusLabel.font = [UIFont systemFontOfSize:14];
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:
        @[self.apiField, self.linkField, button, self.statusLabel]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 16;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [stack.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [stack.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:32],
    ]];
}
- (UITextField *)fieldWithPlaceholder:(NSString *)placeholder text:(NSString *)text {
    UITextField *field = [UITextField new];
    field.placeholder = placeholder;
    field.text = text;
    field.borderStyle = UITextBorderStyleRoundedRect;
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    return field;
}
- (void)parse {
    NSString *api = [self.apiField.text stringByTrimmingCharactersInSet:
        NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *link = [self.linkField.text stringByTrimmingCharactersInSet:
        NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!api.length || !link.length) {
        self.statusLabel.text = @"先填解析接口和分享链接。";
        return;
    }
    [NSUserDefaults.standardUserDefaults setObject:api forKey:@"DYNextCustomParseURL"];
    NSString *encoded = [link stringByAddingPercentEncodingWithAllowedCharacters:
        NSCharacterSet.URLQueryAllowedCharacterSet];
    NSString *request = [api containsString:@"{url}"]
        ? [api stringByReplacingOccurrencesOfString:@"{url}" withString:encoded]
        : [api stringByAppendingString:encoded];
    self.statusLabel.text = @"解析中…";
    __weak typeof(self) weakSelf = self;
    DYExtraFetchJSON(request, ^(id json, NSError *error) {
        NSString *media = [weakSelf mediaURLFromJSON:json];
        if (!media.length) {
            weakSelf.statusLabel.text = @"解析结果里没找到媒体地址。";
            return;
        }
        [weakSelf saveMedia:media];
    });
}
- (NSString *)mediaURLFromJSON:(id)json {
    if ([json isKindOfClass:NSString.class] && [json hasPrefix:@"http"]) return json;
    if ([json isKindOfClass:NSDictionary.class]) {
        for (NSString *key in @[@"video_url", @"url", @"video", @"play", @"music", @"data"]) {
            NSString *found = [self mediaURLFromJSON:json[key]];
            if (found.length) return found;
        }
        for (id value in [json allValues]) {
            NSString *found = [self mediaURLFromJSON:value];
            if (found.length) return found;
        }
    }
    if ([json isKindOfClass:NSArray.class]) {
        for (id value in json) {
            NSString *found = [self mediaURLFromJSON:value];
            if (found.length) return found;
        }
    }
    return nil;
}
- (void)saveMedia:(NSString *)urlString {
    self.statusLabel.text = @"下载中…";
    __weak typeof(self) weakSelf = self;
    NSURL *url = [NSURL URLWithString:urlString];
    [[NSURLSession.sharedSession downloadTaskWithURL:url
        completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
            if (!location) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    weakSelf.statusLabel.text = @"下载失败。";
                });
                return;
            }
            NSString *ext = url.pathExtension.lowercaseString;
            BOOL isVideo = [@[@"mp4", @"mov", @"m4v"] containsObject:ext];
            [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
                if (isVideo) {
                    [PHAssetChangeRequest creationRequestForAssetFromVideoAtFileURL:location];
                } else {
                    NSData *data = [NSData dataWithContentsOfURL:location];
                    UIImage *image = [UIImage imageWithData:data];
                    if (image) [PHAssetChangeRequest creationRequestForAssetFromImage:image];
                }
            } completionHandler:^(BOOL success, NSError *saveError) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    weakSelf.statusLabel.text = success ? @"已保存到相册。" : @"保存失败，检查相册权限。";
                });
            }];
        }] resume];
}
@end

// ---------- Grouped home ----------
@interface DYExtraHomeController : UITableViewController
@property (nonatomic, strong) NSArray<NSDictionary *> *sections;
@end

@implementation DYExtraHomeController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"DYNext";
    self.sections = @[
        @{@"title": @"增强工具", @"rows": @[
            @{@"title": @"功能设置（DY778）", @"detail": @"播放/评论/直播/消息等全部开关", @"action": @"dy778"},
            @{@"title": @"界面设置（DYYY）", @"detail": @"双指长按也可打开", @"action": @"dyyy"},
            @{@"title": @"皮肤装扮", @"detail": @"壁纸/玻璃/粒子/Dock/分享码", @"action": @"skin"},
        ]},
        @{@"title": @"媒体工具", @"rows": @[
            @{@"title": @"自定义解析保存", @"detail": @"填自己的解析接口，无水印保存", @"action": @"parse"},
            @{@"title": @"音乐搜索", @"detail": @"公开音乐源搜索播放", @"action": @"music"},
        ]},
        @{@"title": @"插件与服务", @"rows": @[
            @{@"title": @"授权状态", @"detail": DYFollowAuth.authConfigured
                ? (DYFollowAuth.isAuthorized ? @"已授权" : @"未授权，点击关注解锁")
                : @"未配置作者 UID，全部可用", @"action": @"auth"},
            @{@"title": @"诊断导出", @"detail": @"导出运行状态文本，便于排障", @"action": @"diag"},
            @{@"title": @"插件与服务", @"detail": @"备份/反馈/建议/更新日志", @"action": @"services"},
        ]},
    ];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.sections.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self.sections[section][@"rows"] count];
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.sections[section][@"title"];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"home"]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"home"];
    NSDictionary *row = self.sections[indexPath.section][@"rows"][indexPath.row];
    cell.textLabel.text = row[@"title"];
    cell.detailTextLabel.text = row[@"detail"];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSString *action = self.sections[indexPath.section][@"rows"][indexPath.row][@"action"];
    if ([action isEqualToString:@"dy778"] && DY778SettingsController) {
        [self.navigationController pushViewController:DY778SettingsController() animated:YES];
    } else if ([action isEqualToString:@"dyyy"]) {
        Class cls = NSClassFromString(@"DYYYSettingViewController");
        if (cls) [self.navigationController pushViewController:[cls new] animated:YES];
        else DYExtraAlert(self, @"DYYY", @"界面设置暂不可用，可用双指长按打开。");
    } else if ([action isEqualToString:@"parse"]) {
        [self.navigationController pushViewController:[DYExtraParseController new] animated:YES];
    } else if ([action isEqualToString:@"music"]) {
        [self.navigationController pushViewController:[DYExtraMusicController new] animated:YES];
    } else if ([action isEqualToString:@"auth"]) {
        [self.navigationController pushViewController:[DYFollowAuth authViewController] animated:YES];
    } else if ([action isEqualToString:@"skin"]) {
        Class cls = NSClassFromString(@"DYNskinSettingsController");
        if (cls) [self.navigationController pushViewController:[cls new] animated:YES];
    } else if ([action isEqualToString:@"services"]) {
        Class cls = NSClassFromString(@"DYNextPluginServicesController");
        if (cls) [self.navigationController pushViewController:[cls new] animated:YES];
    } else if ([action isEqualToString:@"diag"]) {
        NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"dynext-diagnostics.txt"];
        [DYExtraDiagnosticsText() writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
        UIActivityViewController *share = [[UIActivityViewController alloc]
            initWithActivityItems:@[[NSURL fileURLWithPath:path]] applicationActivities:nil];
        [self presentViewController:share animated:YES completion:nil];
    }
}
@end

@implementation DYExtraTools
+ (UIViewController *)homeViewController {
    return [DYExtraHomeController new];
}
@end
