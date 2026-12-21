// Merged build: web signature client removed. Fans features fall back to
// host-native paths only; no signature generation, no cookie reuse.
#import "DY778FansWeb.h"
BOOL DY778FansWebConnected(void) { return NO; }
@implementation DY778FansWebClient
- (void)get:(NSString *)route params:(NSDictionary *)params completion:(DY778FansWebReply)completion {
    (void)route; (void)params;
    if (completion) completion(nil, [NSError errorWithDomain:@"DYLiteMerged" code:1 userInfo:@{NSLocalizedDescriptionKey: @"web signature client removed in merged build"}]);
}
- (void)cancel {}
@end
// Signature generation removed in merged build; live-analysis web requests
// fail honestly with "请求签名暂不可用" instead of forging a_bogus.
NSString *DY778WebQuerySignature(NSString *query, NSString *userAgent) {
    (void)query; (void)userAgent; return nil;
}
