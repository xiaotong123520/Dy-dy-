// DYLiteCore.h
// DYLite core: configuration storage + Objective-C runtime hook helper.
//
// Build notes:
//   * ARC required.
//   * No Substrate / ElleKit / fishhook. Method replacement is done purely
//     with the Objective-C runtime (class_addMethod / method_setImplementation).
//   * No private frameworks are linked; host classes are reached only through
//     NSClassFromString + KVC / NSInvocation from the auth and entry modules.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

NS_ASSUME_NONNULL_BEGIN

/// App-group style suite that holds every DYLite preference.
extern NSString * const DYLiteSuiteName; // @"com.luotong.dylite"

/// Posted (on the posting thread) whenever a setting is changed from the UI.
/// userInfo: @{ @"key": <changed key> } when the key is known.
extern NSString * const DYLiteSettingsChangedNotification;

/// Shared defaults backed by DYLiteSuiteName. Falls back to standard defaults
/// if the suite cannot be created, so callers never receive nil.
NSUserDefaults *DYLDefaults(void);

#pragma mark - Typed configuration accessors

/// Returns the stored BOOL for key, or defaultValue when nothing is stored.
#ifdef __cplusplus
extern "C" BOOL DYLBool(NSString *key, BOOL defaultValue);
#else
BOOL DYLBool(NSString *key, BOOL defaultValue);
#endif
#ifdef __cplusplus
extern "C" void DYLSetBool(NSString *key, BOOL value);
#else
void DYLSetBool(NSString *key, BOOL value);
#endif

/// Returns the stored double for key, or defaultValue when nothing is stored.
#ifdef __cplusplus
extern "C" double DYLDouble(NSString *key, double defaultValue);
#else
double DYLDouble(NSString *key, double defaultValue);
#endif
#ifdef __cplusplus
extern "C" void DYLSetDouble(NSString *key, double value);
#else
void DYLSetDouble(NSString *key, double value);
#endif

/// Returns the stored string for key, or nil when nothing is stored.
NSString * _Nullable DYLString(NSString *key);
/// Passing nil removes the stored value.
#ifdef __cplusplus
extern "C" void DYLSetString(NSString *key, NSString * _Nullable value);
#else
void DYLSetString(NSString *key, NSString * _Nullable value);
#endif

/// Broadcasts DYLiteSettingsChangedNotification for key (key may be nil).
#ifdef __cplusplus
extern "C" void DYLPostSettingsChanged(NSString * _Nullable key);
#else
void DYLPostSettingsChanged(NSString * _Nullable key);
#endif

#pragma mark - Runtime hook helper

/// Replaces the instance method `sel` on `cls` with `replacement` using only
/// the Objective-C runtime.
///
/// - If the method is inherited, an override is added to `cls` itself
///   (class_addMethod) so the superclass implementation is left untouched.
/// - If the method is defined directly on `cls`, its IMP is swapped
///   (method_setImplementation).
/// - The previous IMP is written to `originalOut` (when non-NULL) so the
///   replacement can call through to it.
/// - Hooking the same class/selector twice is a no-op that returns the
///   original IMP captured the first time, which keeps repeated install
///   attempts (e.g. on app-launch retry) safe.
///
/// Returns NO without changing anything when cls/sel/replacement is missing
/// or the class does not implement the selector.
#ifdef __cplusplus
extern "C" BOOL DYLHook(Class cls, SEL sel, IMP replacement, IMP * _Nullable originalOut);
#else
BOOL DYLHook(Class cls, SEL sel, IMP replacement, IMP * _Nullable originalOut);
#endif

#pragma mark - Feature installation gate

/// A feature module registers one installer block. Installers run at most
/// once, and only after authorization succeeds; while unauthorized nothing
/// is installed, although the settings UI remains reachable.
typedef void (^DYLFeatureInstaller)(void);

/// Registers (or replaces, before installation) a named feature installer.
/// If features are already installed and the user is authorized, the
/// installer runs immediately.
#ifdef __cplusplus
extern "C" void DYLRegisterFeatureInstaller(NSString *name, DYLFeatureInstaller installer);
#else
void DYLRegisterFeatureInstaller(NSString *name, DYLFeatureInstaller installer);
#endif

/// Runs every registered installer once if authorized; otherwise does
/// nothing and may be called again after a later successful auth check.
#ifdef __cplusplus
extern "C" void DYLInstallFeatures(void);
#else
void DYLInstallFeatures(void);
#endif

/// YES after DYLInstallFeatures has actually run the installers.
#ifdef __cplusplus
extern "C" BOOL DYLFeaturesInstalled(void);
#else
BOOL DYLFeaturesInstalled(void);
#endif

id _Nullable DYLGet(id _Nullable obj, NSString *key);
UIViewController * _Nullable DYLTopVC(void);
#ifdef __cplusplus
extern "C" void DYLToast(NSString *message);
#else
void DYLToast(NSString *message);
#endif
NS_ASSUME_NONNULL_END
