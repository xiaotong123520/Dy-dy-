#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// 批量清理安全计划器：先预览清单，用户二次确认后限速逐个执行。
/// 执行动作由集成层注入（宿主取消关注/移除粉丝入口），本模块不直接调平台接口。
@interface DYNextBatchClearPlanner : NSObject
@property (nonatomic, copy, readonly) NSArray<NSDictionary *> *previewItems; // {uid, nickname, reason}
@property (nonatomic, readonly) BOOL running;
- (instancetype)initWithItems:(NSArray<NSDictionary *> *)items;
/// 确认后执行：每项间隔 interval（下限 1s），单批上限 200，可随时 cancel。
- (void)executeInterval:(NSTimeInterval)interval
                 action:(void (^)(NSDictionary *item, void (^done)(BOOL ok)))action
               progress:(void (^)(NSInteger done, NSInteger total))progress
               finished:(void (^)(NSInteger succeeded, NSInteger failed, BOOL cancelled))finished;
- (void)cancel;
@end
NS_ASSUME_NONNULL_END
