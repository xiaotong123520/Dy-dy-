#import "DYSkinPreset.h"
#import "DYRewriteHook.h"
#import "DYConfiguration.h"
static NSString * const kSuite = @"com.luotong.dynext";
static NSUserDefaults *Prefs(void){ return [[NSUserDefaults alloc] initWithSuiteName:kSuite]; }
static IMP origCommentLayout; static IMP origCellLayout;
static void ApplyWallpaper(UIView *v){
    if (![DYConfiguration boolForKey:@"com.luotong.dynext.skin.wallpaper.comment.enabled"]) return;
    if ([v viewWithTag:0xD17E]) return;
    NSString *path = [DYConfiguration stringForKey:@"com.luotong.dynext.skin.wallpaper.comment.path"];
    UIImage *img = path ? [UIImage imageWithContentsOfFile:path] : nil;
    if (!img) return;
    UIImageView *iv = [[UIImageView alloc] initWithImage:img];
    iv.tag = 0xD17E; iv.contentMode = UIViewContentModeScaleAspectFill; iv.clipsToBounds = YES;
    iv.frame = v.bounds; iv.autoresizingMask = UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    double blur = [Prefs() doubleForKey:@"com.luotong.dynext.skin.wallpaper.comment.blur"];
    if (blur > 0.01) {
        UIVisualEffectView *fx = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial]];
        fx.frame = iv.bounds; fx.autoresizingMask = iv.autoresizingMask; fx.alpha = MIN(1.0, blur);
        [iv addSubview:fx];
    }
    [v insertSubview:iv atIndex:0];
}
static void CommentLayout(id self, SEL _cmd){
    ((void(*)(id,SEL))origCommentLayout)(self,_cmd);
    if ([self isKindOfClass:UIViewController.class]) ApplyWallpaper([(UIViewController*)self view]);
}
static void CellLayout(id self, SEL _cmd){
    ((void(*)(id,SEL))origCellLayout)(self,_cmd);
    if (![DYConfiguration boolForKey:@"com.luotong.dynext.skin.glass.card.enabled"]) return;
    UIView *cell = self; if (![cell isKindOfClass:UIView.class]) return;
    if ([cell viewWithTag:0xD17F]) return;
    UIVisualEffectView *fx = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial]];
    fx.tag = 0xD17F; fx.frame = CGRectInset(cell.bounds, 8, 4);
    fx.autoresizingMask = UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    fx.layer.cornerRadius = 14; fx.clipsToBounds = YES;
    double a = [Prefs() doubleForKey:@"com.luotong.dynext.skin.glass.card.alpha"];
    fx.alpha = a > 0.01 ? MIN(1.0,a) : 0.85;
    [cell insertSubview:fx atIndex:0];
}
@implementation DYSkinPreset
+ (NSArray<NSString *> *)whitelistedKeys {
    return @[@"com.luotong.dynext.theme.accent",
             @"com.luotong.dynext.skin.wallpaper.comment.blur",
             @"com.luotong.dynext.skin.glass.card.alpha",
             @"com.luotong.dynext.skin.glass.card.enabled",
             @"com.luotong.dynext.appearance.enabled",
             @"com.luotong.dynext.material.navigation",
             @"com.luotong.dynext.material.tabbar"];
}
+ (NSString *)exportShareCodeToPasteboard {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    for (NSString *k in [self whitelistedKeys]) { id v=[Prefs() objectForKey:k]; if (v) d[k]=v; }
    NSData *json = [NSJSONSerialization dataWithJSONObject:d options:0 error:nil];
    if (!json) return nil;
    NSString *code = [@"DYNEXT-SKIN1:" stringByAppendingString:[json base64EncodedStringWithOptions:0]];
    [UIPasteboard generalPasteboard].string = code;
    return code;
}
+ (NSInteger)importShareCode:(NSString *)code {
    if (![code hasPrefix:@"DYNEXT-SKIN1:"]) return -1;
    NSData *json = [[NSData alloc] initWithBase64EncodedString:[code substringFromIndex:13] options:0];
    id obj = json ? [NSJSONSerialization JSONObjectWithData:json options:0 error:nil] : nil;
    if (![obj isKindOfClass:NSDictionary.class]) return -1;
    NSInteger n = 0;
    for (NSString *k in [self whitelistedKeys]) {
        id v = obj[k];
        if ([v isKindOfClass:NSString.class] || [v isKindOfClass:NSNumber.class]) { [Prefs() setObject:v forKey:k]; n++; }
    }
    return n;
}
+ (void)install {
    static dispatch_once_t once; dispatch_once(&once, ^{
        Class c = [DYRewriteHook classNamed:@"AWECommentContainerViewController"]
               ?: [DYRewriteHook classNamed:@"_TtC33AWECommentPanelContainerSwiftImpl35CommentContainerInnerViewController"];
        if (c) origCommentLayout = [DYRewriteHook replaceInstanceMethodOnClass:c selector:@selector(viewDidLayoutSubviews) withIMP:(IMP)CommentLayout types:"v@:"];
        Class cell = [DYRewriteHook classNamed:@"AWECommentCell"] ?: UITableViewCell.class;
        // Only hook generic cell when glass enabled at install time to avoid broad impact.
        if ([DYConfiguration boolForKey:@"com.luotong.dynext.skin.glass.card.enabled"])
            origCellLayout = [DYRewriteHook replaceInstanceMethodOnClass:cell selector:@selector(layoutSubviews) withIMP:(IMP)CellLayout types:"v@:"];
    });
}
@end
