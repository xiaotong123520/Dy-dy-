// DYLiteServices.m — config backup / feedback / changelog / diagnostics.
// All service.* switches default OFF. Config values are written back through
// DYLSetString (the core's single setter); booleans/numbers are stored as
// their string form, which DYLBool/DYLDouble parse on read.
#import "DYLiteServices.h"
#import "DYLiteCore.h"

NSString *const DYLiteServicesVersion = @"1.0.0";

static NSString *const kBackup = @"service.backup";
static NSString *const kFeedback = @"service.feedback";
static NSString *const kBaseURL = @"service.baseURL";
static NSString *const kFeedbackLocal = @"service.feedback.local";  // JSON array

/// Every config key this build knows about, with its kind for snapshotting.
static NSArray<NSDictionary *> *DYLKnownKeys(void) {
    return @[
        @{@"key": @"visual.skin", @"kind": @"bool"},
        @{@"key": @"visual.glass", @"kind": @"bool"},
        @{@"key": @"visual.ins", @"kind": @"bool"},
        @{@"key": @"visual.x", @"kind": @"bool"},
        @{@"key": @"visual.orbit", @"kind": @"bool"},
        @{@"key": @"visual.bubbleWall", @"kind": @"bool"},
        @{@"key": @"visual.appearance", @"kind": @"double"},
        @{@"key": @"visual.glassLevel", @"kind": @"double"},
        @{@"key": @"visual.skin.gradient", @"kind": @"bool"},
        @{@"key": @"visual.skin.blur", @"kind": @"bool"},
        @{@"key": @"visual.skin.stars", @"kind": @"bool"},
        @{@"key": @"visual.skin.gradientTop", @"kind": @"string"},
        @{@"key": @"visual.skin.gradientBottom", @"kind": @"string"},
        @{@"key": @"tool.music", @"kind": @"bool"},
        @{@"key": @"tool.music.server", @"kind": @"string"},
        @{@"key": @"service.backup", @"kind": @"bool"},
        @{@"key": @"service.feedback", @"kind": @"bool"},
        @{@"key": @"service.baseURL", @"kind": @"string"},
    ];
}

static NSDictionary *DYLSnapshotConfig(void) {
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    for (NSDictionary *entry in DYLKnownKeys()) {
        NSString *key = entry[@"key"];
        NSString *kind = entry[@"kind"];
        if ([kind isEqualToString:@"bool"]) {
            values[key] = @(DYLBool(key, NO));
        } else if ([kind isEqualToString:@"double"]) {
            values[key] = @(DYLDouble(key, 0));
        } else {
            NSString *s = DYLString(key);
            if (s) values[key] = s;
        }
    }
    return values;
}

#pragma mark - Backup export / import

NSString *DYLiteServicesExportConfigJSON(void) {
    NSDictionary *payload = @{
        @"app": @"DYLite",
        @"version": DYLiteServicesVersion,
        @"exportedAt": @((long long)[NSDate date].timeIntervalSince1970),
        @"config": DYLSnapshotConfig(),
    };
    NSData *data = [NSJSONSerialization dataWithJSONObject:payload
        options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys
          error:nil];
    return data ? [[NSString alloc] initWithData:data
                                        encoding:NSUTF8StringEncoding] : @"{}";
}

NSInteger DYLiteServicesImportConfigJSON(NSString *json) {
    if (!json.length) return -1;
    id obj = [NSJSONSerialization JSONObjectWithData:
              [json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    if (![obj isKindOfClass:[NSDictionary class]]) return -1;
    NSDictionary *config = [obj[@"config"] isKindOfClass:[NSDictionary class]]
        ? obj[@"config"] : obj;   // tolerate a bare config dict
    NSMutableSet *known = [NSMutableSet set];
    for (NSDictionary *entry in DYLKnownKeys()) [known addObject:entry[@"key"]];
    NSInteger applied = 0;
    for (NSString *key in config) {
        if (![known containsObject:key]) continue;   // ignore foreign keys
        id value = config[key];
        if ([value isKindOfClass:[NSNumber class]]) {
            // Booleans and numbers both round-trip through their string form.
            DYLSetString(key, [value stringValue]);
            applied++;
        } else if ([value isKindOfClass:[NSString class]]) {
            DYLSetString(key, value);
            applied++;
        }
    }
    return applied;
}

#pragma mark - Shared UI helpers

static void DYLShareText(UIViewController *from, NSString *text,
                         NSString *subject) {
    UIActivityViewController *share = [[UIActivityViewController alloc]
        initWithActivityItems:@[text ?: @""]
        applicationActivities:nil];
    [share setValue:subject forKey:@"subject"];
    share.popoverPresentationController.sourceView = from.view;
    share.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetMidX(from.view.bounds),
                   CGRectGetMidY(from.view.bounds), 1, 1);
    [from presentViewController:share animated:YES completion:nil];
}

static void DYLAlert(UIViewController *from, NSString *title, NSString *message) {
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:title message:message
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好"
                                              style:UIAlertActionStyleDefault
                                            handler:nil]];
    [from presentViewController:alert animated:YES completion:nil];
}

static void DYLPresentPage(UIViewController *page) {
    UIViewController *top = DYLTopVC();
    if (!top) return;
    if (top.navigationController &&
        ![top isKindOfClass:[UINavigationController class]]) {
        [top.navigationController pushViewController:page animated:YES];
        return;
    }
    UINavigationController *nav =
        [[UINavigationController alloc] initWithRootViewController:page];
    page.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                             target:page action:@selector(dylServicesClose)];
    [top presentViewController:nav animated:YES completion:nil];
}

@interface UIViewController (DYLServicesClose)
- (void)dylServicesClose;
@end
@implementation UIViewController (DYLServicesClose)
- (void)dylServicesClose { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

#pragma mark - Backup page

@interface DYLBackupVC : UITableViewController
@end

@implementation DYLBackupVC
- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        self.title = @"配置备份";
    }
    return self;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 2; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return 2;
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return s == 0 ? @"导出" : @"导入";
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    return s == 1 ? @"导入会覆盖当前同名开关，重启后全部生效。" : nil;
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"c"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                               reuseIdentifier:@"c"];
    NSArray *titles = @[@[@"分享备份 JSON", @"复制备份到剪贴板"],
                        @[@"从剪贴板导入", @"粘贴 JSON 导入"]];
    cell.textLabel.text = titles[ip.section][ip.row];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == 0 && ip.row == 0) {
        DYLShareText(self, DYLiteServicesExportConfigJSON(), @"DYLite 配置备份");
    } else if (ip.section == 0 && ip.row == 1) {
        UIPasteboard.generalPasteboard.string = DYLiteServicesExportConfigJSON();
        DYLAlert(self, nil, @"备份已复制到剪贴板");
    } else if (ip.section == 1 && ip.row == 0) {
        [self confirmImport:UIPasteboard.generalPasteboard.string ?: @""];
    } else {
        UIAlertController *alert = [UIAlertController
            alertControllerWithTitle:@"粘贴备份 JSON" message:nil
                      preferredStyle:UIAlertControllerStyleAlert];
        [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
            field.placeholder = @"{\"app\":\"DYLite\",…}";
        }];
        __weak typeof(self) weakSelf = self;
        [alert addAction:[UIAlertAction actionWithTitle:@"取消"
            style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"导入"
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [weakSelf confirmImport:alert.textFields.firstObject.text ?: @""];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
    }
}
- (void)confirmImport:(NSString *)json {
    if (!json.length) {
        DYLAlert(self, @"没有可导入的内容", @"剪贴板为空或未粘贴 JSON。");
        return;
    }
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"导入备份？"
        message:@"将覆盖当前同名开关设置。"
                  preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"导入"
        style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        NSInteger applied = DYLiteServicesImportConfigJSON(json);
        if (applied < 0) {
            DYLAlert(weakSelf, @"导入失败", @"内容不是有效的备份 JSON。");
        } else {
            DYLAlert(weakSelf, @"导入成功",
                [NSString stringWithFormat:@"已应用 %ld 项设置，重启后全部生效。",
                 (long)applied]);
        }
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end

#pragma mark - Feedback page

@interface DYLFeedbackVC : UIViewController <UITextViewDelegate>
@end

@implementation DYLFeedbackVC {
    UISegmentedControl *_category;
    UITextView *_body;
    UITextField *_contact;
    UILabel *_status;
}
- (instancetype)init {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        self.title = @"反馈 / 建议";
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    _category = [[UISegmentedControl alloc]
        initWithItems:@[@"问题反馈", @"功能建议", @"其他"]];
    _category.selectedSegmentIndex = 0;
    _body = [[UITextView alloc] init];
    _body.font = [UIFont systemFontOfSize:15];
    _body.layer.borderWidth = 0.5;
    _body.layer.borderColor = UIColor.separatorColor.CGColor;
    _body.layer.cornerRadius = 10;
    _body.delegate = self;
    _contact = [[UITextField alloc] init];
    _contact.placeholder = @"联系方式（选填）";
    _contact.borderStyle = UITextBorderStyleRoundedRect;
    _contact.autocapitalizationType = UITextAutocapitalizationTypeNone;
    UIButton *submit = [UIButton buttonWithType:UIButtonTypeSystem];
    [submit setTitle:@"提交" forState:UIControlStateNormal];
    submit.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    [submit addTarget:self action:@selector(submit)
     forControlEvents:UIControlEventTouchUpInside];
    _status = [[UILabel alloc] init];
    _status.font = [UIFont systemFontOfSize:13];
    _status.textColor = UIColor.secondaryLabelColor;
    _status.numberOfLines = 0;
    NSString *base = DYLString(kBaseURL);
    _status.text = base.length
        ? [NSString stringWithFormat:@"将提交到 %@，同时保存在本地记录。", base]
        : @"服务器地址未配置（service.baseURL 为空），提交后仅保存在本地记录。";

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:
        @[_category, _body, _contact, submit, _status]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 14;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:safe.topAnchor constant:16],
        [stack.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [_body.heightAnchor constraintEqualToConstant:180],
        [_contact.heightAnchor constraintEqualToConstant:44],
        [submit.heightAnchor constraintEqualToConstant:48],
    ]];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
        initWithTarget:self.view action:@selector(endEditing:)];
    tap.cancelsTouchesInView = NO;
    [self.view addGestureRecognizer:tap];
}
- (NSArray *)localRecords {
    NSString *json = DYLString(kFeedbackLocal);
    if (!json.length) return @[];
    id obj = [NSJSONSerialization JSONObjectWithData:
              [json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    return [obj isKindOfClass:[NSArray class]] ? obj : @[];
}
- (void)saveLocal:(NSDictionary *)record {
    NSMutableArray *records = [[self localRecords] mutableCopy];
    [records insertObject:record atIndex:0];
    while (records.count > 100) [records removeLastObject];
    NSData *data = [NSJSONSerialization dataWithJSONObject:records
                                                   options:0 error:nil];
    if (data) {
        DYLSetString(kFeedbackLocal,
            [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]);
    }
}
- (void)submit {
    NSString *text = [_body.text stringByTrimmingCharactersInSet:
                      NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!text.length) {
        DYLAlert(self, nil, @"先写点内容再提交吧");
        return;
    }
    NSDictionary *record = @{
        @"category": @[@"问题反馈", @"功能建议", @"其他"][_category.selectedSegmentIndex],
        @"body": text,
        @"contact": _contact.text ?: @"",
        @"version": DYLiteServicesVersion,
        @"system": [NSString stringWithFormat:@"%@ %@",
                    UIDevice.currentDevice.systemName,
                    UIDevice.currentDevice.systemVersion],
        @"createdAt": @((long long)[NSDate date].timeIntervalSince1970),
    };
    [self saveLocal:record];
    NSString *base = [DYLString(kBaseURL) stringByTrimmingCharactersInSet:
                      NSCharacterSet.whitespaceCharacterSet];
    if (!base.length) {
        _status.text = @"已保存在本地记录。服务器地址未配置"
                       @"（service.baseURL 为空），未发送到服务器。";
        _body.text = @"";
        return;
    }
    NSURL *url = [NSURL URLWithString:
        [[base stringByTrimmingCharactersInSet:
          [NSCharacterSet characterSetWithCharactersInString:@"/"]]
         stringByAppendingString:@"/feedback"]];
    BOOL localHost = [url.host isEqualToString:@"localhost"] ||
                     [url.host isEqualToString:@"127.0.0.1"];
    if (!url || (![url.scheme isEqualToString:@"https"] && !localHost)) {
        _status.text = @"已保存在本地记录。服务器地址无效或不是 https，未发送。";
        return;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"POST";
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:record
                                                       options:0 error:nil];
    _status.text = @"正在提交…";
    __weak typeof(self) weakSelf = self;
    [[[NSURLSession sharedSession] dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            NSInteger code = [(NSHTTPURLResponse *)response statusCode];
            if (!error && code >= 200 && code < 300) {
                self->_status.text = @"提交成功，感谢反馈！（本地也有记录）";
                self->_body.text = @"";
            } else {
                self->_status.text = [NSString stringWithFormat:
                    @"已保存在本地记录，但发送失败（%@）。",
                    error.localizedDescription ?:
                        [NSString stringWithFormat:@"HTTP %ld", (long)code]];
            }
        });
    }] resume];
}
@end

#pragma mark - Changelog / diagnostics pages

static NSString *DYLChangelogText(void) {
    return @"DYLite 更新日志\n"
           @"\n"
           @"1.0.0\n"
           @"· DySkin 皮肤：壁纸、渐变、模糊、星光粒子，明暗三档，分享码导入导出\n"
           @"· 液态玻璃：iOS 26 UIGlassEffect，低版本自动回退毛玻璃\n"
           @"· Ins 样式：主页数据条玻璃、头像渐变环\n"
           @"· X 样式：底部胶囊悬浮栏\n"
           @"· 环绕收纳：右侧按钮沿弧线展开 / 收起\n"
           @"· 消息页气泡墙装扮\n"
           @"· 在线音乐：搜索、播放、歌词、收藏与最近播放\n"
           @"· 配置备份 / 反馈 / 诊断导出\n"
           @"\n"
           @"全部功能默认关闭，在设置里逐项开启，重启后生效。\n";
}

static NSString *DYLDiagnosticsText(void) {
    NSMutableString *text = [NSMutableString string];
    [text appendFormat:@"DYLite 诊断\n版本：%@\n", DYLiteServicesVersion];
    [text appendFormat:@"系统：%@ %@\n", UIDevice.currentDevice.systemName,
     UIDevice.currentDevice.systemVersion];
    [text appendFormat:@"设备：%@\n", UIDevice.currentDevice.model];
    [text appendFormat:@"宿主：%@ %@\n\n",
     NSBundle.mainBundle.bundleIdentifier ?: @"?",
     NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] ?: @"?"];
    [text appendString:@"开关快照：\n"];
    NSDictionary *snapshot = DYLSnapshotConfig();
    NSMutableDictionary *kinds = [NSMutableDictionary dictionary];
    for (NSDictionary *entry in DYLKnownKeys()) kinds[entry[@"key"]] = entry[@"kind"];
    NSArray *keys = [snapshot.allKeys sortedArrayUsingSelector:
                     @selector(compare:)];
    for (NSString *key in keys) {
        id value = snapshot[key];
        NSString *shown = nil;
        if ([kinds[key] isEqualToString:@"bool"]) {
            shown = [value boolValue] ? @"开" : @"关";
        } else if ([value isKindOfClass:[NSNumber class]]) {
            shown = [value stringValue];
        } else {
            shown = value;
        }
        // Never leak a configured server address into a shared diagnostic.
        if ([key isEqualToString:kBaseURL]) {
            shown = [value length] ? @"已配置" : @"未配置";
        }
        [text appendFormat:@"· %@ = %@\n", key, shown];
    }
    return text;
}

@interface DYLTextPageVC : UIViewController
- (instancetype)initWithTitle:(NSString *)title
                         text:(NSString *)text
                    shareable:(BOOL)shareable;
@end

@implementation DYLTextPageVC {
    NSString *_text;
    BOOL _shareable;
}
- (instancetype)initWithTitle:(NSString *)title
                         text:(NSString *)text
                    shareable:(BOOL)shareable {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        self.title = title;
        _text = [text copy];
        _shareable = shareable;
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    UITextView *tv = [[UITextView alloc] initWithFrame:self.view.bounds];
    tv.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tv.editable = NO;
    tv.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightRegular];
    tv.text = _text;
    tv.textContainerInset = UIEdgeInsetsMake(16, 16, 16, 16);
    [self.view addSubview:tv];
    if (_shareable) {
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
            initWithBarButtonSystemItem:UIBarButtonSystemItemAction
                                 target:self action:@selector(share)];
    }
}
- (void)share { DYLShareText(self, _text, self.title); }
@end

#pragma mark - Menu + entry points

@interface DYLServicesMenuVC : UITableViewController
@end

@implementation DYLServicesMenuVC {
    NSArray<NSDictionary *> *_entries;
}
- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        self.title = @"服务";
        NSMutableArray *entries = [NSMutableArray array];
        if (DYLBool(kBackup, NO)) {
            [entries addObject:@{@"title": @"配置备份", @"action": @"backup"}];
        }
        if (DYLBool(kFeedback, NO)) {
            [entries addObject:@{@"title": @"反馈 / 建议", @"action": @"feedback"}];
        }
        [entries addObject:@{@"title": @"更新日志", @"action": @"changelog"}];
        [entries addObject:@{@"title": @"诊断导出", @"action": @"diagnostics"}];
        _entries = entries;
    }
    return self;
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return _entries.count;
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"c"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                               reuseIdentifier:@"c"];
    cell.textLabel.text = _entries[ip.row][@"title"];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSString *action = _entries[ip.row][@"action"];
    UIViewController *page = nil;
    if ([action isEqualToString:@"backup"]) page = [[DYLBackupVC alloc] init];
    else if ([action isEqualToString:@"feedback"]) page = [[DYLFeedbackVC alloc] init];
    else if ([action isEqualToString:@"changelog"]) {
        page = [[DYLTextPageVC alloc] initWithTitle:@"更新日志"
                                               text:DYLChangelogText()
                                          shareable:NO];
    } else {
        page = [[DYLTextPageVC alloc] initWithTitle:@"诊断导出"
                                               text:DYLDiagnosticsText()
                                          shareable:YES];
    }
    [self.navigationController pushViewController:page animated:YES];
}
@end

void DYLiteServicesInstall(void) {
    // No host-app hooks: pages are presented on demand. Kept for symmetry
    // with the other modules' install entry points.
}

void DYLiteServicesPresentMenu(void) {
    DYLPresentPage([[DYLServicesMenuVC alloc] init]);
}
void DYLiteServicesPresentBackup(void) {
    DYLPresentPage([[DYLBackupVC alloc] init]);
}
void DYLiteServicesPresentFeedback(void) {
    DYLPresentPage([[DYLFeedbackVC alloc] init]);
}
void DYLiteServicesPresentChangelog(void) {
    DYLPresentPage([[DYLTextPageVC alloc] initWithTitle:@"更新日志"
                                                   text:DYLChangelogText()
                                              shareable:NO]);
}
void DYLiteServicesPresentDiagnostics(void) {
    DYLPresentPage([[DYLTextPageVC alloc] initWithTitle:@"诊断导出"
                                                   text:DYLDiagnosticsText()
                                              shareable:YES]);
}
