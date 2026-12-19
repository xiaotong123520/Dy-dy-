#import <UIKit/UIKit.h>

@interface DYNextDisclaimerController : UIViewController
@property(nonatomic, copy) void (^completion)(BOOL accepted);
@end

@implementation DYNextDisclaimerController {
    UIButton *_checkButton;
    UIButton *_agreeButton;
    BOOL _checked;
    NSInteger _seconds;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.modalPresentationStyle = UIModalPresentationOverFullScreen;
    self.view.backgroundColor = [UIColor colorWithWhite:0 alpha:0.48];

    UIView *card = [UIView new];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = UIColor.systemBackgroundColor;
    card.layer.cornerRadius = 26;
    [self.view addSubview:card];

    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"exclamationmark.shield.fill"]];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.tintColor = UIColor.systemPinkColor;
    [card addSubview:icon];

    UILabel *title = [UILabel new];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"功能使用须知与免责声明";
    title.font = [UIFont boldSystemFontOfSize:21];
    title.textAlignment = NSTextAlignmentCenter;
    [card addSubview:title];

    UILabel *subtitle = [UILabel new];
    subtitle.translatesAutoresizingMaskIntoConstraints = NO;
    subtitle.text = @"请仔细阅读，勾选同意后继续";
    subtitle.textColor = UIColor.secondaryLabelColor;
    subtitle.textAlignment = NSTextAlignmentCenter;
    [card addSubview:subtitle];

    UITextView *terms = [UITextView new];
    terms.translatesAutoresizingMaskIntoConstraints = NO;
    terms.editable = NO;
    terms.backgroundColor = UIColor.secondarySystemBackgroundColor;
    terms.layer.cornerRadius = 16;
    terms.font = [UIFont systemFontOfSize:15];
    terms.text = @"一、功能性质与显示效果\nDYNext 是运行于抖音客户端内的第三方辅助插件。主题色、导航栏/底栏材质、评论复制清理及本地卡片过滤等功能，可能改变你设备上看到的界面或本地交互；本地过滤依赖抖音当前版本提供的视图标识，不能保证识别或隐藏所有广告、商品或推荐内容，也不会因此改变抖音服务器上的推荐、广告投放或统计结果。\n\n二、播放、评论与媒体工具\n倍速、清屏、媒体保存、评论辅助等功能仅在对应版本实际提供并通过测试后才可使用。保存或导出内容前，请确认你拥有相应权利并遵守平台规则及著作权规定。AI 生成的评论或文本仅为草稿，发布前应由你自行核对并主动提交；插件不应在未经确认时替你发布评论、私信或弹幕。\n\n三、直播与互动数据\n如启用直播信息、PK、在线人数、礼物明细或本地统计等模块，展示内容可能来自客户端可见信息或本地计算，可能存在延迟、缺失或识别误差，不代表平台最终数据。任何本地显示、模拟预览或统计结果均不等于真实礼物、充值余额、财富等级、榜单排名或服务器记录；不得将其用于欺骗主播、观众或其他用户。涉及真实点赞、关注、收藏、评论、弹幕、签到、领取或消费的操作，应由你明确发起并确认，插件不提供刷量、批量互动或无人值守付费操作。\n\n四、关注作者授权\n如 DYNext 启用关注作者授权，将以当前抖音登录账号是否真实关注指定作者作为功能准入条件。关注状态可能因接口异常、分页不完整、账号切换或平台规则变化而暂时无法确认；无法确认时应视为未授权。取消关注后，功能可能在下一次成功复核时停止使用。关注仅用于授权判断，不代表作者为插件背书、担保或提供官方支持。请勿通过非官方方式提交账号密码、Cookie 或 Token。\n\n五、本地数据与隐私\n配置备份/恢复仅应处理 DYNext 自身设置白名单中的配置项；导入不可信配置可能造成设置变化。消息留存、编辑历史、特别关注或本地统计等功能（如未来版本提供）可能在设备上保存相应内容，请仅在有权查看的账号和设备上使用，并定期清理。不要将私信、个人资料或其他用户内容擅自公开或传播。当前版本的网络审计为被动本地状态记录，不应读取请求正文或上传账号凭据。\n\n六、兼容性、风险与责任\nDYNext 依赖抖音内部类、界面结构及系统环境，抖音更新、越狱环境、其他插件或系统版本变化均可能导致功能失效、显示异常、耗电、崩溃或数据丢失。请先备份重要数据，并逐项启用功能；出现异常时立即关闭相关模块并卸载插件。你应遵守适用法律、抖音平台规则及第三方内容权利要求。插件不是抖音官方产品，作者不代表抖音或与抖音存在官方合作关系。\n\n七、版本说明\n本声明覆盖 DYNext 当前已实现功能及后续明确标注为实验性/测试中的模块，不代表 DY778 清单中的所有功能已经移植或可用。具体功能以当前安装版本的设置页面、更新记录和实际测试结果为准。";
    [card addSubview:terms];

    _checkButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _checkButton.translatesAutoresizingMaskIntoConstraints = NO;
    _checkButton.layer.borderWidth = 1;
    _checkButton.layer.borderColor = UIColor.separatorColor.CGColor;
    _checkButton.layer.cornerRadius = 13;
    _checkButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    [_checkButton setTitle:@"  我已阅读并同意以上说明" forState:UIControlStateNormal];
    [_checkButton setImage:[UIImage systemImageNamed:@"circle"] forState:UIControlStateNormal];
    [_checkButton setImage:[UIImage systemImageNamed:@"checkmark.circle.fill"] forState:UIControlStateSelected];
    [_checkButton addTarget:self action:@selector(toggleCheck) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:_checkButton];

    _agreeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _agreeButton.translatesAutoresizingMaskIntoConstraints = NO;
    _agreeButton.layer.cornerRadius = 15;
    _agreeButton.backgroundColor = UIColor.systemGray3Color;
    _agreeButton.enabled = NO;
    [_agreeButton setTitle:@"请先仔细阅读 (3s)" forState:UIControlStateNormal];
    [_agreeButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [_agreeButton addTarget:self action:@selector(accept) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:_agreeButton];

    UIButton *cancel = [UIButton buttonWithType:UIButtonTypeSystem];
    cancel.translatesAutoresizingMaskIntoConstraints = NO;
    [cancel setTitle:@"暂不使用" forState:UIControlStateNormal];
    [cancel setTitleColor:UIColor.secondaryLabelColor forState:UIControlStateNormal];
    [cancel addTarget:self action:@selector(reject) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:cancel];

    [NSLayoutConstraint activateConstraints:@[
        [card.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [card.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [card.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [icon.topAnchor constraintEqualToAnchor:card.topAnchor constant:24],
        [icon.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
        [icon.widthAnchor constraintEqualToConstant:42],
        [icon.heightAnchor constraintEqualToConstant:42],
        [title.topAnchor constraintEqualToAnchor:icon.bottomAnchor constant:15],
        [title.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [title.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [subtitle.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:8],
        [subtitle.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:12],
        [subtitle.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-12],
        [terms.topAnchor constraintEqualToAnchor:subtitle.bottomAnchor constant:16],
        [terms.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [terms.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [terms.heightAnchor constraintEqualToConstant:250],
        [_checkButton.topAnchor constraintEqualToAnchor:terms.bottomAnchor constant:16],
        [_checkButton.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [_checkButton.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [_checkButton.heightAnchor constraintEqualToConstant:64],
        [_agreeButton.topAnchor constraintEqualToAnchor:_checkButton.bottomAnchor constant:16],
        [_agreeButton.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [_agreeButton.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [_agreeButton.heightAnchor constraintEqualToConstant:60],
        [cancel.topAnchor constraintEqualToAnchor:_agreeButton.bottomAnchor constant:14],
        [cancel.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
        [cancel.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-18]
    ]];

    _seconds = 3;
    [self updateAgreeButton];
    [self countdown];
}

- (void)toggleCheck {
    _checked = !_checked;
    _checkButton.selected = _checked;
    _checkButton.layer.borderColor = (_checked ? UIColor.systemPinkColor : UIColor.separatorColor).CGColor;
    [self updateAgreeButton];
}

- (void)countdown {
    if (_seconds <= 0) { [self updateAgreeButton]; return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        self->_seconds -= 1;
        [self updateAgreeButton];
        [self countdown];
    });
}

- (void)updateAgreeButton {
    BOOL ready = _checked && _seconds <= 0;
    _agreeButton.enabled = ready;
    _agreeButton.backgroundColor = ready ? UIColor.systemPinkColor : UIColor.systemGray3Color;
    NSString *label = _seconds > 0 ? [NSString stringWithFormat:@"请先仔细阅读 (%lds)", (long)_seconds] : (_checked ? @"我已阅读并同意，继续使用" : @"请勾选同意后继续");
    [_agreeButton setTitle:label forState:UIControlStateNormal];
}

- (void)accept { if (self.completion) self.completion(YES); }
- (void)reject { if (self.completion) self.completion(NO); }
@end
