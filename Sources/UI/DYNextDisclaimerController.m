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
    terms.text = @"1. 功能范围：仅启用 DYNext 明确标注的本地显示或个人辅助功能，不会模拟真实礼物、余额、财富等级或服务器排行榜。\n\n2. 账号操作：不会未经确认自动关注、点赞、评论、发送消息或发起消费请求。需要产生账号行为时，必须由你主动操作并由抖音原生界面完成。\n\n3. 数据与隐私：不收集或上传 Cookie、Token、密码、私信及设备标识。\n\n4. 使用确认：你可以随时关闭功能；如功能行为与说明不符，请立即停用并反馈。";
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
