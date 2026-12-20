#import <Foundation/Foundation.h>
#import <objc/runtime.h>
NS_ASSUME_NONNULL_BEGIN
/// Clean-room runtime hook helper (own implementation).
@interface DYRewriteHook : NSObject
/// Replace instance method; block receives (id self, IMP original, SEL cmd, ...) via trampoline is
/// complex, so callers use the typed variant below. Returns original IMP or NULL.
+ (IMP _Nullable)replaceInstanceMethodOnClass:(Class)cls selector:(SEL)sel withIMP:(IMP)imp types:(const char *)types;
+ (Class _Nullable)classNamed:(NSString *)name;
@end
NS_ASSUME_NONNULL_END
