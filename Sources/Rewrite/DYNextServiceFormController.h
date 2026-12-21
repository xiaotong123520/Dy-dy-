#import <UIKit/UIKit.h>
#import "DYNextServiceAPI.h"

NS_ASSUME_NONNULL_BEGIN

/// 反馈 / 建议表单的共享基类（自有实现）：滚动表单、必填校验、附件选择
/// （最多 6 个、单个 ≤ 50MB）、提交状态与本地提交记录。
/// 子类只需在 buildForm 里按顺序添加字段，并实现 formKind / recordTitle。
@interface DYNextServiceFormController : UIViewController

/// @"feedback" 或 @"suggestion"，决定提交接口与本地记录。
- (NSString *)formKind;
/// 提交记录里显示的标题（取自表单内容）。
- (NSString *)recordTitle;
/// 记录区标题，如 @"反馈记录"。
- (NSString *)recordsTitle;
/// 子类在此添加字段与按钮。
- (void)buildForm;
/// 子类组装要提交的字段（不含附件）。
- (NSDictionary<NSString *, NSString *> *)submissionFields;

- (void)addTextFieldWithKey:(NSString *)key
                      title:(NSString *)title
                placeholder:(NSString *)placeholder
               initialValue:(nullable NSString *)initialValue
                   required:(BOOL)required;
- (void)addTextViewWithKey:(NSString *)key
                     title:(NSString *)title
               placeholder:(NSString *)placeholder
                  required:(BOOL)required;
/// 附件区：两个按钮（图片/视频、文件）+ 已选清单。
- (void)addAttachmentSectionWithHint:(NSString *)hint
                         mediaTitle:(NSString *)mediaTitle
                          fileTitle:(NSString *)fileTitle;
- (void)addNote:(NSString *)note;
- (void)addSubmitButtonWithTitle:(NSString *)title;

- (NSString *)valueForKey:(NSString *)key;
- (NSArray<DYNextServiceAttachment *> *)attachments;
- (void)showAlertWithTitle:(NSString *)title message:(NSString *)message;

@end

NS_ASSUME_NONNULL_END
