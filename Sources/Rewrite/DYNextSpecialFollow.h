#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// 特别关注：本地名单存储。开播状态由集成层注入查询 block（宿主服务），
/// 本模块不持有 Cookie/Token、不直接请求平台接口。
@interface DYNextSpecialFollow : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) NSArray<NSDictionary *> *entries; // {uid, nickname}
- (void)addUID:(NSString *)uid nickname:(NSString *)nickname;
- (void)removeUID:(NSString *)uid;
/// 轮询：checker 返回 uid->是否开播；状态由关→开时回调 onLive。间隔下限 60s。
- (void)startPollingInterval:(NSTimeInterval)interval
                     checker:(void (^)(NSArray<NSString *> *uids,
                                       void (^done)(NSDictionary<NSString *, NSNumber *> *states)))checker
                      onLive:(void (^)(NSDictionary *entry))onLive;
- (void)stopPolling;
@end
NS_ASSUME_NONNULL_END
