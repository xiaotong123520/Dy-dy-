#import "DYCommentExtra.h"
#import "DYRewriteHook.h"
#import "DYConfiguration.h"
@implementation DYCommentExtra
+ (NSString *)exactTimeStringForTimestamp:(NSTimeInterval)ts {
    NSDateFormatter *f = [NSDateFormatter new];
    f.dateFormat = @"yyyy-MM-dd HH:mm:ss"; f.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    return [f stringFromDate:[NSDate dateWithTimeIntervalSince1970:ts]];
}
+ (NSString *)stripAuthorPrefix:(NSString *)text {
    if (!text.length) return text ?: @"";
    NSRange r = [text rangeOfString:@"："];
    if (r.location != NSNotFound && r.location < 24) return [text substringFromIndex:r.location+1];
    r = [text rangeOfString:@": "];
    if (r.location != NSNotFound && r.location < 24) return [text substringFromIndex:r.location+2];
    return text;
}
+ (NSURL *)voiceDir {
    NSURL *docs = [[NSFileManager defaultManager] URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *dir = [docs URLByAppendingPathComponent:@"DYNextVoiceComments" isDirectory:YES];
    [[NSFileManager defaultManager] createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}
+ (NSArray<NSURL *> *)savedVoiceFiles {
    return [[NSFileManager defaultManager] contentsOfDirectoryAtURL:[self voiceDir]
        includingPropertiesForKeys:nil options:0 error:nil] ?: @[];
}
+ (BOOL)saveVoiceData:(NSData *)data suggestedName:(NSString *)name {
    if (!data.length) return NO;
    NSString *safe = [[name componentsSeparatedByCharactersInSet:
        [NSCharacterSet characterSetWithCharactersInString:@"/\\:"]] componentsJoinedByString:@"_"];
    if (!safe.length) safe = [NSString stringWithFormat:@"voice-%lld.m4a",(long long)[NSDate date].timeIntervalSince1970];
    return [data writeToURL:[[self voiceDir] URLByAppendingPathComponent:safe] atomically:YES];
}
+ (void)install {
    static dispatch_once_t once; dispatch_once(&once, ^{
        // Double-tap open comment: attach recognizer when play interaction VC appears.
        Class c = [DYRewriteHook classNamed:@"AWEPlayInteractionViewController"];
        if (!c) return;
        static IMP origAppear;
        origAppear = [DYRewriteHook replaceInstanceMethodOnClass:c selector:@selector(viewDidAppear:)
            withIMP:imp_implementationWithBlock(^(id self_, BOOL animated){
                ((void(*)(id,SEL,BOOL))origAppear)(self_, @selector(viewDidAppear:), animated);
                if (![DYConfiguration boolForKey:@"com.luotong.dynext.comment.doubleTapOpen"]) return;
                UIView *v = [(UIViewController*)self_ view];
                for (UIGestureRecognizer *g in v.gestureRecognizers)
                    if ([g isKindOfClass:UITapGestureRecognizer.class] && [(UITapGestureRecognizer*)g numberOfTapsRequired]==2) return;
                UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self_ action:@selector(dynext_openComment)];
                tap.numberOfTapsRequired = 2; [v addGestureRecognizer:tap];
            }) types:"v@:B"];
        // Best-effort opener: try common selectors, no-op if absent.
        class_addMethod(c, @selector(dynext_openComment), imp_implementationWithBlock(^(id self_){
            for (NSString *s in @[@"openCommentPanel",@"showCommentView",@"didTapCommentButton:"]) {
                SEL sel = NSSelectorFromString(s);
                if ([self_ respondsToSelector:sel]) {
                    if ([s hasSuffix:@":"]) ((void(*)(id,SEL,id))[self_ methodForSelector:sel])(self_, sel, nil);
                    else ((void(*)(id,SEL))[self_ methodForSelector:sel])(self_, sel);
                    return;
                }
            }
        }), "v@:");
    });
}
@end
