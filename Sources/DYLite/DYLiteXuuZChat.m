// DYLiteXuuZChat.m — see DYLiteXuuZChat.h. Original clean-room
// implementation: a local dice/猜拳 text selector, a quick-edit card
// text generator, and a quick entry for editing the shared
// chat.sparkTargets list. Pasteboard + manual send only; no host
// result is read or altered, no message is sent by this module, and
// no selector is hooked. ARC.

#import "DYLiteXuuZChat.h"
#import "DYLiteCore.h"
#import <UIKit/UIKit.h>
#import <stdlib.h>

#pragma mark - Keys

static NSString *const kEnabled      = @"xuuz.chat.enabled";
static NSString *const kDiceFace     = @"xuuz.chat.dice.face";
static NSString *const kRPSChoice    = @"xuuz.chat.rps.choice";
static NSString *const kCardTitle    = @"xuuz.chat.card.title";
static NSString *const kCardSubtitle = @"xuuz.chat.card.subtitle";
static NSString *const kCardLink     = @"xuuz.chat.card.link";
// Shared with the settings page, which owns the auto-message switches.
static NSString *const kSparkTargets = @"chat.sparkTargets";

#pragma mark - Config helpers

static BOOL DYLXChatOn(void) {
    @try { return DYLBool(kEnabled, NO); }
    @catch (__unused NSException *e) { return NO; }
}
static NSString *DYLXChatCfg(NSString *key) {
    @try {
        NSString *v = DYLString(key);
        return [v isKindOfClass:[NSString class]] ? v : nil;
    } @catch (__unused NSException *e) { return nil; }
}
static void DYLXChatSetCfg(NSString *key, NSString *value) {
    @try {
        DYLSetString(key, value ?: @"");
        DYLPostSettingsChanged(key);
    } @catch (__unused NSException *e) {}
}
static NSString *DYLXChatTrim(NSString *text) {
    if (![text isKindOfClass:[NSString class]]) return @"";
    return [text stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
}
/// Copy/generate actions honour the master switch; config editing in
/// the panel does not, so the user can prepare everything while off.
static BOOL DYLXChatRequireEnabled(void) {
    if (DYLXChatOn()) return YES;
    DYLToast(@"聊天小工具未开启（xuuz.chat.enabled），请先在面板顶部打开");
    return NO;
}
static void DYLXChatCopy(NSString *text, NSString *toast) {
    if (!text.length) return;
    UIPasteboard.generalPasteboard.string = text;
    DYLToast(toast);
}
/// Split a stored list the same forgiving way the settings page text
/// field implies: commas / semicolons / newlines all separate names.
static NSArray<NSString *> *DYLXChatParseList(NSString *raw) {
    if (!raw.length) return @[];
    NSCharacterSet *sep = [NSCharacterSet
        characterSetWithCharactersInString:@",，;；\n\r\t"];
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    for (NSString *part in [raw componentsSeparatedByCharactersInSet:sep]) {
        NSString *t = DYLXChatTrim(part);
        if (t.length && ![out containsObject:t]) [out addObject:t];
    }
    return [out copy];
}

#pragma mark - Choice tables

static NSArray<NSString *> *DYLXChatDiceGlyphs(void) {
    return @[@"⚀", @"⚁", @"⚂", @"⚃", @"⚄", @"⚅"];
}
static NSArray<NSString *> *DYLXChatRPSNames(void) {
    return @[@"石头", @"剪刀", @"布"];
}
static NSArray<NSString *> *DYLXChatRPSGlyphs(void) {
    return @[@"✊", @"✌️", @"✋"];
}

#pragma mark - Panel view controller

@interface DYLiteXuuZChatPanelVC : UIViewController
    <UITextFieldDelegate, UITextViewDelegate>
@property (nonatomic, strong) UISwitch *enableSwitch;
@property (nonatomic, strong) UISegmentedControl *modeSeg;
@property (nonatomic, strong) UIStackView *choiceStack;
@property (nonatomic, strong) UILabel *choicePreview;
@property (nonatomic, strong) UITextField *cardTitleField;
@property (nonatomic, strong) UITextField *cardSubtitleField;
@property (nonatomic, strong) UITextField *cardLinkField;
@property (nonatomic, strong) UILabel *cardPreview;
@property (nonatomic, strong) UITextView *sparkView;
@property (nonatomic, strong) UILabel *sparkCount;
@property (nonatomic, assign) BOOL diceMode;
@property (nonatomic, assign) NSInteger diceFace; // 1-6
@property (nonatomic, assign) NSInteger rpsIndex; // 0-2
@end

@implementation DYLiteXuuZChatPanelVC

#pragma mark Small builders

- (UILabel *)sectionLabel:(NSString *)text {
    UILabel *l = [[UILabel alloc] init];
    l.text = text;
    l.font = [UIFont boldSystemFontOfSize:17];
    l.textColor = UIColor.labelColor;
    return l;
}
- (UILabel *)noteLabel:(NSString *)text {
    UILabel *l = [[UILabel alloc] init];
    l.text = text;
    l.font = [UIFont systemFontOfSize:13];
    l.textColor = UIColor.secondaryLabelColor;
    l.numberOfLines = 0;
    return l;
}
- (UIButton *)actionButton:(NSString *)title
                    action:(SEL)action
                   primary:(BOOL)primary {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont boldSystemFontOfSize:15];
    b.layer.cornerRadius = 10;
    b.backgroundColor = primary ? UIColor.systemBlueColor
                                : UIColor.secondarySystemBackgroundColor;
    [b setTitleColor:primary ? UIColor.whiteColor : UIColor.labelColor
            forState:UIControlStateNormal];
    [b addTarget:self action:action
        forControlEvents:UIControlEventTouchUpInside];
    [b.heightAnchor constraintEqualToConstant:44].active = YES;
    return b;
}
- (UIStackView *)buttonRow:(NSArray<UIButton *> *)buttons {
    UIStackView *row = [[UIStackView alloc]
        initWithArrangedSubviews:buttons];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 10;
    row.distribution = UIStackViewDistributionFillEqually;
    return row;
}
- (UITextField *)fieldWithPlaceholder:(NSString *)placeholder
                                  key:(NSString *)key {
    UITextField *f = [[UITextField alloc] init];
    f.placeholder = placeholder;
    f.text = DYLXChatCfg(key) ?: @"";
    f.borderStyle = UITextBorderStyleRoundedRect;
    f.font = [UIFont systemFontOfSize:15];
    f.autocapitalizationType = UITextAutocapitalizationTypeNone;
    f.autocorrectionType = UITextAutocorrectionTypeNo;
    f.delegate = self;
    f.accessibilityIdentifier = key;
    [f.heightAnchor constraintEqualToConstant:40].active = YES;
    [f addTarget:self action:@selector(cardFieldChanged:)
        forControlEvents:UIControlEventEditingChanged];
    return f;
}

#pragma mark Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"聊天小工具";
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"完成" style:UIBarButtonItemStyleDone
               target:self action:@selector(dismissPanel)];

    // Restore last local choices (defaults: dice 6, 石头）.
    NSInteger face = [DYLXChatCfg(kDiceFace) integerValue];
    self.diceFace = (face >= 1 && face <= 6) ? face : 6;
    NSUInteger rps = [DYLXChatRPSNames()
        indexOfObject:DYLXChatCfg(kRPSChoice) ?: @""];
    self.rpsIndex = (rps == NSNotFound) ? 0 : (NSInteger)rps;
    self.diceMode = YES;

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    [self.view addSubview:scroll];
    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:stack];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [stack.topAnchor constraintEqualToAnchor:scroll.topAnchor
                                         constant:16],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.bottomAnchor
                                            constant:-24],
        [stack.leadingAnchor constraintEqualToAnchor:scroll.leadingAnchor
                                             constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.trailingAnchor
                                              constant:-16],
        [stack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor
                                           constant:-32],
    ]];

    // Master switch (default off).
    UILabel *enableTitle = [self sectionLabel:@"启用聊天小工具"];
    self.enableSwitch = [[UISwitch alloc] init];
    self.enableSwitch.on = DYLXChatOn();
    [self.enableSwitch addTarget:self
                          action:@selector(enableChanged:)
                forControlEvents:UIControlEventValueChanged];
    UIStackView *enableRow = [[UIStackView alloc]
        initWithArrangedSubviews:@[enableTitle, self.enableSwitch]];
    enableRow.axis = UILayoutConstraintAxisHorizontal;
    enableRow.alignment = UIStackViewAlignmentCenter;
    [stack addArrangedSubview:enableRow];
    [stack addArrangedSubview:[self noteLabel:
        @"默认关闭（xuuz.chat.enabled）。关着也能先填好下面的配置；"
         "复制/生成动作要打开后才能用。"]];

    // --- 骰子 / 猜拳本地选择器 ---
    [stack addArrangedSubview:[self sectionLabel:@"骰子 / 猜拳（本地选择）"]];
    self.modeSeg = [[UISegmentedControl alloc]
        initWithItems:@[@"骰子", @"猜拳"]];
    self.modeSeg.selectedSegmentIndex = 0;
    [self.modeSeg addTarget:self action:@selector(modeChanged:)
           forControlEvents:UIControlEventValueChanged];
    [stack addArrangedSubview:self.modeSeg];
    self.choiceStack = [[UIStackView alloc] init];
    self.choiceStack.axis = UILayoutConstraintAxisHorizontal;
    self.choiceStack.spacing = 8;
    self.choiceStack.distribution = UIStackViewDistributionFillEqually;
    [stack addArrangedSubview:self.choiceStack];
    self.choicePreview = [self noteLabel:@""];
    self.choicePreview.font = [UIFont systemFontOfSize:16];
    self.choicePreview.textColor = UIColor.labelColor;
    self.choicePreview.textAlignment = NSTextAlignmentCenter;
    [stack addArrangedSubview:self.choicePreview];
    [stack addArrangedSubview:[self buttonRow:@[
        [self actionButton:@"🎲 本地随机" action:@selector(randomChoice)
                   primary:NO],
        [self actionButton:@"复制文本" action:@selector(copyChoice)
                   primary:YES],
    ]]];
    [stack addArrangedSubview:[self noteLabel:
        @"与「改宿主骰子结果」的区别：这里只是本地选一个点数/类型，"
         "复制成一句普通文本，你粘贴后手动发送；绝不篡改、也不读取"
         "宿主骰子/猜拳的真实结果。"]];
    [self rebuildChoiceButtons];

    // --- 快速编辑卡片 ---
    [stack addArrangedSubview:[self sectionLabel:@"快速编辑卡片"]];
    self.cardTitleField =
        [self fieldWithPlaceholder:@"卡片标题" key:kCardTitle];
    self.cardSubtitleField =
        [self fieldWithPlaceholder:@"卡片副标题（可空）" key:kCardSubtitle];
    self.cardLinkField =
        [self fieldWithPlaceholder:@"链接文本（可空）" key:kCardLink];
    self.cardLinkField.keyboardType = UIKeyboardTypeURL;
    [stack addArrangedSubview:self.cardTitleField];
    [stack addArrangedSubview:self.cardSubtitleField];
    [stack addArrangedSubview:self.cardLinkField];
    self.cardPreview = [self noteLabel:@""];
    self.cardPreview.font = [UIFont systemFontOfSize:15];
    self.cardPreview.textColor = UIColor.labelColor;
    [stack addArrangedSubview:self.cardPreview];
    [stack addArrangedSubview:[self buttonRow:@[
        [self actionButton:@"保存卡片配置" action:@selector(saveCard)
                   primary:NO],
        [self actionButton:@"生成卡片文本并复制" action:@selector(copyCard)
                   primary:YES],
    ]]];
    [stack addArrangedSubview:[self noteLabel:
        @"标题/副标题/链接存 xuuz.chat.card.*，生成的是可粘贴的文本"
         "卡片，手动发送；不伪造宿主卡片消息。"]];
    [self refreshCardPreview];

    // --- 自动消息快速配置 ---
    [stack addArrangedSubview:[self sectionLabel:@"自动消息快速配置"]];
    [stack addArrangedSubview:[self actionButton:@"去设置页配置续火花"
                                           action:@selector(sparkGuide)
                                          primary:NO]];
    [stack addArrangedSubview:[self noteLabel:
        @"自动续火花的开关与文案在 DYLite 设置页里配"
         "（chat.autospark / chat.sparkText）；这里是快捷入口，"
         "可直接编辑续火花名单，存共享键 chat.sparkTargets。"
         "一行一个名字，也可用逗号分隔。"]];
    self.sparkView = [[UITextView alloc] init];
    self.sparkView.font = [UIFont systemFontOfSize:15];
    self.sparkView.layer.borderWidth = 0.5;
    self.sparkView.layer.borderColor =
        UIColor.separatorColor.CGColor;
    self.sparkView.layer.cornerRadius = 8;
    self.sparkView.delegate = self;
    self.sparkView.text = DYLXChatCfg(kSparkTargets) ?: @"";
    [self.sparkView.heightAnchor
        constraintEqualToConstant:110].active = YES;
    [stack addArrangedSubview:self.sparkView];
    self.sparkCount = [self noteLabel:@""];
    [stack addArrangedSubview:self.sparkCount];
    [stack addArrangedSubview:[self buttonRow:@[
        [self actionButton:@"保存续火花名单" action:@selector(saveSpark)
                   primary:YES],
    ]]];
    [self refreshSparkCount];
}

- (void)dismissPanel {
    [self.view endEditing:YES];
    [self dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark Master switch

- (void)enableChanged:(UISwitch *)sender {
    @try {
        DYLSetBool(kEnabled, sender.isOn);
        DYLPostSettingsChanged(kEnabled);
    } @catch (__unused NSException *e) {}
    DYLToast(sender.isOn ? @"聊天小工具已开启" : @"聊天小工具已关闭");
}

#pragma mark 骰子 / 猜拳

- (void)modeChanged:(UISegmentedControl *)sender {
    self.diceMode = sender.selectedSegmentIndex == 0;
    [self rebuildChoiceButtons];
}
- (void)rebuildChoiceButtons {
    for (UIView *v in [self.choiceStack.arrangedSubviews copy]) {
        [self.choiceStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    NSArray<NSString *> *titles = self.diceMode
        ? DYLXChatDiceGlyphs() : DYLXChatRPSGlyphs();
    for (NSUInteger i = 0; i < titles.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        NSString *title = self.diceMode
            ? [NSString stringWithFormat:@"%@ %lu", titles[i],
               (unsigned long)i + 1]
            : [NSString stringWithFormat:@"%@ %@",
               titles[i], DYLXChatRPSNames()[i]];
        [b setTitle:title forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont boldSystemFontOfSize:16];
        b.layer.cornerRadius = 10;
        b.tag = (NSInteger)i;
        [b addTarget:self action:@selector(choiceTapped:)
            forControlEvents:UIControlEventTouchUpInside];
        [b.heightAnchor constraintEqualToConstant:52].active = YES;
        [self.choiceStack addArrangedSubview:b];
    }
    [self refreshChoiceUI];
}
- (NSInteger)selectedChoiceIndex {
    return self.diceMode ? self.diceFace - 1 : self.rpsIndex;
}
- (void)refreshChoiceUI {
    NSInteger selected = [self selectedChoiceIndex];
    for (UIView *v in self.choiceStack.arrangedSubviews) {
        if (![v isKindOfClass:[UIButton class]]) continue;
        UIButton *b = (UIButton *)v;
        BOOL on = b.tag == selected;
        b.backgroundColor = on ? UIColor.systemBlueColor
                               : UIColor.secondarySystemBackgroundColor;
        [b setTitleColor:on ? UIColor.whiteColor : UIColor.labelColor
                forState:UIControlStateNormal];
    }
    self.choicePreview.text = [self choiceText];
}
- (NSString *)choiceText {
    if (self.diceMode) {
        return [NSString stringWithFormat:@"🎲 骰子：%ld 点 %@",
                (long)self.diceFace,
                DYLXChatDiceGlyphs()[(NSUInteger)self.diceFace - 1]];
    }
    return [NSString stringWithFormat:@"%@ 猜拳：%@",
            DYLXChatRPSGlyphs()[(NSUInteger)self.rpsIndex],
            DYLXChatRPSNames()[(NSUInteger)self.rpsIndex]];
}
- (void)applyChoiceIndex:(NSInteger)index {
    if (self.diceMode) {
        self.diceFace = index + 1;
        DYLXChatSetCfg(kDiceFace,
            [NSString stringWithFormat:@"%ld", (long)self.diceFace]);
    } else {
        self.rpsIndex = index;
        DYLXChatSetCfg(kRPSChoice,
            DYLXChatRPSNames()[(NSUInteger)index]);
    }
    [self refreshChoiceUI];
}
- (void)choiceTapped:(UIButton *)sender {
    [self applyChoiceIndex:sender.tag];
}
- (void)randomChoice {
    // Local randomness only -- this never touches the host's dice.
    NSUInteger count = self.diceMode ? 6 : 3;
    [self applyChoiceIndex:(NSInteger)arc4random_uniform(
        (uint32_t)count)];
}
- (void)copyChoice {
    if (!DYLXChatRequireEnabled()) return;
    DYLXChatCopy([self choiceText],
                 @"已复制，粘贴到聊天框手动发送");
}

#pragma mark 快速编辑卡片

- (void)cardFieldChanged:(__unused UITextField *)sender {
    [self refreshCardPreview];
}
- (NSString *)cardText {
    NSString *title = DYLXChatTrim(self.cardTitleField.text);
    NSString *subtitle = DYLXChatTrim(self.cardSubtitleField.text);
    NSString *link = DYLXChatTrim(self.cardLinkField.text);
    NSMutableString *text = [NSMutableString stringWithString:
        @"┌─ 卡片 ─┐\n"];
    [text appendFormat:@"%@\n", title.length ? title : @"（未填标题）"];
    if (subtitle.length) [text appendFormat:@"%@\n", subtitle];
    if (link.length) [text appendFormat:@"🔗 %@\n", link];
    [text appendString:@"└──────┘"];
    return [text copy];
}
- (void)refreshCardPreview {
    self.cardPreview.text = [self cardText];
}
- (void)saveCard {
    DYLXChatSetCfg(kCardTitle, DYLXChatTrim(self.cardTitleField.text));
    DYLXChatSetCfg(kCardSubtitle,
                   DYLXChatTrim(self.cardSubtitleField.text));
    DYLXChatSetCfg(kCardLink, DYLXChatTrim(self.cardLinkField.text));
    DYLToast(@"卡片配置已保存（xuuz.chat.card.*）");
}
- (void)copyCard {
    if (!DYLXChatRequireEnabled()) return;
    if (!DYLXChatTrim(self.cardTitleField.text).length) {
        DYLToast(@"请先填写卡片标题");
        return;
    }
    [self saveCard];
    DYLXChatCopy([self cardText],
                 @"卡片文本已复制，粘贴后手动发送");
}

#pragma mark 自动消息快速配置

- (void)sparkGuide {
    // Jump entry: this module cannot present the settings page itself
    // (that lives in DYLiteSettings, owned elsewhere), so say exactly
    // where the real switches are instead of pretending to navigate.
    DYLToast(@"自动续火花开关与文案在 DYLite 设置页配置"
              "（chat.autospark / chat.sparkText）；"
              "名单可直接在本面板下方编辑保存");
}
- (void)refreshSparkCount {
    NSUInteger n = DYLXChatParseList(self.sparkView.text).count;
    self.sparkCount.text = [NSString stringWithFormat:
        @"当前名单 %lu 人（去重后，存 chat.sparkTargets）",
        (unsigned long)n];
}
- (void)textViewDidChange:(__unused UITextView *)textView {
    [self refreshSparkCount];
}
- (void)saveSpark {
    NSArray<NSString *> *names = DYLXChatParseList(self.sparkView.text);
    NSString *joined = [names componentsJoinedByString:@"\n"];
    DYLXChatSetCfg(kSparkTargets, joined);
    self.sparkView.text = joined;
    [self refreshSparkCount];
    DYLToast([NSString stringWithFormat:
        @"续火花名单已保存（%lu 人）", (unsigned long)names.count]);
}

#pragma mark Keyboard

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

@end

#pragma mark - Entry points

void DYLiteXuuZChatInstall(void) {
    // Nothing to hook and nothing visible to install: the panel is the
    // whole surface, and its actions re-read xuuz.chat.enabled on
    // every tap, so install is deliberately a no-op beyond being
    // idempotent and thread-safe for the feature-installer registry.
    static dispatch_once_t once;
    dispatch_once(&once, ^{});
}

void DYLiteXuuZChatPresentPanel(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top || [top isKindOfClass:[UIAlertController class]]) {
            DYLToast(@"当前页面无法打开聊天小工具面板");
            return;
        }
        DYLiteXuuZChatPanelVC *panel =
            [[DYLiteXuuZChatPanelVC alloc] init];
        UINavigationController *nav = [[UINavigationController alloc]
            initWithRootViewController:panel];
        nav.modalPresentationStyle = UIModalPresentationFormSheet;
        [top presentViewController:nav animated:YES completion:nil];
    });
}
