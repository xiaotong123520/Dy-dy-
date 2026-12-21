// DYLiteXuuZSecret.m — 模块2 密友 (见头文件说明).
// Clean-room 自写, 只对照公开功能名. 扫描式, 无 hook, 纯本地 UI 隐藏:
// 不删数据, 不联网, 不改宿主模型. 密码/名单明文存本地 defaults,
// 仅本地遮挡, 非加密.
#import "DYLiteXuuZSecret.h"
#import "DYLiteCore.h"
#import <objc/runtime.h>

#pragma mark - Keys (xuuz.secret.*, 默认关/空)

static NSString *const kEnabled  = @"xuuz.secret.enabled";
static NSString *const kNames    = @"xuuz.secret.names";
static NSString *const kPassword = @"xuuz.secret.password";

static BOOL SecretEnabled(void) { return DYLBool(kEnabled, NO); }

static NSString *SecretTrim(NSString *s) {
    return [s stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
}

/// 名单解析: 逗号分隔为主, 容忍中文标点/分号/换行; 去空白去重保序.
static NSArray<NSString *> *SecretNames(void) {
    NSString *raw = DYLString(kNames);
    if (!raw.length) return @[];
    NSCharacterSet *sep = [NSCharacterSet
        characterSetWithCharactersInString:@",，、;；\n\r"];
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    for (NSString *part in [raw componentsSeparatedByCharactersInSet:sep]) {
        NSString *name = SecretTrim(part);
        if (name.length && ![out containsObject:name]) [out addObject:name];
    }
    return out;
}
static void SecretSaveNames(NSArray<NSString *> *names) {
    DYLSetString(kNames, [names componentsJoinedByString:@","]);
    DYLPostSettingsChanged(kNames);
}
static NSString *SecretPassword(void) {
    return SecretTrim(DYLString(kPassword) ?: @"");
}

#pragma mark - Original-state bookkeeping (alpha+hidden 恢复)

static char kAssocOrig;  // NSDictionary: hidden/alpha/interaction 原值
static NSHashTable<UIView *> *gTouched;  // weak: cell 可能先被释放
static const NSInteger kOurTag = 0x58555A53;  // 'XUZS', 标记管理器根视图

static void SecretTouch(UIView *view) {
    if (!gTouched) gTouched = [NSHashTable weakObjectsHashTable];
    if ([gTouched containsObject:view]) return;
    [gTouched addObject:view];
    objc_setAssociatedObject(view, &kAssocOrig, @{
        @"hidden": @(view.hidden),
        @"alpha": @(view.alpha),
        @"interaction": @(view.userInteractionEnabled),
    }, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void SecretRestoreView(UIView *view) {
    NSDictionary *orig = objc_getAssociatedObject(view, &kAssocOrig);
    if (!orig) return;
    view.hidden = [orig[@"hidden"] boolValue];
    view.alpha = [orig[@"alpha"] doubleValue];
    view.userInteractionEnabled = [orig[@"interaction"] boolValue];
    objc_setAssociatedObject(view, &kAssocOrig, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [gTouched removeObject:view];
}
static void SecretRestoreAll(void) {
    for (UIView *view in [gTouched allObjects]) SecretRestoreView(view);
    [gTouched removeAllObjects];
}
static void SecretHideCell(UIView *cell) {
    // 只做 alpha+hidden+不可点, 不动行高/frame/约束: 留一格空白,
    // 换取与宿主布局零冲突, 且恢复只需还原这三项原值.
    SecretTouch(cell);
    cell.alpha = 0;
    cell.hidden = YES;
    cell.userInteractionEnabled = NO;
}

#pragma mark - Scan helpers

static BOOL SecretIsOurs(UIView *view) {
    return view.tag == kOurTag ||
           [NSStringFromClass(view.class) hasPrefix:@"DYLiteXuuZSecret"];
}

/// cell 内可见 UILabel 文案 + accessibilityLabel, 去空白后的集合.
static NSSet<NSString *> *SecretCellTexts(UIView *cell) {
    NSMutableSet<NSString *> *texts = [NSMutableSet set];
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:cell];
    NSInteger seen = 0;
    while (stack.count && seen < 300) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        seen++;
        if (view != cell && view.hidden) continue;
        if ([view isKindOfClass:UILabel.class]) {
            NSString *t = SecretTrim(((UILabel *)view).text ?: @"");
            if (t.length) [texts addObject:t];
        }
        NSString *acc = SecretTrim(view.accessibilityLabel ?: @"");
        if (acc.length) [texts addObject:acc];
        [stack addObjectsFromArray:view.subviews];
    }
    return texts;
}

/// 类名带会话列表特征的 cell (无消息页上下文时的兜底资格).
/// 刻意不含 message/chat, 免得误伤聊天页气泡 cell.
static BOOL SecretCellClassHinted(UIView *cell) {
    NSString *cls = NSStringFromClass(cell.class).lowercaseString;
    for (NSString *hint in @[@"conversation", @"session", @"inbox",
                             @"friendlist", @"chatlist"])
        if ([cls containsString:hint]) return YES;
    return NO;
}

/// 消息页上下文: 可见 VC 类名带列表特征. 标题文案在主扫描里判.
static BOOL SecretVCContext(void) {
    NSMutableArray<UIViewController *> *stack = [NSMutableArray array];
    for (UIWindow *win in UIApplication.sharedApplication.windows)
        if (win.rootViewController) [stack addObject:win.rootViewController];
    NSInteger seen = 0;
    while (stack.count && seen < 400) {
        UIViewController *vc = stack.lastObject;
        [stack removeLastObject];
        seen++;
        if (vc.view.window && !vc.view.hidden) {
            NSString *cls = NSStringFromClass(vc.class).lowercaseString;
            for (NSString *hint in @[@"inbox", @"messagelist",
                                     @"conversationlist", @"chatlist",
                                     @"sessionlist", @"imlist"])
                if ([cls containsString:hint]) return YES;
        }
        [stack addObjectsFromArray:vc.childViewControllers];
        if (vc.presentedViewController)
            [stack addObject:vc.presentedViewController];
    }
    return NO;
}

/// 搜索框候选: UISearchBar, 或 placeholder 带"搜索/search"的文本框.
/// 排除: 本模块视图、安全输入框 (密码框)、设置页功能搜索框
/// (placeholder 带"功能"), 免得在设置页填密码时误触发快速关闭.
static BOOL SecretIsSearchField(UIView *view) {
    if ([view isKindOfClass:UISearchBar.class]) {
        NSString *ph = ((UISearchBar *)view).placeholder ?: @"";
        return ![ph containsString:@"功能"];
    }
    if ([view isKindOfClass:UITextField.class]) {
        UITextField *tf = (UITextField *)view;
        if (tf.secureTextEntry) return NO;
        NSString *ph = tf.placeholder ?: @"";
        return [ph containsString:@"搜索"] ||
               [ph.lowercaseString containsString:@"search"];
    }
    return NO;
}
static NSString *SecretFieldText(UIView *view) {
    if ([view isKindOfClass:UISearchBar.class])
        return ((UISearchBar *)view).text ?: @"";
    return ((UITextField *)view).text ?: @"";
}

static BOOL gClosing = NO;

/// 搜索框输对密码: 关闭密友, 恢复全部行, 清空搜索框.
static void SecretQuickClose(UIView *field) {
    if (gClosing) return;
    gClosing = YES;
    DYLSetBool(kEnabled, NO);
    DYLPostSettingsChanged(kEnabled);
    SecretRestoreAll();
    if ([field isKindOfClass:UISearchBar.class])
        ((UISearchBar *)field).text = @"";
    else
        ((UITextField *)field).text = @"";
    [field resignFirstResponder];
    DYLToast(@"密友已关闭，列表已恢复显示");
    gClosing = NO;
}

#pragma mark - Scan

static void SecretScan(void) {
    if (!SecretEnabled()) {
        if (gTouched.count) SecretRestoreAll();
        return;
    }
    NSSet<NSString *> *names =
        [NSSet setWithArray:SecretNames()];
    NSString *password = SecretPassword();

    NSMutableArray<UIView *> *cells = [NSMutableArray array];
    NSMutableArray<UIView *> *searchFields = [NSMutableArray array];
    BOOL titleContext = NO;

    // 有界迭代 DFS 全部窗口; 本模块子树 (管理器) 整棵跳过,
    // 否则管理器里的名单行会被自己隐藏.
    NSMutableArray<UIView *> *stack = [NSMutableArray array];
    for (UIWindow *win in UIApplication.sharedApplication.windows)
        [stack addObject:win];
    NSInteger seen = 0;
    while (stack.count && seen < 8000) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        seen++;
        if (SecretIsOurs(view)) continue;
        if ([view isKindOfClass:UITableViewCell.class] ||
            [view isKindOfClass:UICollectionViewCell.class])
            [cells addObject:view];
        if (SecretIsSearchField(view)) [searchFields addObject:view];
        if (!titleContext && [view isKindOfClass:UILabel.class] &&
            !view.hidden) {
            NSString *t = SecretTrim(((UILabel *)view).text ?: @"");
            if ([t isEqualToString:@"消息"] ||
                [t isEqualToString:@"私信"]) {
                // 只认顶部标题, 底栏"消息"tab 在屏幕底部, y 排除.
                CGRect r = [view convertRect:view.bounds toView:nil];
                if (r.origin.y < 170 && r.size.height > 0)
                    titleContext = YES;
            }
        }
        [stack addObjectsFromArray:view.subviews];
    }

    // 快速关闭优先于隐藏: 输对密码立即全恢复.
    if (password.length) {
        for (UIView *field in searchFields) {
            if ([SecretTrim(SecretFieldText(field))
                    isEqualToString:password]) {
                SecretQuickClose(field);
                return;
            }
        }
    }

    BOOL context = titleContext || SecretVCContext();
    for (UIView *cell in cells) {
        BOOL matched = NO;
        if (names.count && (context || SecretCellClassHinted(cell))) {
            // 精确相等才算命中: 预览文案里出现名字不误伤.
            // cell 复用后文案变了, 下一轮扫描自动恢复/改藏.
            matched = [SecretCellTexts(cell) intersectsSet:names];
        }
        if (matched) SecretHideCell(cell);
        else if ([gTouched containsObject:cell]) SecretRestoreView(cell);
    }
}

static void SecretRefresh(void) {
    dispatch_async(dispatch_get_main_queue(), ^{ SecretScan(); });
}

#pragma mark - Manager panel

@interface DYLiteXuuZSecretManagerVC : UITableViewController
@end

@implementation DYLiteXuuZSecretManagerVC {
    UISwitch *_enabledSwitch;
}

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleGrouped];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"密友";
    self.view.tag = kOurTag;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                             target:self action:@selector(close)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                             target:self action:@selector(addName)];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

#pragma mark Manager actions

- (void)toggleEnabled:(UISwitch *)sw {
    DYLSetBool(kEnabled, sw.isOn);
    DYLPostSettingsChanged(kEnabled);
    if (sw.isOn && !SecretNames().count)
        DYLToast(@"已开启，但名单为空，先添加密友昵称");
    else if (sw.isOn && !SecretPassword().length)
        DYLToast(@"已开启，但未设密码，搜索框无法快速关闭");
    else
        DYLToast(sw.isOn ? @"密友已开启" : @"密友已关闭，列表已恢复显示");
    SecretRefresh();
    [self.tableView reloadData];
}
- (void)addName {
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:@"添加密友"
        message:@"填消息列表里显示的昵称原文，须完全一致才会隐藏。"
        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"好友昵称";
        tf.returnKeyType = UIReturnKeyDone;
    }];
    __weak typeof(self) weakSelf = self;
    [a addAction:[UIAlertAction actionWithTitle:@"添加"
        style:UIAlertActionStyleDefault
        handler:^(__unused UIAlertAction *act) {
            NSString *name = SecretTrim(a.textFields.firstObject.text ?: @"");
            if (!name.length) { DYLToast(@"昵称不能为空"); return; }
            NSMutableArray<NSString *> *names =
                [SecretNames() mutableCopy];
            if ([names containsObject:name]) {
                DYLToast(@"名单里已有这个昵称"); return;
            }
            [names addObject:name];
            SecretSaveNames(names);
            DYLToast([NSString stringWithFormat:@"已添加密友：%@", name]);
            SecretRefresh();
            [weakSelf.tableView reloadData];
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)changePassword {
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:@"修改解锁密码"
        message:@"消息页搜索框输入此密码可快速关闭密友；开启状态下进管理器也要输它。\n留空保存即清除密码。密码明文存本地，仅遮挡非加密，勿复用重要密码。"
        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"新密码";
        tf.secureTextEntry = YES;
    }];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"再输一次";
        tf.secureTextEntry = YES;
    }];
    __weak typeof(self) weakSelf = self;
    [a addAction:[UIAlertAction actionWithTitle:@"保存"
        style:UIAlertActionStyleDefault
        handler:^(__unused UIAlertAction *act) {
            NSString *p1 = SecretTrim(a.textFields[0].text ?: @"");
            NSString *p2 = SecretTrim(a.textFields[1].text ?: @"");
            if (![p1 isEqualToString:p2]) {
                DYLToast(@"两次输入不一致，未保存"); return;
            }
            DYLSetString(kPassword, p1.length ? p1 : nil);
            DYLPostSettingsChanged(kPassword);
            if (!p1.length)
                DYLToast(@"密码已清除");
            else if (p1.length < 4)
                DYLToast(@"密码已保存，但太短，搜索时容易误触发");
            else
                DYLToast(@"密码已保存");
            [weakSelf.tableView reloadData];
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)restoreNow {
    DYLSetBool(kEnabled, NO);
    DYLPostSettingsChanged(kEnabled);
    SecretRestoreAll();
    DYLToast(@"密友已关闭，列表已恢复显示");
    [self.tableView reloadData];
}
- (void)confirmDeleteName:(NSString *)name {
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:@"移出名单"
        message:[NSString stringWithFormat:
                 @"把「%@」移出密友名单？其消息行将恢复显示。", name]
        preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [a addAction:[UIAlertAction actionWithTitle:@"移出"
        style:UIAlertActionStyleDestructive
        handler:^(__unused UIAlertAction *act) {
            NSMutableArray<NSString *> *names =
                [SecretNames() mutableCopy];
            [names removeObject:name];
            SecretSaveNames(names);
            SecretRefresh();
            [weakSelf.tableView reloadData];
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark Manager table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 3; }
- (NSInteger)tableView:(UITableView *)tv
 numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 2;
    if (section == 1) return MAX((NSInteger)SecretNames().count, 1);
    return 3;
}
- (NSString *)tableView:(UITableView *)tv
titleForHeaderInSection:(NSInteger)section {
    return @[@"状态", @"密友名单（左滑或点按删除）", @"操作"][section];
}
- (NSString *)tableView:(UITableView *)tv
titleForFooterInSection:(NSInteger)section {
    if (section != 2) return nil;
    return @"纯本地遮挡：不删数据、不联网，被隐藏行留一格空白。"
           @"密码与名单明文存本地，仅防随手翻看，非加密。";
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"c"];
    if (!cell)
        cell = [[UITableViewCell alloc]
            initWithStyle:UITableViewCellStyleValue1
          reuseIdentifier:@"c"];
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.textLabel.textColor = UIColor.labelColor;
    cell.detailTextLabel.text = nil;
    NSArray<NSString *> *names = SecretNames();
    if (ip.section == 0 && ip.row == 0) {
        cell.textLabel.text = @"开启密友（隐藏名单内好友行）";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        if (!_enabledSwitch) {
            _enabledSwitch = [UISwitch new];
            [_enabledSwitch addTarget:self
                               action:@selector(toggleEnabled:)
                     forControlEvents:UIControlEventValueChanged];
        }
        _enabledSwitch.on = SecretEnabled();
        cell.accessoryView = _enabledSwitch;
    } else if (ip.section == 0) {
        cell.textLabel.text = @"当前状态";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.detailTextLabel.text = [NSString stringWithFormat:
            @"名单 %lu 人 · %@",
            (unsigned long)names.count,
            SecretPassword().length ? @"密码已设" : @"未设密码"];
    } else if (ip.section == 1) {
        if (names.count) {
            cell.textLabel.text = names[ip.row];
        } else {
            cell.textLabel.text = @"暂无密友，点右上角 + 添加";
            cell.textLabel.textColor = UIColor.secondaryLabelColor;
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        }
    } else {
        cell.textLabel.text = @[@"添加密友", @"修改解锁密码",
                                @"立即恢复显示（关闭密友）"][ip.row];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}
- (void)tableView:(UITableView *)tv
didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSArray<NSString *> *names = SecretNames();
    if (ip.section == 1 && names.count)
        [self confirmDeleteName:names[ip.row]];
    else if (ip.section == 2 && ip.row == 0)
        [self addName];
    else if (ip.section == 2 && ip.row == 1)
        [self changePassword];
    else if (ip.section == 2 && ip.row == 2)
        [self restoreNow];
}
- (BOOL)tableView:(UITableView *)tv
canEditRowAtIndexPath:(NSIndexPath *)ip {
    return ip.section == 1 && SecretNames().count > 0;
}
- (void)tableView:(UITableView *)tv
commitEditingStyle:(UITableViewCellEditingStyle)style
forRowAtIndexPath:(NSIndexPath *)ip {
    if (style != UITableViewCellEditingStyleDelete) return;
    NSMutableArray<NSString *> *names = [SecretNames() mutableCopy];
    if (ip.row >= (NSInteger)names.count) return;
    [names removeObjectAtIndex:ip.row];
    SecretSaveNames(names);
    SecretRefresh();
    [tv reloadData];
}
@end

static void SecretPresentManagerDirect(void) {
    UIViewController *top = DYLTopVC();
    if (!top || [top isKindOfClass:DYLiteXuuZSecretManagerVC.class])
        return;
    UINavigationController *nav = [[UINavigationController alloc]
        initWithRootViewController:[DYLiteXuuZSecretManagerVC new]];
    [top presentViewController:nav animated:YES completion:nil];
}

void DYLiteXuuZSecretPresentManager(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        // 开启且已设密码: 先验证, 免得随手打开管理器就看到名单.
        // 未开启/未设密码直接进; 忘密码可在设置页改 xuuz.secret.password.
        NSString *password = SecretPassword();
        if (!SecretEnabled() || !password.length) {
            SecretPresentManagerDirect();
            return;
        }
        UIViewController *top = DYLTopVC();
        if (!top) return;
        UIAlertController *a = [UIAlertController
            alertControllerWithTitle:@"密友"
            message:@"输入解锁密码进入管理器。"
            preferredStyle:UIAlertControllerStyleAlert];
        [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
            tf.placeholder = @"解锁密码";
            tf.secureTextEntry = YES;
        }];
        [a addAction:[UIAlertAction actionWithTitle:@"进入"
            style:UIAlertActionStyleDefault
            handler:^(__unused UIAlertAction *act) {
                NSString *input =
                    SecretTrim(a.textFields.firstObject.text ?: @"");
                if ([input isEqualToString:password]) {
                    // 等验证 alert 关闭动画结束再 present, 免得被系统吞掉.
                    dispatch_after(
                        dispatch_time(DISPATCH_TIME_NOW,
                                      (int64_t)(0.35 * NSEC_PER_SEC)),
                        dispatch_get_main_queue(),
                        ^{ SecretPresentManagerDirect(); });
                } else
                    DYLToast(@"密码不对");
            }]];
        [a addAction:[UIAlertAction actionWithTitle:@"取消"
            style:UIAlertActionStyleCancel handler:nil]];
        [top presentViewController:a animated:YES completion:nil];
    });
}

#pragma mark - Install

static NSTimer *gTimer;
static BOOL gInstalled = NO;

void DYLiteXuuZSecretInstall(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gInstalled) { SecretScan(); return; }
        gInstalled = YES;
        [[NSNotificationCenter defaultCenter]
            addObserverForName:DYLiteSettingsChangedNotification
                        object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) {
                        SecretScan();
                    }];
        // 定时器常驻但关闭时扫描只读一个 BOOL 就返回 (并恢复残留行),
        // 这样设置页即便没发通知改了键, 也能在一秒内生效/恢复.
        gTimer = [NSTimer scheduledTimerWithTimeInterval:0.9
            repeats:YES block:^(__unused NSTimer *t) { SecretScan(); }];
        SecretScan();
    });
}
