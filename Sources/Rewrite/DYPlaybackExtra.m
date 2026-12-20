#import "DYPlaybackExtra.h"
#import "DYRewriteHook.h"
#import "DYConfiguration.h"
static IMP origSearchAppear, origStatusHidden;
static BOOL NameMatches(NSString *n, NSArray<NSString*>*keys){
    for (NSString *k in keys) if ([n rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    return NO;
}
static void CleanSearch(UIView *v, int depth){
    if (!v || depth > 8) return;
    NSString *n = NSStringFromClass(v.class);
    if (NameMatches(n, @[@"SearchHistory",@"SearchGuess",@"RankList",@"SearchVoice",@"HotSearch"]))
        v.hidden = YES;
    for (UIView *s in v.subviews) CleanSearch(s, depth+1);
}
static void SearchAppear(id self, SEL _cmd, BOOL animated){
    ((void(*)(id,SEL,BOOL))origSearchAppear)(self,_cmd,animated);
    if ([DYConfiguration boolForKey:@"com.luotong.dynext.playback.search.clean"] &&
        [self isKindOfClass:UIViewController.class])
        CleanSearch([(UIViewController*)self view], 0);
}
static BOOL StatusHidden(id self, SEL _cmd){
    if ([DYConfiguration boolForKey:@"com.luotong.dynext.playback.statusbar.hide"]) return YES;
    return origStatusHidden ? ((BOOL(*)(id,SEL))origStatusHidden)(self,_cmd) : NO;
}
@implementation DYPlaybackExtra
+ (void)install {
    static dispatch_once_t once; dispatch_once(&once, ^{
        for (NSString *name in @[@"AWESearchViewController",@"AWEHotSearchViewController"]) {
            Class c = [DYRewriteHook classNamed:name];
            if (c && !origSearchAppear)
                origSearchAppear = [DYRewriteHook replaceInstanceMethodOnClass:c selector:@selector(viewDidAppear:) withIMP:(IMP)SearchAppear types:"v@:B"];
        }
        Class vc = UIViewController.class;
        origStatusHidden = [DYRewriteHook replaceInstanceMethodOnClass:vc selector:@selector(prefersStatusBarHidden) withIMP:(IMP)StatusHidden types:"B@:"];
    });
}
@end
