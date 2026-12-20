#import "DYNCustomParser.h"
static NSString *const kEnabled = @"DYNext.Parse.Enabled";
static NSString *const kTemplate = @"DYNext.Parse.URLTemplate";
@implementation DYNCustomParser
+ (BOOL)isEnabled { return [[NSUserDefaults standardUserDefaults] boolForKey:kEnabled]; }
+ (NSString *)endpointTemplate {
    return [[NSUserDefaults standardUserDefaults] stringForKey:kTemplate]; }
+ (NSString *)scan:(id)obj {
    if ([obj isKindOfClass:[NSString class]]) {
        NSString *s = obj;
        if ([s hasPrefix:@"http"] &&
            ([s containsString:@".mp4"] || [s containsString:@".mov"] ||
             [s containsString:@".jpg"] || [s containsString:@".png"] ||
             [s containsString:@"video"] || [s containsString:@"play"]))
            return s;
        return nil;
    }
    if ([obj isKindOfClass:[NSDictionary class]])
        for (id v in [(NSDictionary *)obj allValues]) { NSString *r = [self scan:v]; if (r) return r; }
    if ([obj isKindOfClass:[NSArray class]])
        for (id v in (NSArray *)obj) { NSString *r = [self scan:v]; if (r) return r; }
    return nil;
}
+ (void)resolveShareURL:(NSString *)shareURL
                   done:(void (^)(NSURL *, NSError *))done {
    NSString *tpl = [self endpointTemplate];
    if (![self isEnabled] || !tpl.length) {
        done(nil, [NSError errorWithDomain:@"DYNext" code:2 userInfo:
            @{NSLocalizedDescriptionKey: @"自定义解析未开启或未填接口"}]); return;
    }
    NSString *enc = [shareURL stringByAddingPercentEncodingWithAllowedCharacters:
                     [NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString *full = [tpl stringByReplacingOccurrencesOfString:@"{url}" withString:enc ?: @""];
    NSURL *u = [NSURL URLWithString:full];
    if (!u) { done(nil, nil); return; }
    [[[NSURLSession sharedSession] dataTaskWithURL:u
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        if (err || !data) { done(nil, err); return; }
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSString *link = json ? [self scan:json] : nil;
        done(link ? [NSURL URLWithString:link] : nil, nil);
    }] resume];
}
@end
