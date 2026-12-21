#import "DYNextFeedbackController.h"
#import "DYNextServiceConfig.h"
#import <UIKit/UIKit.h>

@implementation DYNextFeedbackController

- (NSString *)formKind { return @"feedback"; }
- (NSString *)recordsTitle { return @"反馈记录"; }
- (NSString *)recordTitle {
    NSString *description = [self valueForKey:@"description"];
    return description.length > 24 ? [description substringToIndex:24] : description;
}

- (void)viewDidLoad {
    self.title = @"反馈 Bug";
    [super viewDidLoad];
}

- (void)buildForm {
    [self addTextFieldWithKey:@"deviceModel" title:@"手机型号" placeholder:@""
                 initialValue:[DYNextServiceConfig deviceModelDisplayName] required:NO];
    [self addTextFieldWithKey:@"systemVersion" title:@"手机系统版本" placeholder:@""
                 initialValue:[DYNextServiceConfig systemVersionDisplayName] required:NO];
    [self addTextFieldWithKey:@"contact" title:@"联系方式（选填）"
                  placeholder:@"QQ / 微信 / TG，方便联系复现" initialValue:nil required:NO];
    [self addTextViewWithKey:@"description" title:@"Bug 详细描述（必填）"
                 placeholder:@"请描述具体异常现象与操作步骤（例如：在哪个页面、开启了什么功能后出现）"
                    required:YES];
    [self addAttachmentSectionWithHint:@"上传截图 / 录屏 / 文件（选填，最多 6 个，单文件 ≤ 50MB）"
                            mediaTitle:@"添加图片 / 视频"
                             fileTitle:@"添加文件 / 调试包"];
    [self addNote:@"如果遇到闪退，请打开手机「设置」搜索「分析日志」，再搜索 Aweme 找到最新日期的 "
                  @".ips 文件（注意是 .ips），然后点击上方「添加文件 / 调试包」提交此文件。"];
    [self addNote:@"提交时将自动附带：当前已开启的插件功能开关、抖音与插件版本号、屏幕与深浅色状态"
                  @"（绝不包含密码、令牌或聊天隐私），用于快速定位修复。"];
    [self addSubmitButtonWithTitle:@"提交反馈"];
}

- (NSDictionary<NSString *, NSString *> *)submissionFields {
    NSData *switchData = [NSJSONSerialization
        dataWithJSONObject:[DYNextServiceConfig enabledSwitchSnapshot] options:0 error:nil];
    NSString *switchJSON = switchData
        ? [[NSString alloc] initWithData:switchData encoding:NSUTF8StringEncoding] : @"{}";
    CGSize screen = UIScreen.mainScreen.bounds.size;
    return @{
        @"deviceModel": [self valueForKey:@"deviceModel"],
        @"systemVersion": [self valueForKey:@"systemVersion"],
        @"contact": [self valueForKey:@"contact"],
        @"description": [self valueForKey:@"description"],
        @"pluginVersion": [DYNextServiceConfig pluginVersion],
        @"hostAppVersion": [DYNextServiceConfig hostAppVersion],
        @"enabledSwitches": switchJSON ?: @"{}",
        @"screen": [NSString stringWithFormat:@"%.0fx%.0f@%.0fx",
                     screen.width, screen.height, UIScreen.mainScreen.scale],
        @"interfaceStyle": self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark
            ? @"dark" : @"light",
    };
}

@end
