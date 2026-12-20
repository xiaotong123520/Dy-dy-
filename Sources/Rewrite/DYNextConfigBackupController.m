#import "DYNextConfigBackupController.h"
#import "DYNextServiceConfig.h"

@interface DYNextConfigBackupController () <UITableViewDataSource, UITableViewDelegate,
                                            UIDocumentPickerDelegate>
@property (nonatomic, strong) UITableView *tableView;
@end

@implementation DYNextConfigBackupController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"配置备份与恢复";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds
                                                  style:UITableViewStyleInsetGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.view addSubview:self.tableView];
}

- (void)showAlertWithTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:title
                                            message:message
                                     preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了"
                                              style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 2 : 1;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"备份" : @"恢复";
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return [NSString stringWithFormat:@"当前共 %lu 项 DYNext 配置可备份，仅包含插件自身设置，"
                @"不含账号与聊天数据。",
                (unsigned long)[DYNextServiceConfig backupWhitelistKeys].count];
    }
    return @"导入不可信的配置文件可能改变插件设置，请只导入自己导出的备份。恢复后建议重启抖音生效。";
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"DYNextBackupCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                             reuseIdentifier:identifier];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    if (indexPath.section == 0 && indexPath.row == 0) {
        cell.textLabel.text = @"导出配置备份";
        cell.detailTextLabel.text = @"生成 JSON 文件，可存到文件 App 或分享";
    } else if (indexPath.section == 0) {
        cell.textLabel.text = @"复制配置到剪贴板";
        cell.detailTextLabel.text = @"复制为 JSON 文本";
    } else {
        cell.textLabel.text = @"从文件恢复配置";
        cell.detailTextLabel.text = @"选择之前导出的 JSON 备份";
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0 && indexPath.row == 0) [self exportBackup];
    else if (indexPath.section == 0) [self copyBackup];
    else [self importBackup];
}

#pragma mark - Actions

- (NSData *)backupJSONData {
    NSDictionary *payload = @{
        @"app": @"DYNext",
        @"pluginVersion": [DYNextServiceConfig pluginVersion],
        @"exportedAt": @((long long)NSDate.date.timeIntervalSince1970),
        @"configuration": [DYNextServiceConfig exportedConfiguration],
    };
    return [NSJSONSerialization dataWithJSONObject:payload
                                           options:NSJSONWritingPrettyPrinted
                                             error:nil];
}

- (void)exportBackup {
    NSData *data = [self backupJSONData];
    if (!data) {
        [self showAlertWithTitle:@"导出失败" message:@"配置序列化失败。"];
        return;
    }
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.dateFormat = @"yyyyMMdd-HHmmss";
    NSString *name = [NSString stringWithFormat:@"DYNext-配置备份-%@.json",
                      [formatter stringFromDate:NSDate.date]];
    NSURL *fileURL = [NSURL fileURLWithPath:
        [NSTemporaryDirectory() stringByAppendingPathComponent:name]];
    if (![data writeToURL:fileURL atomically:YES]) {
        [self showAlertWithTitle:@"导出失败" message:@"无法写入临时文件。"];
        return;
    }
    UIActivityViewController *share =
        [[UIActivityViewController alloc] initWithActivityItems:@[fileURL]
                                          applicationActivities:nil];
    share.popoverPresentationController.sourceView = self.view;
    [self presentViewController:share animated:YES completion:nil];
}

- (void)copyBackup {
    NSData *data = [self backupJSONData];
    NSString *text = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
    if (!text.length) {
        [self showAlertWithTitle:@"复制失败" message:@"配置序列化失败。"];
        return;
    }
    UIPasteboard.generalPasteboard.string = text;
    [self showAlertWithTitle:@"已复制" message:@"配置 JSON 已复制到剪贴板。"];
}

- (void)importBackup {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    UIDocumentPickerViewController *picker =
        [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.json", @"public.data"]
                                                               inMode:UIDocumentPickerModeImport];
#pragma clang diagnostic pop
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller
    didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (!url) return;
    BOOL scoped = [url startAccessingSecurityScopedResource];
    NSData *data = [NSData dataWithContentsOfURL:url];
    if (scoped) [url stopAccessingSecurityScopedResource];
    id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    NSDictionary *configuration = nil;
    if ([json isKindOfClass:NSDictionary.class]) {
        id nested = json[@"configuration"];
        configuration = [nested isKindOfClass:NSDictionary.class] ? nested : json;
    }
    if (!configuration.count) {
        [self showAlertWithTitle:@"恢复失败" message:@"文件内容不是有效的 DYNext 配置备份。"];
        return;
    }
    __weak typeof(self) weakSelf = self;
    UIAlertController *confirm = [UIAlertController
        alertControllerWithTitle:@"恢复配置？"
                         message:[NSString stringWithFormat:
                             @"将写入 %lu 项配置并覆盖当前设置，确定继续？",
                             (unsigned long)configuration.count]
                  preferredStyle:UIAlertControllerStyleAlert];
    [confirm addAction:[UIAlertAction actionWithTitle:@"取消"
                                                style:UIAlertActionStyleCancel handler:nil]];
    [confirm addAction:[UIAlertAction actionWithTitle:@"恢复"
                                                style:UIAlertActionStyleDestructive
                                              handler:^(UIAlertAction *action) {
        NSUInteger written = [DYNextServiceConfig restoreConfiguration:configuration];
        [weakSelf.tableView reloadData];
        [weakSelf showAlertWithTitle:@"恢复完成"
                             message:[NSString stringWithFormat:
                                 @"已恢复 %lu 项配置，建议重启抖音后生效。",
                                 (unsigned long)written]];
    }]];
    [self presentViewController:confirm animated:YES completion:nil];
}

@end
