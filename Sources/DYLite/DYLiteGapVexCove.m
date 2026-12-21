// DYLiteGapVexCove.m — VexCove 版 DYYY 缺口补齐（见头文件对照说明）。
// Written from scratch; VexCove/DYYY (MIT, fork of huami1314/DYYY)
// credited for the feature list / setting titles only, no code,
// assets, config keys or city data copied. Scan-based, no hooks on
// selectors other DYLite modules already own (DYLHook is first-wins).
#import "DYLiteGapVexCove.h"
#import "DYLiteCore.h"
#import <ImageIO/ImageIO.h>
#import <Photos/Photos.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>

#pragma mark - Keys (gap.vexcove.*, all default off)

static NSString *const kExactAudience = @"gap.vexcove.liveExactAudience";
static NSString *const kLiveQuality   = @"gap.vexcove.liveQuality";
static NSString *const kLiveLevel     = @"gap.vexcove.liveQualityLevel";
static NSString *const kVideoQuality  = @"gap.vexcove.videoQuality";
static NSString *const kCopyStrip     = @"gap.vexcove.copyStripName";
static NSString *const kTagMode       = @"gap.vexcove.captionTagMode";
static NSString *const kKeywordEditor = @"gap.vexcove.keywordEditor";
static NSString *const kPropFilter    = @"gap.vexcove.propFilterList";
static NSString *const kPropList      = @"gap.vexcove.propList";
static NSString *const kHeicGif       = @"gap.vexcove.heicToGif";
static NSString *const kBatchAll      = @"gap.vexcove.batchAll";
static NSString *const kVoiceSave     = @"gap.vexcove.commentVoiceSave";
static NSString *const kClearOwn      = @"gap.vexcove.clearOwnSettings";
static NSString *const kIconOptions   = @"gap.vexcove.iconOptions";

static BOOL VCOn(NSString *key) { return DYLBool(key, NO); }
static NSInteger VCTagMode(void) {
    NSInteger m = (NSInteger)DYLDouble(kTagMode, 0);
    return (m < 0 || m > 2) ? 0 : m;
}
static NSArray<NSString *> *VCList(NSString *s) {
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    for (NSString *p in [s componentsSeparatedByCharactersInSet:
            [NSCharacterSet characterSetWithCharactersInString:@",，;；\n"]]) {
        NSString *t = [p stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (t.length && ![out containsObject:t]) [out addObject:t];
    }
    return out;
}
static BOOL VCScanOn(void) {
    return VCOn(kExactAudience) || VCOn(kLiveQuality) ||
           VCOn(kVideoQuality) || VCTagMode() != 0 ||
           (VCOn(kPropFilter) && VCList(DYLString(kPropList) ?: @"").count);
}

#pragma mark - Original-state bookkeeping

static char kAssocState;
static NSHashTable<UIView *> *gTouched;

static void VCTouch(UIView *v) {
    if (!gTouched) gTouched = [NSHashTable weakObjectsHashTable];
    if ([gTouched containsObject:v]) return;
    [gTouched addObject:v];
    NSMutableDictionary *orig = [@{
        @"hidden": @(v.hidden), @"alpha": @(v.alpha),
        @"interaction": @(v.userInteractionEnabled),
    } mutableCopy];
    if ([v isKindOfClass:[UILabel class]] && ((UILabel *)v).text)
        orig[@"text"] = ((UILabel *)v).text;
    objc_setAssociatedObject(v, &kAssocState, orig,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void VCRestoreView(UIView *v) {
    NSDictionary *orig = objc_getAssociatedObject(v, &kAssocState);
    if (!orig) return;
    v.hidden = [orig[@"hidden"] boolValue];
    v.alpha = [orig[@"alpha"] doubleValue];
    v.userInteractionEnabled = [orig[@"interaction"] boolValue];
    if (orig[@"text"] && [v isKindOfClass:[UILabel class]])
        ((UILabel *)v).text = orig[@"text"];
    objc_setAssociatedObject(v, &kAssocState, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void VCRestoreAll(void) {
    for (UIView *v in [gTouched allObjects]) VCRestoreView(v);
    [gTouched removeAllObjects];
}

#pragma mark - View-tree helpers

static BOOL VCClassHas(UIView *v, NSArray<NSString *> *needles) {
    NSString *cls = NSStringFromClass(v.class).lowercaseString;
    for (NSString *n in needles)
        if ([cls containsString:n.lowercaseString]) return YES;
    return NO;
}
static NSString *VCTextOf(UIView *v) {
    if ([v isKindOfClass:[UILabel class]]) return ((UILabel *)v).text ?: @"";
    if ([v isKindOfClass:[UIButton class]])
        return [(UIButton *)v titleForState:UIControlStateNormal] ?: @"";
    return v.accessibilityLabel ?: @"";
}
static void VCWalk(void (^visit)(UIView *v)) {
    NSMutableArray<UIView *> *stack = [NSMutableArray array];
    for (UIWindow *win in UIApplication.sharedApplication.windows)
        [stack addObject:win];
    NSInteger seen = 0;
    while (stack.count && seen < 6000) {
        UIView *v = stack.lastObject;
        [stack removeLastObject];
        seen++;
        if (![NSStringFromClass(v.class) hasPrefix:@"DYLiteGap"])
            visit(v);
        for (UIView *sub in v.subviews) [stack addObject:sub];
    }
}
/// Probe KVC keys on a view and up to 6 ancestors; first NSNumber wins.
static NSNumber *VCProbeNumber(UIView *v, NSArray<NSString *> *keys) {
    for (UIView *cur = v; cur; cur = cur.superview) {
        for (NSString *k in keys) {
            id val = DYLGet(cur, k);
            if ([val isKindOfClass:[NSNumber class]]) return val;
            id model = DYLGet(cur, @"model") ?: DYLGet(cur, @"data");
            if (model && ![model isKindOfClass:[UIView class]]) {
                val = DYLGet(model, k);
                if ([val isKindOfClass:[NSNumber class]]) return val;
            }
        }
        if (cur == v.window) break;
    }
    return nil;
}

#pragma mark - 1. 直播真实人数

static void VCExactAudience(UIView *v) {
    if (![v isKindOfClass:[UILabel class]]) return;
    NSString *t = ((UILabel *)v).text ?: @"";
    if (![t containsString:@"万"]) return;
    if (!([t containsString:@"观看"] || [t containsString:@"在线"] ||
          [t containsString:@"人气"])) return;
    NSNumber *exact = VCProbeNumber(v, @[@"audienceCount", @"onlineCount",
        @"viewerCount", @"watchCount", @"userCount", @"roomUserCount"]);
    if (!exact || exact.longLongValue < 10000) return; // 探不到不估算
    NSRegularExpression *re = [NSRegularExpression
        regularExpressionWithPattern:@"[0-9]+(\\.[0-9]+)?万" options:0
                               error:nil];
    NSTextCheckingResult *m = [re firstMatchInString:t options:0
        range:NSMakeRange(0, t.length)];
    if (!m) return;
    NSString *num = [NSNumberFormatter localizedStringFromNumber:exact
        numberStyle:NSNumberFormatterDecimalStyle];
    NSString *replaced = [t stringByReplacingCharactersInRange:m.range
                                                    withString:num];
    if ([replaced isEqualToString:t]) return;
    VCTouch(v);
    ((UILabel *)v).text = replaced;
}

#pragma mark - 2/3. 画质自动选择

static NSArray<NSString *> *VCQualityOrder(void) {
    return @[@"蓝光帧彩", @"蓝光", @"超清", @"高清", @"标清", @"流畅"];
}
static NSMutableDictionary<NSString *, NSDate *> *gQualityTapped;

/// Collect quality buttons that sit inside a quality-picker-like panel.
static NSDictionary<NSString *, UIButton *> *VCQualityButtons(void) {
    NSMutableDictionary<NSString *, UIButton *> *found =
        [NSMutableDictionary dictionary];
    VCWalk(^(UIView *v) {
        if (![v isKindOfClass:[UIButton class]] || v.hidden) return;
        NSString *title = VCTextOf(v);
        if (![VCQualityOrder() containsObject:title]) return;
        BOOL inPanel = NO;
        for (UIView *cur = v.superview; cur && cur != v.window;
             cur = cur.superview) {
            if (VCClassHas(cur, @[@"Quality", @"Definition", @"Resolution",
                                  @"Sheet", @"ActionSheet", @"Panel",
                                  @"Popover", @"Menu"])) { inPanel = YES; break; }
        }
        if (inPanel && !found[title]) found[title] = (UIButton *)v;
    });
    return found;
}
static void VCTapQuality(NSString *mode, NSString *preferred) {
    NSDictionary<NSString *, UIButton *> *buttons = VCQualityButtons();
    if (!buttons.count) return;
    NSString *pick = nil;
    NSArray<NSString *> *order = VCQualityOrder();
    NSUInteger start = preferred ? [order indexOfObject:preferred] : 0;
    if (start == NSNotFound) start = 0;
    for (NSUInteger i = start; i < order.count; i++)
        if (buttons[order[i]]) { pick = order[i]; break; }
    if (!pick) return;
    NSString *stamp = [NSString stringWithFormat:@"%@:%@", mode, pick];
    if (!gQualityTapped) gQualityTapped = [NSMutableDictionary dictionary];
    NSDate *last = gQualityTapped[stamp];
    if (last && -last.timeIntervalSinceNow < 20) return; // 同面板只点一次
    gQualityTapped[stamp] = NSDate.date;
    [buttons[pick] sendActionsForControlEvents:UIControlEventTouchUpInside];
}

#pragma mark - 5. 文案标签三档 / 7. 拍同款名单过滤

static NSMutableSet<NSString *> *gPropSkipped;

static void VCAdvanceFeed(NSString *stamp) {
    if (!gPropSkipped) gPropSkipped = [NSMutableSet set];
    if ([gPropSkipped containsObject:stamp]) return;
    [gPropSkipped addObject:stamp];
    if (gPropSkipped.count > 200) [gPropSkipped removeAllObjects];
    __block UIScrollView *feed = nil;
    VCWalk(^(UIView *v) {
        if (feed || ![v isKindOfClass:[UIScrollView class]]) return;
        UIScrollView *sv = (UIScrollView *)v;
        CGRect f = [sv convertRect:sv.bounds toView:nil];
        if (sv.pagingEnabled && f.size.height > 400 &&
            sv.contentSize.height > f.size.height * 1.5)
            feed = sv;
    });
    if (!feed) return;
    CGFloat h = feed.bounds.size.height;
    CGPoint next = CGPointMake(feed.contentOffset.x,
        MIN(feed.contentOffset.y + h,
            feed.contentSize.height - h));
    [feed setContentOffset:next animated:YES]; // 可上滑回看
}

static void VCScan(void) {
    BOOL exact = VCOn(kExactAudience);
    NSInteger tagMode = VCTagMode();
    NSArray<NSString *> *props = VCOn(kPropFilter)
        ? VCList(DYLString(kPropList) ?: @"") : @[];
    if (exact || tagMode != 0 || props.count) {
        VCWalk(^(UIView *v) {
            if (exact) VCExactAudience(v);
            BOOL isTag = VCClassHas(v, @[@"Hashtag", @"TagGroup",
                @"NoteTag", @"ImageTextTag", @"PhotoTag"]);
            if (tagMode != 0 && isTag &&
                v.frame.size.width > 0 && v.frame.size.width <= 360 &&
                v.frame.size.height > 0 && v.frame.size.height <= 120) {
                VCTouch(v);
                if (tagMode == 1) v.hidden = YES;
                else v.userInteractionEnabled = NO;
            }
            if (props.count && [v isKindOfClass:[UILabel class]]) {
                NSString *t = ((UILabel *)v).text ?: @"";
                for (NSString *p in props)
                    if ([t containsString:p]) {
                        VCAdvanceFeed([p stringByAppendingString:t]);
                        break;
                    }
            }
        });
    }
    if (VCOn(kLiveQuality)) {
        NSString *level = DYLString(kLiveLevel);
        VCTapQuality(@"live", level.length ? level : @"蓝光");
    } else if (VCOn(kVideoQuality)) {
        VCTapQuality(@"video", nil); // 最高档
    }
}

#pragma mark - 4. 复制评论移除昵称

static BOOL gStripReentry = NO;
static void VCStripPasteboard(void) {
    if (!VCOn(kCopyStrip) || gStripReentry) return;
    NSString *s = UIPasteboard.generalPasteboard.string;
    if (!s.length || [s containsString:@"://"]) return;
    NSRegularExpression *re = [NSRegularExpression
        regularExpressionWithPattern:@"^[^:：\\n]{1,30}[:：]\\s*(\\S[\\s\\S]*)$"
                             options:0 error:nil];
    NSTextCheckingResult *m = [re firstMatchInString:s options:0
        range:NSMakeRange(0, s.length)];
    if (!m || m.numberOfRanges < 2) return;
    NSString *body = [s substringWithRange:[m rangeAtIndex:1]];
    if (!body.length || [body isEqualToString:s]) return;
    gStripReentry = YES;
    UIPasteboard.generalPasteboard.string = body;
    gStripReentry = NO;
}

#pragma mark - Shared action helpers

static void VCShareItems(NSArray *items) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top || !items.count) return;
        UIActivityViewController *vc = [[UIActivityViewController alloc]
            initWithActivityItems:items applicationActivities:nil];
        vc.popoverPresentationController.sourceView = top.view;
        vc.popoverPresentationController.sourceRect =
            CGRectMake(CGRectGetMidX(top.view.bounds),
                       CGRectGetMidY(top.view.bounds), 1, 1);
        [top presentViewController:vc animated:YES completion:nil];
    });
}
static void VCAlert(NSString *title, NSString *msg,
                    NSArray<UIAlertAction *> *actions) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top) return;
        UIAlertController *a = [UIAlertController
            alertControllerWithTitle:title message:msg
                      preferredStyle:UIAlertControllerStyleAlert];
        for (UIAlertAction *act in actions) [a addAction:act];
        [a addAction:[UIAlertAction actionWithTitle:@"取消"
            style:UIAlertActionStyleCancel handler:nil]];
        [top presentViewController:a animated:YES completion:nil];
    });
}
static UIAlertAction *VCAction(NSString *title, void (^handler)(void)) {
    return [UIAlertAction actionWithTitle:title
        style:UIAlertActionStyleDefault
        handler:^(__unused UIAlertAction *a) { if (handler) handler(); }];
}

#pragma mark - 6. 过滤词列表编辑器 (syncs filter.keyword)

static void VCKeywordEditor(void) {
    if (!VCOn(kKeywordEditor)) { DYLToast(@"过滤词编辑器未开启"); return; }
    NSArray<NSString *> *words = VCList(DYLString(@"filter.keyword") ?: @"");
    NSMutableArray<UIAlertAction *> *actions = [NSMutableArray array];
    [actions addObject:VCAction(@"＋ 添加过滤词", ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            UIViewController *top = DYLTopVC();
            if (!top) return;
            UIAlertController *a = [UIAlertController
                alertControllerWithTitle:@"添加过滤词" message:nil
                          preferredStyle:UIAlertControllerStyleAlert];
            [a addTextFieldWithConfigurationHandler:
                ^(UITextField *tf) { tf.placeholder = @"关键词"; }];
            // __weak 打破 a -> action -> handler block -> a 循环引用。
            __weak UIAlertController *weakA = a;
            [a addAction:[UIAlertAction actionWithTitle:@"添加"
                style:UIAlertActionStyleDefault
                handler:^(__unused UIAlertAction *x) {
                    NSString *w = [weakA.textFields.firstObject.text
                        stringByTrimmingCharactersInSet:
                            NSCharacterSet.whitespaceAndNewlineCharacterSet];
                    if (!w.length) return;
                    NSMutableArray *all = [VCList(
                        DYLString(@"filter.keyword") ?: @"") mutableCopy];
                    if (![all containsObject:w]) [all addObject:w];
                    DYLSetString(@"filter.keyword",
                                 [all componentsJoinedByString:@","]);
                    DYLPostSettingsChanged(@"filter.keyword");
                    DYLToast([NSString stringWithFormat:
                        @"已添加，共 %lu 个", (unsigned long)all.count]);
                }]];
            [a addAction:[UIAlertAction actionWithTitle:@"取消"
                style:UIAlertActionStyleCancel handler:nil]];
            [top presentViewController:a animated:YES completion:nil];
        });
    })];
    for (NSString *w in [words subarrayWithRange:
            NSMakeRange(0, MIN(words.count, (NSUInteger)20))]) {
        [actions addObject:VCAction(
            [NSString stringWithFormat:@"删除「%@」", w], ^{
                NSMutableArray *all = [VCList(
                    DYLString(@"filter.keyword") ?: @"") mutableCopy];
                [all removeObject:w];
                DYLSetString(@"filter.keyword",
                             [all componentsJoinedByString:@","]);
                DYLPostSettingsChanged(@"filter.keyword");
                DYLToast(@"已删除");
            })];
    }
    VCAlert(@"过滤词列表",
        words.count ? [words componentsJoinedByString:@"、"]
                    : @"暂无过滤词（同步到已有关键词过滤）", actions);
}

#pragma mark - 8. 动图 HEIC 转 GIF

@interface DYLiteGapVexCovePicker : NSObject <UIDocumentPickerDelegate>
@end
@implementation DYLiteGapVexCovePicker
- (void)documentPicker:(UIDocumentPickerViewController *)picker
    didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (!url) return;
    BOOL scoped = [url startAccessingSecurityScopedResource];
    NSData *data = [NSData dataWithContentsOfURL:url];
    if (scoped) [url stopAccessingSecurityScopedResource];
    if (!data.length) { DYLToast(@"读取文件失败"); return; }
    CGImageSourceRef src = CGImageSourceCreateWithData(
        (__bridge CFDataRef)data, NULL);
    if (!src) { DYLToast(@"不是可识别的图片文件"); return; }
    size_t frames = CGImageSourceGetCount(src);
    if (frames < 2) {
        CFRelease(src);
        DYLToast(@"这是单帧图片，无需转 GIF");
        return;
    }
    NSString *path = [NSTemporaryDirectory()
        stringByAppendingPathComponent:@"DYLiteGapVexCove.gif"];
    CGImageDestinationRef dst = CGImageDestinationCreateWithURL(
        (__bridge CFURLRef)[NSURL fileURLWithPath:path],
        (__bridge CFStringRef)UTTypeGIF.identifier, frames, NULL);
    if (!dst) { CFRelease(src); DYLToast(@"GIF 创建失败"); return; }
    NSDictionary *gifProps = @{(__bridge NSString *)
        kCGImagePropertyGIFDictionary: @{(__bridge NSString *)
            kCGImagePropertyGIFLoopCount: @0}};
    CGImageDestinationSetProperties(dst, (__bridge CFDictionaryRef)gifProps);
    for (size_t i = 0; i < frames; i++) {
        NSDictionary *frameProps = @{(__bridge NSString *)
            kCGImagePropertyGIFDictionary: @{(__bridge NSString *)
                kCGImagePropertyGIFDelayTime: @0.1}};
        CGImageDestinationAddImageFromSource(dst, src, i,
            (__bridge CFDictionaryRef)frameProps);
    }
    BOOL ok = CGImageDestinationFinalize(dst);
    CFRelease(dst);
    CFRelease(src);
    if (!ok) { DYLToast(@"GIF 导出失败"); return; }
    DYLToast([NSString stringWithFormat:@"已转 GIF（%zu 帧）", frames]);
    VCShareItems(@[[NSURL fileURLWithPath:path]]);
}
@end
static DYLiteGapVexCovePicker *gPicker;
static void VCHeicToGif(void) {
    if (!VCOn(kHeicGif)) { DYLToast(@"HEIC 转 GIF 未开启"); return; }
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top) return;
        if (!gPicker) gPicker = [DYLiteGapVexCovePicker new];
        UIDocumentPickerViewController *picker =
            [[UIDocumentPickerViewController alloc]
                initForOpeningContentTypes:@[UTTypeImage]
                                    asCopy:YES];
        picker.delegate = gPicker;
        [top presentViewController:picker animated:YES completion:nil];
    });
}

#pragma mark - 9. 一键批量保存全部资源 (clipboard direct links)

static void VCBatchAll(void) {
    if (!VCOn(kBatchAll)) { DYLToast(@"批量保存未开启"); return; }
    NSString *text = UIPasteboard.generalPasteboard.string ?: @"";
    NSRegularExpression *re = [NSRegularExpression
        regularExpressionWithPattern:@"https?://[^\\s\"'<>]+"
                             options:0 error:nil];
    NSMutableArray<NSURL *> *urls = [NSMutableArray array];
    for (NSTextCheckingResult *m in [re matchesInString:text options:0
            range:NSMakeRange(0, text.length)]) {
        NSString *s = [text substringWithRange:m.range];
        NSString *ext = s.pathExtension.lowercaseString;
        if ([@[@"jpg", @"jpeg", @"png", @"webp", @"heic", @"gif",
               @"mp4", @"mov", @"m4v"] containsObject:ext]) {
            // 含中文/非法字符的直链 URLWithString 返回 nil，插入会崩溃。
            NSURL *u = [NSURL URLWithString:s];
            if (u) [urls addObject:u];
        }
    }
    if (!urls.count) {
        DYLToast(@"剪贴板里没有图片/视频直链");
        return;
    }
    DYLToast([NSString stringWithFormat:@"开始保存 %lu 个资源…",
              (unsigned long)urls.count]);
    __block NSInteger done = 0, failed = 0;
    dispatch_group_t group = dispatch_group_create();
    for (NSURL *url in urls) {
        dispatch_group_enter(group);
        [[NSURLSession.sharedSession dataTaskWithURL:url
            completionHandler:^(NSData *data, NSURLResponse *resp,
                                NSError *err) {
            BOOL isVideo = [@[@"mp4", @"mov", @"m4v"] containsObject:
                url.pathExtension.lowercaseString];
            if (err || !data.length) {
                failed++; dispatch_group_leave(group); return;
            }
            NSString *path = [NSTemporaryDirectory()
                stringByAppendingPathComponent:
                    [NSString stringWithFormat:@"vc-%@.%@",
                        NSUUID.UUID.UUIDString,
                        url.pathExtension.lowercaseString]];
            [data writeToFile:path atomically:YES];
            [PHPhotoLibrary requestAuthorizationForAccessLevel:
                PHAccessLevelAddOnly handler:^(PHAuthorizationStatus st) {
                if (st != PHAuthorizationStatusAuthorized &&
                    st != PHAuthorizationStatusLimited) {
                    failed++; dispatch_group_leave(group); return;
                }
                [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
                    if (isVideo)
                        [PHAssetChangeRequest
                            creationRequestForAssetFromVideoAtFileURL:
                                [NSURL fileURLWithPath:path]];
                    else
                        [PHAssetChangeRequest
                            creationRequestForAssetFromImageAtFileURL:
                                [NSURL fileURLWithPath:path]];
                } completionHandler:^(BOOL ok, NSError *e) {
                    if (ok) done++; else failed++;
                    dispatch_group_leave(group);
                }];
            }];
        }] resume];
    }
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        DYLToast([NSString stringWithFormat:@"批量保存完成：成功 %ld，失败 %ld",
                  (long)done, (long)failed]);
    });
}

#pragma mark - 10. 保存评论区语音

static void VCVoiceSave(void) {
    if (!VCOn(kVoiceSave)) { DYLToast(@"保存评论语音未开启"); return; }
    __block NSString *found = nil;
    VCWalk(^(UIView *v) {
        if (found) return;
        NSString *t = VCTextOf(v);
        if (!([t containsString:@"语音"] ||
              VCClassHas(v, @[@"Voice", @"AudioComment"]))) return;
        for (UIView *cur = v; cur && cur != v.window; cur = cur.superview) {
            for (NSString *k in @[@"audioURL", @"voiceURL", @"url",
                                  @"audioUrl", @"playURL"]) {
                id val = DYLGet(cur, k);
                if ([val isKindOfClass:[NSString class]] &&
                    [val hasPrefix:@"http"]) { found = val; return; }
                if ([val isKindOfClass:[NSURL class]]) {
                    found = [(NSURL *)val absoluteString]; return;
                }
                id model = DYLGet(cur, @"model") ?: DYLGet(cur, @"data");
                if (model && ![model isKindOfClass:[UIView class]]) {
                    val = DYLGet(model, k);
                    if ([val isKindOfClass:[NSString class]] &&
                        [val hasPrefix:@"http"]) { found = val; return; }
                }
            }
        }
    });
    if (!found) {
        DYLToast(@"未探到可见语音评论的音频直链");
        return;
    }
    NSURL *url = [NSURL URLWithString:found];
    if (!url) { DYLToast(@"语音链接无效"); return; }
    DYLToast(@"正在下载评论语音…");
    [[NSURLSession.sharedSession dataTaskWithURL:url
        completionHandler:^(NSData *data, NSURLResponse *resp,
                            NSError *err) {
        if (err || !data.length) { DYLToast(@"语音下载失败"); return; }
        NSString *ext = url.pathExtension.length
            ? url.pathExtension.lowercaseString : @"m4a";
        NSString *path = [NSTemporaryDirectory()
            stringByAppendingPathComponent:
                [@"comment-voice." stringByAppendingString:ext]];
        [data writeToFile:path atomically:YES];
        VCShareItems(@[[NSURL fileURLWithPath:path]]);
    }] resume];
}

#pragma mark - 11. 清除本模块设置 / 12. 图标单项清除

static void VCClearOwn(void) {
    if (!VCOn(kClearOwn)) { DYLToast(@"清除本模块设置未开启"); return; }
    VCAlert(@"清除本模块设置？",
        @"只删除 gap.vexcove.* 键，不碰抖音与其它模块设置。",
        @[[UIAlertAction actionWithTitle:@"清除"
            style:UIAlertActionStyleDestructive
            handler:^(__unused UIAlertAction *a) {
                NSUserDefaults *d = DYLDefaults();
                NSInteger n = 0;
                for (NSString *key in d.dictionaryRepresentation.allKeys)
                    if ([key hasPrefix:@"gap.vexcove."]) {
                        [d removeObjectForKey:key]; n++;
                    }
                [d synchronize];
                DYLPostSettingsChanged(nil);
                DYLiteGapVexCoveRefresh();
                DYLToast([NSString stringWithFormat:
                    @"已清除 %ld 个本模块键", (long)n]);
            }]]);
}
static void VCIconOptions(void) {
    if (!VCOn(kIconOptions)) { DYLToast(@"图标选项未开启"); return; }
    NSString *lib = NSSearchPathForDirectoriesInDomains(
        NSLibraryDirectory, NSUserDomainMask, YES).firstObject;
    NSMutableArray<NSString *> *files = [NSMutableArray array];
    for (NSString *dir in @[@"DYLiteGapDYYYAction/icons",
                            @"DYLiteExtraDYYY/icons"]) {
        NSString *full = [lib stringByAppendingPathComponent:dir];
        for (NSString *name in [NSFileManager.defaultManager
                contentsOfDirectoryAtPath:full error:nil] ?: @[])
            [files addObject:[full stringByAppendingPathComponent:name]];
    }
    if (!files.count) { DYLToast(@"没有已选的自定义图标"); return; }
    NSMutableArray<UIAlertAction *> *actions = [NSMutableArray array];
    for (NSString *path in [files subarrayWithRange:
            NSMakeRange(0, MIN(files.count, (NSUInteger)20))]) {
        [actions addObject:VCAction(
            [NSString stringWithFormat:@"清除 %@",
                path.lastPathComponent], ^{
                [NSFileManager.defaultManager removeItemAtPath:path
                                                         error:nil];
                DYLPostSettingsChanged(nil);
                DYLToast(@"图标已清除，重启或刷新后恢复默认");
            })];
    }
    VCAlert(@"图标选项", @"逐个清除已选的自定义图标文件", actions);
}

#pragma mark - Panel

@interface DYLiteGapVexCovePanelVC : UIViewController <UITextFieldDelegate>
@end

@implementation DYLiteGapVexCovePanelVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"VexCove 补齐";
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    NSArray<NSArray *> *switches = @[
        @[kExactAudience, @"直播真实人数"],
        @[kLiveQuality, @"默认直播画质自动选择"],
        @[kVideoQuality, @"提高视频画质（自动选最高）"],
        @[kCopyStrip, @"复制评论移除昵称"],
        @[kKeywordEditor, @"过滤词列表编辑器"],
        @[kPropFilter, @"拍同款名单过滤"],
        @[kHeicGif, @"动图 HEIC 转 GIF"],
        @[kBatchAll, @"一键批量保存全部资源"],
        @[kVoiceSave, @"保存评论区语音"],
        @[kClearOwn, @"清除本模块设置"],
        @[kIconOptions, @"图标选项单项清除"],
    ];
    UIScrollView *scroll = [[UIScrollView alloc]
        initWithFrame:self.view.bounds];
    scroll.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:scroll];
    CGFloat w = self.view.bounds.size.width, y = 24;
    for (NSArray *row in switches) {
        UILabel *label = [[UILabel alloc]
            initWithFrame:CGRectMake(16, y, w - 96, 36)];
        label.text = row[1];
        label.font = [UIFont systemFontOfSize:16];
        [scroll addSubview:label];
        UISwitch *sw = [[UISwitch alloc]
            initWithFrame:CGRectMake(w - 72, y + 2, 52, 32)];
        sw.on = VCOn(row[0]);
        sw.accessibilityIdentifier = row[0];
        [sw addTarget:self action:@selector(toggle:)
            forControlEvents:UIControlEventValueChanged];
        [scroll addSubview:sw];
        y += 48;
    }
    // Value rows: key, title, placeholder / current text.
    NSArray<NSArray *> *values = @[
        @[kLiveLevel, @"默认直播画质档位",
          DYLString(kLiveLevel) ?: @"蓝光"],
        @[kPropList, @"拍同款名单（逗号分隔）",
          DYLString(kPropList) ?: @""],
        @[kTagMode, @"文案标签样式 0显示/1隐藏/2禁跳转",
          [NSString stringWithFormat:@"%ld", (long)VCTagMode()]],
    ];
    for (NSArray *row in values) {
        UILabel *label = [[UILabel alloc]
            initWithFrame:CGRectMake(16, y, w - 32, 28)];
        label.text = row[1];
        label.font = [UIFont systemFontOfSize:15];
        [scroll addSubview:label];
        y += 32;
        UITextField *tf = [[UITextField alloc]
            initWithFrame:CGRectMake(16, y, w - 32, 40)];
        tf.text = row[2];
        tf.borderStyle = UITextBorderStyleRoundedRect;
        tf.accessibilityIdentifier = row[0];
        tf.delegate = self;
        tf.returnKeyType = UIReturnKeyDone;
        [scroll addSubview:tf];
        y += 52;
    }
    NSArray<NSArray *> *actions = @[
        @[@"管理过滤词列表", @"keyword"],
        @[@"选择动图文件转 GIF", @"heic"],
        @[@"批量保存剪贴板直链", @"batch"],
        @[@"保存可见评论语音", @"voice"],
        @[@"清除单个自定义图标", @"icon"],
        @[@"清除本模块全部设置", @"clear"],
    ];
    for (NSArray *row in actions) {
        UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
        btn.frame = CGRectMake(16, y, w - 32, 44);
        [btn setTitle:row[0] forState:UIControlStateNormal];
        btn.titleLabel.font = [UIFont systemFontOfSize:16];
        btn.accessibilityIdentifier = row[1];
        [btn addTarget:self action:@selector(runAction:)
            forControlEvents:UIControlEventTouchUpInside];
        [scroll addSubview:btn];
        y += 52;
    }
    scroll.contentSize = CGSizeMake(w, y + 80);
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                             target:self action:@selector(close)];
}
- (void)toggle:(UISwitch *)sw {
    if (!sw.accessibilityIdentifier.length) return;
    DYLSetBool(sw.accessibilityIdentifier, sw.isOn);
    DYLPostSettingsChanged(sw.accessibilityIdentifier);
    DYLiteGapVexCoveRefresh();
}
- (BOOL)textFieldShouldReturn:(UITextField *)tf {
    [tf resignFirstResponder];
    return YES;
}
- (void)textFieldDidEndEditing:(UITextField *)tf {
    NSString *key = tf.accessibilityIdentifier;
    if (!key.length) return;
    if ([key isEqualToString:kTagMode]) {
        NSInteger m = tf.text.integerValue;
        DYLSetDouble(kTagMode, (m < 0 || m > 2) ? 0 : m);
    } else {
        DYLSetString(key, tf.text.length ? tf.text : nil);
    }
    DYLPostSettingsChanged(key);
    DYLiteGapVexCoveRefresh();
}
- (void)runAction:(UIButton *)btn {
    NSString *a = btn.accessibilityIdentifier;
    if ([a isEqualToString:@"keyword"]) VCKeywordEditor();
    else if ([a isEqualToString:@"heic"]) VCHeicToGif();
    else if ([a isEqualToString:@"batch"]) VCBatchAll();
    else if ([a isEqualToString:@"voice"]) VCVoiceSave();
    else if ([a isEqualToString:@"icon"]) VCIconOptions();
    else if ([a isEqualToString:@"clear"]) VCClearOwn();
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

void DYLiteGapVexCovePresentPanel(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top) return;
        UINavigationController *nav = [[UINavigationController alloc]
            initWithRootViewController:[DYLiteGapVexCovePanelVC new]];
        [top presentViewController:nav animated:YES completion:nil];
    });
}

#pragma mark - Install / Refresh

static NSTimer *gTimer;
static BOOL gInstalled = NO;

void DYLiteGapVexCoveRefresh(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (VCScanOn()) {
            if (!gTimer) {
                gTimer = [NSTimer scheduledTimerWithTimeInterval:1.2
                    repeats:YES block:^(__unused NSTimer *t) { VCScan(); }];
            }
            VCScan();
        } else {
            [gTimer invalidate];
            gTimer = nil;
            VCRestoreAll();
        }
    });
}

void DYLiteGapVexCoveInstall(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gInstalled) { DYLiteGapVexCoveRefresh(); return; }
        gInstalled = YES;
        [[NSNotificationCenter defaultCenter]
            addObserverForName:DYLiteSettingsChangedNotification
                        object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) {
                        DYLiteGapVexCoveRefresh();
                    }];
        [[NSNotificationCenter defaultCenter]
            addObserverForName:UIPasteboardChangedNotification
                        object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) {
                        VCStripPasteboard();
                    }];
        DYLiteGapVexCoveRefresh();
    });
}
