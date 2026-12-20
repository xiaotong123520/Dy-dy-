#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 一个待上传附件（截图 / 录屏 / 调试包）。
@interface DYNextServiceAttachment : NSObject
@property (nonatomic, copy) NSString *fileName;
@property (nonatomic, copy) NSString *mimeType;
@property (nonatomic, strong) NSData *data;
+ (instancetype)attachmentWithFileName:(NSString *)fileName
                              mimeType:(NSString *)mimeType
                                  data:(NSData *)data;
@end

typedef void (^DYNextServiceCompletion)(BOOL success, NSString *_Nullable message);
typedef void (^DYNextServiceJSONCompletion)(NSDictionary<NSString *, id> *_Nullable json,
                                            NSString *_Nullable errorMessage);

/// 服务端接口层（自有实现）。接口约定（集成时服务端按此实现）：
///   POST {base}/feedback    multipart：fields + files[]
///   POST {base}/suggestion  multipart：fields + files[]
///   GET  {base}/changelog   -> {"entries":[{"version":"0.4.0","date":"2026-12-20","notes":"..."}]}
///   GET  {base}/update?version=0.4.0
///                           -> {"latestVersion":"0.5.0","notes":"...","downloadURL":"https://..."}
/// base 未配置时所有调用直接回调失败，message 说明原因，绝不假装成功。
/// 不发送任何账号密码、Cookie 或 Token。
@interface DYNextServiceAPI : NSObject

+ (void)submitFeedbackWithFields:(NSDictionary<NSString *, NSString *> *)fields
                     attachments:(NSArray<DYNextServiceAttachment *> *)attachments
                      completion:(DYNextServiceCompletion)completion;

+ (void)submitSuggestionWithFields:(NSDictionary<NSString *, NSString *> *)fields
                       attachments:(NSArray<DYNextServiceAttachment *> *)attachments
                        completion:(DYNextServiceCompletion)completion;

+ (void)fetchChangelogWithCompletion:(DYNextServiceJSONCompletion)completion;
+ (void)checkUpdateWithCompletion:(DYNextServiceJSONCompletion)completion;

/// 点分版本号比较：latest 是否比 current 新。
+ (BOOL)isVersion:(NSString *)latest newerThan:(NSString *)current;

@end

NS_ASSUME_NONNULL_END
