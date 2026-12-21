#import "DYNRecallArchive.h"
static NSString *const kStoreKey = @"DYNext.RecallArchive.v1";
static const NSUInteger kMaxEntries = 500;
@implementation DYNRecallArchive
+ (instancetype)shared { static DYNRecallArchive *s; static dispatch_once_t t;
    dispatch_once(&t, ^{ s = [self new]; }); return s; }
- (NSMutableArray *)load {
    NSArray *a = [[NSUserDefaults standardUserDefaults] arrayForKey:kStoreKey];
    return a ? [a mutableCopy] : [NSMutableArray array];
}
- (void)archiveMessageID:(NSString *)mid conversationID:(NSString *)cid
              senderName:(NSString *)name text:(NSString *)text {
    if (!mid.length || !cid.length) return;
    NSMutableArray *all = [self load];
    for (NSDictionary *e in all) if ([e[@"id"] isEqualToString:mid]) return;
    [all insertObject:@{@"id":mid, @"cid":cid, @"name":name ?: @"",
                        @"text":text ?: @"", @"ts":@([[NSDate date] timeIntervalSince1970])}
              atIndex:0];
    while (all.count > kMaxEntries) [all removeLastObject];
    [[NSUserDefaults standardUserDefaults] setObject:all forKey:kStoreKey];
}
- (NSArray<NSDictionary *> *)entriesForConversation:(NSString *)cid {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *e in [self load]) if ([e[@"cid"] isEqualToString:cid]) [out addObject:e];
    return out;
}
- (void)clearAll { [[NSUserDefaults standardUserDefaults] removeObjectForKey:kStoreKey]; }
@end
