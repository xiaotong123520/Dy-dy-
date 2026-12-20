#import "DYNskin.h"
#import <objc/runtime.h>
#import <PhotosUI/PhotosUI.h>

static NSString *const kPrefix = @"com.luotong.dynext.skin.";
static NSUserDefaults *DYNSkinDefaults(void) {
    return [[NSUserDefaults alloc] initWithSuiteName:@"com.luotong.dynext"]
        ?: NSUserDefaults.standardUserDefaults;
}
static BOOL DYNSkinBool(NSString *key) {
    return [DYNSkinDefaults() boolForKey:[kPrefix stringByAppendingString:key]];
}
static NSInteger DYNSkinInt(NSString *key, NSInteger fallback) {
    id value = [DYNSkinDefaults() objectForKey:[kPrefix stringByAppendingString:key]];
    return value ? [value integerValue] : fallback;
}
static void DYNSkinSet(id value, NSString *key) {
    [DYNSkinDefaults() setObject:value forKey:[kPrefix stringByAppendingString:key]];
    [NSNotificationCenter.defaultCenter postNotificationName:@"DYNextSkinDidChange" object:nil];
}

// Wallpaper files: slot (global/message/chat/profile/comment) x light/dark.
static NSString *DYNSkinWallpaperPath(NSString *slot, BOOL dark) {
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject
        stringByAppendingPathComponent:@"DYNextSkin"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES
        attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:
        [NSString stringWithFormat:@"%@-%@.jpg", slot, dark ? @"dark" : @"light"]];
}
static UIImage *DYNSkinWallpaper(NSString *slot, BOOL dark) {
    UIImage *image = [UIImage imageWithContentsOfFile:DYNSkinWallpaperPath(slot, dark)];
    if (!image) image = [UIImage imageWithContentsOfFile:DYNSkinWallpaperPath(slot, !dark)];
    if (!image && ![slot isEqualToString:@"global"]) image = DYNSkinWallpaper(@"global", dark);
    return image;
}

@interface DYNskinBackgroundView : UIView
@property (nonatomic, strong) UIImageView *imageView;
@property (nonatomic, strong) UIVisualEffectView *blurView;
@property (nonatomic, strong) UIView *veilView;
@property (nonatomic, strong) CAEmitterLayer *emitter;
@property (nonatomic, copy) NSString *slot;
- (void)reload;
@end

@implementation DYNskinBackgroundView
- (instancetype)initWithSlot:(NSString *)slot {
    if ((self = [super initWithFrame:CGRectZero])) {
        _slot = [slot copy];
        self.userInteractionEnabled = NO;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _imageView = [[UIImageView alloc] initWithFrame:self.bounds];
        _imageView.contentMode = UIViewContentModeScaleAspectFill;
        _imageView.autoresizingMask = self.autoresizingMask;
        [self addSubview:_imageView];
        _blurView = [[UIVisualEffectView alloc] initWithEffect:nil];
        _blurView.frame = self.bounds;
        _blurView.autoresizingMask = self.autoresizingMask;
        [self addSubview:_blurView];
        _veilView = [[UIView alloc] initWithFrame:self.bounds];
        _veilView.autoresizingMask = self.autoresizingMask;
        [self addSubview:_veilView];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload)
            name:@"DYNextSkinDidChange" object:nil];
        [self reload];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    self.emitter.frame = CGRectMake(0, 0, self.bounds.size.width, self.bounds.size.height * 0.4);
    self.emitter.emitterPosition = CGPointMake(self.bounds.size.width / 2, 0);
    self.emitter.emitterSize = CGSizeMake(self.bounds.size.width, 1);
}
- (void)reload {
    BOOL master = DYNSkinBool(@"master");
    BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    UIImage *image = master ? DYNSkinWallpaper(self.slot, dark) : nil;
    self.hidden = !image && !DYNSkinBool(@"particles");
    self.imageView.image = image;
    NSInteger blur = DYNSkinInt(@"wallpaperBlur", 22);
    self.blurView.effect = (image && blur > 0)
        ? [UIBlurEffect effectWithStyle:dark ? UIBlurEffectStyleDark : UIBlurEffectStyleLight] : nil;
    self.blurView.alpha = MIN(1.0, blur / 100.0 * 1.6);
    self.veilView.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:dark ? 0.25 : 0.08];
    [self.emitter removeFromSuperlayer];
    self.emitter = nil;
    if (master && DYNSkinBool(@"particles")) {
        CAEmitterLayer *emitter = [CAEmitterLayer layer];
        emitter.emitterShape = kCAEmitterLayerLine;
        CAEmitterCell *cell = [CAEmitterCell emitterCell];
        cell.birthRate = 2;
        cell.lifetime = 6;
        cell.velocity = 12;
        cell.velocityRange = 8;
        cell.yAcceleration = 4;
        cell.scale = 0.04;
        cell.scaleRange = 0.03;
        cell.alphaRange = 0.6;
        cell.alphaSpeed = -0.12;
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(24, 24), NO, 0);
        UIBezierPath *star = [UIBezierPath bezierPath];
        for (int i = 0; i < 10; i++) {
            CGFloat radius = (i % 2 == 0) ? 11 : 4.5;
            CGFloat angle = -M_PI_2 + i * M_PI / 5;
            CGPoint point = CGPointMake(12 + radius * cos(angle), 12 + radius * sin(angle));
            if (i == 0) [star moveToPoint:point]; else [star addLineToPoint:point];
        }
        [star closePath];
        [UIColor.whiteColor setFill];
        [star fill];
        cell.contents = (__bridge id)UIGraphicsGetImageFromCurrentImageContext().CGImage;
        UIGraphicsEndImageContext();
        emitter.emitterCells = @[cell];
        [self.layer addSublayer:emitter];
        self.emitter = emitter;
        [self setNeedsLayout];
    }
}
@end

static void DYNSkinApplyAppearance(void) {
    if (!DYNSkinBool(@"master")) return;
    NSInteger mode = DYNSkinInt(@"appearance", 0); // 0 system 1 light 2 dark
    for (UIWindowScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in scene.windows) {
            window.overrideUserInterfaceStyle = mode == 1 ? UIUserInterfaceStyleLight
                : mode == 2 ? UIUserInterfaceStyleDark : UIUserInterfaceStyleUnspecified;
        }
    }
}

static NSString *DYNSkinSlotForViewController(UIViewController *vc) {
    NSString *name = NSStringFromClass(vc.class);
    if ([name containsString:@"Message"] || [name containsString:@"Inbox"]) return @"message";
    if ([name containsString:@"Chat"] || [name containsString:@"Conversation"]) return @"chat";
    if ([name containsString:@"Profile"]) return @"profile";
    return nil;
}

static void DYNSkinHook(Class cls, SEL selector, IMP replacement) {
    Method method = class_getInstanceMethod(cls, selector);
    if (!method) return;
    IMP original = method_getImplementation(method);
    if (class_addMethod(cls, selector, replacement, method_getTypeEncoding(method))) return;
    method_setImplementation(method, replacement);
    (void)original;
}

static IMP gOriginalViewDidLayout;
static void DYNSkinViewDidLayout(UIViewController *self, SEL _cmd) {
    ((void (*)(id, SEL))gOriginalViewDidLayout)(self, _cmd);
    if (!DYNSkinBool(@"master")) return;
    NSString *slot = DYNSkinSlotForViewController(self);
    if (!slot) return;
    if (([slot isEqualToString:@"message"] && !DYNSkinBool(@"messageDecor")) ||
        ([slot isEqualToString:@"chat"] && !DYNSkinBool(@"chatDecor")) ||
        ([slot isEqualToString:@"profile"] && !DYNSkinBool(@"profileDecor"))) return;
    for (UIView *subview in self.view.subviews) {
        if ([subview isKindOfClass:DYNskinBackgroundView.class]) return;
    }
    DYNskinBackgroundView *background = [[DYNskinBackgroundView alloc] initWithSlot:slot];
    background.frame = self.view.bounds;
    [self.view insertSubview:background atIndex:0];
}

@implementation DYNskin
+ (void)install {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Method method = class_getInstanceMethod(UIViewController.class, @selector(viewDidLayoutSubviews));
        gOriginalViewDidLayout = method_getImplementation(method);
        DYNSkinHook(UIViewController.class, @selector(viewDidLayoutSubviews),
            (IMP)DYNSkinViewDidLayout);
        [NSNotificationCenter.defaultCenter addObserverForName:@"DYNextSkinDidChange"
            object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *note) { DYNSkinApplyAppearance(); }];
        dispatch_async(dispatch_get_main_queue(), ^{ DYNSkinApplyAppearance(); });
    });
}
+ (UIViewController *)settingsViewController {
    return [NSClassFromString(@"DYNskinSettingsController") new];
}
@end

@interface DYNskinSettingsController : UITableViewController <PHPickerViewControllerDelegate>
@property (nonatomic, strong) NSArray<NSDictionary *> *sections;
@property (nonatomic, copy) NSString *pendingSlot;
@end

@implementation DYNskinSettingsController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"皮肤装扮";
    self.sections = @[
        @{@"title": @"总开关", @"rows": @[
            @{@"title": @"启用皮肤装扮", @"key": @"master", @"type": @"switch"},
            @{@"title": @"顶部星光粒子", @"key": @"particles", @"type": @"switch"},
        ]},
        @{@"title": @"全局外观与壁纸", @"rows": @[
            @{@"title": @"外观模式（0跟随 1浅色 2深色）", @"key": @"appearance", @"type": @"stepper", @"max": @2},
            @{@"title": @"玻璃材质（0清透 1标准 2磨砂）", @"key": @"glassStyle", @"type": @"stepper", @"max": @2},
            @{@"title": @"壁纸模糊度 %", @"key": @"wallpaperBlur", @"type": @"stepper", @"max": @100},
            @{@"title": @"设置全局壁纸", @"type": @"wallpaper", @"slot": @"global"},
            @{@"title": @"设置消息页壁纸", @"type": @"wallpaper", @"slot": @"message"},
            @{@"title": @"设置聊天壁纸", @"type": @"wallpaper", @"slot": @"chat"},
            @{@"title": @"设置主页壁纸", @"type": @"wallpaper", @"slot": @"profile"},
            @{@"title": @"设置评论区壁纸", @"type": @"wallpaper", @"slot": @"comment"},
        ]},
        @{@"title": @"消息与聊天装扮", @"rows": @[
            @{@"title": @"消息页装扮", @"key": @"messageDecor", @"type": @"switch"},
            @{@"title": @"聊天对话装扮", @"key": @"chatDecor", @"type": @"switch"},
            @{@"title": @"主页装扮", @"key": @"profileDecor", @"type": @"switch"},
            @{@"title": @"聊天排版（0经典 1液态双侧 2时间轴）", @"key": @"chatLayout", @"type": @"stepper", @"max": @2},
        ]},
        @{@"title": @"底栏 Dock", @"rows": @[
            @{@"title": @"隐藏角标", @"key": @"dockHideBadge", @"type": @"switch"},
            @{@"title": @"Dock 自动收缩", @"key": @"dockAutoShrink", @"type": @"switch"},
            @{@"title": @"Dock 缩放 %", @"key": @"dockScale", @"type": @"stepper", @"max": @150},
        ]},
        @{@"title": @"方案分享与同步", @"rows": @[
            @{@"title": @"导出分享码", @"type": @"export"},
            @{@"title": @"导入分享码", @"type": @"import"},
        ]},
    ];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.sections.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self.sections[section][@"rows"] count];
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.sections[section][@"title"];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"skin"]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"skin"];
    NSDictionary *row = self.sections[indexPath.section][@"rows"][indexPath.row];
    cell.textLabel.text = row[@"title"];
    cell.detailTextLabel.text = nil;
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    if ([row[@"type"] isEqualToString:@"switch"]) {
        UISwitch *toggle = [UISwitch new];
        toggle.on = DYNSkinBool(row[@"key"]);
        toggle.tag = indexPath.section * 100 + indexPath.row;
        [toggle addTarget:self action:@selector(toggleChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
    } else if ([row[@"type"] isEqualToString:@"stepper"]) {
        NSInteger value = DYNSkinInt(row[@"key"], [row[@"key"] isEqualToString:@"wallpaperBlur"] ? 22
            : [row[@"key"] isEqualToString:@"dockScale"] ? 100 : 0);
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld", (long)value];
        UIStepper *stepper = [UIStepper new];
        stepper.minimumValue = 0;
        stepper.maximumValue = [row[@"max"] doubleValue];
        stepper.stepValue = [row[@"max"] integerValue] > 10 ? 5 : 1;
        stepper.value = value;
        stepper.tag = indexPath.section * 100 + indexPath.row;
        [stepper addTarget:self action:@selector(stepperChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = stepper;
    } else {
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}
- (NSDictionary *)rowForTag:(NSInteger)tag {
    return self.sections[tag / 100][@"rows"][tag % 100];
}
- (void)toggleChanged:(UISwitch *)toggle {
    DYNSkinSet(@(toggle.isOn), [self rowForTag:toggle.tag][@"key"]);
}
- (void)stepperChanged:(UIStepper *)stepper {
    DYNSkinSet(@((NSInteger)stepper.value), [self rowForTag:stepper.tag][@"key"]);
    [self.tableView reloadData];
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *row = self.sections[indexPath.section][@"rows"][indexPath.row];
    if ([row[@"type"] isEqualToString:@"wallpaper"]) {
        self.pendingSlot = row[@"slot"];
        PHPickerConfiguration *config = [[PHPickerConfiguration alloc] init];
        config.selectionLimit = 1;
        config.filter = PHPickerFilter.imagesFilter;
        PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:config];
        picker.delegate = self;
        [self presentViewController:picker animated:YES completion:nil];
    } else if ([row[@"type"] isEqualToString:@"export"]) {
        NSMutableDictionary *payload = [NSMutableDictionary dictionary];
        for (NSString *key in @[@"master", @"particles", @"appearance", @"glassStyle",
                                 @"wallpaperBlur", @"messageDecor", @"chatDecor", @"profileDecor",
                                 @"chatLayout", @"dockHideBadge", @"dockAutoShrink", @"dockScale"]) {
            id value = [DYNSkinDefaults() objectForKey:[kPrefix stringByAppendingString:key]];
            if (value) payload[key] = value;
        }
        NSData *json = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
        NSString *code = [@"DYNextSkin1:" stringByAppendingString:
            [json base64EncodedStringWithOptions:0]];
        UIPasteboard.generalPasteboard.string = code;
        [self alert:@"分享码已复制" message:@"不含壁纸和私人文案。"];
    } else if ([row[@"type"] isEqualToString:@"import"]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"导入分享码"
            message:nil preferredStyle:UIAlertControllerStyleAlert];
        [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
            field.placeholder = @"粘贴 DYNextSkin1: 开头的分享码";
        }];
        [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"导入" style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *action) {
                NSString *code = alert.textFields.firstObject.text ?: @"";
                NSRange range = [code rangeOfString:@"DYNextSkin1:"];
                if (range.location == NSNotFound) return;
                NSString *base64 = [[code substringFromIndex:NSMaxRange(range)]
                    stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                NSData *json = [[NSData alloc] initWithBase64EncodedString:base64 options:0];
                NSDictionary *payload = json
                    ? [NSJSONSerialization JSONObjectWithData:json options:0 error:nil] : nil;
                if (![payload isKindOfClass:NSDictionary.class]) return;
                for (NSString *key in payload) DYNSkinSet(payload[key], key);
                [self.tableView reloadData];
            }]];
        [self presentViewController:alert animated:YES completion:nil];
    }
}
- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    NSItemProvider *provider = results.firstObject.itemProvider;
    if (![provider canLoadObjectOfClass:UIImage.class]) return;
    NSString *slot = self.pendingSlot ?: @"global";
    BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    [provider loadObjectOfClass:UIImage.class completionHandler:^(UIImage *image, NSError *error) {
        if (!image) return;
        NSData *jpeg = UIImageJPEGRepresentation(image, 0.86);
        [jpeg writeToFile:DYNSkinWallpaperPath(slot, dark) atomically:YES];
        dispatch_async(dispatch_get_main_queue(), ^{
            [NSNotificationCenter.defaultCenter postNotificationName:@"DYNextSkinDidChange" object:nil];
        });
    }];
}
- (void)alert:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
        message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end
