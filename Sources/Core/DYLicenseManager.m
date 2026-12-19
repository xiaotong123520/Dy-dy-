#import "DYLicenseManager.h"
#import <Security/Security.h>
#import "DYDeviceIdentity.h"

static NSString * const DYLicenseDomain = @"com.luotong.dynext";
static NSString * const DYLicenseTokenKey = @"com.luotong.dynext.license.token";
static NSString * const DYLicensePublicKey = @"MIIBCgKCAQEAyKRtRf1N6iuh+0uEbWmqlXebbYHicrK2YT0XKkF1hTpeDMzMbIAFYtH9ss6uvWA2Q2N3ecqi2BqF0iTrr7lXzIQW8OBC6EadsWiJkYrvLKTa41zNCSgya2ocAQtpOWHz04lpVkha+2iKZYmHX+0rwZ+2Zu/7B8j42k1DccVIjFmtk0GNVx6B7vW+uj9dCQiFjIq5SkXiRy7iK8zl+yFJYF96XOAv+MpEOXLPrh+TaAiuFpf1P9sNDllIFMTKr/kff/vBMwTnjd8zUzBKYty48Rb2sYOWVBS+gftF6LANuAMVgb4u/QpSg0PQC0Be3SBNA09usD5W95ncfFC3YMfKKQIDAQAB";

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
    NSNumber *licenseVersion = payload[@"license_version"];
    NSString *boundFingerprint = payload[@"device_key_fingerprint"];
    NSError *identityError = nil;
    NSString *localFingerprint = [[DYDeviceIdentity shared] publicKeyFingerprint:&identityError];
    if (licenseVersion.integerValue != 2 || ![boundFingerprint isKindOfClass:NSString.class] ||
        localFingerprint.length == 0 || ![boundFingerprint isEqualToString:localFingerprint]) {
        if (errorOut) *errorOut = @"许可证未绑定当前设备，或本机设备身份不可用。请在此设备重新申请授权。";
        return NO;
    }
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
    [defaults setObject:@"manual" forKey:@"com.luotong.dynext.license.source"];
    [defaults removeObjectForKey:@"com.luotong.dynext.license.input"];
    [defaults synchronize];
    return YES;
}

- (BOOL)activateMobileConfigData:(NSData *)data error:(NSString **)error {
    if (data.length == 0 || data.length > 1024 * 1024) { if (error) *error = @"描述文件为空或超过 1 MB。"; return NO; }
    NSError *parseError = nil;
    id root = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:nil error:&parseError];
    if (![root isKindOfClass:NSDictionary.class]) { if (error) *error = @"不是有效的 iOS 配置描述文件（plist）。"; return NO; }
    NSDictionary *profile = (NSDictionary *)root;
    if (![profile[@"PayloadType"] isEqual:@"Configuration"]) { if (error) *error = @"文件不是 Configuration 类型的描述文件。"; return NO; }
    id content = profile[@"PayloadContent"];
    if (![content isKindOfClass:NSArray.class]) { if (error) *error = @"描述文件中没有 PayloadContent。"; return NO; }
    NSDictionary *licensePayload = nil;
    NSString *signatureB64 = nil;
    for (id item in (NSArray *)content) {
        if (![item isKindOfClass:NSDictionary.class]) continue;
        NSDictionary *payload = (NSDictionary *)item;
        if (![payload[@"PayloadType"] isEqual:@"com.luotong.dynext.license"]) continue;
        if ([payload[@"DYNextLicense"] isKindOfClass:NSDictionary.class]) licensePayload = payload[@"DYNextLicense"];
        if ([payload[@"DYNextSignature"] isKindOfClass:NSString.class]) signatureB64 = payload[@"DYNextSignature"];
        break;
    }
    if (!licensePayload || signatureB64.length == 0) { if (error) *error = @"未找到 DYNext 签名授权载荷。"; return NO; }
    NSError *jsonError = nil;
    NSData *payloadData = [NSJSONSerialization dataWithJSONObject:licensePayload options:NSJSONWritingSortedKeys error:&jsonError];
    NSData *signatureData = [[NSData alloc] initWithBase64EncodedString:signatureB64 options:NSDataBase64DecodingIgnoreUnknownCharacters];
    NSData *publicKeyData = [[NSData alloc] initWithBase64EncodedString:DYLicensePublicKey options:0];
    if (!payloadData || !signatureData || !publicKeyData) { if (error) *error = @"描述文件签名数据格式无效。"; return NO; }
    NSDictionary *attributes = @{ (__bridge id)kSecAttrKeyType: (__bridge id)kSecAttrKeyTypeRSA, (__bridge id)kSecAttrKeyClass: (__bridge id)kSecAttrKeyClassPublic, (__bridge id)kSecAttrKeySizeInBits: @2048 };
    CFErrorRef keyError = NULL;
    SecKeyRef publicKey = SecKeyCreateWithData((__bridge CFDataRef)publicKeyData, (__bridge CFDictionaryRef)attributes, &keyError);
    if (!publicKey) { if (keyError) CFRelease(keyError); if (error) *error = @"内置授权公钥无法载入。"; return NO; }
    CFErrorRef verifyError = NULL;
    BOOL verified = SecKeyVerifySignature(publicKey, kSecKeyAlgorithmRSASignatureMessagePKCS1v15SHA256, (__bridge CFDataRef)payloadData, (__bridge CFDataRef)signatureData, &verifyError);
    CFRelease(publicKey);
    if (verifyError) CFRelease(verifyError);
    if (!verified) { if (error) *error = @"描述文件签名验证失败，文件可能被篡改或并非由 DYNext 签发。"; return NO; }
    if (![licensePayload[@"product"] isEqual:@"DYNext"] || ![licensePayload[@"license_id"] isKindOfClass:NSString.class]) { if (error) *error = @"授权载荷不属于 DYNext 或缺少授权编号。"; return NO; }
    NSNumber *licenseVersion = licensePayload[@"license_version"];
    NSString *boundFingerprint = licensePayload[@"device_key_fingerprint"];
    NSError *identityError = nil;
    NSString *localFingerprint = [[DYDeviceIdentity shared] publicKeyFingerprint:&identityError];
    if (licenseVersion.integerValue != 2 || ![boundFingerprint isKindOfClass:NSString.class] ||
        localFingerprint.length == 0 || ![boundFingerprint isEqualToString:localFingerprint]) {
        if (error) *error = @"描述文件未绑定当前设备，或本机设备身份不可用。请在此设备重新申请授权。";
        return NO;
    }
    id expiry = licensePayload[@"expires_at"];
    if (expiry && expiry != NSNull.null && (![expiry respondsToSelector:@selector(doubleValue)] || [expiry doubleValue] <= NSDate.date.timeIntervalSince1970)) { if (error) *error = @"描述文件授权已过期或有效期无效。"; return NO; }
    NSDictionary *envelope = @{ @"payload": [payloadData base64EncodedStringWithOptions:0], @"signature": [signatureData base64EncodedStringWithOptions:0] };
    NSData *envelopeData = [NSJSONSerialization dataWithJSONObject:envelope options:NSJSONWritingSortedKeys error:&jsonError];
    if (!envelopeData) { if (error) *error = @"无法保存授权数据。"; return NO; }
    NSString *token = [envelopeData base64EncodedStringWithOptions:0];
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:DYLicenseDomain];
    [defaults setObject:token forKey:DYLicenseTokenKey];
    [defaults setObject:@"mobileconfig" forKey:@"com.luotong.dynext.license.source"];
    [defaults synchronize];
    return YES;
}

- (void)clearLocalLicense {
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:DYLicenseDomain];
    [defaults removeObjectForKey:DYLicenseTokenKey];
    [defaults removeObjectForKey:@"com.luotong.dynext.license.source"];
    [defaults synchronize];
}
- (BOOL)isLicensed {
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:DYLicenseDomain];
    NSString *token = [defaults stringForKey:DYLicenseTokenKey];
    return token.length > 0 && [self verifyLicense:token payload:nil error:nil];
}

- (NSString *)statusText {
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:DYLicenseDomain];
    NSString *token = [defaults stringForKey:DYLicenseTokenKey];
    if (token.length == 0) return @"未激活：请导入 DYNext.mobileconfig 描述文件。";
    NSString *error = nil;
    NSDictionary *payload = nil;
    if (![self verifyLicense:token payload:&payload error:&error]) return [NSString stringWithFormat:@"许可证无效：%@", error ?: @"校验失败"];
    NSString *source = [defaults stringForKey:@"com.luotong.dynext.license.source"];
    NSString *sourceLabel = [source isEqualToString:@"mobileconfig"] ? @"描述文件" : @"手动许可证";
    return [NSString stringWithFormat:@"已激活 · %@ · %@", sourceLabel, payload[@"license_id"]];
}
@end
