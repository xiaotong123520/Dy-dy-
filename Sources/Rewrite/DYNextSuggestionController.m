#import "DYNextSuggestionController.h"
#import "DYNextServiceConfig.h"

@implementation DYNextSuggestionController

- (NSString *)formKind { return @"suggestion"; }
- (NSString *)recordsTitle { return @"建议记录"; }
- (NSString *)recordTitle { return [self valueForKey:@"featureName"]; }

- (void)viewDidLoad {
    self.title = @"功能建议";
    [super viewDidLoad];
}

- (void)buildForm {
    [self addTextFieldWithKey:@"featureName" title:@"建议功能名称（必填）"
                  placeholder:@"例如：评论区快捷复制 / 液态配色自定义" initialValue:nil required:YES];
    [self addTextFieldWithKey:@"contact" title:@"联系方式（选填）"
                  placeholder:@"QQ / 微信 / TG，方便沟通细节" initialValue:nil required:NO];
    [self addTextViewWithKey:@"detail" title:@"建议详细说明（必填）"
                 placeholder:@"请详细描述你想要的新功能、使用场景或期待的交互效果"
                    required:YES];
    [self addAttachmentSectionWithHint:@"上传参考截图 / 录屏（选填，最多 6 个，单文件 ≤ 50MB）"
                            mediaTitle:@"添加图片 / 视频"
                             fileTitle:@"添加参考文件"];
    [self addNote:@"你的功能建议将直接上传至后台，作者会定期查阅并在后续版本中评估实现。"];
    [self addSubmitButtonWithTitle:@"提交功能建议"];
}

- (NSDictionary<NSString *, NSString *> *)submissionFields {
    return @{
        @"featureName": [self valueForKey:@"featureName"],
        @"contact": [self valueForKey:@"contact"],
        @"detail": [self valueForKey:@"detail"],
        @"pluginVersion": [DYNextServiceConfig pluginVersion],
        @"hostAppVersion": [DYNextServiceConfig hostAppVersion],
        @"deviceModel": [DYNextServiceConfig deviceModelDisplayName],
        @"systemVersion": [DYNextServiceConfig systemVersionDisplayName],
    };
}

@end
