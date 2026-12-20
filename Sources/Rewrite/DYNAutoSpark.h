// DYNext clean-room rewrite (batch B). Own implementation.
#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// Host send abstraction. Integration layer provides a block that sends
/// a text message to a conversation via the host IM service.
typedef void (^DYNSparkSendBlock)(NSString *targetUID, NSString *text,
                                  void (^done)(BOOL ok));
/// Auto streak ("spark") keeper. DEFAULT OFF: runs only after the user
/// explicitly enables it and fills the target list in settings.
@interface DYNAutoSpark : NSObject
@property (nonatomic, copy, nullable) DYNSparkSendBlock sendBlock;
+ (instancetype)shared;
+ (BOOL)isEnabled;                 // DYNext.AutoSpark.Enabled, default NO
- (void)startIfEnabled;            // call on app foreground
- (void)stop;
- (NSArray<NSString *> *)targets;  // user-configured UIDs
- (NSString *)messageText;
- (BOOL)isWithinTimeWindow:(NSDate *)date;
- (void)runOnce;                   // one pass, daily-deduped per target
@end
NS_ASSUME_NONNULL_END
