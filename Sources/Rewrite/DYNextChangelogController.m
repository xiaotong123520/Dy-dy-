#import "DYNextChangelogController.h"
#import "DYNextServiceAPI.h"
#import "DYNextServiceConfig.h"

@interface DYNextChangelogController () <UITableViewDataSource>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, copy) NSArray<NSDictionary<NSString *, id> *> *entries;
@property (nonatomic, copy) NSString *statusText;
@end

@implementation DYNextChangelogController

/// 内置日志：服务端未配置或拉取失败时展示，保证页面不白屏。
+ (NSArray<NSDictionary<NSString *, id> *> *)bundledEntries {
    return @[
        @{@"version": [DYNextServiceConfig pluginVersion],
          @"date": @"",
          @"notes": @"当前版本。完整更新日志将在服务端配置后在线下发。"},
    ];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"更新日志";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.entries = [DYNextChangelogController bundledEntries];
    self.statusText = [DYNextServiceConfig isServiceConfigured] ? @"正在获取最新日志…" : @"";

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds
                                                  style:UITableViewStyleInsetGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.dataSource = self;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 80;
    UIRefreshControl *refresh = [UIRefreshControl new];
    [refresh addTarget:self action:@selector(loadChangelog)
      forControlEvents:UIControlEventValueChanged];
    self.tableView.refreshControl = refresh;
    [self.view addSubview:self.tableView];
    [self loadChangelog];
}

- (void)loadChangelog {
    __weak typeof(self) weakSelf = self;
    [DYNextServiceAPI fetchChangelogWithCompletion:^(NSDictionary *json, NSString *errorMessage) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf.tableView.refreshControl endRefreshing];
        id entries = json[@"entries"];
        if ([entries isKindOfClass:NSArray.class] && [entries count]) {
            NSMutableArray *valid = [NSMutableArray array];
            for (id item in (NSArray *)entries) {
                if ([item isKindOfClass:NSDictionary.class]) [valid addObject:item];
            }
            if (valid.count) {
                strongSelf.entries = [valid copy];
                strongSelf.statusText = @"";
            }
        } else if (errorMessage.length) {
            strongSelf.statusText = [NSString stringWithFormat:@"在线日志获取失败（%@），以下为内置日志。",
                                     errorMessage];
        }
        [strongSelf.tableView reloadData];
    }];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.entries.count;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.statusText.length ? self.statusText : nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"DYNextChangelogCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                             reuseIdentifier:identifier];
    NSDictionary<NSString *, id> *entry = self.entries[(NSUInteger)indexPath.row];
    NSString *version = [entry[@"version"] isKindOfClass:NSString.class] ? entry[@"version"] : @"";
    NSString *date = [entry[@"date"] isKindOfClass:NSString.class] ? entry[@"date"] : @"";
    cell.textLabel.text = date.length
        ? [NSString stringWithFormat:@"v%@ · %@", version, date]
        : [NSString stringWithFormat:@"v%@", version];
    cell.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    cell.detailTextLabel.text =
        [entry[@"notes"] isKindOfClass:NSString.class] ? entry[@"notes"] : @"";
    cell.detailTextLabel.numberOfLines = 0;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}

@end
