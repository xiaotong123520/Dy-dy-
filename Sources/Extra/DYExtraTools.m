#import "DYExtraTools.h"
#import "DYFollowAuth.h"
#import "DYNextSettingsHome.h"
#import <AVFoundation/AVFoundation.h>
#import <Photos/Photos.h>
#import <objc/message.h>

extern UIViewController *DY778SettingsPageController(NSString *page) __attribute__((weak_import));
extern void DY778Set(NSString *key, id value) __attribute__((weak_import));
extern BOOL DY778Bool(NSString *key) __attribute__((weak_import));
extern double DY778Number(NSString *key) __attribute__((weak_import));
extern NSString *DY778String(NSString *key) __attribute__((weak_import));
extern NSUserDefaults *DY778Preferences(void) __attribute__((weak_import));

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


// ---------- DYNext own page renderer ----------
// Renders every feature row (switch/choice/slider/number/color/action/nav)
// in DYNext's own grouped UI. Row definitions come from the bundled feature
// modules; the upstream settings view controller is never shown. It is kept
// as a hidden child only so specialized action editors keep working.
@interface DYNextPageController : UITableViewController <UIColorPickerViewControllerDelegate>
@property (nonatomic, copy) NSString *page;
@property (nonatomic, strong) UIViewController *model;
@property (nonatomic, strong) NSArray<NSDictionary *> *sections;
@property (nonatomic, copy) NSString *colorKey;
- (instancetype)initWithPage:(NSString *)page title:(NSString *)title;
@end

@implementation DYNextPageController
- (instancetype)initWithPage:(NSString *)page title:(NSString *)title {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _page = [page copy];
        self.title = title;
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    if (DY778SettingsPageController) {
        self.model = DY778SettingsPageController(self.page);
        if (self.model) {
            [self addChildViewController:self.model];
            self.model.view.hidden = YES;
            self.model.view.frame = CGRectZero;
            [self.view insertSubview:self.model.view atIndex:0];
            [self.model didMoveToParentViewController:self];
            [self.model loadViewIfNeeded];
        }
    }
    [self reloadSections];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (self.model && [self.model respondsToSelector:@selector(refresh)])
        [self.model performSelector:@selector(refresh)];
    [self reloadSections];
    [self.tableView reloadData];
}
- (void)reloadSections {
    NSArray *sections = nil;
    @try { sections = [self.model valueForKey:@"sections"]; } @catch (__unused NSException *e) {}
    self.sections = [sections isKindOfClass:NSArray.class] ? sections : @[];
    if (!self.title.length && self.model.title.length) self.title = self.model.title;
}
- (NSDictionary *)rowAt:(NSIndexPath *)path {
    return self.sections[path.section][@"rows"][path.row];
}
- (void)dynextClose { [self dismissViewControllerAnimated:YES completion:nil]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.sections.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self.sections[section][@"rows"] count];
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    NSString *title = self.sections[section][@"title"];
    return title.length ? title : nil;
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    NSString *footer = self.sections[section][@"footer"];
    return footer.length ? footer : nil;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    NSDictionary *row = [self rowAt:path];
    NSString *kind = row[@"kind"], *key = row[@"key"];
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"dynpage"]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"dynpage"];
    cell.textLabel.text = row[@"title"];
    cell.textLabel.numberOfLines = 0;
    cell.detailTextLabel.text = row[@"subtitle"];
    cell.detailTextLabel.numberOfLines = 0;
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.textLabel.textColor = UIColor.labelColor;
    if ([kind isEqualToString:@"switch"]) {
        UISwitch *toggle = [UISwitch new];
        id stored = DY778Preferences ? [DY778Preferences() objectForKey:key] : nil;
        BOOL defaultsOn = [key hasPrefix:@"toast."] || [key hasPrefix:@"quickSettings."]
            || [key hasPrefix:@"liveAnalysis.display."];
        toggle.on = defaultsOn ? (![stored isKindOfClass:NSNumber.class] || [stored boolValue])
                               : (DY778Bool ? DY778Bool(key) : NO);
        toggle.tag = path.section * 10000 + path.row;
        [toggle addTarget:self action:@selector(toggleChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        cell.accessoryType = UITableViewCellAccessoryNone;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if ([kind isEqualToString:@"choice"]) {
        id value = DY778Preferences ? [DY778Preferences() objectForKey:key] : nil;
        NSUInteger index = [row[@"values"] indexOfObject:value];
        cell.detailTextLabel.text = index != NSNotFound ? row[@"labels"][index]
            : [NSString stringWithFormat:@"自定义 · %@", value ?: @""];
    } else if ([kind isEqualToString:@"slider"]) {
        UISlider *slider = [[UISlider alloc] initWithFrame:CGRectMake(0, 0, 140, 32)];
        slider.minimumValue = [row[@"min"] floatValue];
        slider.maximumValue = [row[@"max"] floatValue];
        slider.value = DY778Number ? DY778Number(key) : 0;
        slider.tag = path.section * 10000 + path.row;
        [slider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = slider;
        cell.accessoryType = UITableViewCellAccessoryNone;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%.2f%@", slider.value, row[@"unit"] ?: @""];
    } else if ([kind isEqualToString:@"number"]) {
        double value = DY778Number ? DY778Number(key) : 0;
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%g · 点击修改", value];
    } else if ([kind isEqualToString:@"color"]) {
        cell.detailTextLabel.text = DY778String ? [DY778String(key) uppercaseString] : @"";
    } else if ([kind isEqualToString:@"info"] || [kind isEqualToString:@"warning"]) {
        cell.accessoryType = UITableViewCellAccessoryNone;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        if ([kind isEqualToString:@"warning"]) cell.textLabel.textColor = UIColor.systemRedColor;
    } else if ([kind isEqualToString:@"danger"]) {
        cell.textLabel.textColor = UIColor.systemRedColor;
    }
    return cell;
}
- (NSDictionary *)rowForTag:(NSInteger)tag {
    NSIndexPath *path = [NSIndexPath indexPathForRow:tag % 10000 inSection:tag / 10000];
    return [self rowAt:path];
}
- (void)toggleChanged:(UISwitch *)toggle {
    NSDictionary *row = [self rowForTag:toggle.tag];
    NSString *key = row[@"key"];
    NSString *peer = [key isEqualToString:@"autoPlay.enabled"] ? @"playback.stopAtEnd"
        : [key isEqualToString:@"playback.stopAtEnd"] ? @"autoPlay.enabled" : nil;
    if (toggle.on && peer && DY778Bool && DY778Bool(peer)) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"播放设置冲突"
            message:@"自动播放与播完自动暂停无法同时生效，开启此项将关闭另一项。"
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel
            handler:^(UIAlertAction *a) { toggle.on = NO; }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"开启" style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *a) { if (DY778Set) DY778Set(key, @YES); }]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    if (DY778Set) DY778Set(key, @(toggle.isOn));
}
- (void)sliderChanged:(UISlider *)slider {
    NSDictionary *row = [self rowForTag:slider.tag];
    if (DY778Set) DY778Set(row[@"key"], @(slider.value));
    NSIndexPath *path = [NSIndexPath indexPathForRow:slider.tag % 10000 inSection:slider.tag / 10000];
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:path];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%.2f%@", slider.value, row[@"unit"] ?: @""];
}
- (void)forwardToModel:(NSIndexPath *)path {
    if (!self.model) return;
    UITableView *modelTable = nil;
    @try { modelTable = [self.model valueForKey:@"tableView"]; } @catch (__unused NSException *e) {}
    if ([self.model respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)])
        [(id<UITableViewDelegate>)self.model tableView:modelTable ?: self.tableView
            didSelectRowAtIndexPath:path];
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    NSDictionary *row = [self rowAt:path];
    NSString *kind = row[@"kind"], *key = row[@"key"];
    static NSSet *specialNav;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        specialNav = [NSSet setWithObjects:@"radar", @"spark", @"listClear", @"displayStats",
            @"fansCheckin", @"quickSettings.preferences", @"toast.preferences", nil];
    });
    if ([kind isEqualToString:@"nav"] && ![specialNav containsObject:key]) {
        DYNextPageController *next = [[DYNextPageController alloc] initWithPage:key title:row[@"title"]];
        [self.navigationController pushViewController:next animated:YES];
        return;
    }
    if ([kind isEqualToString:@"choice"]) {
        UIAlertController *sheet = [UIAlertController alertControllerWithTitle:row[@"title"]
            message:nil preferredStyle:UIAlertControllerStyleActionSheet];
        NSArray *values = row[@"values"], *labels = row[@"labels"];
        for (NSUInteger i = 0; i < values.count; i++) {
            [sheet addAction:[UIAlertAction actionWithTitle:labels[i]
                style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
                    if (DY778Set) DY778Set(key, values[i]);
                    [self reloadSections]; [tableView reloadData];
                }]];
        }
        [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        sheet.popoverPresentationController.sourceView = [tableView cellForRowAtIndexPath:path];
        [self presentViewController:sheet animated:YES completion:nil];
        return;
    }
    if ([kind isEqualToString:@"number"]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:row[@"title"]
            message:row[@"subtitle"] preferredStyle:UIAlertControllerStyleAlert];
        [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
            field.keyboardType = UIKeyboardTypeDecimalPad;
            field.text = [NSString stringWithFormat:@"%g", DY778Number ? DY778Number(key) : 0];
        }];
        [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *a) {
                if (DY778Set) DY778Set(key, @([alert.textFields.firstObject.text doubleValue]));
                [tableView reloadRowsAtIndexPaths:@[path] withRowAnimation:UITableViewRowAnimationNone];
            }]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    if ([kind isEqualToString:@"color"]) {
        self.colorKey = key;
        UIColorPickerViewController *picker = [UIColorPickerViewController new];
        picker.supportsAlpha = NO;
        picker.delegate = self;
        picker.title = row[@"title"];
        [self presentViewController:picker animated:YES completion:nil];
        return;
    }
    if ([kind isEqualToString:@"switch"] || [kind isEqualToString:@"slider"]
        || [kind isEqualToString:@"info"] || [kind isEqualToString:@"warning"]) return;
    [self forwardToModel:path];
}
- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)picker {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [picker.selectedColor getRed:&r green:&g blue:&b alpha:&a];
    NSString *hex = [NSString stringWithFormat:@"#%02X%02X%02X",
        (int)round(r * 255), (int)round(g * 255), (int)round(b * 255)];
    if (DY778Set && self.colorKey) DY778Set(self.colorKey, hex);
    [self.tableView reloadData];
}
@end

// ---------- DYNext catalog (switches rendered in DYNext's own UI) ----------
#include "DYNextCatalogData.inc"

@interface DYNextCatalogController : UITableViewController
@property (nonatomic, strong) NSArray<NSDictionary *> *items;
- (instancetype)initWithSectionIndex:(NSUInteger)index title:(NSString *)title;
@end

@implementation DYNextCatalogController
- (instancetype)initWithSectionIndex:(NSUInteger)index title:(NSString *)title {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        NSArray *sections = DYNextCatalogSections();
        self.items = index < sections.count ? sections[index][@"items"] : @[];
        self.title = title;
    }
    return self;
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.items.count;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *item = self.items[indexPath.row];
    NSString *type = item[@"type"];
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:type]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:type];
    cell.textLabel.text = item[@"title"];
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([type isEqualToString:@"switch"]) {
        UISwitch *toggle = [UISwitch new];
        toggle.on = [defaults boolForKey:item[@"key"]];
        toggle.tag = indexPath.row;
        [toggle addTarget:self action:@selector(toggleChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        cell.detailTextLabel.text = nil;
    } else if ([type isEqualToString:@"picker"]) {
        id value = [defaults objectForKey:item[@"key"]];
        cell.detailTextLabel.text = value ? [NSString stringWithFormat:@"%@", value] : @"默认";
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    } else {
        id value = [defaults objectForKey:item[@"key"]];
        cell.detailTextLabel.text = [value isKindOfClass:NSString.class] && [value length]
            ? value : item[@"placeholder"];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    }
    return cell;
}
- (void)toggleChanged:(UISwitch *)sender {
    NSDictionary *item = self.items[sender.tag];
    [NSUserDefaults.standardUserDefaults setBool:sender.isOn forKey:item[@"key"]];
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *item = self.items[indexPath.row];
    NSString *type = item[@"type"];
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([type isEqualToString:@"picker"]) {
        NSArray *options = [item[@"key"] isEqualToString:@"DYYYLiveQuality"]
            ? @[@"蓝光帧彩", @"蓝光", @"超清", @"高清", @"标清", @"自动"]
            : @[@0.75, @1.0, @1.25, @1.5, @2.0, @2.5, @3.0];
        UIAlertController *alert = [UIAlertController
            alertControllerWithTitle:item[@"title"] message:nil
            preferredStyle:UIAlertControllerStyleActionSheet];
        for (id option in options) {
            [alert addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@", option]
                style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                    [defaults setObject:option forKey:item[@"key"]];
                    [tableView reloadRowsAtIndexPaths:@[indexPath]
                        withRowAnimation:UITableViewRowAnimationNone];
                }]];
        }
        [alert addAction:[UIAlertAction actionWithTitle:@"取消"
            style:UIAlertActionStyleCancel handler:nil]];
        alert.popoverPresentationController.sourceView =
            [tableView cellForRowAtIndexPath:indexPath];
        [self presentViewController:alert animated:YES completion:nil];
    } else if ([type isEqualToString:@"textfield"]) {
        UIAlertController *alert = [UIAlertController
            alertControllerWithTitle:item[@"title"] message:item[@"placeholder"]
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
            id value = [defaults objectForKey:item[@"key"]];
            field.text = [value isKindOfClass:NSString.class] ? value : nil;
            field.placeholder = item[@"placeholder"];
        }];
        [alert addAction:[UIAlertAction actionWithTitle:@"保存"
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                NSString *text = alert.textFields.firstObject.text ?: @"";
                if (text.length) [defaults setObject:text forKey:item[@"key"]];
                else [defaults removeObjectForKey:item[@"key"]];
                [tableView reloadRowsAtIndexPaths:@[indexPath]
                    withRowAnimation:UITableViewRowAnimationNone];
            }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"取消"
            style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
    }
}
@end

// ---------- About ----------
@interface DYNextAboutController : UITableViewController
@end
@implementation DYNextAboutController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"关于 DYNext";
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 2 : 1;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"版本信息" : @"说明";
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"about"]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"about"];
    if (indexPath.section == 0 && indexPath.row == 0) {
        cell.textLabel.text = @"插件名称"; cell.detailTextLabel.text = @"DYNext";
    } else if (indexPath.section == 0) {
        cell.textLabel.text = @"版本"; cell.detailTextLabel.text = @"0.4.x";
    } else {
        cell.textLabel.text = @"完全免费，付费购买请退款举报";
        cell.detailTextLabel.text = nil;
    }
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}
@end

// ---------- Grouped home (single DYNext entry) ----------
@interface DYExtraHomeController : UITableViewController
@property (nonatomic, strong) NSArray<NSDictionary *> *sections;
@end

static NSDictionary *DYNextRow(NSString *title, NSString *detail, NSString *action) {
    return @{@"title": title, @"detail": detail ?: @"", @"action": action};
}
static NSDictionary *DYNextPageRow(NSString *title, NSString *detail, NSString *page) {
    return DYNextRow(title, detail, [@"page:" stringByAppendingString:page]);
}
static NSDictionary *DYNextCatalogRow(NSString *title, NSString *detail, NSUInteger index) {
    return DYNextRow(title, detail, [NSString stringWithFormat:@"catalog:%lu", (unsigned long)index]);
}

@implementation DYExtraHomeController
- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"DYNext";
    // Liquid-glass home (self-written, DYins-style structure): gradient
    // backdrop, translucent glass hero card with streaming-light edge,
    // four grouped sections of glass rows.
    UIView *backdrop = [[UIView alloc] initWithFrame:self.view.bounds];
    backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    CAGradientLayer *bg = [CAGradientLayer layer];
    bg.frame = backdrop.bounds;
    bg.colors = @[(id)[UIColor colorWithRed:0.85 green:0.90 blue:1.0 alpha:1].CGColor,
                  (id)[UIColor colorWithRed:0.96 green:0.90 blue:1.0 alpha:1].CGColor,
                  (id)[UIColor colorWithRed:1.0 green:0.93 blue:0.90 alpha:1].CGColor];
    bg.startPoint = CGPointMake(0, 0); bg.endPoint = CGPointMake(1, 1);
    [backdrop.layer addSublayer:bg];
    self.tableView.backgroundView = backdrop;
    self.tableView.backgroundColor = UIColor.clearColor;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
            target:self action:@selector(dynextClose)];
    CGFloat width = self.view.bounds.size.width;
    UIView *hero = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 132)];
    UIVisualEffectView *card = [[UIVisualEffectView alloc]
        initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial]];
    card.frame = CGRectMake(16, 12, width - 32, 108);
    card.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    card.layer.cornerRadius = 24;
    card.layer.masksToBounds = YES;
    card.layer.borderWidth = 1;
    card.layer.borderColor = [UIColor.whiteColor colorWithAlphaComponent:0.65].CGColor;
    // Streaming-light edge: animated gradient ring around the hero card.
    CAGradientLayer *ring = [CAGradientLayer layer];
    ring.frame = card.bounds;
    ring.colors = @[(id)UIColor.systemBlueColor.CGColor, (id)UIColor.systemPurpleColor.CGColor,
                    (id)UIColor.systemPinkColor.CGColor, (id)UIColor.systemBlueColor.CGColor];
    ring.startPoint = CGPointMake(0, 0); ring.endPoint = CGPointMake(1, 1);
    CAShapeLayer *ringMask = [CAShapeLayer layer];
    ringMask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(card.bounds, 1, 1)
        cornerRadius:23].CGPath;
    ringMask.fillColor = UIColor.clearColor.CGColor;
    ringMask.strokeColor = UIColor.whiteColor.CGColor;
    ringMask.lineWidth = 2;
    ring.mask = ringMask;
    [card.layer addSublayer:ring];
    CABasicAnimation *flow = [CABasicAnimation animationWithKeyPath:@"locations"];
    flow.fromValue = @[@0.0, @0.33, @0.66, @1.0];
    flow.toValue = @[@0.33, @0.66, @1.0, @1.33];
    flow.duration = 3.0;
    flow.repeatCount = HUGE_VALF;
    [ring addAnimation:flow forKey:@"stream"];
    UILabel *name = [[UILabel alloc] initWithFrame:CGRectMake(20, 14, card.bounds.size.width - 40, 36)];
    name.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    name.text = @"DYNext";
    name.font = [UIFont boldSystemFontOfSize:30];
    [card.contentView addSubview:name];
    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(20, 54, card.bounds.size.width - 40, 20)];
    sub.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    sub.text = @"视觉与美化 · 工具与下载 · 净化与过滤 · 插件与服务";
    sub.font = [UIFont systemFontOfSize:13];
    sub.textColor = UIColor.secondaryLabelColor;
    [card.contentView addSubview:sub];
    UILabel *auth = [[UILabel alloc] initWithFrame:CGRectMake(20, 78, card.bounds.size.width - 40, 20)];
    auth.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    auth.text = DYFollowAuth.isAuthorized ? @"授权状态：已授权" : @"授权状态：未授权（在下方「插件与服务」关注解锁）";
    auth.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    auth.textColor = DYFollowAuth.isAuthorized ? UIColor.systemGreenColor : UIColor.systemOrangeColor;
    [card.contentView addSubview:auth];
    [hero addSubview:card];
    self.tableView.tableHeaderView = hero;
    self.sections = @[
        @{@"title": @"视觉与美化", @"rows": @[
            DYNextRow(@"皮肤装扮", @"壁纸/玻璃/粒子/Dock/分享码", @"skin"),
            DYNextPageRow(@"外观设置", @"主题与点缀色", @"appearance"),
            DYNextPageRow(@"播放界面比例", @"右侧栏、昵称与文案大小", @"playbackScale"),
            DYNextCatalogRow(@"界面透明与缩放", @"顶栏/全局透明、元素缩放、底栏标题", 1),
            DYNextCatalogRow(@"隐藏设置", @"底栏/侧栏/按钮/标签隐藏", 2),
            DYNextCatalogRow(@"顶栏移除", @"推荐/关注/精选等频道移除", 3),
        ]},
        @{@"title": @"工具与下载", @"rows": @[
            DYNextPageRow(@"消息留存", @"防撤回、会话记录与作品预览", @"recall"),
            DYNextPageRow(@"编辑历史", @"消息原文、编辑版本与提醒", @"edit"),
            DYNextPageRow(@"特别关注", @"联系人变化与动态档案", @"radar"),
            DYNextPageRow(@"聊天火花", @"本机火花状态与天数", @"spark"),
            DYNextPageRow(@"时间标签", @"聊天消息时间格式、位置与颜色", @"time"),
            DYNextPageRow(@"群消息提醒", @"新群免打扰、折叠群特殊通知", @"newGroupMute"),
            DYNextPageRow(@"直播信息", @"在线人数、开播时长与样式", @"liveInfo"),
            DYNextPageRow(@"直播数据", @"人气榜、观众送礼值与个人贡献", @"liveAnalysis"),
            DYNextPageRow(@"直播身份", @"游客身份与 ttwid 设置", @"liveIdentity"),
            DYNextPageRow(@"直播悬浮入口", @"统一收纳、贴边与透明度", @"liveEntries"),
            DYNextPageRow(@"直播自动点赞", @"直播间双击启动与次数设置", @"liveLike"),
            DYNextPageRow(@"灯牌助手", @"已点亮灯牌 · 1 钻续灯", @"lamp"),
            DYNextPageRow(@"红包助手", @"自动抢红包、提醒与参与记录", @"redEnvelope"),
            DYNextPageRow(@"福袋助手", @"参与条件、提醒与福袋记录", @"lucky"),
            DYNextPageRow(@"PK进度条", @"两端精确分与交界差值", @"livePK"),
            DYNextPageRow(@"连线主播人数", @"PK 与多人连线房间在线人数", @"seatAudience"),
            DYNextPageRow(@"超级福袋助手", @"自动参与、提醒与参与记录", @"superLucky"),
            DYNextPageRow(@"直播定时弹幕", @"预选内容、发送间隔与定时任务", @"liveTools"),
            DYNextPageRow(@"粉丝团自动签到", @"主播多选 · 每日时间 · 免费签到", @"fansCheckin"),
            DYNextPageRow(@"直播自动领积分", @"前台静默领取 · 跨日重置", @"livePoints"),
            DYNextPageRow(@"作品解析", @"分享按钮排序、作品下载与弹窗外观", @"shareParser"),
            DYNextPageRow(@"视频播放", @"倍速、全屏与广告章节跳过", @"playback"),
            DYNextPageRow(@"拍摄增强", @"普通视频拍摄上限 99999 秒", @"recording"),
            DYNextPageRow(@"自动播放", @"作品连播与直播卡片停留时间", @"autoPlay"),
            DYNextPageRow(@"评论设置", @"评论排序、正文展开与蓝字", @"comments"),
            DYNextPageRow(@"评论可见", @"评论可见范围设置", @"commentVisibility"),
            DYNextPageRow(@"操作确认", @"作品与评论互动防误触", @"confirm"),
            DYNextPageRow(@"星牌查询", @"消费等级与粉丝灯牌", @"fans"),
            DYNextPageRow(@"主页与隐私", @"默认作品页与记录上传设置", @"profilePrivacy"),
            DYNextPageRow(@"底栏标签", @"底栏文字自定义", @"tabLabels"),
            DYNextCatalogRow(@"面板设置", @"长按/双击面板保存与动作", 5),
            DYNextCatalogRow(@"功能设置", @"双击评论、保存头像表情等", 6),
            DYNextCatalogRow(@"悬浮按钮", @"快捷倍速与一键清屏", 7),
            DYNextRow(@"自定义解析保存", @"填自己的解析接口，无水印保存", @"parse"),
            DYNextRow(@"音乐搜索", @"公开音乐源搜索播放", @"music"),
        ]},
        @{@"title": @"净化与过滤", @"rows": @[
            DYNextCatalogRow(@"基本与过滤", @"弹幕改色、倍速、推荐过滤、净化全屏", 0),
            DYNextCatalogRow(@"隐藏面板", @"长按面板项目精简", 4),
            DYNextPageRow(@"测试功能", @"疑似广告过滤", @"experimental"),
            DYNextPageRow(@"列表清理", @"作品与关注清理，分类筛选", @"listClear"),
            DYNextPageRow(@"缓存管理", @"空间占用、清理与自动整理", @"cache"),
        ]},
        @{@"title": @"插件与服务", @"rows": @[
            DYNextRow(@"授权状态", DYFollowAuth.authConfigured
                ? (DYFollowAuth.isAuthorized ? @"已授权" : @"未授权，点击关注解锁")
                : @"未配置作者 UID，全部可用", @"auth"),
            DYNextPageRow(@"账号切换", @"长按底栏“我”切换或登录账号", @"accountSwitch"),
            DYNextPageRow(@"数字自定义", @"主页与作品数字，仅本机显示", @"displayStats"),
            DYNextPageRow(@"快捷设置小窗", @"长按底栏我 · 三指双击", @"quickSettings.preferences"),
            DYNextPageRow(@"Toast 提示中心", @"总开关与各功能提示", @"toast.preferences"),
            DYNextRow(@"配置备份与服务", @"备份/反馈/建议/更新日志", @"services"),
            DYNextRow(@"诊断导出", @"导出运行状态文本，便于排障", @"diag"),
            DYNextRow(@"关于 DYNext", @"版本信息与说明", @"about"),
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
    cell.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.45];
    cell.layer.cornerRadius = 14;
    cell.layer.masksToBounds = YES;
    cell.layer.borderWidth = 0.5;
    cell.layer.borderColor = [UIColor.whiteColor colorWithAlphaComponent:0.6].CGColor;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *row = self.sections[indexPath.section][@"rows"][indexPath.row];
    NSString *action = row[@"action"];
    UIViewController *next = nil;
    if ([action hasPrefix:@"page:"]) {
        next = [[DYNextPageController alloc] initWithPage:[action substringFromIndex:5]
            title:row[@"title"]];
    } else if ([action hasPrefix:@"catalog:"]) {
        NSUInteger index = [[action substringFromIndex:8] integerValue];
        next = [[DYNextCatalogController alloc] initWithSectionIndex:index title:row[@"title"]];
    } else if ([action isEqualToString:@"parse"]) {
        next = [DYExtraParseController new];
    } else if ([action isEqualToString:@"music"]) {
        next = [DYExtraMusicController new];
    } else if ([action isEqualToString:@"auth"]) {
        next = [DYFollowAuth authViewController];
    } else if ([action isEqualToString:@"skin"]) {
        Class cls = NSClassFromString(@"DYNskinSettingsController");
        if (cls) next = [cls new];
    } else if ([action isEqualToString:@"services"]) {
        Class cls = NSClassFromString(@"DYNextPluginServicesController");
        if (cls) next = [cls new];
    } else if ([action isEqualToString:@"about"]) {
        next = [DYNextAboutController new];
    } else if ([action isEqualToString:@"diag"]) {
        NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"dynext-diagnostics.txt"];
        [DYExtraDiagnosticsText() writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
        UIActivityViewController *share = [[UIActivityViewController alloc]
            initWithActivityItems:@[[NSURL fileURLWithPath:path]] applicationActivities:nil];
        [self presentViewController:share animated:YES completion:nil];
        return;
    }
    if (next) [self.navigationController pushViewController:next animated:YES];
    else DYExtraAlert(self, row[@"title"], @"该页面暂不可用。");
}
@end

@implementation DYExtraTools
+ (UIViewController *)homeViewController {
    return [DYExtraHomeController new];
}
@end
