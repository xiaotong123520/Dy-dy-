#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "../Core/DYConfiguration.h"

// Conservative local presentation filter. It only checks explicit accessibility
// identifiers and never inspects text, network requests, or account data.
static const void *DYOriginalHiddenKey = &DYOriginalHiddenKey;
static const void *DYHiddenByDYNextKey = &DYHiddenByDYNextKey;

static BOOL DYIdentifierContains(UIView *view, NSArray<NSString *> *tokens) {
    NSString *identifier = view.accessibilityIdentifier.lowercaseString;
    if (![identifier isKindOfClass:NSString.class] || identifier.length == 0) return NO;
    for (NSString *token in tokens) {
        if ([identifier containsString:token]) return YES;
    }
    return NO;
}

%hook UIView
- (void)layoutSubviews {
    %orig;

    BOOL enabled = [DYConfiguration boolForKey:@"com.luotong.dynext.enabled"];
    BOOL sponsored = enabled &&
        [DYConfiguration boolForKey:@"com.luotong.dynext.filter.sponsored"] &&
        DYIdentifierContains(self, @[@"sponsored_card", @"advertisement_card", @"feed_ad_card", @"aweme_ad_card"]);
    BOOL commerce = enabled &&
        [DYConfiguration boolForKey:@"com.luotong.dynext.filter.commerce"] &&
        DYIdentifierContains(self, @[@"shopping_product_card", @"commerce_product_card", @"feed_shop_card"]);
    BOOL shouldHide = sponsored || commerce;

    BOOL managed = [objc_getAssociatedObject(self, DYHiddenByDYNextKey) boolValue];
    if (shouldHide) {
        if (!managed) {
            objc_setAssociatedObject(self, DYOriginalHiddenKey, @(self.hidden), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(self, DYHiddenByDYNextKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        self.hidden = YES;
    } else if (managed) {
        BOOL originalHidden = [objc_getAssociatedObject(self, DYOriginalHiddenKey) boolValue];
        self.hidden = originalHidden;
        objc_setAssociatedObject(self, DYOriginalHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(self, DYHiddenByDYNextKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
%end
