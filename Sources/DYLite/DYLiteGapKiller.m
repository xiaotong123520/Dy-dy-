// DYLiteGapKiller.m — DYKiller 对照剩余缺口补齐（自写，见头文件）。
// 有界视图树扫描（任一开关开启时 1.4s 巡检）；每轮先恢复上一轮
// 改动再按当前开关应用，宿主元素靠类名关键词+可见文案+几何启发式
// 识别，识别不到静默跳过。ARC，只用 DYLiteCore API。
#import "DYLiteGapKiller.h"
#import "DYLiteCore.h"
#import <AVFoundation/AVFoundation.h>
#import <Photos/Photos.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static NSString *const kP = @"gap.killer.";
static NSString *K(NSString *n) { return [kP stringByAppendingString:n]; }
static BOOL On(NSString *n) { return DYLBool(K(n), NO); }
static double Num(NSString *n) { return DYLDouble(K(n), 0); }
static NSString *Str(NSString *n) { return DYLString(K(n)) ?: @""; }
static NSArray<NSString *> *List(NSString *n) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *s in [Str(n) componentsSeparatedByCharactersInSet:
         [NSCharacterSet characterSetWithCharactersInString:@",，;；\n"]]) {
        NSString *t = [s stringByTrimmingCharactersInSet:
                       NSCharacterSet.whitespaceCharacterSet];
        if (t.length) [out addObject:t];
    }
    return out;
}
static NSDictionary<NSString *, NSString *> *MapOf(NSString *n) {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    for (NSString *pair in List(n)) {
        NSRange r = [pair rangeOfString:@"="];
        if (r.location == NSNotFound || r.location == 0) continue;
        out[[pair substringToIndex:r.location]] =
            [pair substringFromIndex:r.location + 1];
    }
    return out;
}

// 面板规格：key 后缀 / 标题 / 类型 b=开关 d=数值 s=文本
static NSArray<NSArray<NSString *> *> *Specs(void) {
    static NSArray *specs;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
      specs = @[
        // 聊天
        @[@"chatRemoveBack", @"聊天隐藏返回键", @"b"],
        @[@"chatRemoveCall", @"聊天隐藏通话入口", @"b"],
        @[@"chatRemoveMenu", @"聊天隐藏菜单入口", @"b"],
        @[@"chatRemoveUnread", @"聊天隐藏未读提示", @"b"],
        @[@"chatPlayEntryHide", @"聊天隐藏一起看/一起玩入口", @"b"],
        @[@"chatGroupNoExpand", @"聊天群聊区不自动展开", @"b"],
        @[@"chatTopCenter", @"聊天顶栏标题居中", @"b"],
        @[@"chatTopBlur", @"聊天顶栏毛玻璃", @"b"],
        @[@"chatInputGlass", @"聊天输入框毛玻璃", @"b"],
        @[@"chatVideoBottomHide", @"聊天视频隐藏底栏", @"b"],
        // 评论 / 菜单
        @[@"commentTabsHide", @"评论隐藏分页名(逗号分隔)", @"s"],
        @[@"commentTopTagsHide", @"评论隐藏顶部标签(逗号分隔)", @"s"],
        @[@"commentRenameMap", @"评论分页改名(旧=新,逗号分隔)", @"s"],
        @[@"catalogRenameMap", @"目录改名(旧=新,逗号分隔)", @"s"],
        @[@"commentLocationHide", @"评论隐藏属地", @"b"],
        @[@"commentMediaBottomHide", @"评论媒体隐藏底栏", @"b"],
        @[@"commentMenuColumns", @"评论长按菜单列数(0关)", @"d"],
        @[@"feedMenuColumns", @"长按菜单列数(0关)", @"d"],
        @[@"feedMenuNoPanel", @"长按菜单去面板背景", @"b"],
        @[@"shareHideTexts", @"分享栏隐藏项(逗号分隔)", @"s"],
        // 朋友 / 消息
        @[@"friendFastReplyHide", @"朋友隐藏快回入口", @"b"],
        @[@"friendFollowTagHide", @"朋友隐藏关注标签", @"b"],
        @[@"friendRelationTagHide", @"朋友隐藏关系标签", @"b"],
        @[@"friendStoryTagHide", @"朋友隐藏故事标签", @"b"],
        @[@"friendAvatarEntryHide", @"朋友隐藏头像入口", @"b"],
        @[@"friendSendMessageHide", @"朋友隐藏发消息按钮", @"b"],
        @[@"messagePlusHide", @"消息隐藏加号入口", @"b"],
        @[@"messageSearchHide", @"消息隐藏搜索入口", @"b"],
        @[@"messageSideBarHide", @"消息隐藏侧栏入口", @"b"],
        @[@"messageFriendAvatarHide", @"消息隐藏好友头像行", @"b"],
        // 主页 / 搜索 / 顶栏 / 详情
        @[@"profileAddFriendHide", @"主页隐藏加好友", @"b"],
        @[@"profileAvatarPlusHide", @"主页隐藏头像加号", @"b"],
        @[@"profileCapsuleHide", @"主页隐藏胶囊入口", @"b"],
        @[@"profileEditHide", @"主页隐藏编辑资料", @"b"],
        @[@"profileSearchHide", @"主页隐藏搜索入口", @"b"],
        @[@"profileSideBarHide", @"主页隐藏侧栏入口", @"b"],
        @[@"profileStatsHide", @"主页隐藏数据行", @"b"],
        @[@"profileSwitchHide", @"主页隐藏切换账号", @"b"],
        @[@"profileVisitorHide", @"主页隐藏访客入口", @"b"],
        @[@"profileSettingsEntryName", @"主页设置入口改名", @"s"],
        @[@"searchVoiceHide", @"搜索隐藏语音入口", @"b"],
        @[@"searchRankFooterHide", @"搜索隐藏榜单页脚", @"b"],
        @[@"topBarSearchHide", @"顶栏隐藏搜索入口", @"b"],
        @[@"topBarSideBarHide", @"顶栏隐藏侧栏入口", @"b"],
        @[@"detailReturnHide", @"详情隐藏返回键", @"b"],
        // 播放锚点逐项
        @[@"riskNoticeHide", @"隐藏风险提示锚点", @"b"],
        @[@"paidHide", @"隐藏付费内容锚点", @"b"],
        @[@"propHide", @"隐藏道具/特效锚点", @"b"],
        @[@"quickReplyHide", @"隐藏快回锚点", @"b"],
        @[@"coCreatorHide", @"隐藏共创锚点", @"b"],
        @[@"jianyingHide", @"隐藏剪映锚点", @"b"],
        @[@"appDownloadHide", @"隐藏应用下载锚点", @"b"],
        @[@"storeHide", @"隐藏店铺锚点", @"b"],
        @[@"selectedHide", @"隐藏精选锚点", @"b"],
        @[@"slidesTagHide", @"隐藏幻灯标签", @"b"],
        @[@"articleTagHide", @"隐藏图文标签", @"b"],
        @[@"gameTagHide", @"隐藏游戏标签", @"b"],
        @[@"hotspotHide", @"隐藏热点锚点", @"b"],
        @[@"locationAnchorHide", @"隐藏定位锚点", @"b"],
        @[@"musicAnchorHide", @"隐藏音乐锚点", @"b"],
        @[@"friendShareHide", @"隐藏好友分享锚点", @"b"],
        @[@"otherRecommendHide", @"隐藏他人推荐锚点", @"b"],
        @[@"topicStickerHide", @"隐藏话题贴纸", @"b"],
        @[@"chapterHighlightsHide", @"隐藏章节亮点", @"b"],
        @[@"playbackBottomTransparent", @"播放底栏透明", @"b"],
        // 外观数值
        @[@"avatarAlpha", @"头像透明度%(0关)", @"d"],
        @[@"avatarScale", @"头像缩放%(0关,100原大)", @"d"],
        @[@"nicknameScale", @"昵称缩放%(0关)", @"d"],
        @[@"descriptionScale", @"文案缩放%(0关)", @"d"],
        @[@"musicAlpha", @"音乐转盘透明度%(0关)", @"d"],
        @[@"musicScale", @"音乐转盘缩放%(0关)", @"d"],
        @[@"interactionScale", @"互动列缩放%(0关)", @"d"],
        @[@"interactionAlpha", @"互动图标透明度%(0关)", @"d"],
        @[@"interactionLabelAlpha", @"互动数值透明度%(0关)", @"d"],
        @[@"followButtonAlpha", @"关注按钮透明度%(0关)", @"d"],
        @[@"innerNotiCorner", @"内推通知圆角pt(0关)", @"d"],
        @[@"glassTabCapsuleH", @"玻璃底栏胶囊高pt(0关)", @"d"],
        @[@"glassTabCapsuleL", @"玻璃底栏胶囊长pt(0关)", @"d"],
        @[@"glassTabPlusSize", @"底栏拍摄键大小pt(0关)", @"d"],
        @[@"topBarGlassH", @"顶栏玻璃高pt(0关)", @"d"],
        @[@"topBarGlassL", @"顶栏玻璃长pt(0关)", @"d"],
        @[@"progressBaseBottom", @"进度条距底pt(0关)", @"d"],
        @[@"relatedBarOffsetY", @"相关栏上移pt", @"d"],
        @[@"storyIndicatorOffsetY", @"故事指示器上移pt", @"d"],
        @[@"speedFloatScale", @"倍速悬浮钮缩放%(0关)", @"d"],
        // 玻璃面 / 其它开关
        @[@"innerNotiGlass", @"内推通知毛玻璃", @"b"],
        @[@"tipsGlass", @"提示气泡毛玻璃", @"b"],
        @[@"listenGlass", @"听抖音面板毛玻璃", @"b"],
        @[@"noteGlass", @"图文详情面板毛玻璃", @"b"],
        @[@"topChannelCapsule", @"顶栏频道玻璃胶囊", @"b"],
        @[@"glassTabCollapse", @"玻璃底栏滚动收起", @"b"],
        @[@"glassTabCollapseHideDot", @"底栏收起时隐藏红点", @"b"],
        @[@"doubleColumnImmersion", @"双列流沉浸(隐顶/底栏)", @"b"],
        @[@"progressPlayedOnly", @"进度仅强调已播段", @"b"],
        @[@"unreadDotStyle", @"未读徽标改圆点", @"b"],
        @[@"speedForce", @"倍速强制保持(用倍速钮档位)", @"b"],
        @[@"autoPlayLiveIdle", @"直播闲置自动下一条", @"b"],
        @[@"autoPlayLiveIdleSec", @"直播闲置秒数(0=60)", @"d"],
        @[@"autoPlayOwned", @"自己作品播完自动下一条", @"b"],
        @[@"sharePlate", @"分享图版(面板按钮存相册)", @"b"],
        @[@"settingsLock", @"本面板 PIN 锁", @"b"],
        @[@"settingsPIN", @"面板 PIN(4-8位数字)", @"s"],
        // 颜色 / 图标文本
        @[@"danmakuGradientHexes", @"弹幕渐变色表(#RRGGBB逗号分隔)", @"s"],
        @[@"publishTimeHex", @"发布时间颜色 #RRGGBB", @"s"],
        @[@"publishLocationHex", @"发布属地颜色 #RRGGBB", @"s"],
        @[@"publishGradientHexes", @"发布信息渐变色表(逗号分隔)", @"s"],
        @[@"tabIconSymbols", @"底栏图标SF(逗号分隔按序)", @"s"],
        @[@"plusIconSymbol", @"拍摄键图标SF名", @"s"],
        @[@"speedFloatSymbol", @"倍速钮图标SF名", @"s"],
      ];
    });
    return specs;
}
static BOOL AnyOn(void) {
    for (NSArray<NSString *> *s in Specs()) {
        if ([s[2] isEqualToString:@"b"] && On(s[0]) &&
            ![s[0] isEqualToString:@"settingsLock"] &&
            ![s[0] isEqualToString:@"sharePlate"]) return YES;
        if ([s[2] isEqualToString:@"d"] && Num(s[0]) != 0) return YES;
        if ([s[2] isEqualToString:@"s"] && Str(s[0]).length &&
            ![s[0] isEqualToString:@"settingsPIN"]) return YES;
    }
    return NO;
}

// 通用隐藏规则：key -> 类名关键词 / 可见文案（任一命中且几何合理）
static NSDictionary<NSString *, NSDictionary *> *HideRules(void) {
    static NSDictionary *rules;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
      rules = @{
        @"chatRemoveCall": @{@"cls": @[@"callbutton", @"voicecall", @"videocall"],
                             @"txt": @[@"语音通话", @"视频通话"]},
        @"chatRemoveMenu": @{@"cls": @[@"chatmore", @"moremenu", @"chatmenu"],
                             @"txt": @[]},
        @"chatRemoveUnread": @{@"cls": @[@"unreadtip", @"unreadbanner"],
                               @"txt": @[@"条未读", @"未读消息"]},
        @"chatPlayEntryHide": @{@"cls": @[@"playtogether", @"togetherentry"],
                                @"txt": @[@"一起看", @"一起玩", @"一起听"]},
        @"commentLocationHide": @{@"cls": @[@"commentlocation", @"iplocation"],
                                  @"txt": @[]},
        @"friendFastReplyHide": @{@"cls": @[@"fastreply", @"quickreplyentry"],
                                  @"txt": @[@"快回"]},
        @"friendFollowTagHide": @{@"cls": @[@"followtag"], @"txt": @[@"已关注", @"互相关注"]},
        @"friendRelationTagHide": @{@"cls": @[@"relationtag"], @"txt": @[@"朋友", @"好友"]},
        @"friendStoryTagHide": @{@"cls": @[@"storytag"], @"txt": @[@"限时日常", @"日常"]},
        @"friendSendMessageHide": @{@"cls": @[@"sendmessagebtn"],
                                    @"txt": @[@"发消息"]},
        @"messageSearchHide": @{@"cls": @[@"messagesearch"], @"txt": @[]},
        @"profileAddFriendHide": @{@"cls": @[@"addfriend"], @"txt": @[@"加好友", @"添加好友"]},
        @"profileAvatarPlusHide": @{@"cls": @[@"avatarplus", @"avataradd"], @"txt": @[]},
        @"profileCapsuleHide": @{@"cls": @[@"profilecapsule", @"capsuleentry"], @"txt": @[]},
        @"profileEditHide": @{@"cls": @[@"editprofile"], @"txt": @[@"编辑资料"]},
        @"profileSearchHide": @{@"cls": @[@"profilesearch"], @"txt": @[]},
        @"profileStatsHide": @{@"cls": @[@"profilestats", @"userdata"], @"txt": @[]},
        @"profileSwitchHide": @{@"cls": @[@"switchaccount"], @"txt": @[@"切换账号"]},
        @"profileVisitorHide": @{@"cls": @[@"visitorentry", @"profilevisitor"],
                                 @"txt": @[@"访客", @"谁看过我"]},
        @"searchVoiceHide": @{@"cls": @[@"voicesearch", @"searchvoice"],
                              @"txt": @[@"语音搜索"]},
        @"searchRankFooterHide": @{@"cls": @[@"rankfooter", @"hotrankfooter"], @"txt": @[]},
        @"riskNoticeHide": @{@"cls": @[@"risknotice", @"riskbanner"],
                             @"txt": @[@"风险提示", @"谨防诈骗"]},
        @"paidHide": @{@"cls": @[@"paidcontent", @"paidanchor"], @"txt": @[@"付费内容", @"付费观看"]},
        @"propHide": @{@"cls": @[@"propanchor", @"effectanchor"], @"txt": @[@"同款道具", @"同款特效"]},
        @"quickReplyHide": @{@"cls": @[@"quickreplyanchor"], @"txt": @[@"快捷回复"]},
        @"coCreatorHide": @{@"cls": @[@"cocreator", @"coauthor"], @"txt": @[@"共创"]},
        @"jianyingHide": @{@"cls": @[@"jianying"], @"txt": @[@"剪映"]},
        @"appDownloadHide": @{@"cls": @[@"appdownload", @"downloadanchor"],
                              @"txt": @[@"下载应用", @"立即下载"]},
        @"storeHide": @{@"cls": @[@"storeanchor", @"shopanchor"], @"txt": @[@"店铺", @"进店"]},
        @"selectedHide": @{@"cls": @[@"selectedanchor"], @"txt": @[@"精选"]},
        @"slidesTagHide": @{@"cls": @[@"slidestag"], @"txt": @[@"幻灯片"]},
        @"articleTagHide": @{@"cls": @[@"articletag", @"notetag"], @"txt": @[@"图文"]},
        @"gameTagHide": @{@"cls": @[@"gametag", @"gameanchor"], @"txt": @[@"小游戏", @"游戏"]},
        @"hotspotHide": @{@"cls": @[@"hotspotanchor"], @"txt": @[@"热点"]},
        @"locationAnchorHide": @{@"cls": @[@"locationanchor", @"poianchor"], @"txt": @[]},
        @"musicAnchorHide": @{@"cls": @[@"musicanchor"], @"txt": @[]},
        @"friendShareHide": @{@"cls": @[@"friendshareanchor"], @"txt": @[@"分享给朋友"]},
        @"otherRecommendHide": @{@"cls": @[@"otherrecommend", @"userrecommend"],
                                 @"txt": @[@"相关推荐", @"为你推荐"]},
        @"topicStickerHide": @{@"cls": @[@"topicsticker", @"challengesticker"], @"txt": @[]},
        @"chapterHighlightsHide": @{@"cls": @[@"chapterhighlight"], @"txt": @[@"章节亮点", @"精彩章节"]},
      };
    });
    return rules;
}

#pragma mark - 原值存取 / 恢复

static char kOrig, kPanelKey;
static NSHashTable<UIView *> *Touched(void) {
    static NSHashTable *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [NSHashTable weakObjectsHashTable]; });
    return t;
}
static NSMutableDictionary *Orig(UIView *v, BOOL create) {
    NSMutableDictionary *d = objc_getAssociatedObject(v, &kOrig);
    if (!d && create) {
        d = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(v, &kOrig, d, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return d;
}
static void Touch(UIView *v) {
    NSMutableDictionary *d = Orig(v, YES);
    if (d[@"hidden"]) return;
    d[@"hidden"] = @(v.hidden);
    d[@"alpha"] = @(v.alpha);
    d[@"transform"] = [NSValue valueWithCGAffineTransform:v.transform];
    d[@"corner"] = @(v.layer.cornerRadius);
    d[@"bg"] = v.backgroundColor ?: (id)[NSNull null];
    if ([v isKindOfClass:[UILabel class]]) {
        d[@"text"] = ((UILabel *)v).text ?: (id)[NSNull null];
        d[@"textColor"] = ((UILabel *)v).textColor ?: (id)[NSNull null];
    }
    if ([v isKindOfClass:[UIImageView class]])
        d[@"image"] = ((UIImageView *)v).image ?: (id)[NSNull null];
    [Touched() addObject:v];
}
static const NSInteger kGlassTag = 0x47415001; // 'GAP'
static void RestoreAll(void) {
    for (UIView *v in Touched().allObjects) {
        NSMutableDictionary *d = Orig(v, NO);
        if (!d) continue;
        v.hidden = [d[@"hidden"] boolValue];
        v.alpha = [d[@"alpha"] doubleValue];
        v.transform = [d[@"transform"] CGAffineTransformValue];
        v.layer.cornerRadius = [d[@"corner"] doubleValue];
        v.backgroundColor = d[@"bg"] == [NSNull null] ? nil : d[@"bg"];
        if ([v isKindOfClass:[UILabel class]]) {
            if (d[@"text"]) ((UILabel *)v).text =
                d[@"text"] == [NSNull null] ? nil : d[@"text"];
            if (d[@"textColor"] && d[@"textColor"] != [NSNull null])
                ((UILabel *)v).textColor = d[@"textColor"];
        }
        if ([v isKindOfClass:[UIImageView class]] && d[@"image"])
            ((UIImageView *)v).image =
                d[@"image"] == [NSNull null] ? nil : d[@"image"];
        [[v viewWithTag:kGlassTag] removeFromSuperview];
        objc_setAssociatedObject(v, &kOrig, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [Touched() removeAllObjects];
}

#pragma mark - 视图树工具

static UIWindow *KeyWindow(void) {
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows)
            if (w.isKeyWindow) return w;
    }
    return UIApplication.sharedApplication.windows.firstObject;
}
static NSArray<UIView *> *AllViews(UIWindow *win) {
    NSMutableArray *out = [NSMutableArray array];
    if (!win) return out;
    NSMutableArray<NSArray *> *stack = [NSMutableArray arrayWithObject:@[win, @0]];
    while (stack.count && out.count < 3500) {
        NSArray *it = stack.lastObject; [stack removeLastObject];
        UIView *v = it[0]; NSInteger depth = [it[1] integerValue];
        if (v.tag == kGlassTag) continue;
        [out addObject:v];
        if (depth >= 16) continue;
        for (UIView *sub in v.subviews)
            [stack addObject:@[sub, @(depth + 1)]];
    }
    return out;
}
static NSString *Cls(UIView *v) {
    return NSStringFromClass(v.class).lowercaseString;
}
static BOOL ClsHas(UIView *v, NSString *n) { return [Cls(v) containsString:n]; }
static BOOL ClsHasAny(UIView *v, NSArray<NSString *> *ns) {
    for (NSString *n in ns) if (ClsHas(v, n)) return YES;
    return NO;
}
static NSString *TextOf(UIView *v) {
    if ([v isKindOfClass:[UILabel class]]) return ((UILabel *)v).text ?: @"";
    if ([v isKindOfClass:[UIButton class]])
        return [(UIButton *)v titleForState:UIControlStateNormal] ?: @"";
    return v.accessibilityLabel ?: @"";
}
static CGRect FrameW(UIView *v) {
    return v.window ? [v convertRect:v.bounds toView:v.window] : v.frame;
}
static UIColor *HexColor(NSString *hex) {
    if (hex.length != 7 || ![hex hasPrefix:@"#"]) return nil;
    unsigned val = 0;
    if (![[NSScanner scannerWithString:[hex substringFromIndex:1]]
            scanHexInt:&val]) return nil;
    return [UIColor colorWithRed:((val >> 16) & 0xFF) / 255.0
                           green:((val >> 8) & 0xFF) / 255.0
                            blue:(val & 0xFF) / 255.0 alpha:1];
}
static AVPlayer *FindPlayer(NSArray<UIView *> *views) {
    for (UIView *v in views) {
        NSMutableArray<CALayer *> *stack =
            [NSMutableArray arrayWithObject:v.layer];
        int guard = 0;
        while (stack.count && guard++ < 120) {
            CALayer *l = stack.lastObject; [stack removeLastObject];
            if ([l isKindOfClass:[AVPlayerLayer class]] &&
                ((AVPlayerLayer *)l).player)
                return ((AVPlayerLayer *)l).player;
            for (CALayer *sub in l.sublayers) [stack addObject:sub];
        }
    }
    return nil;
}
static void AddGlass(UIView *v, CGFloat corner) {
    if ([v viewWithTag:kGlassTag]) return;
    Touch(v);
    UIVisualEffectView *frost = [[UIVisualEffectView alloc]
        initWithEffect:[UIBlurEffect effectWithStyle:
                        UIBlurEffectStyleSystemMaterial]];
    frost.tag = kGlassTag;
    frost.userInteractionEnabled = NO;
    frost.alpha = 0.85;
    frost.frame = v.bounds;
    frost.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                             UIViewAutoresizingFlexibleHeight;
    frost.layer.cornerRadius = corner;
    frost.layer.masksToBounds = YES;
    [v insertSubview:frost atIndex:0];
}

#pragma mark - 扫描应用

static NSDate *gLiveSeenAt;
static BOOL gOwnedSwipedForEnd = NO;

static void SwipeNext(UIWindow *win) {
    // 找全屏纵向滚动容器，程序化翻一页（可下滑回看）
    for (UIView *v in AllViews(win)) {
        if (![v isKindOfClass:[UIScrollView class]]) continue;
        UIScrollView *sv = (UIScrollView *)v;
        CGRect f = FrameW(sv);
        if (f.size.height < win.bounds.size.height * 0.7) continue;
        if (sv.contentSize.height <= f.size.height + 10) continue;
        CGPoint target = CGPointMake(sv.contentOffset.x,
            MIN(sv.contentOffset.y + f.size.height,
                sv.contentSize.height - f.size.height));
        [sv setContentOffset:target animated:YES];
        return;
    }
}

static void Scan(void) {
    UIWindow *win = KeyWindow();
    if (!win) return;
    RestoreAll();
    NSArray<UIView *> *views = AllViews(win);
    CGFloat W = win.bounds.size.width, H = win.bounds.size.height;

    // 收集上下文
    BOOL inChat = NO, inProfile = NO, inMessage = NO, inFriend = NO,
         inSearch = NO, inLive = NO, inDouble = NO, ownedMarker = NO;
    for (UIView *v in views) {
        NSString *c = Cls(v);
        if ([c containsString:@"chat"] || [c containsString:@"conversation"]) inChat = YES;
        if ([c containsString:@"profile"]) inProfile = YES;
        if ([c containsString:@"message"]) inMessage = YES;
        if ([c containsString:@"friend"]) inFriend = YES;
        if ([c containsString:@"search"]) inSearch = YES;
        if ([c containsString:@"live"]) inLive = YES;
        if ([c containsString:@"doublecolumn"] || [c containsString:@"waterfall"]) inDouble = YES;
        NSString *t = TextOf(v);
        if ([t containsString:@"我的作品"] || [t containsString:@"已发布"]) ownedMarker = YES;
    }

    NSArray<NSString *> *commentTabs = List(@"commentTabsHide");
    NSArray<NSString *> *commentTags = List(@"commentTopTagsHide");
    NSArray<NSString *> *shareHide = List(@"shareHideTexts");
    NSDictionary *commentRename = MapOf(@"commentRenameMap");
    NSDictionary *catalogRename = MapOf(@"catalogRenameMap");
    NSMutableArray<UIColor *> *gradient = [NSMutableArray array];
    for (NSString *h in List(@"danmakuGradientHexes")) {
        UIColor *c = HexColor(h); if (c) [gradient addObject:c];
    }
    NSMutableArray<UIColor *> *pubGradient = [NSMutableArray array];
    for (NSString *h in List(@"publishGradientHexes")) {
        UIColor *c = HexColor(h); if (c) [pubGradient addObject:c];
    }
    UIColor *pubTimeColor = HexColor(Str(@"publishTimeHex"));
    UIColor *pubLocColor = HexColor(Str(@"publishLocationHex"));
    NSArray<NSString *> *tabSymbols = List(@"tabIconSymbols");
    NSInteger tabIconIdx = 0;
    double commentCols = Num(@"commentMenuColumns");
    double feedCols = Num(@"feedMenuColumns");

    for (UIView *v in views) {
        if (v == win || v.hidden) continue;
        CGRect f = FrameW(v);
        if (f.size.width <= 0 || f.size.height <= 0) continue;
        NSString *c = Cls(v);
        NSString *text = TextOf(v);
        BOOL isLabel = [v isKindOfClass:[UILabel class]];
        BOOL small = f.size.height <= 110 && f.size.width <= W * 0.98;
        BOOL topZone = f.origin.y < 130;
        BOOL bottomZone = f.origin.y + f.size.height > H - 130;
        BOOL rightZone = f.origin.x > W * 0.72;

        // 通用隐藏规则
        if (small) {
            for (NSString *key in HideRules()) {
                if (!On(key)) continue;
                NSDictionary *rule = HideRules()[key];
                BOOL hit = ClsHasAny(v, rule[@"cls"]);
                if (!hit && text.length) {
                    for (NSString *t in rule[@"txt"])
                        if ([text containsString:t]) { hit = YES; break; }
                }
                // 文案命中只作用于小元素，避免误藏大容器
                if (hit && (f.size.height <= 70 ||
                            ClsHasAny(v, @[@"cell", @"item", @"entry", @"button",
                                           @"tag", @"sticker", @"anchor", @"bar"]))) {
                    Touch(v); v.hidden = YES;
                }
            }
        }
        if (v.hidden) continue;

        // 区域限定隐藏
        if (inChat && topZone) {
            if (On(@"chatRemoveBack") && f.origin.x < 70 &&
                [v isKindOfClass:[UIControl class]]) { Touch(v); v.hidden = YES; continue; }
            if (On(@"chatTopBlur") && f.size.width > W * 0.8 &&
                f.size.height < 130) AddGlass(v, 0);
            if (On(@"chatTopCenter") && isLabel && text.length &&
                f.size.width < W * 0.7) {
                Touch(v);
                v.transform = CGAffineTransformMakeTranslation(
                    (W - f.size.width) / 2 - f.origin.x, 0);
            }
        }
        if (On(@"chatGroupNoExpand") && inChat &&
            (ClsHas(v, @"groupzone") || ClsHas(v, @"groupfold")) && small) {
            Touch(v); v.hidden = YES; continue;
        }
        if (On(@"chatInputGlass") && inChat && bottomZone &&
            (ClsHas(v, @"input") || ClsHas(v, @"toolbar")) &&
            f.size.width > W * 0.7) AddGlass(v, 16);
        if (On(@"chatVideoBottomHide") && inChat && bottomZone &&
            ClsHas(v, @"bottombar")) { Touch(v); v.hidden = YES; continue; }
        if (On(@"commentMediaBottomHide") && bottomZone &&
            ClsHasAny(v, @[@"commentmedia", @"mediabottom"])) {
            Touch(v); v.hidden = YES; continue;
        }
        if (inFriend && On(@"friendAvatarEntryHide") &&
            ClsHas(v, @"avatarentry") && small) { Touch(v); v.hidden = YES; continue; }
        if (inMessage && topZone) {
            if (On(@"messagePlusHide") && rightZone &&
                [v isKindOfClass:[UIControl class]]) { Touch(v); v.hidden = YES; continue; }
            if (On(@"messageSideBarHide") && f.origin.x < 70 &&
                [v isKindOfClass:[UIControl class]]) { Touch(v); v.hidden = YES; continue; }
        }
        if (inMessage && On(@"messageFriendAvatarHide") &&
            ClsHas(v, @"friendavatar") && small) { Touch(v); v.hidden = YES; continue; }
        if (inProfile && topZone) {
            if (On(@"profileSearchHide") && rightZone &&
                [v isKindOfClass:[UIControl class]] &&
                [text containsString:@"搜索"]) { Touch(v); v.hidden = YES; continue; }
            if (On(@"profileSideBarHide") && f.origin.x < 70 &&
                [v isKindOfClass:[UIControl class]]) { Touch(v); v.hidden = YES; continue; }
        }
        if (inSearch && topZone && On(@"searchVoiceHide") && rightZone &&
            ClsHasAny(v, @[@"voice", @"mic"])) { Touch(v); v.hidden = YES; continue; }
        if (topZone && On(@"topBarSearchHide") && rightZone &&
            (ClsHas(v, @"search") || [text isEqualToString:@"搜索"]) && small) {
            Touch(v); v.hidden = YES; continue;
        }
        if (topZone && On(@"topBarSideBarHide") && f.origin.x < 70 &&
            ClsHasAny(v, @[@"sidebar", @"menuentry"])) { Touch(v); v.hidden = YES; continue; }
        if (topZone && On(@"detailReturnHide") && f.origin.x < 70 &&
            ClsHasAny(v, @[@"detailback", @"returnbutton"])) {
            Touch(v); v.hidden = YES; continue;
        }
        if (On(@"doubleColumnImmersion") && inDouble &&
            (ClsHasAny(v, @[@"tabbar"]) && bottomZone ||
             (topZone && ClsHasAny(v, @[@"topbar", @"channelbar"])))) {
            Touch(v); v.alpha = 0; continue;
        }
        if (On(@"playbackBottomTransparent") && bottomZone &&
            ClsHasAny(v, @[@"bottombar", @"relatedbar", @"bottomcontainer"]) &&
            f.size.width > W * 0.8) {
            Touch(v); v.backgroundColor = UIColor.clearColor;
        }
        if (On(@"feedMenuNoPanel") &&
            ClsHasAny(v, @[@"menupanel", @"longpresspanel", @"actionpanel"])) {
            Touch(v); v.backgroundColor = UIColor.clearColor;
            for (UIView *sub in v.subviews)
                if ([sub isKindOfClass:[UIVisualEffectView class]]) {
                    Touch(sub); sub.hidden = YES;
                }
        }

        // 按名隐藏 / 改名（标签与按钮文案精确或包含命中）
        if (isLabel && text.length && small) {
            for (NSString *n in commentTabs)
                if ([text isEqualToString:n]) { Touch(v); v.hidden = YES; }
            for (NSString *n in commentTags)
                if ([text isEqualToString:n]) { Touch(v); v.hidden = YES; }
            for (NSString *n in shareHide)
                if ([text containsString:n]) { Touch(v); v.hidden = YES; }
            if (v.hidden) continue;
            NSString *renamed = commentRename[text] ?: catalogRename[text];
            if (!renamed && Str(@"profileSettingsEntryName").length &&
                [text isEqualToString:@"设置"] && inProfile)
                renamed = Str(@"profileSettingsEntryName");
            if (renamed) { Touch(v); ((UILabel *)v).text = renamed; }
        }

        // 菜单宫格列数：菜单类 collection 的 flow layout 改 item 宽
        double cols = 0;
        if ([v isKindOfClass:[UICollectionView class]]) {
            if (commentCols >= 2 && ClsHas(v, @"comment")) cols = commentCols;
            else if (feedCols >= 2 &&
                     ClsHasAny(v, @[@"menu", @"action", @"longpress"]))
                cols = feedCols;
            if (cols >= 2) {
                UICollectionViewFlowLayout *layout =
                    (UICollectionViewFlowLayout *)
                    ((UICollectionView *)v).collectionViewLayout;
                if ([layout isKindOfClass:[UICollectionViewFlowLayout class]]) {
                    CGFloat spacing = layout.minimumInteritemSpacing;
                    CGFloat iw = (f.size.width - spacing * (cols + 1)) / cols;
                    if (iw > 30 && fabs(layout.itemSize.width - iw) > 1) {
                        layout.itemSize = CGSizeMake(iw, layout.itemSize.height);
                        [layout invalidateLayout];
                    }
                }
            }
        }

        // 玻璃面
        if (On(@"innerNotiGlass") &&
            ClsHasAny(v, @[@"innernotification", @"innernoti", @"toastbanner"]))
            AddGlass(v, Num(@"innerNotiCorner") > 0 ? Num(@"innerNotiCorner") : 14);
        if (Num(@"innerNotiCorner") > 0 &&
            ClsHasAny(v, @[@"innernotification", @"innernoti"])) {
            Touch(v); v.layer.cornerRadius = Num(@"innerNotiCorner");
            v.layer.masksToBounds = YES;
        }
        if (On(@"tipsGlass") && ClsHasAny(v, @[@"tipsview", @"tipbubble", @"hintbubble"]))
            AddGlass(v, 12);
        if (On(@"listenGlass") && ClsHasAny(v, @[@"listen", @"audiofeed"]) &&
            f.size.width > W * 0.7 && f.size.height > 60)
            AddGlass(v, 18);
        if (On(@"noteGlass") && ClsHasAny(v, @[@"notedetail", @"imagedetail"]) &&
            f.size.width > W * 0.7 && f.size.height > 60)
            AddGlass(v, 18);
        if (On(@"topChannelCapsule") && topZone &&
            ClsHasAny(v, @[@"channelbar", @"topchannel", @"channeltab"]))
            AddGlass(v, f.size.height / 2);
        double topGlassH = Num(@"topBarGlassH"), topGlassL = Num(@"topBarGlassL");
        if ((topGlassH > 0 || topGlassL > 0) && topZone &&
            ClsHasAny(v, @[@"topbar", @"navigationbar"]) &&
            f.size.width > W * 0.8) {
            Touch(v);
            CGFloat sx = topGlassL > 0 ? MIN(topGlassL, W) / f.size.width : 1;
            CGFloat sy = topGlassH > 0 ? topGlassH / f.size.height : 1;
            v.transform = CGAffineTransformMakeScale(sx, sy);
        }

        // 底栏：胶囊尺寸 / 拍摄键 / 图标 / 收起
        BOOL isTabBar = ClsHas(v, @"tabbar") && bottomZone;
        if (isTabBar) {
            double capH = Num(@"glassTabCapsuleH"), capL = Num(@"glassTabCapsuleL");
            if (capH > 0 || capL > 0) {
                Touch(v);
                CGFloat sx = capL > 0 ? MIN(capL, W) / f.size.width : 1;
                CGFloat sy = capH > 0 ? capH / f.size.height : 1;
                v.transform = CGAffineTransformMakeScale(sx, sy);
            }
            if (On(@"glassTabCollapse")) {
                // 以当前滚动偏移判定：内容已滚动则收起（缩小+下移）
                BOOL scrolled = NO;
                for (UIView *o in views)
                    if ([o isKindOfClass:[UIScrollView class]] &&
                        ((UIScrollView *)o).contentOffset.y > 80) { scrolled = YES; break; }
                if (scrolled) {
                    Touch(v);
                    v.transform = CGAffineTransformConcat(
                        CGAffineTransformMakeScale(0.82, 0.82),
                        CGAffineTransformMakeTranslation(0, 10));
                    if (On(@"glassTabCollapseHideDot"))
                        for (UIView *sub in v.subviews)
                            if (ClsHasAny(sub, @[@"badge", @"dot", @"reddot"])) {
                                Touch(sub); sub.hidden = YES;
                            }
                }
            }
        }
        if (bottomZone && fabs(f.origin.x + f.size.width / 2 - W / 2) < 40 &&
            [v isKindOfClass:[UIControl class]] && f.size.width < 90) {
            double plusSize = Num(@"glassTabPlusSize");
            if (plusSize > 0 && f.size.width > 0) {
                Touch(v);
                CGFloat s = plusSize / f.size.width;
                v.transform = CGAffineTransformMakeScale(s, s);
            }
            if (Str(@"plusIconSymbol").length)
                for (UIView *sub in v.subviews)
                    if ([sub isKindOfClass:[UIImageView class]]) {
                        UIImage *img = [UIImage systemImageNamed:Str(@"plusIconSymbol")];
                        if (img) { Touch(sub); ((UIImageView *)sub).image = img; }
                        break;
                    }
        }
        if (tabSymbols.count && bottomZone &&
            [v isKindOfClass:[UIControl class]] && f.size.width < 110 &&
            f.size.height < 80 && tabIconIdx < (NSInteger)tabSymbols.count) {
            for (UIView *sub in v.subviews)
                if ([sub isKindOfClass:[UIImageView class]]) {
                    UIImage *img = [UIImage systemImageNamed:tabSymbols[tabIconIdx]];
                    if (img) { Touch(sub); ((UIImageView *)sub).image = img; }
                    tabIconIdx++;
                    break;
                }
        }

        // 未读徽标改圆点：隐藏数字、缩成小圆
        if (On(@"unreadDotStyle") &&
            ClsHasAny(v, @[@"badge", @"unreadcount"]) && f.size.width < 60) {
            Touch(v);
            if (isLabel) ((UILabel *)v).text = @"";
            v.layer.cornerRadius = MIN(f.size.width, f.size.height) / 2;
            v.layer.masksToBounds = YES;
            v.transform = CGAffineTransformMakeScale(0.55, 0.55);
        }

        // 播放页元素透明/缩放（右侧互动列、头像、昵称、文案、音乐、关注）
        static NSArray *rows;
        static dispatch_once_t rowsOnce;
        dispatch_once(&rowsOnce, ^{
            rows = @[
              @[@"avatarAlpha", @"avatarScale", @[@"avatarview", @"playavatar"]],
              @[@"", @"nicknameScale", @[@"nickname", @"authorname"]],
              @[@"", @"descriptionScale", @[@"descriptionlabel", @"captionlabel"]],
              @[@"musicAlpha", @"musicScale", @[@"musiccover", @"musicdisc"]],
              @[@"interactionAlpha", @"interactionScale",
                @[@"interactionview", @"actionbar", @"rightbar"]],
              @[@"followButtonAlpha", @"", @[@"followbutton", @"followprompt"]],
            ];
        });
        for (NSArray *r in rows) {
            if (!ClsHasAny(v, r[2])) continue;
            double a = [r[0] length] ? Num(r[0]) : 0;
            double s = [r[1] length] ? Num(r[1]) : 0;
            if (a > 0 && a < 100) { Touch(v); v.alpha = a / 100.0; }
            if (s > 0 && s != 100) {
                Touch(v);
                CGFloat k = MAX(0.3, MIN(2.0, s / 100.0));
                v.transform = CGAffineTransformMakeScale(k, k);
            }
        }
        if (Num(@"interactionLabelAlpha") > 0 && Num(@"interactionLabelAlpha") < 100 &&
            isLabel && rightZone && text.length &&
            [[NSCharacterSet decimalDigitCharacterSet]
                characterIsMember:[text characterAtIndex:0]]) {
            Touch(v); v.alpha = Num(@"interactionLabelAlpha") / 100.0;
        }

        // 进度 / 相关栏 / 故事指示器偏移
        if (ClsHasAny(v, @[@"progressslider", @"progressbar", @"progressview"])) {
            if (Num(@"progressBaseBottom") > 0) {
                Touch(v);
                CGFloat dy = (H - Num(@"progressBaseBottom")) -
                             (f.origin.y + f.size.height);
                v.transform = CGAffineTransformMakeTranslation(0, dy);
            }
            if (On(@"progressPlayedOnly")) { Touch(v); v.alpha = 0.9; }
        }
        if (Num(@"relatedBarOffsetY") != 0 &&
            ClsHasAny(v, @[@"relatedbar", @"relatedsearch", @"relatedvideo"])) {
            Touch(v);
            v.transform = CGAffineTransformMakeTranslation(
                0, -Num(@"relatedBarOffsetY"));
        }
        if (Num(@"storyIndicatorOffsetY") != 0 &&
            ClsHasAny(v, @[@"storyindicator", @"pageindicator", @"dotsindicator"])) {
            Touch(v);
            v.transform = CGAffineTransformMakeTranslation(
                0, -Num(@"storyIndicatorOffsetY"));
        }

        // 弹幕渐变 / 发布信息颜色
        if (gradient.count && isLabel && text.length &&
            ClsHasAny(v, @[@"danmaku", @"barrage"])) {
            Touch(v);
            ((UILabel *)v).textColor =
                gradient[ABS((NSInteger)text.hash) % (NSInteger)gradient.count];
        }
        if (isLabel && text.length && (pubTimeColor || pubLocColor || pubGradient.count)) {
            BOOL looksTime = [text rangeOfString:@"20"].location != NSNotFound &&
                             [text containsString:@"-"];
            BOOL looksLoc = [text containsString:@"IP属地"] ||
                            [text hasPrefix:@"·"];
            if (looksTime || looksLoc) {
                Touch(v);
                UIColor *col = pubGradient.count
                    ? pubGradient[ABS((NSInteger)text.hash) %
                                  (NSInteger)pubGradient.count]
                    : (looksTime ? pubTimeColor : pubLocColor);
                if (col) ((UILabel *)v).textColor = col;
            }
        }

        // 倍速悬浮钮外观（ExtraKiller 的按钮靠 tag/文案识别）
        if ((Num(@"speedFloatScale") > 0 || Str(@"speedFloatSymbol").length) &&
            [v isKindOfClass:[UIButton class]] &&
            [text containsString:@"x"] && f.size.width < 90 &&
            f.origin.y > H * 0.3) {
            if (Num(@"speedFloatScale") > 0 && Num(@"speedFloatScale") != 100) {
                Touch(v);
                CGFloat k = MAX(0.4, MIN(2.0, Num(@"speedFloatScale") / 100.0));
                v.transform = CGAffineTransformMakeScale(k, k);
            }
            if (Str(@"speedFloatSymbol").length) {
                UIImage *img = [UIImage systemImageNamed:Str(@"speedFloatSymbol")];
                if (img) [(UIButton *)v setImage:img forState:UIControlStateNormal];
            }
        }
    }

    // 倍速强制保持：读 extra.killer.speedFloatList 首档外当前档位不可知，
    // 用 gap 自有记录：面板外以播放器当前 rate 为准被改动后恢复。
    AVPlayer *player = FindPlayer(views);
    if (On(@"speedForce") && player && player.rate > 0) {
        static float gForcedRate = 0;
        // 首次见到非 1 档位即锁定；之后被宿主重置则恢复
        if (player.rate != 1.0f) gForcedRate = player.rate;
        else if (gForcedRate > 0 && gForcedRate != 1.0f)
            player.rate = gForcedRate;
    }
    // 直播闲置 / 自己作品播完自动下一条
    if (On(@"autoPlayLiveIdle") && inLive) {
        if (!gLiveSeenAt) gLiveSeenAt = [NSDate date];
        double idle = Num(@"autoPlayLiveIdleSec") > 0
                          ? Num(@"autoPlayLiveIdleSec") : 60;
        if ([[NSDate date] timeIntervalSinceDate:gLiveSeenAt] > idle) {
            SwipeNext(win);
            gLiveSeenAt = [NSDate date];
        }
    } else {
        gLiveSeenAt = nil;
    }
    if (On(@"autoPlayOwned") && ownedMarker && player && player.currentItem) {
        double cur = CMTimeGetSeconds(player.currentTime);
        double dur = CMTimeGetSeconds(player.currentItem.duration);
        if (isfinite(cur) && isfinite(dur) && dur > 0 && cur >= dur - 0.3) {
            if (!gOwnedSwipedForEnd) { SwipeNext(win); gOwnedSwipedForEnd = YES; }
        } else if (cur < dur - 2) {
            gOwnedSwipedForEnd = NO;
        }
    }
}

#pragma mark - 分享图版 / 配置快照撤销

static void SaveSharePlate(void) {
    if (!On(@"sharePlate")) { DYLToast(@"先打开「分享图版」"); return; }
    UIWindow *win = KeyWindow();
    if (!win) return;
    CGSize size = win.bounds.size;
    UIGraphicsBeginImageContextWithOptions(size, YES, 0);
    [win drawViewHierarchyInRect:win.bounds afterScreenUpdates:NO];
    UIImage *shot = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (!shot) { DYLToast(@"截图失败"); return; }
    // 加白边图版 + 底部留白条
    CGFloat pad = 36, footer = 90;
    CGSize canvas = CGSizeMake(size.width + pad * 2,
                               size.height + pad * 2 + footer);
    UIGraphicsBeginImageContextWithOptions(canvas, YES, 0);
    [UIColor.whiteColor setFill];
    UIRectFill(CGRectMake(0, 0, canvas.width, canvas.height));
    [shot drawInRect:CGRectMake(pad, pad, size.width, size.height)];
    NSString *stamp = [NSDateFormatter localizedStringFromDate:[NSDate date]
        dateStyle:NSDateFormatterMediumStyle
        timeStyle:NSDateFormatterShortStyle];
    [stamp drawInRect:CGRectMake(pad, pad + size.height + 28,
                                 size.width, 40)
       withAttributes:@{NSFontAttributeName:
                            [UIFont systemFontOfSize:26],
                        NSForegroundColorAttributeName:
                            UIColor.darkGrayColor}];
    UIImage *plate = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (!plate) { DYLToast(@"生成图版失败"); return; }
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly
        handler:^(PHAuthorizationStatus status) {
        if (status != PHAuthorizationStatusAuthorized &&
            status != PHAuthorizationStatusLimited) {
            dispatch_async(dispatch_get_main_queue(),
                           ^{ DYLToast(@"相册权限未授权"); });
            return;
        }
        [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
            [PHAssetCreationRequest creationRequestForAssetFromImage:plate];
        } completionHandler:^(BOOL ok, NSError *err) {
            dispatch_async(dispatch_get_main_queue(),
                           ^{ DYLToast(ok ? @"图版已存相册" : @"保存失败"); });
        }];
    }];
}

static NSString *const kSnapshotKey = @"gap.killer.snapshotJSON";
static void SnapshotConfig(void) {
    NSDictionary *all = DYLDefaults().dictionaryRepresentation;
    NSMutableDictionary *keep = [NSMutableDictionary dictionary];
    for (NSString *key in all) {
        if ([key isEqualToString:kSnapshotKey]) continue;
        if ([key hasPrefix:@"gap."] || [key hasPrefix:@"extra."] ||
            [key hasPrefix:@"visual."] || [key hasPrefix:@"tool."] ||
            [key hasPrefix:@"filter."] || [key hasPrefix:@"comment."] ||
            [key hasPrefix:@"chat."] || [key hasPrefix:@"live."]) {
            NSString *lower = key.lowercaseString;
            if ([lower containsString:@"key"] || [lower containsString:@"token"] ||
                [lower containsString:@"secret"] || [lower containsString:@"pin"])
                continue;
            keep[key] = all[key];
        }
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:keep
                                                   options:0 error:nil];
    if (!data) { DYLToast(@"快照失败"); return; }
    DYLSetString(kSnapshotKey,
                 [[NSString alloc] initWithData:data
                                       encoding:NSUTF8StringEncoding]);
    DYLToast([NSString stringWithFormat:@"已快照 %lu 项配置",
              (unsigned long)keep.count]);
}
static void UndoConfig(void) {
    NSString *json = DYLString(kSnapshotKey);
    if (!json.length) { DYLToast(@"没有可撤销的快照"); return; }
    NSDictionary *keep = [NSJSONSerialization
        JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding]
                   options:0 error:nil];
    if (![keep isKindOfClass:[NSDictionary class]]) {
        DYLToast(@"快照损坏"); return;
    }
    for (NSString *key in keep) {
        id val = keep[key];
        if ([val isKindOfClass:[NSNumber class]]) {
            // BOOL 与 double 无法区分：整数 0/1 按 BOOL，其余按 double
            double d = [val doubleValue];
            if (d == 0 || d == 1) DYLSetBool(key, d != 0);
            else DYLSetDouble(key, d);
        } else if ([val isKindOfClass:[NSString class]]) {
            DYLSetString(key, val);
        }
    }
    DYLPostSettingsChanged(nil);
    DYLiteGapKillerRefresh();
    DYLToast([NSString stringWithFormat:@"已恢复 %lu 项配置",
              (unsigned long)keep.count]);
}

#pragma mark - 设置面板

@interface DYGapPanelVC : UIViewController
@end
@implementation DYGapPanelVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"DYKiller 缺口补齐";
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    for (UIView *sub in self.view.subviews.copy) [sub removeFromSuperview];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                             target:self action:@selector(close)];
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                              UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:scroll];
    CGFloat w = self.view.bounds.size.width, y = 16;
    NSArray<NSArray<NSString *> *> *actions = @[
        @[@"保存分享图版到相册", @"plate"],
        @[@"配置快照(撤销前先点)", @"snapshot"],
        @[@"撤销恢复到快照", @"undo"],
    ];
    for (NSArray<NSString *> *a in actions) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.frame = CGRectMake(16, y, w - 32, 40);
        b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        [b setTitle:a[0] forState:UIControlStateNormal];
        objc_setAssociatedObject(b, &kPanelKey, a[1],
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [b addTarget:self action:@selector(action:)
            forControlEvents:UIControlEventTouchUpInside];
        [scroll addSubview:b];
        y += 44;
    }
    for (NSArray<NSString *> *s in Specs()) {
        UILabel *label = [[UILabel alloc]
            initWithFrame:CGRectMake(16, y, w - 130, 36)];
        label.text = s[1];
        label.font = [UIFont systemFontOfSize:14];
        label.numberOfLines = 2;
        [scroll addSubview:label];
        if ([s[2] isEqualToString:@"b"]) {
            UISwitch *sw = [[UISwitch alloc]
                initWithFrame:CGRectMake(w - 72, y + 2, 52, 32)];
            sw.on = On(s[0]);
            objc_setAssociatedObject(sw, &kPanelKey, s[0],
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [sw addTarget:self action:@selector(toggle:)
                forControlEvents:UIControlEventValueChanged];
            [scroll addSubview:sw];
        } else {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
            b.frame = CGRectMake(w - 118, y, 102, 36);
            b.contentHorizontalAlignment =
                UIControlContentHorizontalAlignmentRight;
            NSString *val;
            if ([s[0] isEqualToString:@"settingsPIN"])
                val = Str(s[0]).length ? @"已设置" : @"未设置";
            else if ([s[2] isEqualToString:@"d"])
                val = [NSString stringWithFormat:@"%g", Num(s[0])];
            else
                val = Str(s[0]).length ? Str(s[0]) : @"未设置";
            [b setTitle:val forState:UIControlStateNormal];
            b.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
            objc_setAssociatedObject(b, &kPanelKey, s,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [b addTarget:self action:@selector(edit:)
                forControlEvents:UIControlEventTouchUpInside];
            [scroll addSubview:b];
        }
        y += 44;
    }
    scroll.contentSize = CGSizeMake(w, y + 60);
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)action:(UIButton *)b {
    NSString *name = objc_getAssociatedObject(b, &kPanelKey);
    if ([name isEqualToString:@"plate"]) SaveSharePlate();
    else if ([name isEqualToString:@"snapshot"]) SnapshotConfig();
    else if ([name isEqualToString:@"undo"]) UndoConfig();
}
- (void)toggle:(UISwitch *)sw {
    NSString *name = objc_getAssociatedObject(sw, &kPanelKey);
    DYLSetBool(K(name), sw.isOn);
    DYLPostSettingsChanged(K(name));
    DYLiteGapKillerRefresh();
}
- (void)edit:(UIButton *)b {
    NSArray<NSString *> *s = objc_getAssociatedObject(b, &kPanelKey);
    UIAlertController *ac = [UIAlertController
        alertControllerWithTitle:s[1] message:nil
                  preferredStyle:UIAlertControllerStyleAlert];
    BOOL isPIN = [s[0] isEqualToString:@"settingsPIN"];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = isPIN ? @"" : ([s[2] isEqualToString:@"d"]
            ? [NSString stringWithFormat:@"%g", Num(s[0])] : Str(s[0]));
        if ([s[2] isEqualToString:@"d"] || isPIN)
            tf.keyboardType = UIKeyboardTypeDecimalPad;
        tf.secureTextEntry = isPIN;
    }];
    __weak typeof(self) weak = self;
    __weak UIAlertController *weakAC = ac;
    [ac addAction:[UIAlertAction actionWithTitle:@"保存"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *val = weakAC.textFields.firstObject.text ?: @"";
        if ([s[2] isEqualToString:@"d"])
            DYLSetDouble(K(s[0]), val.doubleValue);
        else
            DYLSetString(K(s[0]), val.length ? val : nil);
        DYLPostSettingsChanged(K(s[0]));
        DYLiteGapKillerRefresh();
        [weak viewDidLoad];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}
@end

static void PresentPanelUnlocked(void) {
    UIViewController *top = DYLTopVC();
    if (!top) return;
    UINavigationController *nav = [[UINavigationController alloc]
        initWithRootViewController:[DYGapPanelVC new]];
    [top presentViewController:nav animated:YES completion:nil];
}
void DYLiteGapKillerPresentPanel(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (On(@"settingsLock") && Str(@"settingsPIN").length >= 4) {
            UIViewController *top = DYLTopVC();
            if (!top) return;
            UIAlertController *ac = [UIAlertController
                alertControllerWithTitle:@"输入 PIN" message:nil
                          preferredStyle:UIAlertControllerStyleAlert];
            [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
                tf.keyboardType = UIKeyboardTypeNumberPad;
                tf.secureTextEntry = YES;
            }];
            __weak UIAlertController *weakAC = ac;
            [ac addAction:[UIAlertAction actionWithTitle:@"解锁"
                style:UIAlertActionStyleDefault
                handler:^(UIAlertAction *a) {
                if ([weakAC.textFields.firstObject.text
                        isEqualToString:Str(@"settingsPIN")])
                    PresentPanelUnlocked();
                else
                    DYLToast(@"PIN 不正确");
            }]];
            [ac addAction:[UIAlertAction actionWithTitle:@"取消"
                style:UIAlertActionStyleCancel handler:nil]];
            [top presentViewController:ac animated:YES completion:nil];
            return;
        }
        PresentPanelUnlocked();
    });
}

#pragma mark - Install / Refresh

static NSTimer *gTimer;
static BOOL gInstalled = NO;

void DYLiteGapKillerRefresh(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (AnyOn()) {
            if (!gTimer) {
                gTimer = [NSTimer scheduledTimerWithTimeInterval:1.4
                    repeats:YES block:^(NSTimer *t) { Scan(); }];
            }
            Scan();
        } else {
            [gTimer invalidate]; gTimer = nil;
            RestoreAll();
            gLiveSeenAt = nil;
        }
    });
}

void DYLiteGapKillerInstall(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gInstalled) { DYLiteGapKillerRefresh(); return; }
        gInstalled = YES;
        [[NSNotificationCenter defaultCenter]
            addObserverForName:DYLiteSettingsChangedNotification
                        object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *n) {
                        DYLiteGapKillerRefresh();
                    }];
        DYLiteGapKillerRefresh();
    });
}
