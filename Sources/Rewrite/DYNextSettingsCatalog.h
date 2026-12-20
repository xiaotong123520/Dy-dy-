#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
extern NSNotificationName const DYNextConfigDidChangeNotification;
@interface DYNextSettingsRow : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy, nullable) NSString *subtitle;
@property (nonatomic, copy, nullable) NSString *configKey;      // 开关行
@property (nonatomic, copy, nullable) NSString *targetClassName; // 跳转行
+ (instancetype)rowWithTitle:(NSString *)title subtitle:(nullable NSString *)subtitle
                   configKey:(nullable NSString *)key target:(nullable NSString *)cls;
@end
@interface DYNextSettingsSection : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSArray<DYNextSettingsRow *> *rows;
+ (instancetype)sectionWithTitle:(NSString *)title rows:(NSArray<DYNextSettingsRow *> *)rows;
@end
@interface DYNextSettingsCatalog : NSObject
+ (NSArray<DYNextSettingsSection *> *)allSections;
+ (NSUserDefaults *)defaults;
+ (BOOL)boolForKey:(NSString *)key;
+ (void)setBool:(BOOL)value forKey:(NSString *)key;
@end
NS_ASSUME_NONNULL_END
