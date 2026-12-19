#import <UIKit/UIKit.h>
#import "../Core/DYConfiguration.h"

// Native UIKit appearance layer. This intentionally styles only public UIKit
// containers; app-private view classes are not guessed or blindly hooked.
static UIColor *DYAppearanceAccent(void) {
    NSString *hex = [DYConfiguration stringForKey:@"com.luotong.dynext.theme.accent"] ?: @"5B7CFA";
    hex = [[hex stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (hex.length != 6) return UIColor.systemBlueColor;
    unsigned int rgb = 0;
    NSScanner *scanner = [NSScanner scannerWithString:hex];
    if (![scanner scanHexInt:&rgb] || !scanner.isAtEnd) return UIColor.systemBlueColor;
    return [UIColor colorWithRed:((rgb >> 16) & 255)/255.0 green:((rgb >> 8) & 255)/255.0 blue:(rgb & 255)/255.0 alpha:1.0];
}

static BOOL DYAppearanceEnabled(void) {
    return [DYConfiguration boolForKey:@"com.luotong.dynext.enabled"] &&
           [DYConfiguration boolForKey:@"com.luotong.dynext.appearance.enabled"];
}

%hook UINavigationBar
- (void)layoutSubviews {
    %orig;
    if (!DYAppearanceEnabled()) return;
    UIColor *accent = DYAppearanceAccent();
    self.tintColor = accent;
    if (@available(iOS 13.0, *)) {
        UINavigationBarAppearance *appearance = self.standardAppearance;
        if ([DYConfiguration boolForKey:@"com.luotong.dynext.material.navigation"]) {
            appearance.backgroundEffect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
            appearance.backgroundColor = UIColor.clearColor;
            appearance.shadowColor = UIColor.clearColor;
        } else {
            appearance.backgroundEffect = nil;
            appearance.backgroundColor = UIColor.secondarySystemBackgroundColor;
        }
        self.standardAppearance = appearance;
        self.scrollEdgeAppearance = appearance;
        self.compactAppearance = appearance;
    }
}
%end

%hook UITabBar
- (void)layoutSubviews {
    %orig;
    if (!DYAppearanceEnabled()) return;
    self.tintColor = DYAppearanceAccent();
    if (@available(iOS 13.0, *)) {
        UITabBarAppearance *appearance = self.standardAppearance;
        if ([DYConfiguration boolForKey:@"com.luotong.dynext.material.tabbar"]) {
            appearance.backgroundEffect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
            appearance.backgroundColor = UIColor.clearColor;
            appearance.shadowColor = UIColor.clearColor;
        } else {
            appearance.backgroundEffect = nil;
            appearance.backgroundColor = UIColor.secondarySystemBackgroundColor;
        }
        self.standardAppearance = appearance;
        if (@available(iOS 15.0, *)) {
            self.scrollEdgeAppearance = appearance;
        }
    }
}
%end
