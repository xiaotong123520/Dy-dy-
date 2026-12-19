#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// Per-installation identity for device-bound DYNext licensing.
@interface DYDeviceIdentity : NSObject
+ (instancetype)shared;
- (BOOL)prepareIdentity:(NSError * _Nullable * _Nullable)error;
/// ANSI X9.63 uncompressed P-256 public key bytes.
- (nullable NSData *)publicKeyData:(NSError * _Nullable * _Nullable)error;
/// SHA-256 fingerprint of the public key, not an Apple UDID or hardware serial.
- (nullable NSString *)publicKeyFingerprint:(NSError * _Nullable * _Nullable)error;
/// Signs a server-issued, single-use challenge. Private key material is never exported.
- (nullable NSData *)signChallenge:(NSData *)challenge error:(NSError * _Nullable * _Nullable)error;
- (BOOL)isSecureEnclaveBacked;
@end
NS_ASSUME_NONNULL_END
