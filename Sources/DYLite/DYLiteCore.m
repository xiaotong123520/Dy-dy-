// DYLiteCore.m
// See DYLiteCore.h. ARC, Objective-C runtime only, no Substrate.

#import "DYLiteCore.h"
#import "DYLiteAuth.h"

NSString * const DYLiteSuiteName = @"com.luotong.dylite";
NSString * const DYLiteSettingsChangedNotification = @"DYLiteSettingsChangedNotification";

#pragma mark - Defaults

NSUserDefaults *DYLDefaults(void) {
    static NSUserDefaults *defaults = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        defaults = [[NSUserDefaults alloc] initWithSuiteName:DYLiteSuiteName];
        if (!defaults) {
            defaults = [NSUserDefaults standardUserDefaults];
        }
    });
    return defaults;
}

BOOL DYLBool(NSString *key, BOOL defaultValue) {
    if (key.length == 0) return defaultValue;
    id value = [DYLDefaults() objectForKey:key];
    if (!value) return defaultValue;
    if ([value respondsToSelector:@selector(boolValue)]) return [value boolValue];
    return defaultValue;
}

void DYLSetBool(NSString *key, BOOL value) {
    if (key.length == 0) return;
    [DYLDefaults() setBool:value forKey:key];
    [DYLDefaults() synchronize];
}

double DYLDouble(NSString *key, double defaultValue) {
    if (key.length == 0) return defaultValue;
    id value = [DYLDefaults() objectForKey:key];
    if (!value) return defaultValue;
    if ([value respondsToSelector:@selector(doubleValue)]) return [value doubleValue];
    return defaultValue;
}

void DYLSetDouble(NSString *key, double value) {
    if (key.length == 0) return;
    [DYLDefaults() setDouble:value forKey:key];
    [DYLDefaults() synchronize];
}

NSString * _Nullable DYLString(NSString *key) {
    if (key.length == 0) return nil;
    id value = [DYLDefaults() objectForKey:key];
    if ([value isKindOfClass:[NSString class]]) return value;
    if (value) return [value description];
    return nil;
}

void DYLSetString(NSString *key, NSString * _Nullable value) {
    if (key.length == 0) return;
    if (value) {
        [DYLDefaults() setObject:value forKey:key];
    } else {
        [DYLDefaults() removeObjectForKey:key];
    }
    [DYLDefaults() synchronize];
}

void DYLPostSettingsChanged(NSString * _Nullable key) {
    NSDictionary *userInfo = key ? @{ @"key": key } : nil;
    [[NSNotificationCenter defaultCenter] postNotificationName:DYLiteSettingsChangedNotification
                                                        object:nil
                                                      userInfo:userInfo];
}

#pragma mark - Runtime hook helper

static NSMutableDictionary<NSString *, NSValue *> *DYLHookRegistry(void) {
    static NSMutableDictionary<NSString *, NSValue *> *registry = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        registry = [NSMutableDictionary dictionary];
    });
    return registry;
}

BOOL DYLHook(Class cls, SEL sel, IMP replacement, IMP * _Nullable originalOut) {
    if (!cls || !sel || !replacement) return NO;

    NSMutableDictionary<NSString *, NSValue *> *registry = DYLHookRegistry();
    NSString *registryKey = [NSString stringWithFormat:@"%@/%@",
                             NSStringFromClass(cls), NSStringFromSelector(sel)];

    @synchronized (registry) {
        NSValue *existing = registry[registryKey];
        if (existing) {
            if (originalOut) *originalOut = (IMP)[existing pointerValue];
            return YES;
        }

        Method method = class_getInstanceMethod(cls, sel);
        if (!method) return NO;

        IMP original = method_getImplementation(method);
        if (!original) return NO;
        if (original == replacement) {
            registry[registryKey] = [NSValue valueWithPointer:(void *)original];
            if (originalOut) *originalOut = original;
            return YES;
        }

        const char *types = method_getTypeEncoding(method);
        // Inherited method: add an override on cls so the superclass keeps
        // its own implementation. Direct method: class_addMethod fails and
        // we swap the IMP in place.
        if (!class_addMethod(cls, sel, replacement, types ?: "v@:")) {
            method_setImplementation(method, replacement);
        }

        registry[registryKey] = [NSValue valueWithPointer:(void *)original];
        if (originalOut) *originalOut = original;
        return YES;
    }
}

#pragma mark - Feature installation gate

static NSMutableDictionary<NSString *, DYLFeatureInstaller> *DYLInstallers(void) {
    static NSMutableDictionary<NSString *, DYLFeatureInstaller> *installers = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        installers = [NSMutableDictionary dictionary];
    });
    return installers;
}

static BOOL DYLInstalledFlag = NO;

void DYLRegisterFeatureInstaller(NSString *name, DYLFeatureInstaller installer) {
    if (name.length == 0 || !installer) return;

    BOOL runNow = NO;
    @synchronized (DYLInstallers()) {
        DYLInstallers()[name] = [installer copy];
        runNow = DYLInstalledFlag;
    }
    // Registered after installation already happened (and therefore after
    // authorization): run it right away so late modules are not stranded.
    if (runNow && [DYLiteAuth isAuthorized]) {
        installer();
    }
}

void DYLInstallFeatures(void) {
    // Unauthorized: install nothing. The settings page stays reachable so
    // the user can follow the author and unlock from there.
    if (![DYLiteAuth isAuthorized]) return;

    NSArray<DYLFeatureInstaller> *toRun = nil;
    @synchronized (DYLInstallers()) {
        if (DYLInstalledFlag) return;
        // Mark before running so a re-entrant call from an installer
        // cannot run the set twice.
        DYLInstalledFlag = YES;
        toRun = [DYLInstallers() allValues];
    }
    for (DYLFeatureInstaller installer in toRun) {
        installer();
    }
}

BOOL DYLFeaturesInstalled(void) {
    @synchronized (DYLInstallers()) {
        return DYLInstalledFlag;
    }
}

id _Nullable DYLGet(id _Nullable obj, NSString *key) {
    if (!obj || !key.length) return nil;
    @try { return [obj valueForKey:key]; } @catch (__unused NSException *e) { return nil; }
}
UIViewController * _Nullable DYLTopVC(void) {
    UIWindow *win = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) if (w.isKeyWindow) win = w;
    }
    if (!win) win = UIApplication.sharedApplication.windows.firstObject;
    UIViewController *vc = win.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    if ([vc isKindOfClass:UINavigationController.class]) vc = ((UINavigationController *)vc).visibleViewController ?: vc;
    if ([vc isKindOfClass:UITabBarController.class]) vc = ((UITabBarController *)vc).selectedViewController ?: vc;
    return vc;
}
void DYLToast(NSString *message) {
    if (!message.length) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *vc = DYLTopVC(); if (!vc) return;
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"DYLite" message:message preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
        [vc presentViewController:a animated:YES completion:nil];
    });
}
