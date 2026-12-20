#import "DYNextServiceAPI.h"
#import "DYNextServiceConfig.h"

@implementation DYNextServiceAttachment
+ (instancetype)attachmentWithFileName:(NSString *)fileName
                              mimeType:(NSString *)mimeType
                                  data:(NSData *)data {
    DYNextServiceAttachment *attachment = [DYNextServiceAttachment new];
    attachment.fileName = fileName.length ? fileName : @"attachment";
    attachment.mimeType = mimeType.length ? mimeType : @"application/octet-stream";
    attachment.data = data ?: [NSData data];
    return attachment;
}
@end

@implementation DYNextServiceAPI

+ (NSURLSession *)session {
    NSURLSessionConfiguration *configuration = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    configuration.timeoutIntervalForRequest = 20;
    configuration.timeoutIntervalForResource = 120;
    return [NSURLSession sessionWithConfiguration:configuration];
}

+ (void)failOnMain:(DYNextServiceCompletion)completion message:(NSString *)message {
    dispatch_async(dispatch_get_main_queue(), ^{ completion(NO, message); });
}

+ (void)submitToPath:(NSString *)path
              fields:(NSDictionary<NSString *, NSString *> *)fields
         attachments:(NSArray<DYNextServiceAttachment *> *)attachments
          completion:(DYNextServiceCompletion)completion {
    NSString *base = [DYNextServiceConfig serviceBaseURL];
    if (!base.length) {
        [self failOnMain:completion message:@"服务端地址未配置，暂时无法提交。内容已保留在本页，可稍后再试。"];
        return;
    }
    NSURL *url = [NSURL URLWithString:[base stringByAppendingString:path]];
    if (!url) {
        [self failOnMain:completion message:@"服务端地址无效，请检查配置。"];
        return;
    }
    NSString *boundary = [NSString stringWithFormat:@"DYNextBoundary-%@", NSUUID.UUID.UUIDString];
    NSMutableData *body = [NSMutableData data];
    void (^appendText)(NSString *) = ^(NSString *text) {
        [body appendData:[text dataUsingEncoding:NSUTF8StringEncoding]];
    };
    for (NSString *key in fields) {
        appendText([NSString stringWithFormat:@"--%@\r\n", boundary]);
        appendText([NSString stringWithFormat:
            @"Content-Disposition: form-data; name=\"%@\"\r\n\r\n%@\r\n", key, fields[key] ?: @""]);
    }
    for (DYNextServiceAttachment *attachment in attachments) {
        appendText([NSString stringWithFormat:@"--%@\r\n", boundary]);
        appendText([NSString stringWithFormat:
            @"Content-Disposition: form-data; name=\"files[]\"; filename=\"%@\"\r\n",
            attachment.fileName]);
        appendText([NSString stringWithFormat:@"Content-Type: %@\r\n\r\n", attachment.mimeType]);
        [body appendData:attachment.data];
        appendText(@"\r\n");
    }
    appendText([NSString stringWithFormat:@"--%@--\r\n", boundary]);

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"POST";
    [request setValue:[NSString stringWithFormat:@"multipart/form-data; boundary=%@", boundary]
        forHTTPHeaderField:@"Content-Type"];
    [request setValue:[NSString stringWithFormat:@"DYNext/%@", [DYNextServiceConfig pluginVersion]]
        forHTTPHeaderField:@"User-Agent"];

    NSURLSessionUploadTask *task =
        [[self session] uploadTaskWithRequest:request
                                     fromData:body
                            completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error) {
                completion(NO, [NSString stringWithFormat:@"提交失败：%@", error.localizedDescription]);
            } else if (status >= 200 && status < 300) {
                completion(YES, @"提交成功，感谢反馈。");
            } else {
                completion(NO, [NSString stringWithFormat:@"服务器返回 %ld，提交未成功，请稍后再试。",
                                (long)status]);
            }
        });
    }];
    [task resume];
}

+ (void)submitFeedbackWithFields:(NSDictionary<NSString *, NSString *> *)fields
                     attachments:(NSArray<DYNextServiceAttachment *> *)attachments
                      completion:(DYNextServiceCompletion)completion {
    [self submitToPath:@"/feedback" fields:fields attachments:attachments completion:completion];
}

+ (void)submitSuggestionWithFields:(NSDictionary<NSString *, NSString *> *)fields
                       attachments:(NSArray<DYNextServiceAttachment *> *)attachments
                        completion:(DYNextServiceCompletion)completion {
    [self submitToPath:@"/suggestion" fields:fields attachments:attachments completion:completion];
}

+ (void)getJSONFromPath:(NSString *)path completion:(DYNextServiceJSONCompletion)completion {
    NSString *base = [DYNextServiceConfig serviceBaseURL];
    if (!base.length) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(nil, @"服务端地址未配置");
        });
        return;
    }
    NSURL *url = [NSURL URLWithString:[base stringByAppendingString:path]];
    if (!url) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, @"服务端地址无效"); });
        return;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    [request setValue:[NSString stringWithFormat:@"DYNext/%@", [DYNextServiceConfig pluginVersion]]
        forHTTPHeaderField:@"User-Agent"];
    [[[self session] dataTaskWithRequest:request
                       completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error || status < 200 || status >= 300 || !data) {
                completion(nil, error ? error.localizedDescription
                                      : [NSString stringWithFormat:@"服务器返回 %ld", (long)status]);
                return;
            }
            id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([json isKindOfClass:NSDictionary.class]) {
                completion(json, nil);
            } else {
                completion(nil, @"服务器返回内容无法解析");
            }
        });
    }] resume];
}

+ (void)fetchChangelogWithCompletion:(DYNextServiceJSONCompletion)completion {
    [self getJSONFromPath:@"/changelog" completion:completion];
}

+ (void)checkUpdateWithCompletion:(DYNextServiceJSONCompletion)completion {
    NSString *path = [NSString stringWithFormat:@"/update?version=%@",
                      [DYNextServiceConfig pluginVersion]];
    [self getJSONFromPath:path completion:completion];
}

+ (BOOL)isVersion:(NSString *)latest newerThan:(NSString *)current {
    if (!latest.length || !current.length) return NO;
    NSArray<NSString *> *a = [latest componentsSeparatedByString:@"."];
    NSArray<NSString *> *b = [current componentsSeparatedByString:@"."];
    NSUInteger count = MAX(a.count, b.count);
    for (NSUInteger i = 0; i < count; i++) {
        NSInteger av = i < a.count ? a[i].integerValue : 0;
        NSInteger bv = i < b.count ? b[i].integerValue : 0;
        if (av != bv) return av > bv;
    }
    return NO;
}

@end
