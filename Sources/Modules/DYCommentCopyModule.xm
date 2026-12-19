#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "../Core/DYConfiguration.h"

// Optional compatibility hook. The target class is resolved dynamically so
// unsupported Douyin builds simply leave this module inactive.
@interface DYNextCommentCopyElement : NSObject
- (void)elementTapped;
@end

static id DYSafeValue(id object, NSString *key) {
    if (!object || ![object respondsToSelector:NSSelectorFromString(key)]) return nil;
    @try { return [object valueForKey:key]; }
    @catch (__unused NSException *exception) { return nil; }
}

static NSString *DYSelectedCommentAuthor(id element) {
    id context = DYSafeValue(element, @"commentPageContext");
    id params = DYSafeValue(context, @"params");
    id comment = DYSafeValue(params, @"selectdComment");
    id author = DYSafeValue(comment, @"author");
    id nickname = DYSafeValue(author, @"nickname");
    return [nickname isKindOfClass:NSString.class] && [nickname length] ? nickname : nil;
}

static void DYRemoveAuthorPrefix(NSString *nickname, NSInteger previousChangeCount) {
    UIPasteboard *pasteboard = UIPasteboard.generalPasteboard;
    if (pasteboard.changeCount == previousChangeCount || ![pasteboard.string isKindOfClass:NSString.class]) return;
    NSString *prefix = [@"@" stringByAppendingString:nickname];
    if (![pasteboard.string hasPrefix:prefix]) return;
    NSString *tail = [pasteboard.string substringFromIndex:prefix.length];
    NSRange separator = [tail rangeOfString:@"^\\s*[:：]\\s*" options:NSRegularExpressionSearch];
    if (separator.location == NSNotFound) return;
    NSString *body = [tail substringFromIndex:NSMaxRange(separator)];
    if (body.length) pasteboard.string = body;
}

%hook DYNextCommentCopyElement
- (void)elementTapped {
    if (![DYConfiguration boolForKey:@"com.luotong.dynext.comment.copyClean"]) {
        %orig;
        return;
    }
    NSString *nickname = DYSelectedCommentAuthor(self);
    if (!nickname) { %orig; return; }
    NSInteger before = UIPasteboard.generalPasteboard.changeCount;
    %orig;
    dispatch_async(dispatch_get_main_queue(), ^{
        DYRemoveAuthorPrefix(nickname, before);
    });
}
%end

%ctor {
    @autoreleasepool {
        Class target = NSClassFromString(@"AWECommentLongPressPanelSwiftImpl.CommentLongPressPanelCopyElement");
        if (target && class_getInstanceMethod(target, @selector(elementTapped))) {
            %init(DYNextCommentCopyElement = target);
        }
    }
}
