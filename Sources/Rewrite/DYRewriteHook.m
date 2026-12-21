#import "DYRewriteHook.h"
@implementation DYRewriteHook
+ (Class)classNamed:(NSString *)name { return NSClassFromString(name); }
+ (IMP)replaceInstanceMethodOnClass:(Class)cls selector:(SEL)sel withIMP:(IMP)imp types:(const char *)types {
    if (!cls || !sel || !imp) return NULL;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NULL;
    IMP orig = method_getImplementation(m);
    const char *t = types ?: method_getTypeEncoding(m);
    if (class_addMethod(cls, sel, imp, t)) return orig; // was inherited
    method_setImplementation(m, imp);
    return orig;
}
@end
