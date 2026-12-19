#import "DYDeviceIdentity.h"
#import <Security/Security.h>
#import <CommonCrypto/CommonDigest.h>

static NSString * const DYIdentityTagString = @"com.luotong.dynext.device.identity.v1";

@interface DYDeviceIdentity ()
@property (nonatomic, assign) BOOL secureEnclaveBacked;
@end

@implementation DYDeviceIdentity
+ (instancetype)shared {
    static DYDeviceIdentity *identity;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ identity = [DYDeviceIdentity new]; });
    return identity;
}
- (NSData *)applicationTag {
    return [DYIdentityTagString dataUsingEncoding:NSUTF8StringEncoding];
}
- (SecKeyRef)copyPrivateKey:(NSError **)error {
    NSDictionary *query = @{
        (__bridge id)kSecClass:(__bridge id)kSecClassKey,
        (__bridge id)kSecAttrKeyType:(__bridge id)kSecAttrKeyTypeECSECPrimeRandom,
        (__bridge id)kSecAttrKeyClass:(__bridge id)kSecAttrKeyClassPrivate,
        (__bridge id)kSecAttrApplicationTag:[self applicationTag],
        (__bridge id)kSecReturnRef:@YES
    };
    SecKeyRef key = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, (CFTypeRef *)&key);
    if (status == errSecSuccess && key) return key;
    if (status != errSecItemNotFound && error) {
        *error = [NSError errorWithDomain:NSOSStatusErrorDomain code:status
            userInfo:@{NSLocalizedDescriptionKey:@"读取 DYNext 设备私钥失败。"}];
    }
    return NULL;
}
- (BOOL)createKeyWithSecureEnclave:(BOOL)useSecureEnclave error:(NSError **)error {
    NSMutableDictionary *privateAttributes = [@{
        (__bridge id)kSecAttrIsPermanent:@YES,
        (__bridge id)kSecAttrApplicationTag:[self applicationTag]
    } mutableCopy];

    NSMutableDictionary *attributes = [@{
        (__bridge id)kSecAttrKeyType:(__bridge id)kSecAttrKeyTypeECSECPrimeRandom,
        (__bridge id)kSecAttrKeySizeInBits:@256,
        (__bridge id)kSecPrivateKeyAttrs:privateAttributes
    } mutableCopy];

    if (useSecureEnclave) {
        // Secure Enclave keys require the token identifier at the top-level key attributes
        // and an access-control object that restricts use to private-key operations.
        CFErrorRef accessError = NULL;
        SecAccessControlRef access = SecAccessControlCreateWithFlags(
            kCFAllocatorDefault,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecAccessControlPrivateKeyUsage,
            &accessError
        );
        if (!access) {
            if (error && accessError) *error = CFBridgingRelease(accessError);
            else if (accessError) CFRelease(accessError);
            return NO;
        }
        privateAttributes[(__bridge id)kSecAttrAccessControl] = (__bridge_transfer id)access;
        attributes[(__bridge id)kSecAttrTokenID] = (__bridge id)kSecAttrTokenIDSecureEnclave;
    } else {
        // Software-key fallback remains device-only, but is not hardware-backed.
        privateAttributes[(__bridge id)kSecAttrAccessible] =
            (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
    }

    CFErrorRef cfError = NULL;
    SecKeyRef key = SecKeyCreateRandomKey((__bridge CFDictionaryRef)attributes, &cfError);
    if (key) {
        CFRelease(key);
        self.secureEnclaveBacked = useSecureEnclave;
        return YES;
    }
    if (error && cfError) *error = CFBridgingRelease(cfError);
    else if (cfError) CFRelease(cfError);
    return NO;
}
- (BOOL)prepareIdentity:(NSError **)error {
    NSError *lookupError = nil;
    SecKeyRef existing = [self copyPrivateKey:&lookupError];
    if (existing) {
        // Recover the backing-token state from Keychain metadata after process restart.
        CFDictionaryRef keyAttributes = SecKeyCopyAttributes(existing);
        if (keyAttributes) {
            id tokenID = [(__bridge NSDictionary *)keyAttributes objectForKey:(__bridge id)kSecAttrTokenID];
            self.secureEnclaveBacked = [tokenID isEqual:(__bridge id)kSecAttrTokenIDSecureEnclave];
            CFRelease(keyAttributes);
        }
        CFRelease(existing);
        // Retain an existing identity; never silently rotate a registered device key.
        return YES;
    }
    if (lookupError) { if (error) *error = lookupError; return NO; }
    NSError *enclaveError = nil;
    if ([self createKeyWithSecureEnclave:YES error:&enclaveError]) return YES;
    NSError *fallbackError = nil;
    if ([self createKeyWithSecureEnclave:NO error:&fallbackError]) return YES;
    if (error) *error = fallbackError ?: enclaveError ?: [NSError errorWithDomain:@"DYNextLicense" code:1
        userInfo:@{NSLocalizedDescriptionKey:@"无法创建本机授权密钥。"}];
    return NO;
}
- (NSData *)publicKeyData:(NSError **)error {
    if (![self prepareIdentity:error]) return nil;
    SecKeyRef privateKey = [self copyPrivateKey:error];
    if (!privateKey) return nil;
    SecKeyRef publicKey = SecKeyCopyPublicKey(privateKey);
    CFRelease(privateKey);
    if (!publicKey) {
        if (error) *error = [NSError errorWithDomain:@"DYNextLicense" code:2
            userInfo:@{NSLocalizedDescriptionKey:@"无法导出设备公钥。"}];
        return nil;
    }
    CFErrorRef cfError = NULL;
    CFDataRef data = SecKeyCopyExternalRepresentation(publicKey, &cfError);
    CFRelease(publicKey);
    if (!data) {
        if (error && cfError) *error = CFBridgingRelease(cfError);
        else if (cfError) CFRelease(cfError);
        return nil;
    }
    return CFBridgingRelease(data);
}
- (NSString *)publicKeyFingerprint:(NSError **)error {
    NSData *publicKey = [self publicKeyData:error];
    if (!publicKey) return nil;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(publicKey.bytes, (CC_LONG)publicKey.length, digest);
    NSMutableString *hex = [NSMutableString stringWithCapacity:sizeof(digest) * 2];
    for (NSUInteger i = 0; i < sizeof(digest); i++) [hex appendFormat:@"%02x", digest[i]];
    return hex;
}
- (NSData *)signChallenge:(NSData *)challenge error:(NSError **)error {
    if (challenge.length == 0 || challenge.length > 4096) {
        if (error) *error = [NSError errorWithDomain:@"DYNextLicense" code:3
            userInfo:@{NSLocalizedDescriptionKey:@"授权挑战为空或长度超限。"}];
        return nil;
    }
    if (![self prepareIdentity:error]) return nil;
    SecKeyRef privateKey = [self copyPrivateKey:error];
    if (!privateKey) return nil;
    CFErrorRef cfError = NULL;
    CFDataRef signature = SecKeyCreateSignature(privateKey,
        kSecKeyAlgorithmECDSASignatureMessageX962SHA256,
        (__bridge CFDataRef)challenge, &cfError);
    CFRelease(privateKey);
    if (!signature) {
        if (error && cfError) *error = CFBridgingRelease(cfError);
        else if (cfError) CFRelease(cfError);
        return nil;
    }
    return CFBridgingRelease(signature);
}
- (BOOL)isSecureEnclaveBacked { return self.secureEnclaveBacked; }
@end
