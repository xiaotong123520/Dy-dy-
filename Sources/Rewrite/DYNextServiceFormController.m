#import "DYNextServiceFormController.h"
#import "DYNextServiceConfig.h"
#import <MobileCoreServices/MobileCoreServices.h>

static const NSUInteger DYServiceMaxAttachments = 6;
static const unsigned long long DYServiceMaxAttachmentBytes = 50ULL * 1024 * 1024;

@interface DYNextServiceFormController () <UIImagePickerControllerDelegate,
                                           UINavigationControllerDelegate,
                                           UIDocumentPickerDelegate>
@property (nonatomic, strong) UIStackView *stackView;
@property (nonatomic, strong) NSMutableDictionary<NSString *, UITextField *> *textFields;
@property (nonatomic, strong) NSMutableDictionary<NSString *, UITextView *> *textViews;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *requiredTitles;
@property (nonatomic, strong) NSMutableArray<DYNextServiceAttachment *> *mutableAttachments;
@property (nonatomic, strong) UILabel *attachmentListLabel;
@property (nonatomic, strong) UILabel *recordsLabel;
@property (nonatomic, strong) UIButton *submitButton;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@end

@implementation DYNextServiceFormController

- (NSString *)formKind { return @"feedback"; }
- (NSString *)recordTitle { return self.title ?: @""; }
- (NSString *)recordsTitle { return @"提交记录"; }
- (void)buildForm {}
- (NSDictionary<NSString *, NSString *> *)submissionFields { return @{}; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.textFields = [NSMutableDictionary dictionary];
    self.textViews = [NSMutableDictionary dictionary];
    self.requiredTitles = [NSMutableDictionary dictionary];
    self.mutableAttachments = [NSMutableArray array];

    UIScrollView *scrollView = [UIScrollView new];
    scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    scrollView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.view addSubview:scrollView];

    self.stackView = [UIStackView new];
    self.stackView.axis = UILayoutConstraintAxisVertical;
    self.stackView.spacing = 10;
    self.stackView.translatesAutoresizingMaskIntoConstraints = NO;
    [scrollView addSubview:self.stackView];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scrollView.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [scrollView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [scrollView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [scrollView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [self.stackView.topAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.topAnchor constant:16],
        [self.stackView.leadingAnchor constraintEqualToAnchor:scrollView.frameLayoutGuide.leadingAnchor constant:16],
        [self.stackView.trailingAnchor constraintEqualToAnchor:scrollView.frameLayoutGuide.trailingAnchor constant:-16],
        [self.stackView.bottomAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.bottomAnchor constant:-32],
    ]];

    [self buildForm];
    [self addRecordsSection];
}

#pragma mark - Field builders

- (UILabel *)sectionLabelWithText:(NSString *)text {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont systemFontOfSize:14];
    label.textColor = UIColor.secondaryLabelColor;
    label.numberOfLines = 0;
    return label;
}

- (UIView *)cardWithContent:(UIView *)content height:(CGFloat)height {
    UIView *card = [UIView new];
    card.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    card.layer.cornerRadius = 12;
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:content];
    [NSLayoutConstraint activateConstraints:@[
        [content.topAnchor constraintEqualToAnchor:card.topAnchor constant:6],
        [content.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14],
        [content.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14],
        [content.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-6],
        [card.heightAnchor constraintGreaterThanOrEqualToConstant:height],
    ]];
    return card;
}

- (void)addTextFieldWithKey:(NSString *)key
                      title:(NSString *)title
                placeholder:(NSString *)placeholder
               initialValue:(NSString *)initialValue
                   required:(BOOL)required {
    [self.stackView addArrangedSubview:[self sectionLabelWithText:title]];
    UITextField *field = [UITextField new];
    field.placeholder = placeholder;
    field.text = initialValue;
    field.font = [UIFont systemFontOfSize:16];
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    self.textFields[key] = field;
    if (required) self.requiredTitles[key] = title;
    [self.stackView addArrangedSubview:[self cardWithContent:field height:52]];
}

- (void)addTextViewWithKey:(NSString *)key
                     title:(NSString *)title
               placeholder:(NSString *)placeholder
                  required:(BOOL)required {
    [self.stackView addArrangedSubview:[self sectionLabelWithText:title]];
    UITextView *textView = [UITextView new];
    textView.font = [UIFont systemFontOfSize:16];
    textView.backgroundColor = UIColor.clearColor;
    textView.accessibilityLabel = placeholder;
    self.textViews[key] = textView;
    if (required) self.requiredTitles[key] = title;
    UILabel *hint = [UILabel new];
    hint.text = placeholder;
    hint.font = [UIFont systemFontOfSize:15];
    hint.textColor = UIColor.placeholderTextColor;
    hint.numberOfLines = 0;
    UIView *card = [self cardWithContent:textView height:150];
    hint.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:hint];
    [NSLayoutConstraint activateConstraints:@[
        [hint.topAnchor constraintEqualToAnchor:card.topAnchor constant:14],
        [hint.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [hint.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18],
    ]];
    __weak UILabel *weakHint = hint;
    __weak UITextView *weakTextView = textView;
    [[NSNotificationCenter defaultCenter] addObserverForName:UITextViewTextDidChangeNotification
                                                      object:textView
                                                       queue:NSOperationQueue.mainQueue
                                                  usingBlock:^(NSNotification *note) {
        weakHint.hidden = weakTextView.text.length > 0;
    }];
    [self.stackView addArrangedSubview:card];
}

- (UIButton *)outlineButtonWithTitle:(NSString *)title action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    button.layer.borderWidth = 1;
    button.layer.borderColor = UIColor.separatorColor.CGColor;
    button.layer.cornerRadius = 12;
    button.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    [button.heightAnchor constraintEqualToConstant:52].active = YES;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)addAttachmentSectionWithHint:(NSString *)hint
                         mediaTitle:(NSString *)mediaTitle
                          fileTitle:(NSString *)fileTitle {
    [self.stackView addArrangedSubview:[self sectionLabelWithText:hint]];
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 12;
    row.distribution = UIStackViewDistributionFillEqually;
    [row addArrangedSubview:[self outlineButtonWithTitle:mediaTitle action:@selector(pickMedia)]];
    [row addArrangedSubview:[self outlineButtonWithTitle:fileTitle action:@selector(pickFile)]];
    [self.stackView addArrangedSubview:row];
    self.attachmentListLabel = [self sectionLabelWithText:@"未添加附件"];
    [self.stackView addArrangedSubview:self.attachmentListLabel];
}

- (void)addNote:(NSString *)note {
    UILabel *label = [self sectionLabelWithText:note];
    label.font = [UIFont systemFontOfSize:13];
    [self.stackView addArrangedSubview:label];
}

- (void)addSubmitButtonWithTitle:(NSString *)title {
    self.submitButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.submitButton setTitle:title forState:UIControlStateNormal];
    [self.submitButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    self.submitButton.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    self.submitButton.backgroundColor = UIColor.blackColor;
    self.submitButton.layer.cornerRadius = 14;
    [self.submitButton.heightAnchor constraintEqualToConstant:56].active = YES;
    [self.submitButton addTarget:self action:@selector(submitTapped)
                forControlEvents:UIControlEventTouchUpInside];
    [self.stackView addArrangedSubview:self.submitButton];
    self.spinner = [[UIActivityIndicatorView alloc]
        initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.hidesWhenStopped = YES;
    [self.stackView addArrangedSubview:self.spinner];
}

- (void)addRecordsSection {
    self.recordsLabel = [self sectionLabelWithText:@""];
    [self.stackView addArrangedSubview:self.recordsLabel];
    [self refreshRecords];
}

- (void)refreshRecords {
    NSArray<NSDictionary<NSString *, id> *> *records =
        [DYNextServiceConfig recordsForKind:[self formKind]];
    NSMutableString *text = [NSMutableString stringWithFormat:@"%@（%lu 条）",
                             [self recordsTitle], (unsigned long)records.count];
    if (!records.count) {
        [text appendString:@"\n暂无提交记录"];
    } else {
        NSDateFormatter *formatter = [NSDateFormatter new];
        formatter.dateFormat = @"yyyy-MM-dd HH:mm";
        for (NSDictionary<NSString *, id> *record in records) {
            NSDate *date = record[@"date"];
            NSString *dateText = [date isKindOfClass:NSDate.class]
                ? [formatter stringFromDate:date] : @"";
            [text appendFormat:@"\n%@  %@  %@", dateText,
             record[@"title"] ?: @"", record[@"status"] ?: @""];
        }
    }
    self.recordsLabel.text = text;
}

#pragma mark - Values

- (NSString *)valueForKey:(NSString *)key {
    UITextField *field = self.textFields[key];
    if (field) return [field.text stringByTrimmingCharactersInSet:
                       NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
    UITextView *textView = self.textViews[key];
    if (textView) return [textView.text stringByTrimmingCharactersInSet:
                          NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
    return @"";
}

- (NSArray<DYNextServiceAttachment *> *)attachments {
    return [self.mutableAttachments copy];
}

- (void)showAlertWithTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:title
                                            message:message
                                     preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了"
                                              style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - Attachment picking

- (BOOL)acceptAttachmentNamed:(NSString *)name data:(NSData *)data mimeType:(NSString *)mimeType {
    if (self.mutableAttachments.count >= DYServiceMaxAttachments) {
        [self showAlertWithTitle:@"附件已达上限"
                         message:[NSString stringWithFormat:@"最多添加 %lu 个附件。",
                                  (unsigned long)DYServiceMaxAttachments]];
        return NO;
    }
    if (data.length > DYServiceMaxAttachmentBytes) {
        [self showAlertWithTitle:@"文件过大" message:@"单个附件不能超过 50MB。"];
        return NO;
    }
    [self.mutableAttachments addObject:
        [DYNextServiceAttachment attachmentWithFileName:name mimeType:mimeType data:data]];
    [self refreshAttachmentList];
    return YES;
}

- (void)refreshAttachmentList {
    if (!self.mutableAttachments.count) {
        self.attachmentListLabel.text = @"未添加附件";
        return;
    }
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (DYNextServiceAttachment *attachment in self.mutableAttachments) {
        [names addObject:[NSString stringWithFormat:@"%@（%.1f MB）", attachment.fileName,
                          attachment.data.length / 1024.0 / 1024.0]];
    }
    self.attachmentListLabel.text =
        [NSString stringWithFormat:@"已添加 %lu 个：%@",
         (unsigned long)names.count, [names componentsJoinedByString:@"、"]];
}

- (void)pickMedia {
    UIImagePickerController *picker = [UIImagePickerController new];
    picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
    picker.mediaTypes = @[(NSString *)kUTTypeImage, (NSString *)kUTTypeMovie];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker
    didFinishPickingMediaWithInfo:(NSDictionary<UIImagePickerControllerInfoKey, id> *)info {
    [picker dismissViewControllerAnimated:YES completion:nil];
    NSURL *mediaURL = info[UIImagePickerControllerMediaURL];
    UIImage *image = info[UIImagePickerControllerOriginalImage];
    if (mediaURL) {
        NSData *data = [NSData dataWithContentsOfURL:mediaURL];
        if (data) [self acceptAttachmentNamed:mediaURL.lastPathComponent
                                         data:data mimeType:@"video/quicktime"];
    } else if (image) {
        NSData *data = UIImageJPEGRepresentation(image, 0.9);
        NSString *name = [NSString stringWithFormat:@"screenshot-%@.jpg",
                          @((long long)NSDate.date.timeIntervalSince1970)];
        if (data) [self acceptAttachmentNamed:name data:data mimeType:@"image/jpeg"];
    }
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}

- (void)pickFile {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    UIDocumentPickerViewController *picker =
        [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.data"]
                                                               inMode:UIDocumentPickerModeImport];
#pragma clang diagnostic pop
    picker.delegate = self;
    picker.allowsMultipleSelection = YES;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller
    didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    for (NSURL *url in urls) {
        BOOL scoped = [url startAccessingSecurityScopedResource];
        NSData *data = [NSData dataWithContentsOfURL:url];
        if (scoped) [url stopAccessingSecurityScopedResource];
        if (data) {
            NSString *extension = url.pathExtension.lowercaseString;
            NSString *mime = [extension isEqualToString:@"ips"] ? @"text/plain"
                           : [extension isEqualToString:@"png"] ? @"image/png"
                           : [extension isEqualToString:@"jpg"] || [extension isEqualToString:@"jpeg"]
                               ? @"image/jpeg" : @"application/octet-stream";
            if (![self acceptAttachmentNamed:url.lastPathComponent data:data mimeType:mime]) break;
        }
    }
}

#pragma mark - Submit

- (void)submitTapped {
    for (NSString *key in self.requiredTitles) {
        if (![self valueForKey:key].length) {
            [self showAlertWithTitle:@"请填写必填项"
                             message:[NSString stringWithFormat:@"%@不能为空。",
                                      self.requiredTitles[key]]];
            return;
        }
    }
    [self.view endEditing:YES];
    self.submitButton.enabled = NO;
    [self.spinner startAnimating];
    NSDictionary<NSString *, NSString *> *fields = [self submissionFields];
    NSArray<DYNextServiceAttachment *> *attachments = [self attachments];
    __weak typeof(self) weakSelf = self;
    DYNextServiceCompletion completion = ^(BOOL success, NSString *message) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.submitButton.enabled = YES;
        [strongSelf.spinner stopAnimating];
        if (success) {
            [DYNextServiceConfig appendRecord:@{
                @"date": NSDate.date,
                @"title": [strongSelf recordTitle],
                @"status": @"已提交",
            } forKind:[strongSelf formKind]];
            [strongSelf.mutableAttachments removeAllObjects];
            [strongSelf refreshAttachmentList];
            [strongSelf refreshRecords];
        }
        [strongSelf showAlertWithTitle:success ? @"提交成功" : @"提交失败"
                               message:message ?: @""];
    };
    if ([[self formKind] isEqualToString:@"suggestion"]) {
        [DYNextServiceAPI submitSuggestionWithFields:fields
                                         attachments:attachments
                                          completion:completion];
    } else {
        [DYNextServiceAPI submitFeedbackWithFields:fields
                                       attachments:attachments
                                        completion:completion];
    }
}

@end
