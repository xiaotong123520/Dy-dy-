// DYNext port stub: upstream implementation relied on embedded web-request
// signing (a_bogus), which DYNext does not ship. Fans web queries report
// unavailable instead of forging signed requests.
#import "DY778FansWeb.h"
BOOL DY778FansWebConnected(void) { return NO; }
@implementation DY778FansWebClient
- (void)get:(NSString *)route params:(NSDictionary *)params completion:(DY778FansWebReply)completion {
    if (completion) completion(nil, [NSError errorWithDomain:@"DYNext" code:-1
        userInfo:@{NSLocalizedDescriptionKey: @"粉丝 Web 查询在 DYNext 中不可用"}]);
}
- (void)cancel {}
@end
