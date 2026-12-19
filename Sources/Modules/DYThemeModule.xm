#import "DYThemeModule.h"
#import "../Core/DYConfiguration.h"
#import <UIKit/UIKit.h>

static UIColor *DYColorFromHex(NSString *hex) {
    NSString *value = [[hex stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (value.length != 6) return nil;
    unsigned int rgb = 0;
    NSScanner *scanner = [NSScanner scannerWithString:value];
    if (![scanner scanHexInt:&rgb] || !scanner.isAtEnd) return nil;
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0 alpha:1.0];
}

@implementation DYThemeModule
+ (void)applyToViewController:(UIViewController *)controller {
    if (!controller ||
        ![DYConfiguration boolForKey:@"com.luotong.dynext.enabled"] ||
        ![DYConfiguration boolForKey:@"com.luotong.dynext.theme.enabled"]) return;
    NSString *hex = [DYConfiguration stringForKey:@"com.luotong.dynext.theme.accent"] ?: @"5B7CFA";
    UIColor *color = DYColorFromHex(hex);
    if (color) controller.view.tintColor = color;
}
@end

%hook UIViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    [DYThemeModule applyToViewController:self];
}
%end
