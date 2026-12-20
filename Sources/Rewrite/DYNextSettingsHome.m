#import "DYNextSettingsHome.h"
#import "DYNextSettingsCatalog.h"
// 分组设置主页：圆角卡片分组、行图标占位、开关行即时写配置、跳转行 runtime 实例化。
// 目标类不存在时弹提示，不崩溃（便于分批集成）。
@interface DYNextSettingsHomeViewController ()
@property (nonatomic, copy) NSArray<DYNextSettingsSection *> *sections;
@end
@implementation DYNextSettingsHomeViewController
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"DYNext";
    self.sections = [DYNextSettingsCatalog allSections];
    [self.tableView registerClass:UITableViewCell.class forCellReuseIdentifier:@"row"];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return self.sections.count; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return self.sections[s].rows.count;
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return self.sections[s].title;
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    return s == (NSInteger)self.sections.count - 1 ? @"完全免费，付费购买请退款举报" : nil;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    DYNextSettingsRow *row = self.sections[ip.section].rows[ip.row];
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"row" forIndexPath:ip];
    UIListContentConfiguration *cfg = cell.defaultContentConfiguration;
    cfg.text = row.title;
    cfg.secondaryText = row.subtitle;
    cell.contentConfiguration = cfg;
    if (row.configKey) {
        UISwitch *sw = [UISwitch new];
        sw.on = [DYNextSettingsCatalog boolForKey:row.configKey];
        sw.tag = ip.section * 1000 + ip.row;
        [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else {
        cell.accessoryView = nil;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    }
    return cell;
}
- (void)switchChanged:(UISwitch *)sw {
    DYNextSettingsRow *row = self.sections[sw.tag / 1000].rows[sw.tag % 1000];
    if (row.configKey) [DYNextSettingsCatalog setBool:sw.on forKey:row.configKey];
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    DYNextSettingsRow *row = self.sections[ip.section].rows[ip.row];
    if (!row.targetClassName) return;
    Class cls = NSClassFromString(row.targetClassName);
    if (cls && [cls isSubclassOfClass:UIViewController.class]) {
        UIViewController *vc = [cls new];
        vc.title = row.title;
        [self.navigationController pushViewController:vc animated:YES];
    } else {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:row.title
            message:@"该功能正在集成中，当前版本尚未包含。" preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
    }
}
@end
