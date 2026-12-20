#import "DYNextPluginServicesController.h"
#import "DYNextChangelogController.h"
#import "DYNextConfigBackupController.h"
#import "DYNextFeedbackController.h"
#import "DYNextServiceAPI.h"
#import "DYNextServiceConfig.h"
#import "DYNextSuggestionController.h"

@interface DYNextPluginServicesController () <UITableViewDataSource, UITableViewDelegate>
@end

@implementation DYNextPluginServicesController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"插件与服务";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    UITableView *table = [[UITableView alloc] initWithFrame:self.view.bounds
                                                      style:UITableViewStyleInsetGrouped];
    table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    table.dataSource = self;
    table.delegate = self;
    UILabel *footer = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 64)];
    footer.text = [NSString stringWithFormat:@"完全免费，付费购买请退款举报\nDYNext · v%@",
                   [DYNextServiceConfig pluginVersion]];
    footer.font = [UIFont systemFontOfSize:13];
    footer.textColor = UIColor.secondaryLabelColor;
    footer.textAlignment = NSTextAlignmentCenter;
    footer.numberOfLines = 0;
    table.tableFooterView = footer;
    [self.view addSubview:table];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return 5; }

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"DYNextServiceCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                             reuseIdentifier:identifier];
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    NSArray<NSString *> *titles = @[@"配置备份与恢复", @"反馈 Bug", @"功能建议",
                                    @"更新日志", @"屏蔽插件更新"];
    cell.textLabel.text = titles[(NSUInteger)indexPath.row];
    if (indexPath.row == 4) {
        cell.accessoryType = UITableViewCellAccessoryNone;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *toggle = [UISwitch new];
        toggle.on = [DYNextServiceConfig updateBlocked];
        [toggle addTarget:self action:@selector(blockUpdateChanged:)
         forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
    }
    return cell;
}

- (void)blockUpdateChanged:(UISwitch *)sender {
    [DYNextServiceConfig setUpdateBlocked:sender.isOn];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    UIViewController *next = nil;
    switch (indexPath.row) {
        case 0: next = [DYNextConfigBackupController new]; break;
        case 1: next = [DYNextFeedbackController new]; break;
        case 2: next = [DYNextSuggestionController new]; break;
        case 3: next = [DYNextChangelogController new]; break;
        default: return;
    }
    if (self.navigationController) {
        [self.navigationController pushViewController:next animated:YES];
    } else {
        UINavigationController *nav =
            [[UINavigationController alloc] initWithRootViewController:next];
        [self presentViewController:nav animated:YES completion:nil];
    }
}

+ (void)checkForUpdatesFromViewController:(UIViewController *)presenter manual:(BOOL)manual {
    if ([DYNextServiceConfig updateBlocked] && !manual) return;
    if (![DYNextServiceConfig isServiceConfigured]) {
        if (manual) [self showAlertOn:presenter title:@"检查更新"
                              message:@"服务端地址未配置，暂时无法检查更新。"];
        return;
    }
    [DYNextServiceAPI checkUpdateWithCompletion:^(NSDictionary *json, NSString *errorMessage) {
        NSString *latest = [json[@"latestVersion"] isKindOfClass:NSString.class]
            ? json[@"latestVersion"] : nil;
        if (!latest) {
            if (manual) [self showAlertOn:presenter title:@"检查更新"
                                  message:[NSString stringWithFormat:@"检查失败：%@",
                                           errorMessage ?: @"服务器返回异常"]];
            return;
        }
        if (![DYNextServiceAPI isVersion:latest
                               newerThan:[DYNextServiceConfig pluginVersion]]) {
            if (manual) [self showAlertOn:presenter title:@"检查更新"
                                  message:@"当前已是最新版本。"];
            return;
        }
        NSString *notes = [json[@"notes"] isKindOfClass:NSString.class] ? json[@"notes"] : @"";
        NSString *download = [json[@"downloadURL"] isKindOfClass:NSString.class]
            ? json[@"downloadURL"] : nil;
        UIAlertController *alert = [UIAlertController
            alertControllerWithTitle:[NSString stringWithFormat:@"发现新版本 v%@", latest]
                             message:notes.length ? notes : @"有新的 DYNext 版本可用。"
                      preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"稍后再说"
                                                  style:UIAlertActionStyleCancel handler:nil]];
        if (download.length) {
            [alert addAction:[UIAlertAction actionWithTitle:@"前往下载"
                                                      style:UIAlertActionStyleDefault
                                                    handler:^(UIAlertAction *action) {
                NSURL *url = [NSURL URLWithString:download];
                if (url) [UIApplication.sharedApplication openURL:url options:@{}
                                               completionHandler:nil];
            }]];
        }
        UIViewController *top = presenter;
        while (top.presentedViewController) top = top.presentedViewController;
        [top presentViewController:alert animated:YES completion:nil];
    }];
}

+ (void)showAlertOn:(UIViewController *)presenter title:(NSString *)title message:(NSString *)message {
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:title
                                            message:message
                                     preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了"
                                              style:UIAlertActionStyleDefault handler:nil]];
    UIViewController *top = presenter;
    while (top.presentedViewController) top = top.presentedViewController;
    [top presentViewController:alert animated:YES completion:nil];
}

@end
