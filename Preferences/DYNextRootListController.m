#import <Preferences/PSListController.h>
#import <UIKit/UIKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "../Sources/Core/DYLicenseManager.h"

@interface DYNextRootListController : PSListController <UIDocumentPickerDelegate>
@end

@implementation DYNextRootListController
- (NSArray *)specifiers {
    if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    return _specifiers;
}

- (NSDictionary<NSString *, id> *)exportableSettings {
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:@"com.luotong.dynext"];
    NSArray<NSString *> *keys = @[
        @"com.luotong.dynext.enabled",
        @"com.luotong.dynext.theme.enabled",
        @"com.luotong.dynext.theme.accent",
        @"com.luotong.dynext.appearance.enabled",
        @"com.luotong.dynext.material.navigation",
        @"com.luotong.dynext.material.tabbar",@"com.luotong.dynext.appearance.enabled",@"com.luotong.dynext.material.navigation",@"com.luotong.dynext.material.tabbar",
        @"com.luotong.dynext.comment.copyClean",
        @"com.luotong.dynext.networkAudit.enabled",
        @"com.luotong.dynext.filter.sponsored",
        @"com.luotong.dynext.filter.commerce"
    ];
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    for (NSString *key in keys) {
        id value = [defaults objectForKey:key];
        if (value) result[key] = value;
    }
    return result;
}

- (void)exportSettings:(PSSpecifier *)specifier {
    NSError *error = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:[self exportableSettings]
                                                   options:NSJSONWritingPrettyPrinted
                                                     error:&error];
    if (!data || error) {
        [self showMessage:@"导出失败" detail:error.localizedDescription ?: @"无法生成设置文件。"];
        return;
    }
    NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"DYNext-settings.json"]];
    if (![data writeToURL:url options:NSDataWritingAtomic error:&error]) {
        [self showMessage:@"导出失败" detail:error.localizedDescription ?: @"无法写入临时文件。"];
        return;
    }
    UIActivityViewController *activity = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    UIPopoverPresentationController *popover = activity.popoverPresentationController;
    popover.sourceView = self.view;
    popover.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMaxY(self.view.bounds) - 1, 1, 1);
    [self presentViewController:activity animated:YES completion:nil];
}

- (void)importSettings:(PSSpecifier *)specifier {
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeJSON] asCopy:YES];
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (!url) return;
    BOOL accessed = [url startAccessingSecurityScopedResource];
    NSError *error = nil;
    NSData *data = [NSData dataWithContentsOfURL:url options:0 error:&error];
    if (accessed) [url stopAccessingSecurityScopedResource];
    if (!data) {
        [self showMessage:@"导入失败" detail:error.localizedDescription ?: @"无法读取文件。"];
        return;
    }
    id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:&error];
    if (![parsed isKindOfClass:NSDictionary.class]) {
        [self showMessage:@"导入失败" detail:@"文件格式无效，必须是 DYNext JSON 设置文件。"];
        return;
    }

    NSDictionary *input = (NSDictionary *)parsed;
    NSDictionary *allowedTypes = @{
        @"com.luotong.dynext.enabled": @0,
        @"com.luotong.dynext.theme.enabled": @0,
        @"com.luotong.dynext.theme.accent": @"",
        @"com.luotong.dynext.appearance.enabled": @0,
        @"com.luotong.dynext.material.navigation": @0,
        @"com.luotong.dynext.material.tabbar": @0,@"com.luotong.dynext.appearance.enabled": @0,@"com.luotong.dynext.material.navigation": @0,@"com.luotong.dynext.material.tabbar": @0,
        @"com.luotong.dynext.comment.copyClean": @0,
        @"com.luotong.dynext.networkAudit.enabled": @0,
        @"com.luotong.dynext.filter.sponsored": @0,
        @"com.luotong.dynext.filter.commerce": @0
    };
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:@"com.luotong.dynext"];
    NSUInteger imported = 0;
    for (NSString *key in allowedTypes) {
        id value = input[key];
        id expected = allowedTypes[key];
        BOOL valid = [expected isKindOfClass:NSString.class]
            ? [value isKindOfClass:NSString.class]
            : [value isKindOfClass:NSNumber.class];
        if (!valid) continue;
        if ([key isEqualToString:@"com.luotong.dynext.theme.accent"]) {
            NSString *hex = [(NSString *)value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (hex.length != 6) continue;
            NSScanner *scanner = [NSScanner scannerWithString:hex];
            unsigned int rgb = 0;
            if (![scanner scanHexInt:&rgb] || !scanner.isAtEnd) continue;
        }
        [defaults setObject:value forKey:key];
        imported++;
    }
    [defaults synchronize];
    [self showMessage:@"导入完成" detail:[NSString stringWithFormat:@"已恢复 %lu 项本地设置。请重新打开抖音使部分设置生效。", (unsigned long)imported]];
}


- (void)activateLicense:(PSSpecifier *)specifier {
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:@"com.luotong.dynext"];
    NSString *license = [defaults stringForKey:@"com.luotong.dynext.license.input"] ?: @"";
    NSString *error = nil;
    if ([[DYLicenseManager shared] activateLicense:license error:&error]) {
        [self showMessage:@"本地授权已启用" detail:@"许可证验签成功。请重新打开抖音，使 DYNext 功能模块启动。"];
    } else {
        [self showMessage:@"授权验证失败" detail:error ?: @"许可证无效。"];
    }
}

- (void)showMessage:(NSString *)title detail:(NSString *)detail {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:detail preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end
