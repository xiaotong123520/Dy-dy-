// DYLiteXuuZConfig.m — see header. Original clean-room implementation,
// DYLiteCore API only (DYLBool/DYLString/DYLSet*/DYLDefaults/DYLTopVC/
// DYLToast/DYLPostSettingsChanged). ARC.

#import "DYLiteXuuZConfig.h"
#import "DYLiteCore.h"

static NSString *const kEnabled = @"xuuz.config.enabled";
static NSString *const kIconMap = @"xuuz.config.iconMap";

/// Import caps: a settings document is small; anything bigger is not one.
static const NSUInteger kMaxImportBytes = 2 * 1024 * 1024;
static const NSUInteger kMaxImportKeys  = 2000;
static const NSUInteger kMaxStringBytes = 256 * 1024;

#pragma mark - Key whitelist / secret filter

/// Prefixes of every DYLite-owned defaults key family. Anything outside
/// this list (host-app keys that leak into dictionaryRepresentation,
/// foreign payloads, ...) is never exported and never imported.
static NSArray<NSString *> *DYLXConfigPrefixes(void) {
    static NSArray<NSString *> *prefixes = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        prefixes = @[ @"extra.", @"gap.", @"visual.", @"tool.", @"live.",
                      @"comment.", @"filter.", @"batch.", @"chat.",
                      @"service.", @"fans.", @"play.", @"transform.",
                      @"bubble.", @"board.", @"entry.", @"voice.", @"piece.",
                      @"shareCard.", @"msgHeader.", @"music.", @"musicViz.",
                      @"float.", @"wallpaper.", @"marquee.", @"dy3.",
                      @"toolbox.", @"xuuz." ];
    });
    return prefixes;
}

/// YES for keys that must never leave or enter the device through this
/// module: authorization state and anything secret-looking. Checked before
/// the whitelist, so no whitelisted prefix can smuggle one through.
static BOOL DYLXConfigKeyIsForbidden(NSString *key) {
    NSString *lower = key.lowercaseString;
    if ([lower hasPrefix:@"auth."]) return YES;
    static NSArray<NSString *> *needles = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        needles = @[ @"token", @"cookie", @"password", @"passwd", @"secret",
                     @"apikey", @"api_key", @"aikey", @"credential",
                     @"session", @"login", @"privatekey", @"private_key" ];
    });
    for (NSString *needle in needles) {
        if ([lower containsString:needle]) return YES;
    }
    return NO;
}

static BOOL DYLXConfigKeyIsAllowed(NSString *key) {
    if (![key isKindOfClass:[NSString class]] || key.length == 0) return NO;
    if (DYLXConfigKeyIsForbidden(key)) return NO;
    for (NSString *prefix in DYLXConfigPrefixes()) {
        if ([key hasPrefix:prefix] && key.length > prefix.length) return YES;
    }
    return NO;
}

#pragma mark - JSON-safe value sanitising

/// Returns a JSON-safe copy of value, or nil if it contains anything that
/// cannot round-trip through JSON (NSData, NSDate, custom objects, NaN...).
static id _Nullable DYLXConfigSanitize(id value, NSUInteger depth) {
    if (depth > 8) return nil;
    if ([value isKindOfClass:[NSString class]]) {
        if ([(NSString *)value lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > kMaxStringBytes) return nil;
        return value;
    }
    if ([value isKindOfClass:[NSNumber class]]) {
        double d = [(NSNumber *)value doubleValue];
        if (d != d || d == HUGE_VAL || d == -HUGE_VAL) return nil; // NaN / inf
        return value;
    }
    if ([value isKindOfClass:[NSArray class]]) {
        NSMutableArray *out = [NSMutableArray arrayWithCapacity:[(NSArray *)value count]];
        for (id item in (NSArray *)value) {
            id clean = DYLXConfigSanitize(item, depth + 1);
            if (!clean) return nil;
            [out addObject:clean];
        }
        return out;
    }
    if ([value isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        for (id k in (NSDictionary *)value) {
            if (![k isKindOfClass:[NSString class]]) return nil;
            id clean = DYLXConfigSanitize([(NSDictionary *)value objectForKey:k], depth + 1);
            if (!clean) return nil;
            out[k] = clean;
        }
        return out;
    }
    return nil;
}

#pragma mark - Export / import core

/// All exportable settings: whitelisted, non-secret, JSON-safe entries of
/// the DYLite defaults suite.
static NSDictionary<NSString *, id> *DYLXConfigCollectSettings(void) {
    NSDictionary *all = [DYLDefaults() dictionaryRepresentation];
    NSMutableDictionary<NSString *, id> *out = [NSMutableDictionary dictionary];
    for (NSString *key in all) {
        if (!DYLXConfigKeyIsAllowed(key)) continue;
        id clean = DYLXConfigSanitize(all[key], 0);
        if (clean) out[key] = clean;
    }
    return out;
}

static NSString *DYLXConfigExportJSON(void) {
    NSDictionary *settings = DYLXConfigCollectSettings();
    NSISO8601DateFormatter *fmt = [[NSISO8601DateFormatter alloc] init];
    NSDictionary *doc = @{ @"format": @"DYLiteConfig",
                           @"version": @1,
                           @"exportedAt": [fmt stringFromDate:[NSDate date]],
                           @"suite": DYLiteSuiteName,
                           @"settings": settings };
    NSData *data = [NSJSONSerialization dataWithJSONObject:doc
                                                   options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys
                                                     error:nil];
    if (!data) return @"{}";
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"{}";
}

/// Parses pasted JSON (envelope with "settings", or a bare settings
/// dictionary). On success returns the validated key/value pairs to apply
/// and fills skippedOut with rejected keys; returns nil + errorOut when the
/// document itself is unusable.
static NSDictionary<NSString *, id> * _Nullable DYLXConfigParseImport(
        NSString *json, NSArray<NSString *> * _Nullable * _Nullable skippedOut,
        NSString * _Nullable * _Nullable errorOut) {
    NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
    if (data.length == 0) { if (errorOut) *errorOut = @"内容为空"; return nil; }
    if (data.length > kMaxImportBytes) {
        if (errorOut) *errorOut = @"内容过大，不像一份插件设置导出";
        return nil;
    }
    NSError *error = nil;
    id root = [NSJSONSerialization JSONObjectWithData:data options:0 error:&error];
    if (![root isKindOfClass:[NSDictionary class]]) {
        if (errorOut) *errorOut = @"不是有效的 JSON 对象";
        return nil;
    }
    NSDictionary *settings = nil;
    id inner = [(NSDictionary *)root objectForKey:@"settings"];
    if ([inner isKindOfClass:[NSDictionary class]]) {
        settings = inner;
    } else if (inner == nil) {
        settings = (NSDictionary *)root; // bare settings dictionary
    } else {
        if (errorOut) *errorOut = @"settings 字段不是对象";
        return nil;
    }
    if (settings.count > kMaxImportKeys) {
        if (errorOut) *errorOut = @"键数量过多，不像一份插件设置导出";
        return nil;
    }
    NSMutableDictionary<NSString *, id> *accepted = [NSMutableDictionary dictionary];
    NSMutableArray<NSString *> *skipped = [NSMutableArray array];
    for (NSString *key in settings) {
        id clean = DYLXConfigKeyIsAllowed(key)
                       ? DYLXConfigSanitize(settings[key], 0) : nil;
        if (clean) accepted[key] = clean;
        else [skipped addObject:key];
    }
    if (skippedOut) *skippedOut = [skipped sortedArrayUsingSelector:@selector(compare:)];
    return accepted;
}

/// Merge-applies validated settings. Returns the number of keys written.
static NSUInteger DYLXConfigApplyImport(NSDictionary<NSString *, id> *settings) {
    NSUserDefaults *defaults = DYLDefaults();
    for (NSString *key in settings) {
        [defaults setObject:settings[key] forKey:key];
    }
    [defaults synchronize];
    DYLPostSettingsChanged(nil);
    return settings.count;
}

#pragma mark - Icon mapping records

/// iconName -> local image path, decoded from xuuz.config.iconMap.
static NSMutableDictionary<NSString *, NSString *> *DYLXConfigIconMap(void) {
    NSMutableDictionary<NSString *, NSString *> *map = [NSMutableDictionary dictionary];
    NSString *json = DYLString(kIconMap);
    if (json.length == 0) return map;
    id root = [NSJSONSerialization JSONObjectWithData:
                   [json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    if (![root isKindOfClass:[NSDictionary class]]) return map;
    for (id key in (NSDictionary *)root) {
        id value = [(NSDictionary *)root objectForKey:key];
        if ([key isKindOfClass:[NSString class]] && [value isKindOfClass:[NSString class]] &&
            [(NSString *)key length] > 0 && [(NSString *)value length] > 0) {
            map[key] = value;
        }
    }
    return map;
}

static void DYLXConfigSaveIconMap(NSDictionary<NSString *, NSString *> *map) {
    if (map.count == 0) {
        DYLSetString(kIconMap, nil); // empty map == original icons
    } else {
        NSData *data = [NSJSONSerialization dataWithJSONObject:map
                                                       options:NSJSONWritingSortedKeys
                                                         error:nil];
        NSString *json = data ? [[NSString alloc] initWithData:data
                                                      encoding:NSUTF8StringEncoding] : nil;
        DYLSetString(kIconMap, json);
    }
    DYLPostSettingsChanged(kIconMap);
}

/// Resolves a stored path for existence checks / thumbnails: "~" expands,
/// relative paths are taken from Documents. The stored string itself is
/// never rewritten.
static NSString *DYLXConfigResolvedPath(NSString *path) {
    NSString *expanded = [path stringByExpandingTildeInPath];
    if ([expanded isAbsolutePath]) return expanded;
    NSString *docs = NSSearchPathForDirectoriesInDomains(
        NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return docs ? [docs stringByAppendingPathComponent:expanded] : expanded;
}

#pragma mark - Shared UI helpers

static BOOL DYLXConfigEnabled(void) { return DYLBool(kEnabled, NO); }

/// Gate for panel actions. The panel itself always opens (so the switch is
/// reachable); actions ask for the switch first, like other DYLite modules.
static BOOL DYLXConfigRequireEnabled(UIViewController *from) {
    if (DYLXConfigEnabled()) return YES;
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"未开启"
                         message:@"先打开「配置与图标」开关，再使用导出 / 恢复 / 图标映射。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好"
                                              style:UIAlertActionStyleDefault
                                            handler:nil]];
    [from presentViewController:alert animated:YES completion:nil];
    return NO;
}

static void DYLXConfigPush(UIViewController *from, UIViewController *page) {
    if (from.navigationController) {
        [from.navigationController pushViewController:page animated:YES];
    } else {
        UINavigationController *nav =
            [[UINavigationController alloc] initWithRootViewController:page];
        [from presentViewController:nav animated:YES completion:nil];
    }
}

static UITableViewCell *DYLXConfigCell(UITableView *tableView, NSString *reuseId,
                                       UITableViewCellStyle style) {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:reuseId];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:style reuseIdentifier:reuseId];
    }
    return cell;
}

#pragma mark - Export page

@interface DYLXConfigExportVC : UIViewController
@property (nonatomic, strong) UITextView *textView;
@property (nonatomic, copy) NSString *json;
@end

@implementation DYLXConfigExportVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"导出插件设置";
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];

    self.json = DYLXConfigExportJSON();
    NSUInteger count = DYLXConfigCollectSettings().count;
    NSUInteger bytes = [self.json lengthOfBytesUsingEncoding:NSUTF8StringEncoding];

    UILabel *info = [[UILabel alloc] init];
    info.numberOfLines = 0;
    info.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    info.textColor = [UIColor secondaryLabelColor];
    info.text = [NSString stringWithFormat:
        @"共 %lu 个设置键，约 %lu KB。只包含 DYLite 插件设置；"
         "授权状态、API Key / Token / Cookie 等密钥与登录数据永不导出。"
         "导出内容可能含个人备注与本地路径，分享前请确认。",
        (unsigned long)count, (unsigned long)((bytes + 1023) / 1024)];
    info.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:info];

    self.textView = [[UITextView alloc] init];
    self.textView.editable = NO;
    self.textView.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    self.textView.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.textView.layer.cornerRadius = 10;
    self.textView.text = self.json;
    self.textView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.textView];

    UIButton *copyButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [copyButton setTitle:@"复制 JSON" forState:UIControlStateNormal];
    copyButton.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    [copyButton addTarget:self action:@selector(copyTapped)
         forControlEvents:UIControlEventTouchUpInside];

    UIButton *shareButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [shareButton setTitle:@"分享…" forState:UIControlStateNormal];
    shareButton.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    [shareButton addTarget:self action:@selector(shareTapped:)
          forControlEvents:UIControlEventTouchUpInside];

    UIStackView *buttons = [[UIStackView alloc]
        initWithArrangedSubviews:@[ copyButton, shareButton ]];
    buttons.axis = UILayoutConstraintAxisHorizontal;
    buttons.distribution = UIStackViewDistributionFillEqually;
    buttons.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:buttons];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [info.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12],
        [info.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [info.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [self.textView.topAnchor constraintEqualToAnchor:info.bottomAnchor constant:12],
        [self.textView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [self.textView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [buttons.topAnchor constraintEqualToAnchor:self.textView.bottomAnchor constant:12],
        [buttons.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [buttons.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [buttons.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-12],
        [buttons.heightAnchor constraintEqualToConstant:44],
    ]];
}

- (void)copyTapped {
    [UIPasteboard generalPasteboard].string = self.json;
    DYLToast(@"设置 JSON 已复制");
}

- (void)shareTapped:(UIButton *)sender {
    UIActivityViewController *share = [[UIActivityViewController alloc]
        initWithActivityItems:@[ self.json ] applicationActivities:nil];
    share.popoverPresentationController.sourceView = sender;
    share.popoverPresentationController.sourceRect = sender.bounds;
    [self presentViewController:share animated:YES completion:nil];
}

@end

#pragma mark - Import page

@interface DYLXConfigImportVC : UIViewController
@property (nonatomic, strong) UITextView *textView;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIButton *applyButton;
@property (nonatomic, copy, nullable) NSDictionary<NSString *, id> *pending;
@end

@implementation DYLXConfigImportVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"恢复插件设置";
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];

    UILabel *info = [[UILabel alloc] init];
    info.numberOfLines = 0;
    info.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    info.textColor = [UIColor secondaryLabelColor];
    info.text = @"粘贴之前导出的设置 JSON，先校验再恢复。恢复是合并写入："
                 "同名键被覆盖，其余设置不动。白名单之外的键、授权状态与"
                 "密钥 / 登录类键会被拒绝并列出，不会写入。";
    info.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:info];

    self.textView = [[UITextView alloc] init];
    self.textView.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    self.textView.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.textView.layer.cornerRadius = 10;
    self.textView.autocorrectionType = UITextAutocorrectionTypeNo;
    self.textView.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.textView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.textView];

    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.numberOfLines = 0;
    self.statusLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.statusLabel.textColor = [UIColor secondaryLabelColor];
    self.statusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.statusLabel];

    UIButton *pasteButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [pasteButton setTitle:@"从剪贴板粘贴" forState:UIControlStateNormal];
    [pasteButton addTarget:self action:@selector(pasteTapped)
          forControlEvents:UIControlEventTouchUpInside];

    UIButton *checkButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [checkButton setTitle:@"校验" forState:UIControlStateNormal];
    [checkButton addTarget:self action:@selector(checkTapped)
          forControlEvents:UIControlEventTouchUpInside];

    self.applyButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.applyButton setTitle:@"确认恢复" forState:UIControlStateNormal];
    self.applyButton.titleLabel.font =
        [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    self.applyButton.enabled = NO;
    [self.applyButton addTarget:self action:@selector(applyTapped)
               forControlEvents:UIControlEventTouchUpInside];

    UIStackView *buttons = [[UIStackView alloc]
        initWithArrangedSubviews:@[ pasteButton, checkButton, self.applyButton ]];
    buttons.axis = UILayoutConstraintAxisHorizontal;
    buttons.distribution = UIStackViewDistributionFillEqually;
    buttons.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:buttons];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [info.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12],
        [info.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [info.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [self.textView.topAnchor constraintEqualToAnchor:info.bottomAnchor constant:12],
        [self.textView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [self.textView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [self.textView.heightAnchor constraintGreaterThanOrEqualToConstant:160],
        [self.statusLabel.topAnchor constraintEqualToAnchor:self.textView.bottomAnchor constant:8],
        [self.statusLabel.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [self.statusLabel.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [buttons.topAnchor constraintEqualToAnchor:self.statusLabel.bottomAnchor constant:8],
        [buttons.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [buttons.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [buttons.bottomAnchor constraintLessThanOrEqualToAnchor:safe.bottomAnchor constant:-12],
        [buttons.heightAnchor constraintEqualToConstant:44],
    ]];
}

- (void)pasteTapped {
    NSString *clip = [UIPasteboard generalPasteboard].string;
    if (clip.length == 0) {
        self.statusLabel.text = @"剪贴板里没有文本。";
        return;
    }
    self.textView.text = clip;
    [self checkTapped];
}

- (void)checkTapped {
    NSArray<NSString *> *skipped = nil;
    NSString *error = nil;
    NSDictionary<NSString *, id> *accepted =
        DYLXConfigParseImport(self.textView.text ?: @"", &skipped, &error);
    self.pending = accepted;
    self.applyButton.enabled = (accepted.count > 0);
    if (!accepted) {
        self.statusLabel.text = [NSString stringWithFormat:@"校验失败：%@。", error ?: @"未知错误"];
        return;
    }
    NSMutableString *status = [NSMutableString stringWithFormat:
        @"校验通过：可恢复 %lu 个键。", (unsigned long)accepted.count];
    if (skipped.count > 0) {
        [status appendFormat:@"拒绝 %lu 个键（白名单外 / 授权 / 密钥类）：%@",
            (unsigned long)skipped.count,
            [skipped componentsJoinedByString:@"、"]];
    }
    if (accepted.count == 0) [status appendString:@"没有可恢复的内容。"];
    self.statusLabel.text = status;
}

- (void)applyTapped {
    if (self.pending.count == 0) return;
    NSUInteger applied = DYLXConfigApplyImport(self.pending);
    self.pending = nil;
    self.applyButton.enabled = NO;
    self.statusLabel.text = [NSString stringWithFormat:
        @"已恢复 %lu 个设置键，相关开关即时生效（个别功能可能需重进页面）。",
        (unsigned long)applied];
    DYLToast(@"插件设置已恢复");
}

@end

#pragma mark - Icon mapping page

@interface DYLXConfigIconVC : UITableViewController
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *map;
@property (nonatomic, copy) NSArray<NSString *> *names;
@end

@implementation DYLXConfigIconVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"图标映射素材";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                             target:self
                             action:@selector(addTapped)];
    [self reload];
}

- (void)reload {
    self.map = DYLXConfigIconMap();
    self.names = [self.map.allKeys sortedArrayUsingSelector:@selector(compare:)];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? (NSInteger)MAX(self.names.count, 1) : 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"图标名 = 本地图片路径" : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return @"映射记录存 xuuz.config.iconMap（JSON）。相对路径按 Documents 解析；"
                "文件不存在的记录会标注，补齐文件后自动可用。点一行可修改，左滑可删除单条。";
    }
    return @"清空全部映射后，图标恢复为原始图标。";
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 1) {
        UITableViewCell *cell = DYLXConfigCell(tableView, @"restore",
                                               UITableViewCellStyleDefault);
        cell.textLabel.text = @"恢复原始图标（清空全部映射）";
        cell.textLabel.textColor = [UIColor systemRedColor];
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
        cell.accessoryType = UITableViewCellAccessoryNone;
        cell.imageView.image = nil;
        return cell;
    }
    if (self.names.count == 0) {
        UITableViewCell *cell = DYLXConfigCell(tableView, @"empty",
                                               UITableViewCellStyleDefault);
        cell.textLabel.text = @"暂无映射，点右上角 + 新增";
        cell.textLabel.textColor = [UIColor secondaryLabelColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.accessoryType = UITableViewCellAccessoryNone;
        cell.imageView.image = nil;
        return cell;
    }
    NSString *name = self.names[(NSUInteger)indexPath.row];
    NSString *path = self.map[name];
    NSString *resolved = DYLXConfigResolvedPath(path);
    BOOL exists = [[NSFileManager defaultManager] fileExistsAtPath:resolved];
    UITableViewCell *cell = DYLXConfigCell(tableView, @"icon",
                                           UITableViewCellStyleSubtitle);
    cell.textLabel.text = name;
    cell.detailTextLabel.text = exists ? path
        : [NSString stringWithFormat:@"%@（文件不存在）", path];
    cell.detailTextLabel.textColor = exists ? [UIColor secondaryLabelColor]
                                            : [UIColor systemOrangeColor];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    UIImage *thumb = exists ? [UIImage imageWithContentsOfFile:resolved] : nil;
    cell.imageView.image = thumb;
    cell.imageView.contentMode = UIViewContentModeScaleAspectFit;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1) {
        [self restoreOriginalTapped];
        return;
    }
    if (self.names.count == 0) return;
    NSString *name = self.names[(NSUInteger)indexPath.row];
    [self editName:name path:self.map[name]];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == 0 && self.names.count > 0;
}

- (void)tableView:(UITableView *)tableView
    commitEditingStyle:(UITableViewCellEditingStyle)editingStyle
     forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete) return;
    NSString *name = self.names[(NSUInteger)indexPath.row];
    [self.map removeObjectForKey:name];
    DYLXConfigSaveIconMap(self.map);
    [self reload];
    DYLToast(@"已删除该图标映射");
}

- (void)addTapped {
    [self editName:@"" path:@""];
}

- (void)editName:(NSString *)name path:(NSString *)path {
    BOOL isNew = (name.length == 0);
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:isNew ? @"新增图标映射" : @"修改图标映射"
                         message:@"图标名与本地图片路径一一对应。路径可填绝对路径，"
                                  "或相对 Documents 的路径。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"图标名";
        field.text = name;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"本地图片路径，如 icons/like.png";
        field.text = path;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"保存"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        NSString *newName = [alert.textFields[0].text
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSString *newPath = [alert.textFields[1].text
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (newName.length == 0 || newPath.length == 0 ||
            [newName containsString:@"="] || [newName containsString:@"\n"]) {
            DYLToast(@"图标名与路径都不能为空，图标名不能含 =");
            return;
        }
        NSMutableDictionary<NSString *, NSString *> *map = DYLXConfigIconMap();
        if (!isNew && ![newName isEqualToString:name]) {
            [map removeObjectForKey:name];
        }
        map[newName] = newPath;
        DYLXConfigSaveIconMap(map);
        [weakSelf reload];
        BOOL exists = [[NSFileManager defaultManager]
            fileExistsAtPath:DYLXConfigResolvedPath(newPath)];
        DYLToast(exists ? @"图标映射已保存"
                        : @"映射已保存，但该路径下暂无文件");
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消"
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)restoreOriginalTapped {
    if (self.map.count == 0) {
        DYLToast(@"当前没有图标映射，已是原始图标");
        return;
    }
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"恢复原始图标？"
                         message:[NSString stringWithFormat:
                             @"将清空全部 %lu 条图标映射记录，图标恢复为原始图标。"
                              "本地图片文件本身不会被删除。",
                             (unsigned long)self.map.count]
                  preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"清空映射"
                                              style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction *action) {
        DYLXConfigSaveIconMap(@{});
        [weakSelf reload];
        DYLToast(@"已恢复原始图标");
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消"
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end

#pragma mark - Account data policy page

@interface DYLXConfigAccountVC : UIViewController
@end

@implementation DYLXConfigAccountVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"账号数据处理说明";
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];

    UITextView *textView = [[UITextView alloc] init];
    textView.editable = NO;
    textView.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    textView.backgroundColor = [UIColor clearColor];
    textView.text =
        @"本页说明 DYLite 在「配置与图标」里如何处理账号相关数据。\n\n"
         "一、不导出登录数据\n"
         "设置导出只包含 DYLite 自己的插件偏好（开关、滑块、文本、图标映射等）。"
         "以下内容永远不会出现在导出 JSON 里：登录 Token、Cookie、Session、"
         "密码、短信验证码、授权状态（auth.*），以及任何名字看起来像密钥的键"
         "（含 API Key）。导出前按白名单筛选，密钥类键直接剔除。\n\n"
         "二、不做账号备份与恢复\n"
         "DYLite 不备份账号、不恢复账号、不切换账号、不代登录。导出的 JSON "
         "只能恢复插件设置，不能用来在另一台设备上免登录进入任何账号——"
         "导入时白名单之外的键、授权类与密钥类键会被逐项拒绝并列出，"
         "即使手工改过 JSON 也写不进去。换机或重装后，请在抖音官方流程里"
         "重新登录，登录完成后再导入插件设置。\n\n"
         "三、导入的校验\n"
         "恢复前先校验：只接受白名单前缀的键、只接受 JSON 安全的值、"
         "有大小与键数上限；校验结果（可恢复几键、拒绝几键及名单）会先显示，"
         "确认后才合并写入。\n\n"
         "四、分享导出文件时的提醒\n"
         "导出内容可能包含你自己填的备注、关键词、本地文件路径等个人信息。"
         "发给别人之前请先看一眼；不需要的键可以在恢复前从 JSON 里删掉。\n\n"
         "五、图标映射\n"
         "图标映射只记录「图标名 = 本地图片路径」，不包含图片本身，"
         "也不上传任何文件。清空映射即恢复原始图标，图片文件不会被删除。";
    textView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:textView];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [textView.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
        [textView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:12],
        [textView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-12],
        [textView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-8],
    ]];
}

@end

#pragma mark - Main panel

@interface DYLXConfigPanelVC : UITableViewController
@end

@implementation DYLXConfigPanelVC

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"配置与图标";
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 3;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 1 : (section == 1 ? 3 : 1);
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return @"默认关闭。打开后才能导出 / 恢复设置与管理图标映射；"
                "本模块不安装任何钩子、不跑后台任务。";
    }
    if (section == 1) {
        return @"导出为 JSON，可复制或分享；恢复时粘贴 JSON，先校验后合并写入。"
                "授权状态与密钥 / 登录数据永不导出、永不导入。";
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        UITableViewCell *cell = DYLXConfigCell(tableView, @"switch",
                                               UITableViewCellStyleSubtitle);
        cell.textLabel.text = @"配置与图标";
        cell.detailTextLabel.text = @"xuuz.config.enabled";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *toggle = [[UISwitch alloc] init];
        toggle.on = DYLXConfigEnabled();
        [toggle addTarget:self action:@selector(toggleChanged:)
         forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        return cell;
    }
    UITableViewCell *cell = DYLXConfigCell(tableView, @"entry",
                                           UITableViewCellStyleSubtitle);
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    if (indexPath.section == 1) {
        switch (indexPath.row) {
            case 0: {
                cell.textLabel.text = @"导出插件设置";
                cell.detailTextLabel.text = [NSString stringWithFormat:
                    @"全部 DYLite 设置为 JSON（当前 %lu 键），复制 / 分享",
                    (unsigned long)DYLXConfigCollectSettings().count];
                break;
            }
            case 1:
                cell.textLabel.text = @"恢复插件设置";
                cell.detailTextLabel.text = @"粘贴 JSON，白名单校验后合并恢复";
                break;
            default: {
                cell.textLabel.text = @"图标映射素材管理";
                cell.detailTextLabel.text = [NSString stringWithFormat:
                    @"图标名 = 本地图片路径（当前 %lu 条），可恢复原始图标",
                    (unsigned long)DYLXConfigIconMap().count];
                break;
            }
        }
    } else {
        cell.textLabel.text = @"账号数据处理说明";
        cell.detailTextLabel.text = @"不导出登录数据 · 不做账号备份 / 恢复";
    }
    return cell;
}

- (void)toggleChanged:(UISwitch *)toggle {
    DYLSetBool(kEnabled, toggle.on);
    DYLPostSettingsChanged(kEnabled);
    [self.tableView reloadData];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 2) {
        // The policy page is readable regardless of the switch.
        DYLXConfigPush(self, [[DYLXConfigAccountVC alloc] init]);
        return;
    }
    if (indexPath.section != 1) return;
    if (!DYLXConfigRequireEnabled(self)) return;
    UIViewController *page = nil;
    switch (indexPath.row) {
        case 0:  page = [[DYLXConfigExportVC alloc] init]; break;
        case 1:  page = [[DYLXConfigImportVC alloc] init]; break;
        default: page = [[DYLXConfigIconVC alloc]
                             initWithStyle:UITableViewStyleInsetGrouped]; break;
    }
    DYLXConfigPush(self, page);
}

@end

@interface DYLXConfigPanelVC (DYLXConfigClose)
- (void)dylxConfigClose;
@end

#pragma mark - Entry points

void DYLiteXuuZConfigInstall(void) {
    // No hooks, no timers, nothing to install: all behaviour is explicit
    // panel actions, and those honour xuuz.config.enabled (default off).
    // Kept as a stable, idempotent entry point for the module registry.
    (void)DYLXConfigEnabled();
}

void DYLiteXuuZConfigPresentPanel(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top || [top isKindOfClass:[DYLXConfigPanelVC class]]) return;
        DYLXConfigPanelVC *panel = [[DYLXConfigPanelVC alloc] init];
        if (top.navigationController &&
            ![top isKindOfClass:[UINavigationController class]]) {
            [top.navigationController pushViewController:panel animated:YES];
            return;
        }
        UINavigationController *nav =
            [[UINavigationController alloc] initWithRootViewController:panel];
        panel.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
            initWithBarButtonSystemItem:UIBarButtonSystemItemClose
                                 target:panel
                                 action:@selector(dylxConfigClose)];
        [top presentViewController:nav animated:YES completion:nil];
    });
}

@implementation DYLXConfigPanelVC (DYLXConfigClose)
- (void)dylxConfigClose {
    [self dismissViewControllerAnimated:YES completion:nil];
}
@end
