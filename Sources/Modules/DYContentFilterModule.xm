#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "../Core/DYConfiguration.h"

// Deliberately conservative: only explicit accessibility identifiers are used.
// No text scraping, network interception, or ad-request modification.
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
    if (![DYConfiguration boolForKey:@"com.luotong.dynext.enabled"]) return;

    if ([DYConfiguration boolForKey:@"com.luotong.dynext.filter.sponsored"] &&
        DYIdentifierContains(self, @[@"sponsored_card", @"advertisement_card", @"feed_ad_card", @"aweme_ad_card"])) {
        self.hidden = YES;
        return;
    }

    if ([DYConfiguration boolForKey:@"com.luotong.dynext.filter.commerce"] &&
        DYIdentifierContains(self, @[@"shopping_product_card", @"commerce_product_card", @"feed_shop_card"])) {
        self.hidden = YES;
        return;
    }
}
%end
