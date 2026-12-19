// DYNext port stub: upstream transport relied on embedded web-request
// signing (a_bogus), which DYNext does not ship. Live analysis networking
// reports unavailable instead of forging signed requests.
#import "DY778LiveAnalysisTransport.h"
static NSError *DYNextLAError(void) {
    return [NSError errorWithDomain:@"DYNext" code:-1
        userInfo:@{NSLocalizedDescriptionKey: @"直播分析联网在 DYNext 中不可用"}];
}
@implementation DY778LAClient
- (instancetype)initForPublicAudience { return [super init]; }
- (void)get:(NSString *)route params:(NSDictionary *)params completion:(DY778LAReply)reply {
    if (reply) reply(nil, DYNextLAError());
}
- (void)cancel {}
@end
@implementation DY778LAPush
- (void)connectAudienceRoom:(NSString *)room {}
- (void)connectAudienceRoom:(NSString *)room anchor:(NSString *)anchor {}
- (void)connectRoom:(NSString *)room {}
- (void)close {}
@end
@implementation DY778LAPKMonitor
- (void)updateRooms:(NSArray<NSString *> *)rooms {}
- (void)refresh {}
- (void)stop {}
@end
