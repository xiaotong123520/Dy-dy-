#import "DYNextBatchClearPlanner.h"
@interface DYNextBatchClearPlanner ()
@property (nonatomic, copy, readwrite) NSArray<NSDictionary *> *previewItems;
@property (nonatomic, readwrite) BOOL running;
@property (nonatomic) BOOL cancelled;
@end
@implementation DYNextBatchClearPlanner
- (instancetype)initWithItems:(NSArray<NSDictionary *> *)items {
    if (self = [super init]) {
        // 去重（按 uid）+ 单批上限
        NSMutableSet *seen = [NSMutableSet set];
        NSMutableArray *uniq = [NSMutableArray array];
        for (NSDictionary *it in items) {
            NSString *uid = it[@"uid"];
            if (!uid.length || [seen containsObject:uid]) continue;
            [seen addObject:uid]; [uniq addObject:it];
            if (uniq.count >= 200) break;
        }
        _previewItems = [uniq copy];
    }
    return self;
}
- (void)cancel { self.cancelled = YES; }
- (void)executeInterval:(NSTimeInterval)interval action:(id)action
               progress:(void (^)(NSInteger, NSInteger))progress
               finished:(void (^)(NSInteger, NSInteger, BOOL))finished {
    if (self.running || !action) return;
    self.running = YES; self.cancelled = NO;
    NSArray *items = self.previewItems;
    NSTimeInterval gap = MAX(interval, 1.0);
    __block NSInteger idx = 0, ok = 0, fail = 0;
    __weak typeof(self) weak = self;
    __block void (^step)(void);
    step = ^{
        if (weak.cancelled || idx >= (NSInteger)items.count) {
            weak.running = NO;
            if (finished) finished(ok, fail, weak.cancelled);
            return;
        }
        NSDictionary *item = items[idx];
        ((void (^)(NSDictionary *, void (^)(BOOL)))action)(item, ^(BOOL success) {
            success ? ok++ : fail++;
            idx++;
            if (progress) progress(idx, items.count);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(gap * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), step);
        });
    };
    step();
}
@end
