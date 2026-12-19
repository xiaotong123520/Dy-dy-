#import "DYLicenseManager.h"
#import <Security/Security.h>

static NSString * const DYLicenseDomain = @"com.luotong.dynext";
static NSString * const DYLicenseTokenKey = @"com.luotong.dynext.license.token";
static NSString * const DYLicensePublicKey = @"MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAyKRtRf1N6iuh+0uEbWmqlXebbYHicrK2YT0XKkF1hTpeDMzMbIAFYtH9ss6uvWA2Q2N3ecqi2BqF0iTrr7lXzIQW8OBC6EadsWiJkYrvLKTa41zNCSgya2ocAQtpOWHz04lpVkha+2iKZYmHX+0rwZ+2Zu/7B8j42k1DccVIjFmtk0GNVx6B7vW+uj9dCQiFjIq5SkXiRy7iK8zl+yFJYF96XOAv+MpEOXLPrh+TaAiuFpf1P9sNDllIFMTKr/kff/vBMwTnjd8zUzBKYty48Rb2sYOWVBS+gftF6LANuAMVgb4u/QpSg0PQC0Be3SBNA09usD5W95ncfFC3YMfKKQIDAQAB";

@implementation DYLicenseManager
+ (instancetype)shared {
    static DYLicenseManager *manager;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ manager = [DYLicenseManager new]; });
    return manager;
}

- (BOOL)verifyLicense:(NSString *)license payload:(NSDictionary * _Nullable __autoreleasing *)payloadOut error:(NSString * _Nullable __autoreleasing *)errorOut {
    NSData *envelopeData = [[NSData alloc] initWithBase64EncodedString:license options:NSDataBase64DecodingIgnoreUnknownCharacters];
    if (!envelopeData) { if (errorOut) *errorOut = @"许可证格式无效。"; return NO; }
    NSError *jsonError = nil;
    id envelope = [NSJSONSerialization JSONObjectWithData:envelopeData options:0 error:&jsonError];
    if (![envelope isKindOfClass:NSDictionary.class]) { if (errorOut) *errorOut = @"许可证封装不是有效 JSON。"; return NO; }
    NSString *payloadB64 = envelope[@"payload"];
    NSString *signatureB64 = envelope[@"signature"];
    if (![payloadB64 isKindOfClass:NSString.class] || ![signatureB64 isKindOfClass:NSString.class]) { if (errorOut) *errorOut = @"许可证缺少签名数据。"; return NO; }
    NSData *payloadData = [[NSData alloc] initWithBase64EncodedString:payloadB64 options:NSDataBase64DecodingIgnoreUnknownCharacters];
    NSData *signatureData = [[NSData alloc] initWithBase64EncodedString:signatureB64 options:NSDataBase64DecodingIgnoreUnknownCharacters];
    NSData *publicKeyData = [[NSData alloc] initWithBase64EncodedString:DYLicensePublicKey options:0];
    if (!payloadData || !signatureData || !publicKeyData) { if (errorOut) *errorOut = @"许可证数据无法解码。"; return NO; }
    NSDictionary *attributes = @{
        (__bridge id)kSecAttrKeyType: (__bridge id)kSecAttrKeyTypeRSA,
        (__bridge id)kSecAttrKeyClass: (__bridge id)kSecAttrKeyClassPublic,
        (__bridge id)kSecAttrKeySizeInBits: @2048
    };
    CFErrorRef keyError = NULL;
    SecKeyRef publicKey = SecKeyCreateWithData((__bridge CFDataRef)publicKeyData, (__bridge CFDictionaryRef)attributes, &keyError);
    if (!publicKey) { if (keyError) CFRelease(keyError); if (errorOut) *errorOut = @"内置公钥无法载入。"; return NO; }
    CFErrorRef verifyError = NULL;
    BOOL verified = SecKeyVerifySignature(publicKey, kSecKeyAlgorithmRSASignatureMessagePKCS1v15SHA256, (__bridge CFDataRef)payloadData, (__bridge CFDataRef)signatureData, &verifyError);
    CFRelease(publicKey);
    if (verifyError) CFRelease(verifyError);
    if (!verified) { if (errorOut) *errorOut = @"签名校验失败，许可证不是由 DYNext 授权私钥签发。"; return NO; }
    id payloadObject = [NSJSONSerialization JSONObjectWithData:payloadData options:0 error:&jsonError];
    if (![payloadObject isKindOfClass:NSDictionary.class]) { if (errorOut) *errorOut = @"许可证载荷无效。"; return NO; }
    NSDictionary *payload = payloadObject;
    if (![payload[@"product"] isEqual:@"DYNext"] || ![payload[@"license_id"] isKindOfClass:NSString.class]) { if (errorOut) *errorOut = @"许可证不属于 DYNext 或缺少编号。"; return NO; }
    id expiry = payload[@"expires_at"];
    if (expiry && expiry != NSNull.null) {
        if (![expiry respondsToSelector:@selector(doubleValue)] || [expiry doubleValue] <= NSDate.date.timeIntervalSince1970) { if (errorOut) *errorOut = @"许可证已过期或有效期字段无效。"; return NO; }
    }
    if (payloadOut) *payloadOut = payload;
    return YES;
}

- (BOOL)activateLicense:(NSString *)license error:(NSString **)error {
    NSString *trimmed = [license stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length == 0) { if (error) *error = @"请先粘贴许可证。"; return NO; }
    if (![self verifyLicense:trimmed payload:nil error:error]) return NO;
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:DYLicenseDomain];
    [defaults setObject:trimmed forKey:DYLicenseTokenKey];
    [defaults removeObjectForKey:@"com.luotong.dynext.license.input"];
    [defaults synchronize];
    return YES;
}

- (BOOL)isLicensed {
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:DYLicenseDomain];
    NSString *token = [defaults stringForKey:DYLicenseTokenKey];
    return token.length > 0 && [self verifyLicense:token payload:nil error:nil];
}

- (NSString *)statusText {
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:DYLicenseDomain];
    NSString *token = [defaults stringForKey:DYLicenseTokenKey];
    if (token.length == 0) return @"未激活：请粘贴 DYNext 离线许可证并验证。";
    NSString *error = nil;
    NSDictionary *payload = nil;
    if (![self verifyLicense:token payload:&payload error:&error]) return [NSString stringWithFormat:@"许可证无效：%@", error ?: @"校验失败"];
    return [NSString stringWithFormat:@"本地授权有效 · %@", payload[@"license_id"]];
}
@end
