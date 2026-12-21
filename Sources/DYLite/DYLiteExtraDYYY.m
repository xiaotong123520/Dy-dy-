// DYLiteExtraDYYY.m — module 7, DYYY feature-list gap-fill (see header).
// Written from scratch; DYYY (MIT, huami) credited for the feature list
// only, no code copied. Scan-based: no hook on selectors other DYLite
// modules already own (DYLHook is first-wins per class/selector).
#import "DYLiteExtraDYYY.h"
#import "DYLiteCore.h"
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import <Photos/Photos.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

#pragma mark - Tables

// Hide rule: key suffix under extra.dyyy.hide., title, comma-separated
// class-name keywords, comma-separated visible-text keywords, region
// (0 any, 1 bottom bar, 2 top, 3 right column), ancestor levels to hide
// instead of the matched view (0 = the view itself).
typedef struct { const char *key, *title, *cls, *txt; int region, up; } DYYYHideRule;
static const DYYYHideRule kHideRules[] = {
 {"bottomBg","隐藏底栏背景","TabBarBackground,BottomBarBackground,TabBackground","",1,0},
 {"bottomDot","隐藏底栏红点","TabBadge,TabBarBadge","",1,0},
 {"shopBtn","隐藏底栏商城","","商城",1,1},
 {"messageBtn","隐藏底栏消息","","消息",1,1},
 {"friendsBtn","隐藏底栏朋友","","朋友",1,1},
 {"plusBtn","隐藏底栏加号","PlusButton,PublishButton,CreateButton","",1,0},
 {"myBtn","隐藏底栏我的","","我,我的",1,1},
 {"bottomComment","隐藏底栏评论","","评论",1,1},
 {"hotSearchTab","隐藏底栏热榜","","热榜",1,1},
 {"padTab","精简平板底栏","PadTabBar","",1,0},
 {"topBadge","隐藏顶栏红点","TopBarBadge,NavBadge","",2,0},
 {"fullscreenEntry","隐藏全屏观看","FullScreenEntry,FullscreenWatch","全屏观看",0,0},
 {"avatarPlus","隐藏头像加号","FollowPrompt,AvatarPlus,AddFollow","",3,0},
 {"likeCount","隐藏点赞数值","LikeCount,DiggCount","",3,0},
 {"commentCount","隐藏评论数值","CommentCount","",3,0},
 {"collectCount","隐藏收藏数值","CollectCount,FavoriteCount","",3,0},
 {"shareCount","隐藏分享数值","ShareCount","",3,0},
 {"avatarRing","隐藏头像光圈","AvatarRing,AvatarHalo,StoryRing,RingView","",0,0},
 {"avatarLive","隐藏头像直播提示","AvatarLive,LiveBadge,LiveIndicator","直播中",3,0},
 {"gradient","隐藏遮罩效果","GradientMask,ShadowMask,BottomGradient","",0,0},
 {"backBtn","隐藏返回按钮","BackButton","",2,0},
 {"sidebarApps","隐藏常用小程序","","常用小程序",0,1},
 {"sidebarUsers","隐藏常访问的人","","常访问",0,1},
 {"sidebarDot","隐藏侧栏红点","SidebarBadge,SideBarBadge","",0,0},
 {"leftSidebar","隐藏左侧边栏","LeftSideBar,LeftSidebar","",0,0},
 {"pushBanner","隐藏通知权限提示","","开启通知,打开通知",0,2},
 {"msgRedPacket","隐藏消息顶栏红包","","红包",2,1},
 {"msgAvatarList","隐藏消息头像列表","MessageAvatarList,AvatarListView","",2,0},
 {"msgAvatarBubble","隐藏消息头像气泡","AvatarBubble","",0,0},
 {"addFriendBtn","隐藏我的添加朋友","","添加朋友",2,1},
 {"familiarBtn","隐藏朋友日常按钮","","日常",0,1},
 {"groupShop","隐藏群聊商店按钮","","商店",0,1},
 {"groupLive","隐藏群头像直播中","GroupLiveIndicator","直播中",0,0},
 {"groupToolbar","隐藏聊天页工具栏","ChatInputActionBar,IMActionBar","",1,0},
 {"replyBar","隐藏底部私信回复","ReplyBar,QuickReply","",1,0},
 {"postView","隐藏我的页发作品","","发作品",0,1},
 {"followLiveList","隐藏关注顶端直播列表","FollowLiveList,LiveListView","",2,0},
 {"followCapsule","隐藏关注直播胶囊","ConcernCapsule,FollowCapsule","",2,0},
 {"nearbyMenu","隐藏同城顶端菜单","NearbyMenu,MenuView","",2,0},
 {"nearbyCapsule","隐藏吃喝玩乐","NearbyCapsule","吃喝玩乐",2,1},
 {"discoverSearch","隐藏右上搜索","DiscoverButton,SearchButton","",2,0},
 {"commentSearch","隐藏评论搜索","","搜索",0,1},
 {"relatedSearch","隐藏相关搜索","","相关搜索",0,1},
 {"searchBubble","隐藏弹出热搜","SearchBubble,HotSearchBubble","",2,0},
 {"searchSame","隐藏搜索同款","","搜同款,搜索同款",0,1},
 {"searchEntrance","隐藏顶部搜索框","SearchEntrance,SearchBarView","",2,0},
 {"searchEntranceBg","隐藏搜索框背景","SearchEntranceBackground","",2,0},
 {"danmuBtn","隐藏弹幕按钮","DanmuButton,DanmakuButton","弹幕",0,0},
 {"muteBtn","隐藏静音按钮","MuteButton,CancelMute","",0,0},
 {"qishui","隐藏去汽水听","","去汽水听,汽水音乐",0,1},
 {"gongchuang","屏蔽共创信息","","共创",0,1},
 {"hotspotTip","隐藏热点提示","HotspotView,HotSpot","热点",0,0},
 {"recommendTip","隐藏推荐提示","","推荐",0,1},
 {"bottomRelated","隐藏底部相关","BottomRelated,RelatedWord","",1,0},
 {"shareTip","隐藏分享提示","ShareContentView","",0,0},
 {"antiAddicted","隐藏作者声明及风险提示","","作者声明,风险提示",0,1},
 {"anchor","隐藏视频锚点","AnchorContainer,FeedAnchor","",0,0},
 {"location","隐藏视频定位","","定位",0,1},
 {"challengeSticker","隐藏挑战贴纸","ChallengeSticker","",0,0},
 {"editTag","隐藏互动贴纸","EditTag,InteractionSticker","",0,0},
 {"templateLabel","隐藏精选标签","TemplateLabel","",0,0},
 {"friendRecommend","隐藏好友推荐","","好友推荐,你可能认识",0,1},
 {"campusTip","隐藏校园提示","TemplateTags","校园",0,0},
 {"authorShop","隐藏作者店铺","","作者店铺,进店",0,1},
 {"topBarLine","隐藏顶栏横线","TopBarLine,NavLine,SeparatorLine","",2,0},
 {"templateVideo","隐藏视频合集","TemplateVideo,CollectionTag","合集",0,0},
 {"templatePlaylet","隐藏短剧合集","TemplatePlaylet","短剧",0,0},
 {"liveGIF","隐藏动图标签","LiveGIF,GIFTag","动图",0,0},
 {"itemTag","隐藏笔记标签","ItemTag,NoteTag","",0,0},
 {"bottomInteraction","隐藏底部互动","BottomInteraction","",1,0},
 {"cameraLocation","隐藏相机定位","","添加位置",0,1},
 {"commentViews","隐藏评论视图","CommentViews,CommentCountView","",0,0},
 {"commentTips","隐藏评论提示","CommentTips","",0,0},
 {"liveCapsule","隐藏直播提示","LiveCapsule","",0,0},
 {"storyProgress","隐藏视频滑条","StoryProgress,ProgressSlide","",0,0},
 {"dotsIndicator","隐藏图片滑条","DotsIndicator,PageIndicator","",0,0},
 {"chapterProgress","隐藏章节进度","ChapterProgress","",0,0},
 {"lastSeen","隐藏上次看到","","上次看到,上次观看",0,1},
 {"sharePrivateMsg","隐藏分享私信","PrivateMessageShare","私信",0,1},
 {"rightLabel","隐藏昵称右侧","RightLabel","",0,0},
 {"pendant","隐藏红包悬浮","PendantGroup,TouchView,RedPacketFloat","",0,0},
 {"scancode","隐藏输入扫码","ScanCode,Scancode","扫码",0,0},
 {"pauseRelated","隐藏暂停相关","PauseRelated","",0,0},
 {"keyboardAI","隐藏键盘AI","","AI",1,1},
 {"livePlayground","隐藏直播广场","","直播广场",0,1},
 {"enterLive","隐藏进入直播","","进入直播间,点击进入直播",0,1},
 {"liveClose","隐藏直播关闭按钮","LiveRoomClose","",2,0},
 {"liveFullscreen","隐藏直播横屏按钮","LiveRoomFullscreen","横屏",0,1},
 {"giftPavilion","隐藏礼物展馆","","礼物展馆",0,1},
 {"liveClear","隐藏直播退出清屏","","清屏",0,1},
 {"liveMirror","隐藏直播投屏按钮","LiveRoomMirroring","投屏",0,1},
 {"liveDiscovery","隐藏直播发现","","直播发现",0,1},
 {"liveDetail","隐藏直播热榜","","小时榜,人气榜",0,1},
 {"ktvIndicator","隐藏直播点歌","","点歌",0,1},
 {"liveGoods","隐藏直播商品推广","LiveGoods","商品",0,1},
 {"liveLikeAnim","隐藏直播点赞动画","LiveLikeAnimation,LikeHeart","",0,0},
 {"livePopup","隐藏直播进场特效","LivePopup,EnterEffect","",0,0},
 {"liveAdminDanmaku","隐藏直播滚动弹幕","AdminDanmaku,ScrollDanmaku","",0,0},
 {"liveHotMessage","隐藏直播大家在说","","大家在说",0,1},
 {"liveSticker","隐藏直播文字贴纸","LiveStickerView","",0,0},
 {"liveGroupComponent","隐藏直播礼物挑战","GroupComponent","礼物挑战",0,0},
 {"cellularAlert","隐藏流量提醒","","流量提醒,使用流量",0,2},
 {"commentShareFriends","隐藏评论分享菜单项","","分享给朋友",0,1},
 {"commentCopyItem","隐藏评论复制菜单项","","复制",0,1},
 {"commentSaveItem","隐藏评论保存菜单项","","保存图片,保存",0,1},
 {"commentReportItem","隐藏评论举报菜单项","","举报",0,1},
 {"commentSearchItem","隐藏评论搜索菜单项","","搜索",0,1},
 {"commentDailyItem","隐藏评论转发日常菜单项","","转发日常,发日常",0,1},
 {"commentVideoReplyItem","隐藏评论视频回复菜单项","","视频回复",0,1},
 {"commentPicSearchItem","隐藏评论识别图片菜单项","","识别图片,以图搜图",0,1},
};
static const NSUInteger kHideCount = sizeof(kHideRules) / sizeof(kHideRules[0]);

static const char *kChannels[] = {"推荐","朋友","关注","精选","商城","同城",
  "团购","直播","热点","经验","短剧","看剧","少儿","游戏","长视频"};
static const char *kChannelKeys[] = {"recommend","friends","follow","medium",
  "mall","nearby","groupon","live","hot","hangout","playlet","cinema",
  "kids","game","longVideo"};
static const NSUInteger kChannelCount = 15;

// Bool rows beyond hide/channel tables: key, title, group.
typedef struct { const char *key, *title, *group; } DYYYBoolRow;
static const DYYYBoolRow kBoolRows[] = {
 {"filter.hotspot","推荐过滤热点","推荐过滤扩展"},
 {"filter.textPhoto","推荐过滤文字图文","推荐过滤扩展"},
 {"filter.music","推荐过滤音乐","推荐过滤扩展"},
 {"filter.prop","推荐过滤拍同款","推荐过滤扩展"},
 {"filter.hdr","推荐过滤HDR","推荐过滤扩展"},
 {"filter.ai","推荐过滤AI互动","推荐过滤扩展"},
 {"filter.allLive","全部过滤直播","推荐过滤扩展"},
 {"ip.on","时间属地显示","IP属地"},
 {"ip.gradient","属地随机渐变","IP属地"},
 {"danmu.on","启用弹幕改色","弹幕与背景"},
 {"danmu.rainbow","旋转彩虹弹幕","弹幕与背景"},
 {"progress.show","显示进度时长","进度"},
 {"progress.hide","隐藏视频进度","进度"},
 {"float.speed","启用快捷倍速按钮","悬浮按钮"},
 {"float.clear","一键清屏按钮","悬浮按钮"},
 {"clear.danmaku","清屏隐藏弹幕","悬浮按钮"},
 {"clear.progressHide","清屏隐藏进度","悬浮按钮"},
 {"clear.progressRemove","清屏移除进度","悬浮按钮"},
 {"clear.slider","清屏隐藏滑条","悬浮按钮"},
 {"clear.chapter","清屏隐藏章节","悬浮按钮"},
 {"clear.tabBar","清屏隐藏底栏","悬浮按钮"},
 {"clear.speedBtn","清屏隐藏倍速按钮","悬浮按钮"},
 {"gesture.doubleMenu","启用双击打开菜单","双击与长按"},
 {"gesture.dmSave","双击菜单·保存视频/图片","双击与长按"},
 {"gesture.dmAudio","双击菜单·保存音频","双击与长按"},
 {"gesture.dmInterface","双击菜单·接口保存","双击与长按"},
 {"gesture.dmCopyDesc","双击菜单·复制文案","双击与长按"},
 {"gesture.dmCopyLink","双击菜单·复制链接","双击与长按"},
 {"gesture.dmComment","双击菜单·打开评论","双击与长按"},
 {"gesture.dmLike","双击菜单·点赞视频","双击与长按"},
 {"gesture.dmShare","双击菜单·分享视频","双击与长按"},
 {"gesture.dmPanel","双击菜单·长按面板","双击与长按"},
 {"gesture.doubleComment","启用双击打开评论","双击与长按"},
 {"gesture.disableDoubleLike","禁用双击视频点赞","双击与长按"},
 {"gesture.longPressSlideSpeed","长按上下滑调倍速","双击与长按"},
 {"gesture.landscape","横屏视频交互增强","双击与长按"},
 {"gesture.disableHomeRefresh","禁用点击首页刷新","双击与长按"},
 {"gesture.disableSidebarSwipe","禁止侧滑进入边栏","双击与长按"},
 {"gesture.commentKeepDanmaku","查看评论显示弹幕","双击与长按"},
 {"gesture.simplifyPanel","精简长按面板","双击与长按"},
 {"gesture.copyBio","长按简介复制简介","双击与长按"},
 {"gesture.copyDesc","长按文案复制文案","双击与长按"},
 {"gesture.copyMusic","评论音乐点击复制","双击与长按"},
 {"gesture.autoOriginal","启用自动勾选原图","双击与长按"},
 {"gesture.shakeTree","摇一摇导出视图树","双击与长按"},
 {"layout.hideStatusBar","隐藏系统顶栏","缩放与透明"},
 {"layout.notificationBlur","通知栏毛玻璃","缩放与透明"},
 {"layout.sheetBlur","保存面板毛玻璃","缩放与透明"},
 {"layout.panelBlur","长按面板毛玻璃","缩放与透明"},
 {"layout.panelDark","长按面板深色模式","缩放与透明"},
 {"guard.followConfirm","关注二次确认","确认与屏蔽"},
 {"guard.collectConfirm","收藏二次确认","确认与屏蔽"},
 {"guard.hideTeen","移除青少年弹窗","确认与屏蔽"},
 {"guard.hideUpdate","屏蔽更新弹窗","确认与屏蔽"},
 {"guard.haptic","下载完成震动反馈","确认与屏蔽"},
 {"guard.showAllQuality","接口显示清晰选项","确认与屏蔽"},
 {"config.remoteOn","启用本模块远程配置","配置"},
};
static const NSUInteger kBoolCount = sizeof(kBoolRows) / sizeof(kBoolRows[0]);

// Value rows: key, title, group, kind (d=double, s=string), hint.
typedef struct { const char *key, *title, *group, *kind, *hint; } DYYYValRow;
static const DYYYValRow kValRows[] = {
 {"filter.recentDays","推荐只看最近N天(0关)","推荐过滤扩展","d","0"},
 {"filter.users","推荐过滤用户(逗号分隔)","推荐过滤扩展","s","昵称或ID"},
 {"ip.style","属地标签样式0素1胶囊2描边","IP属地","d","1"},
 {"ip.color","属地标签颜色hex","IP属地","s","#FFFFFF"},
 {"ip.offsetY","属地上移距离","IP属地","d","3"},
 {"ip.geoUser","国外解析账号/接口URL","IP属地","s","填账号名或接口URL"},
 {"danmu.color","自定弹幕颜色hex/random","弹幕与背景","s","#FFD60A"},
 {"danmu.bgColor","视频背景颜色hex(空关)","弹幕与背景","s","#000000"},
 {"progress.style","进度样式0时分1剩余2百分比","进度","d","0"},
 {"progress.color","进度标签颜色hex","进度","s","#FFFFFF"},
 {"progress.offsetY","进度纵轴位置","进度","d","-12.5"},
 {"float.speedSize","倍速钮大小","悬浮按钮","d","44"},
 {"float.speedAlpha","倍速钮透明度0-1","悬浮按钮","d","0.9"},
 {"gesture.panelHideNames","长按面板按名隐藏(逗号)","双击与长按","s","举报,倍速"},
 {"gesture.commentFill","设置评论填充文案","双击与长按","s","善语结善缘"},
 {"gesture.timerMinutes","定时关闭分钟(0关)","双击与长按","d","0"},
 {"icon.scale","底栏图标缩放","图标","d","1"},
 {"layout.avatarScale","头像缩放","缩放与透明","d","1"},
 {"layout.topScale","顶栏频道缩放","缩放与透明","d","1"},
 {"layout.nicknameOffsetY","昵称下移距离","缩放与透明","d","0"},
 {"layout.descOffsetY","文案下移距离","缩放与透明","d","0"},
 {"layout.tabBarHeightDelta","底栏高度增量","缩放与透明","d","0"},
 {"layout.topAlpha","顶栏透明度0-1(1关)","缩放与透明","d","1"},
 {"layout.avatarAlpha","首页头像透明度0-1(1关)","缩放与透明","d","1"},
 {"layout.notificationRadius","通知圆角半径","缩放与透明","d","12"},
 {"layout.sheetBlurAlpha","面板毛玻璃透明度0-1","缩放与透明","d","0.85"},
 {"layout.topRename","顶栏标题改名(旧=新,逗号)","缩放与透明","s","推荐=精选"},
 {"config.remoteURL","远程配置地址(仅本模块键)","配置","s","https://"},
};
static const NSUInteger kValCount = sizeof(kValRows) / sizeof(kValRows[0]);

#pragma mark - Config helpers

static NSString *DY3Key(const char *suffix) {
    return [@"extra.dyyy." stringByAppendingString:@(suffix)];
}
static BOOL DY3On(const char *suffix) { return DYLBool(DY3Key(suffix), NO); }
static double DY3Num(const char *suffix, double dflt) {
    return DYLDouble(DY3Key(suffix), dflt);
}
static NSString *DY3Str(const char *suffix) {
    return DYLString(DY3Key(suffix)) ?: @"";
}
static UIColor *DY3Color(NSString *hex) {
    if (hex.length != 7 || ![hex hasPrefix:@"#"]) return nil;
    unsigned v = 0;
    if (![[NSScanner scannerWithString:[hex substringFromIndex:1]]
            scanHexInt:&v]) return nil;
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0 alpha:1.0];
}
static NSArray<NSString *> *DY3List(NSString *s) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *p in [s componentsSeparatedByCharactersInSet:
            [NSCharacterSet characterSetWithCharactersInString:@",，;；\n"]]) {
        NSString *t = [p stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (t.length) [out addObject:t];
    }
    return out;
}
static BOOL DY3AnyOn(void) {
    for (NSUInteger i = 0; i < kBoolCount; i++)
        if (DY3On(kBoolRows[i].key)) return YES;
    for (NSUInteger i = 0; i < kHideCount; i++) {
        NSString *k = [@"hide." stringByAppendingString:@(kHideRules[i].key)];
        if (DYLBool(DY3Key(k.UTF8String), NO)) return YES;
    }
    for (NSUInteger i = 0; i < kChannelCount; i++) {
        NSString *k = [@"channel." stringByAppendingString:@(kChannelKeys[i])];
        if (DYLBool(DY3Key(k.UTF8String), NO)) return YES;
    }
    if (DY3Num("filter.recentDays", 0) > 0 || DY3Str("filter.users").length)
        return YES;
    if (DY3Str("danmu.bgColor").length || DY3Str("gesture.commentFill").length ||
        DY3Str("layout.topRename").length || DY3Str("gesture.panelHideNames").length)
        return YES;
    if (fabs(DY3Num("icon.scale", 1) - 1) > 0.001 ||
        fabs(DY3Num("layout.avatarScale", 1) - 1) > 0.001 ||
        fabs(DY3Num("layout.topScale", 1) - 1) > 0.001 ||
        DY3Num("layout.nicknameOffsetY", 0) != 0 ||
        DY3Num("layout.descOffsetY", 0) != 0 ||
        DY3Num("layout.tabBarHeightDelta", 0) != 0 ||
        DY3Num("layout.topAlpha", 1) < 0.999 ||
        DY3Num("layout.avatarAlpha", 1) < 0.999 ||
        DY3Num("gesture.timerMinutes", 0) > 0) return YES;
    return NO;
}

#pragma mark - View bookkeeping (restore originals)

static char kOrigHidden, kOrigAlpha, kOrigTransform, kOrigText, kOrigColor,
            kOrigBg, kOrigRadius, kOrigImage, kTouched, kOrigFrame;
static void DY3Mark(UIView *v) {
    objc_setAssociatedObject(v, &kTouched, @YES, OBJC_ASSOCIATION_RETAIN);
}
static BOOL DY3Touched(UIView *v) {
    return [objc_getAssociatedObject(v, &kTouched) boolValue];
}
static void DY3SetHidden(UIView *v, BOOL hide) {
    if (!v) return;
    if (!objc_getAssociatedObject(v, &kOrigHidden))
        objc_setAssociatedObject(v, &kOrigHidden, @(v.hidden),
                                 OBJC_ASSOCIATION_RETAIN);
    DY3Mark(v);
    v.hidden = hide ? YES :
        [objc_getAssociatedObject(v, &kOrigHidden) boolValue];
}
static void DY3SetAlpha(UIView *v, CGFloat alpha) {
    if (!v) return;
    if (!objc_getAssociatedObject(v, &kOrigAlpha))
        objc_setAssociatedObject(v, &kOrigAlpha, @(v.alpha),
                                 OBJC_ASSOCIATION_RETAIN);
    DY3Mark(v);
    v.alpha = alpha < 0 ?
        [objc_getAssociatedObject(v, &kOrigAlpha) doubleValue] : alpha;
}
static void DY3SetTransform(UIView *v, CGAffineTransform t, BOOL restore) {
    if (!v) return;
    if (!objc_getAssociatedObject(v, &kOrigTransform))
        objc_setAssociatedObject(v, &kOrigTransform,
            [NSValue valueWithCGAffineTransform:v.transform],
            OBJC_ASSOCIATION_RETAIN);
    DY3Mark(v);
    v.transform = restore ?
        [objc_getAssociatedObject(v, &kOrigTransform)
            CGAffineTransformValue] : t;
}
static void DY3RestoreAll(NSArray<UIView *> *views) {
    for (UIView *v in views) {
        if (!DY3Touched(v)) continue;
        DY3SetHidden(v, NO);
        DY3SetAlpha(v, -1);
        DY3SetTransform(v, CGAffineTransformIdentity, YES);
        id t = objc_getAssociatedObject(v, &kOrigText);
        if (t && [v isKindOfClass:[UILabel class]])
            ((UILabel *)v).text = t == [NSNull null] ? nil : t;
        id c = objc_getAssociatedObject(v, &kOrigColor);
        if (c && [v isKindOfClass:[UILabel class]])
            ((UILabel *)v).textColor = c == [NSNull null] ? nil : c;
        id bg = objc_getAssociatedObject(v, &kOrigBg);
        if (bg) v.backgroundColor = bg == [NSNull null] ? nil : bg;
        id r = objc_getAssociatedObject(v, &kOrigRadius);
        if (r) { v.layer.cornerRadius = [r doubleValue]; }
        id fr = objc_getAssociatedObject(v, &kOrigFrame);
        if (fr) v.frame = [fr CGRectValue];
        id img = objc_getAssociatedObject(v, &kOrigImage);
        if (img && [v isKindOfClass:[UIImageView class]])
            ((UIImageView *)v).image = img == [NSNull null] ? nil : img;
    }
}

static NSArray<UIWindow *> *DY3Windows(void) {
    NSMutableArray *out = [NSMutableArray array];
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows)
            if (!w.hidden) [out addObject:w];
    }
    if (!out.count && UIApplication.sharedApplication.keyWindow)
        [out addObject:UIApplication.sharedApplication.keyWindow];
    return out;
}
static UIWindow *DY3KeyWindow(void) {
    for (UIWindow *w in DY3Windows()) if (w.isKeyWindow) return w;
    return DY3Windows().firstObject;
}
static const NSInteger kTagSpeedBtn = 0x44593301, kTagClearBtn = 0x44593302,
    kTagProgress = 0x44593303, kTagIP = 0x44593304, kTagPanel = 0x44593305;
static BOOL DY3IsOurs(UIView *v) {
    for (UIView *x = v; x; x = x.superview)
        if (x.tag >= kTagSpeedBtn && x.tag <= kTagPanel) return YES;
    return NO;
}
static NSArray<UIView *> *DY3AllViews(void) {
    NSMutableArray *out = [NSMutableArray array];
    NSMutableArray *stack = [NSMutableArray arrayWithArray:DY3Windows()];
    while (stack.count && out.count < 6000) {
        UIView *v = stack.lastObject; [stack removeLastObject];
        [out addObject:v];
        [stack addObjectsFromArray:v.subviews];
    }
    return out;
}
static NSString *DY3ViewText(UIView *v) {
    if ([v isKindOfClass:[UILabel class]]) return ((UILabel *)v).text ?: @"";
    if ([v isKindOfClass:[UIButton class]])
        return ((UIButton *)v).currentTitle ?: v.accessibilityLabel ?: @"";
    return v.accessibilityLabel ?: @"";
}
static BOOL DY3ClassHas(UIView *v, NSString *csv) {
    if (!csv.length) return NO;
    NSString *name = NSStringFromClass(v.class);
    for (NSString *k in [csv componentsSeparatedByString:@","])
        if ([name rangeOfString:k options:NSCaseInsensitiveSearch].location
                != NSNotFound) return YES;
    return NO;
}
static BOOL DY3TextHas(UIView *v, NSString *csv) {
    if (!csv.length) return NO;
    NSString *t = DY3ViewText(v);
    if (!t.length || t.length > 40) return NO;
    for (NSString *k in [csv componentsSeparatedByString:@","])
        if ([t rangeOfString:k].location != NSNotFound &&
            t.length <= k.length + 6) return YES;
    return NO;
}
static BOOL DY3InRegion(UIView *v, int region, CGSize win) {
    if (!region) return YES;
    CGRect f = [v convertRect:v.bounds toView:nil];
    if (region == 1) return CGRectGetMinY(f) > win.height - 140;
    if (region == 2) return CGRectGetMaxY(f) < 170;
    if (region == 3) return CGRectGetMinX(f) > win.width - 110;
    return YES;
}

#pragma mark - Model / player probe (heuristic, best-effort)

static id DY3Probe(id obj, NSArray<NSString *> *keys) {
    if (!obj) return nil;
    for (NSString *k in keys) {
        id v = DYLGet(obj, k);
        if (v && v != [NSNull null]) return v;
    }
    return nil;
}
static NSString *DY3ProbeString(id obj, NSArray<NSString *> *keys) {
    id v = DY3Probe(obj, keys);
    if ([v isKindOfClass:[NSString class]]) return v;
    if ([v isKindOfClass:[NSNumber class]]) return [v stringValue];
    if ([v isKindOfClass:[NSURL class]]) return [v absoluteString];
    return nil;
}
static id DY3CurrentModel(NSArray<UIView *> *views) {
    static __weak id cached = nil;
    NSMutableSet *seen = [NSMutableSet set];
    NSMutableArray *cands = [NSMutableArray array];
    UIViewController *top = DYLTopVC();
    if (top) [cands addObject:top];
    for (UIView *v in views) {
        UIResponder *r = v.nextResponder;
        if ([r isKindOfClass:[UIViewController class]] &&
            ![seen containsObject:r]) {
            [seen addObject:r]; [cands addObject:r];
            if (cands.count > 40) break;
        }
    }
    for (id c in cands) {
        id m = DY3Probe(c, @[@"awemeModel", @"currentAwemeModel", @"aweme",
                             @"itemModel", @"currentModel", @"model"]);
        if (m && ![m isKindOfClass:[NSString class]] &&
            ![m isKindOfClass:[NSNumber class]]) { cached = m; return m; }
    }
    for (UIView *v in views) {
        if (!DY3ClassHas(v, @"Play,Feed,Aweme,Video")) continue;
        id m = DY3Probe(v, @[@"awemeModel", @"model", @"itemModel"]);
        if (m && ![m isKindOfClass:[NSString class]]) { cached = m; return m; }
    }
    return cached;
}
static AVPlayer *DY3CurrentPlayer(NSArray<UIView *> *views) {
    AVPlayer *fallback = nil;
    for (UIView *v in views) {
        CALayer *l = v.layer;
        if ([l isKindOfClass:[AVPlayerLayer class]]) {
            AVPlayer *p = [(AVPlayerLayer *)l player];
            if (p.rate != 0) return p;
            if (p && !fallback) fallback = p;
        }
        for (CALayer *sub in l.sublayers)
            if ([sub isKindOfClass:[AVPlayerLayer class]]) {
                AVPlayer *p = [(AVPlayerLayer *)sub player];
                if (p.rate != 0) return p;
                if (p && !fallback) fallback = p;
            }
    }
    return fallback;
}
static NSString *DY3ModelID(id m) {
    return DY3ProbeString(m, @[@"awemeId", @"aweme_id", @"itemId", @"id",
                               @"groupId"]) ?: @"";
}

#pragma mark - Scan / apply

static BOOL gClearActive = NO;
static NSMutableSet<NSString *> *gSkippedIDs = nil;
static NSDate *gLastSkip = nil;
static NSTimer *gTimer = nil;
static BOOL gInstalled = NO;

static UILabel *DY3OverlayLabel(NSInteger tag) {
    UIWindow *w = DY3KeyWindow();
    if (!w) return nil;
    UILabel *l = (UILabel *)[w viewWithTag:tag];
    if (!l) {
        l = [[UILabel alloc] initWithFrame:CGRectZero];
        l.tag = tag; l.font = [UIFont systemFontOfSize:12];
        l.textColor = UIColor.whiteColor; l.userInteractionEnabled = NO;
        l.layer.cornerRadius = 8; l.clipsToBounds = YES;
        l.textAlignment = NSTextAlignmentCenter;
        [w addSubview:l];
    }
    [w bringSubviewToFront:l];
    return l;
}
static NSString *DY3FmtTime(double s) {
    if (!isfinite(s) || s < 0) s = 0;
    int t = (int)s;
    return t >= 3600 ? [NSString stringWithFormat:@"%d:%02d:%02d",
                        t / 3600, t / 60 % 60, t % 60]
                     : [NSString stringWithFormat:@"%d:%02d", t / 60, t % 60];
}

#pragma mark - IP geo fallback (extra.dyyy.ip.geoUser)

// Only reached when ip.on is on and the model probe found no location.
// geoUser semantics (never leak the account as a credential):
//  - "http(s)://..." = the user's own geo-lookup endpoint, requested
//    as-is (any account/key in it is the user's own, sent only there);
//    JSON country/region/city/location fields are parsed.
//  - anything else = a foreign geo-service account name. It is NOT
//    sent anywhere (no query param, no header); the current egress IP
//    location comes from ip-api's public endpoint (ipapi.co HTTPS
//    fallback, see DY3GeoFetch) and the account name is only annotated
//    locally in the chip.
// Success is cached 10 min per geoUser value; a stale value is shown
// while refreshing. Failure is silent and backs off 60 s so the 0.5 s
// scan cannot hammer the service. The request is async (scan never
// blocks) and the result is stored on the main queue; the next scan
// tick (<=0.5 s) picks it up. All cache state is main-thread only.
static NSString *gGeoCacheLoc = nil;   // raw location text
static NSString *gGeoCacheKey = nil;   // geoUser it belongs to
static NSDate *gGeoCacheAt = nil;
static NSString *gGeoLastTryKey = nil;
static NSDate *gGeoLastTryAt = nil;
static BOOL gGeoInFlight = NO;

static NSString *DY3GeoTrim(NSString *s) {
    return [s stringByTrimmingCharactersInSet:
        NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
}
static NSString *DY3GeoField(NSDictionary *d, NSArray<NSString *> *keys) {
    for (NSString *k in keys) {
        id v = d[k];
        if ([v isKindOfClass:[NSString class]] && DY3GeoTrim(v).length)
            return DY3GeoTrim(v);
        if ([v isKindOfClass:[NSNumber class]]) return [v stringValue];
    }
    return nil;
}
static NSString *DY3GeoParse(NSData *data) {
    if (!data.length) return nil;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0
                                               error:nil];
    if (![obj isKindOfClass:[NSDictionary class]]) return nil;
    NSDictionary *d = obj;
    NSString *status = DY3GeoField(d, @[@"status"]);
    if ([status.lowercaseString isEqualToString:@"fail"]) return nil;
    // Some user endpoints wrap the payload in {"data": {...}}.
    if (!DY3GeoField(d, @[@"location", @"country", @"country_name",
                          @"countryName"]) &&
        [d[@"data"] isKindOfClass:[NSDictionary class]])
        d = d[@"data"];
    NSString *loc = DY3GeoField(d, @[@"location", @"ipLocation",
                                     @"ip_location", @"address"]);
    if (loc.length) return loc;
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    // country_name/countryName first: ipapi.co's "country" is a code.
    for (NSString *v in @[DY3GeoField(d, @[@"country_name", @"countryName",
                                           @"country"]) ?: @"",
                          DY3GeoField(d, @[@"regionName", @"region",
                                           @"region_name", @"province",
                                           @"state"]) ?: @"",
                          DY3GeoField(d, @[@"city", @"cityName"]) ?: @""])
        if (v.length && ![parts containsObject:v]) [parts addObject:v];
    return parts.count ? [parts componentsJoinedByString:@" "] : nil;
}
// One async lookup; stores into the cache on the main queue. The
// account-name branch first tries ip-api, but its free tier is
// HTTP-only (HTTPS answers 403, plain HTTP is ATS-blocked in-app), so
// on failure it falls back to ipapi.co's HTTPS public endpoint. The
// account name is sent to neither.
static void DY3GeoFetch(NSString *user, NSURL *url, BOOL allowFallback) {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.timeoutInterval = 8;
    req.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    [req setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    NSURLSessionConfiguration *cfg =
        NSURLSessionConfiguration.ephemeralSessionConfiguration;
    cfg.timeoutIntervalForRequest = 8;
    [[[NSURLSession sessionWithConfiguration:cfg]
        dataTaskWithRequest:req
        completionHandler:^(NSData *data, NSURLResponse *resp,
                            NSError *err) {
        NSInteger code = [resp isKindOfClass:[NSHTTPURLResponse class]]
            ? [(NSHTTPURLResponse *)resp statusCode] : 0;
        NSString *loc = (!err && code >= 200 && code < 300)
            ? DY3GeoParse(data) : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            // Drop the result if geoUser changed mid-flight; failure
            // keeps any same-key stale cache and stays silent.
            BOOL current = [DY3GeoTrim(DY3Str("ip.geoUser"))
                isEqualToString:user];
            if (loc.length && current) {
                gGeoCacheLoc = [loc copy];
                gGeoCacheKey = [user copy];
                gGeoCacheAt = NSDate.date;
                gGeoInFlight = NO;
            } else if (!loc.length && allowFallback && current) {
                DY3GeoFetch(user,
                    [NSURL URLWithString:@"https://ipapi.co/json/"], NO);
            } else gGeoInFlight = NO;
        });
    }] resume];
}
// Chip text for the egress-IP fallback, or nil (silent). Kicks off the
// async refresh when the cache is missing/stale; never blocks the scan.
static NSString *DY3GeoFallbackPart(void) {
    NSString *user = DY3GeoTrim(DY3Str("ip.geoUser"));
    if (!user.length) return nil;
    NSString *lower = user.lowercaseString;
    BOOL isURL = [lower hasPrefix:@"http://"] ||
                 [lower hasPrefix:@"https://"];
    NSDate *now = NSDate.date;
    BOOL sameKey = [gGeoCacheKey isEqualToString:user];
    BOOL fresh = sameKey && gGeoCacheLoc.length && gGeoCacheAt &&
        [now timeIntervalSinceDate:gGeoCacheAt] < 600; // 10 min
    if (!fresh && !gGeoInFlight &&
        (![gGeoLastTryKey isEqualToString:user] || !gGeoLastTryAt ||
         [now timeIntervalSinceDate:gGeoLastTryAt] >= 60)) {
        NSURL *url = isURL ? [NSURL URLWithString:user]
            : [NSURL URLWithString:@"https://ip-api.com/json/"
                   @"?lang=zh-CN&fields=status,country,regionName,city"];
        if (url && (!isURL || url.host.length)) {
            gGeoInFlight = YES;
            gGeoLastTryKey = [user copy];
            gGeoLastTryAt = now;
            DY3GeoFetch(user, url, !isURL);
        } else {
            // Unusable URL: silent, but don't retry every scan tick.
            gGeoLastTryKey = [user copy];
            gGeoLastTryAt = now;
        }
    }
    if (!sameKey || !gGeoCacheLoc.length) return nil;
    NSString *part = [@"出口IP属地：" stringByAppendingString:gGeoCacheLoc];
    if (!isURL) { // account name annotated locally only, never sent
        NSString *name = user;
        if (user.length > 24)
            name = [[user substringToIndex:
                [user rangeOfComposedCharacterSequenceAtIndex:24].location]
                stringByAppendingString:@"…"];
        part = [part stringByAppendingFormat:@"（账号：%@）", name];
    }
    return part;
}

static void DY3ApplyOverlays(NSArray<UIView *> *views, CGSize win) {
    // Progress duration label.
    UILabel *prog = DY3OverlayLabel(kTagProgress);
    AVPlayer *player = DY3CurrentPlayer(views);
    if (DY3On("progress.show") && player.currentItem) {
        double cur = CMTimeGetSeconds(player.currentTime);
        double dur = CMTimeGetSeconds(player.currentItem.duration);
        if (isfinite(dur) && dur > 0) {
            int style = (int)DY3Num("progress.style", 0);
            prog.text = style == 2
                ? [NSString stringWithFormat:@"%.0f%%", cur / dur * 100]
                : style == 1
                ? [NSString stringWithFormat:@"-%@", DY3FmtTime(dur - cur)]
                : [NSString stringWithFormat:@"%@ / %@",
                   DY3FmtTime(cur), DY3FmtTime(dur)];
            prog.textColor = DY3Color(DY3Str("progress.color"))
                ?: UIColor.whiteColor;
            [prog sizeToFit];
            CGFloat wdt = prog.bounds.size.width + 16;
            prog.frame = CGRectMake((win.width - wdt) / 2,
                win.height - 150 + DY3Num("progress.offsetY", -12.5),
                wdt, 22);
            prog.hidden = gClearActive &&
                (DY3On("clear.progressHide") || DY3On("clear.progressRemove"));
        } else prog.hidden = YES;
    } else if (prog) prog.hidden = YES;

    // IP / time chip from model probe.
    UILabel *ip = DY3OverlayLabel(kTagIP);
    if (DY3On("ip.on")) {
        id m = DY3CurrentModel(views);
        NSString *loc = DY3ProbeString(m, @[@"ipLocation", @"ip_location",
            @"location", @"region"]);
        loc = DY3GeoTrim(loc);
        id author = DY3Probe(m, @[@"author", @"user"]);
        if (!loc.length)
            loc = DY3ProbeString(author, @[@"ipLocation", @"ip_location",
                                           @"location"]);
        double ts = [DY3Probe(m, @[@"createTime", @"create_time"])
                     doubleValue];
        NSMutableArray *parts = [NSMutableArray array];
        if (ts > 0) {
            NSDateFormatter *f = [[NSDateFormatter alloc] init];
            f.dateFormat = @"yyyy-MM-dd HH:mm";
            [parts addObject:[f stringFromDate:
                [NSDate dateWithTimeIntervalSince1970:ts]]];
        }
        loc = DY3GeoTrim(loc);
        // Model location wins; only when it is missing does a non-empty
        // geoUser trigger the egress-IP fallback (async, cached).
        NSString *ipPart = loc.length
            ? [@"IP属地：" stringByAppendingString:loc]
            : DY3GeoFallbackPart();
        if (ipPart.length) [parts addObject:ipPart];
        if (parts.count) {
            ip.text = [parts componentsJoinedByString:@"  "];
            int style = (int)DY3Num("ip.style", 1);
            UIColor *c = DY3Color(DY3Str("ip.color")) ?: UIColor.whiteColor;
            if (DY3On("ip.gradient")) {
                CGFloat hue = fmod(NSDate.date.timeIntervalSince1970 / 8.0, 1.0);
                c = [UIColor colorWithHue:hue saturation:0.65
                               brightness:1 alpha:1];
            }
            ip.textColor = c;
            ip.backgroundColor = style == 1
                ? [UIColor colorWithWhite:0 alpha:0.45] : UIColor.clearColor;
            ip.layer.borderWidth = style == 2 ? 1 : 0;
            ip.layer.borderColor = c.CGColor;
            ip.lineBreakMode = NSLineBreakByTruncatingTail;
            [ip sizeToFit];
            ip.frame = CGRectMake(12,
                win.height - 210 - DY3Num("ip.offsetY", 3),
                MIN(ip.bounds.size.width + 16, win.width - 24), 22);
            ip.hidden = NO;
        } else ip.hidden = YES;
    } else if (ip) ip.hidden = YES;
}

static BOOL DY3ModelMatchesFilter(id m) {
    if (!m) return NO;
    NSString *desc = DY3ProbeString(m, @[@"descriptionString", @"desc",
                                         @"title"]) ?: @"";
    long type = [DY3Probe(m, @[@"awemeType", @"aweme_type", @"type"])
                 longValue];
    if (DY3On("filter.allLive") && (type == 101 ||
        DY3Probe(m, @[@"liveInfo", @"roomId", @"live_room"]))) return YES;
    if (DY3On("filter.hotspot") &&
        (DY3Probe(m, @[@"hotSpot", @"hotspot", @"isHot"]) ||
         [desc containsString:@"热点"])) return YES;
    if (DY3On("filter.textPhoto") && (type == 68 || type == 150) &&
        DY3Probe(m, @[@"textExtra", @"textTags", @"isText"])) return YES;
    if (DY3On("filter.music") && (type == 51 ||
        [desc containsString:@"音乐"] &&
        DY3Probe(m, @[@"musicInfo", @"music"]))) return YES;
    if (DY3On("filter.prop") && DY3Probe(m, @[@"prop", @"effect",
        @"challenge", @"sameStyle", @"templateId"])) return YES;
    if (DY3On("filter.hdr")) {
        id video = DY3Probe(m, @[@"video"]);
        if (DY3Probe(m, @[@"isHDR", @"hdr"]) ||
            DY3Probe(video, @[@"isHDR", @"hdr", @"hdrType"])) return YES;
    }
    if (DY3On("filter.ai") && (DY3Probe(m, @[@"aiInteraction", @"isAI",
        @"aiInfo"]) || [desc containsString:@"AI互动"])) return YES;
    double days = DY3Num("filter.recentDays", 0);
    if (days > 0) {
        double ts = [DY3Probe(m, @[@"createTime", @"create_time"])
                     doubleValue];
        if (ts > 0 && NSDate.date.timeIntervalSince1970 - ts > days * 86400)
            return YES;
    }
    NSArray *users = DY3List(DY3Str("filter.users"));
    if (users.count) {
        id author = DY3Probe(m, @[@"author", @"user"]);
        NSString *nick = DY3ProbeString(author, @[@"nickname", @"nickName",
                                                  @"name"]) ?: @"";
        NSString *uid = DY3ProbeString(author, @[@"uid", @"userId", @"id"])
            ?: @"";
        for (NSString *u in users)
            if ([u isEqualToString:nick] || [u isEqualToString:uid])
                return YES;
    }
    return NO;
}
static void DY3MaybeSkip(NSArray<UIView *> *views) {
    if (!(DY3On("filter.hotspot") || DY3On("filter.textPhoto") ||
          DY3On("filter.music") || DY3On("filter.prop") ||
          DY3On("filter.hdr") || DY3On("filter.ai") ||
          DY3On("filter.allLive") || DY3Num("filter.recentDays", 0) > 0 ||
          DY3Str("filter.users").length)) return;
    if (gLastSkip && [NSDate.date timeIntervalSinceDate:gLastSkip] < 1.5)
        return;
    id m = DY3CurrentModel(views);
    NSString *mid = DY3ModelID(m);
    if (!mid.length || [gSkippedIDs containsObject:mid]) return;
    if (!DY3ModelMatchesFilter(m)) return;
    // Advance the paging feed once; user can swipe back (id remembered).
    for (UIView *v in views) {
        if (![v isKindOfClass:[UIScrollView class]]) continue;
        UIScrollView *sv = (UIScrollView *)v;
        if (!sv.pagingEnabled || sv.bounds.size.height < 400) continue;
        [gSkippedIDs addObject:mid];
        gLastSkip = NSDate.date;
        [sv setContentOffset:CGPointMake(sv.contentOffset.x,
            sv.contentOffset.y + sv.bounds.size.height) animated:YES];
        return;
    }
}

static NSDictionary<NSString *, NSString *> *DY3RenameMap(void) {
    NSMutableDictionary *map = [NSMutableDictionary dictionary];
    for (NSString *pair in DY3List(DY3Str("layout.topRename"))) {
        NSArray *kv = [pair componentsSeparatedByString:@"="];
        if (kv.count == 2) map[kv[0]] = kv[1];
    }
    return map;
}

static void DY3Scan(void) {
    if (!gInstalled) return;
    NSArray<UIView *> *views = DY3AllViews();
    UIWindow *win = DY3KeyWindow();
    CGSize size = win ? win.bounds.size : UIScreen.mainScreen.bounds.size;
    if (!DY3AnyOn() && !gClearActive) { DY3RestoreAll(views); return; }
    DY3RestoreAll(views); // re-applied below; makes switch-off restore

    // Precompute enabled hide rules.
    NSMutableArray<NSNumber *> *enabled = [NSMutableArray array];
    for (NSUInteger i = 0; i < kHideCount; i++) {
        NSString *k = [@"hide." stringByAppendingString:@(kHideRules[i].key)];
        if (DYLBool(DY3Key(k.UTF8String), NO)) [enabled addObject:@(i)];
    }
    NSDictionary *rename = DY3RenameMap();
    NSArray *panelHide = DY3List(DY3Str("gesture.panelHideNames"));
    NSString *fill = DY3Str("gesture.commentFill");
    BOOL danmuOn = DY3On("danmu.on") || DY3On("danmu.rainbow");
    UIColor *danmuColor = DY3Color(DY3Str("danmu.color"));
    BOOL danmuRandom = [DY3Str("danmu.color") isEqualToString:@"random"];
    UIColor *bgColor = DY3Color(DY3Str("danmu.bgColor"));
    double topAlpha = DY3Num("layout.topAlpha", 1);
    double avatarAlpha = DY3Num("layout.avatarAlpha", 1);
    double avatarScale = DY3Num("layout.avatarScale", 1);
    double topScale = DY3Num("layout.topScale", 1);
    double nickOff = DY3Num("layout.nicknameOffsetY", 0);
    double descOff = DY3Num("layout.descOffsetY", 0);
    BOOL teen = DY3On("guard.hideTeen"), update = DY3On("guard.hideUpdate");

    for (UIView *v in views) {
        if (DY3IsOurs(v) || [v isKindOfClass:[UIWindow class]]) continue;
        NSString *cls = NSStringFromClass(v.class);
        NSString *text = DY3ViewText(v);
        CGRect frame = [v convertRect:v.bounds toView:nil];

        // Hide matrix.
        for (NSNumber *n in enabled) {
            const DYYYHideRule *r = &kHideRules[n.unsignedIntegerValue];
            if (!DY3InRegion(v, r->region, size)) continue;
            // Comment-menu text rules only inside menus/sheets (small views
            // in the lower half) to avoid hiding feed text.
            BOOL hit = DY3ClassHas(v, @(r->cls)) || DY3TextHas(v, @(r->txt));
            if (hit && strncmp(r->key, "comment", 7) == 0 &&
                strstr(r->key, "Item")) {
                CGRect fr = [v convertRect:v.bounds toView:nil];
                if (CGRectGetMinY(fr) < size.height * 0.35) hit = NO;
            }
            if (!hit) continue;
            UIView *target = v;
            for (int i = 0; i < r->up && target.superview; i++)
                target = target.superview;
            if (!DY3IsOurs(target)) DY3SetHidden(target, YES);
            break;
        }
        // Channel removal (exact top-bar text).
        if (CGRectGetMaxY(frame) < 170 && text.length &&
            v.bounds.size.height < 60) {
            for (NSUInteger i = 0; i < kChannelCount; i++) {
                NSString *k = [@"channel." stringByAppendingString:
                               @(kChannelKeys[i])];
                if (DYLBool(DY3Key(k.UTF8String), NO) &&
                    [text isEqualToString:@(kChannels[i])]) {
                    UIView *t = v.superview ?: v;
                    if (!DY3IsOurs(t)) DY3SetHidden(t, YES);
                }
            }
            // Top rename.
            NSString *to = rename[text];
            if (to && [v isKindOfClass:[UILabel class]]) {
                if (!objc_getAssociatedObject(v, &kOrigText))
                    objc_setAssociatedObject(v, &kOrigText,
                        text ?: (id)[NSNull null], OBJC_ASSOCIATION_RETAIN);
                DY3Mark(v); ((UILabel *)v).text = to;
            }
            if (fabs(topScale - 1) > 0.001 && text.length &&
                [v isKindOfClass:[UILabel class]])
                DY3SetTransform(v, CGAffineTransformMakeScale(
                    MIN(MAX(topScale, 0.5), 2), MIN(MAX(topScale, 0.5), 2)),
                    NO);
            if (topAlpha < 0.999 &&
                ([cls containsString:@"NavigationBar"] ||
                 [cls containsString:@"TopBar"] ||
                 [cls containsString:@"TabBar"]))
                DY3SetAlpha(v, MAX(topAlpha, 0));
        }
        // Teen / update popups: hide the alert-ish ancestor.
        if ((teen && ([text containsString:@"青少年"] )) ||
            (update && ([text containsString:@"版本更新"] ||
                        [text containsString:@"发现新版本"] ||
                        [text containsString:@"立即更新"]))) {
            UIView *t = v;
            for (int i = 0; i < 4 && t.superview &&
                 t.bounds.size.height < 420; i++) t = t.superview;
            if (!DY3IsOurs(t) && t.bounds.size.height < 500)
                DY3SetHidden(t, YES);
        }
        // Danmaku colour (feed + live labels; live module may also tint,
        // last writer wins while both are on).
        if (danmuOn && [v isKindOfClass:[UILabel class]] &&
            DY3ClassHas(v, @"Danmaku,Danmu,Barrage")) {
            UILabel *l = (UILabel *)v;
            if (!objc_getAssociatedObject(v, &kOrigColor))
                objc_setAssociatedObject(v, &kOrigColor,
                    l.textColor ?: (id)[NSNull null],
                    OBJC_ASSOCIATION_RETAIN);
            DY3Mark(v);
            if (DY3On("danmu.rainbow")) {
                CGFloat hue = fmod(NSDate.date.timeIntervalSince1970 / 6.0 +
                    (l.hash % 100) / 100.0, 1.0);
                l.textColor = [UIColor colorWithHue:hue saturation:0.8
                                         brightness:1 alpha:1];
            } else if (danmuRandom) {
                l.textColor = [UIColor colorWithHue:(l.hash % 360) / 360.0
                    saturation:0.75 brightness:1 alpha:1];
            } else if (danmuColor) l.textColor = danmuColor;
            if (gClearActive && DY3On("clear.danmaku"))
                DY3SetHidden(v, YES);
        }
        // Video background colour.
        if (bgColor && DY3ClassHas(v, @"PlayerView,VideoView,FeedCell")) {
            if (!objc_getAssociatedObject(v, &kOrigBg))
                objc_setAssociatedObject(v, &kOrigBg,
                    v.backgroundColor ?: (id)[NSNull null],
                    OBJC_ASSOCIATION_RETAIN);
            DY3Mark(v); v.backgroundColor = bgColor;
        }
        // Progress hiding / clear-screen categories.
        BOOL isProgress = DY3ClassHas(v,
            @"ProgressSlider,ProgressBar,TimeProgress,SeekBar");
        if (isProgress && (DY3On("progress.hide") ||
            (gClearActive && (DY3On("clear.progressHide") ||
                              DY3On("clear.progressRemove")))))
            DY3SetHidden(v, YES);
        if (gClearActive) {
            if (DY3On("clear.slider") &&
                DY3ClassHas(v, @"DotsIndicator,StoryProgress,PageIndicator"))
                DY3SetHidden(v, YES);
            if (DY3On("clear.chapter") &&
                DY3ClassHas(v, @"ChapterProgress"))
                DY3SetHidden(v, YES);
            if (DY3On("clear.tabBar") &&
                ([v isKindOfClass:[UITabBar class]] ||
                 DY3ClassHas(v, @"TabBar")))
                DY3SetHidden(v, YES);
            if (DY3On("clear.danmaku") &&
                DY3ClassHas(v, @"Danmaku,Danmu,Barrage"))
                DY3SetHidden(v, YES);
        }
        // Comment keep danmaku: un-hide danmaku layers we hid.
        if (DY3On("gesture.commentKeepDanmaku") &&
            DY3ClassHas(v, @"Danmaku,Danmu,Barrage") && v.hidden &&
            DY3Touched(v))
            v.hidden = NO;
        // Simplify / name-hide long-press panel items.
        if ((DY3On("gesture.simplifyPanel") || panelHide.count) &&
            CGRectGetMinY(frame) > size.height * 0.35 &&
            text.length && text.length <= 12) {
            for (NSString *name in panelHide)
                if ([text containsString:name]) {
                    UIView *t = v.superview ?: v;
                    if (!DY3IsOurs(t)) DY3SetHidden(t, YES);
                }
        }
        // Avatar scale / alpha, nickname & caption offset.
        if (DY3ClassHas(v, @"AvatarView,AvatarButton")) {
            if (fabs(avatarScale - 1) > 0.001)
                DY3SetTransform(v, CGAffineTransformMakeScale(
                    MIN(MAX(avatarScale, 0.5), 2),
                    MIN(MAX(avatarScale, 0.5), 2)), NO);
            if (avatarAlpha < 0.999) DY3SetAlpha(v, MAX(avatarAlpha, 0));
        }
        if (nickOff != 0 && DY3ClassHas(v, @"Nickname,NickName,AuthorName"))
            DY3SetTransform(v, CGAffineTransformMakeTranslation(0, nickOff),
                            NO);
        if (descOff != 0 && DY3ClassHas(v, @"Description,DescLabel,Caption"))
            DY3SetTransform(v, CGAffineTransformMakeTranslation(0, descOff),
                            NO);
        // Notification banner radius / blur alpha.
        if (DY3ClassHas(v, @"Notification,Banner,Toast") &&
            frame.origin.y < 160) {
            if (!objc_getAssociatedObject(v, &kOrigRadius))
                objc_setAssociatedObject(v, &kOrigRadius,
                    @(v.layer.cornerRadius), OBJC_ASSOCIATION_RETAIN);
            DY3Mark(v);
            v.layer.cornerRadius = DY3Num("layout.notificationRadius", 12);
            v.clipsToBounds = YES;
            if (DY3On("layout.notificationBlur")) DY3SetAlpha(v, 0.88);
        }
        // Sheet / panel blur + dark.
        if ((DY3On("layout.sheetBlur") || DY3On("layout.panelBlur") ||
             DY3On("layout.panelDark")) &&
            DY3ClassHas(v, @"Sheet,Panel,ActionSheet,ShareView")) {
            DY3SetAlpha(v, DY3Num("layout.sheetBlurAlpha", 0.85));
            if (DY3On("layout.panelDark")) {
                if (!objc_getAssociatedObject(v, &kOrigBg))
                    objc_setAssociatedObject(v, &kOrigBg,
                        v.backgroundColor ?: (id)[NSNull null],
                        OBJC_ASSOCIATION_RETAIN);
                DY3Mark(v);
                v.backgroundColor = [UIColor colorWithWhite:0.12 alpha:0.95];
            }
        }
        // Comment placeholder fill.
        if (fill.length && [v isKindOfClass:[UITextField class]]) {
            UITextField *tf = (UITextField *)v;
            if (tf.placeholder.length &&
                ([tf.placeholder containsString:@"评论"] ||
                 [tf.placeholder containsString:@"说点什么"]))
                tf.placeholder = fill;
        }
        // Auto-select original photo.
        if (DY3On("gesture.autoOriginal") &&
            ([text isEqualToString:@"原图"] ||
             [text containsString:@"原图"])) {
            UIControl *c = [v isKindOfClass:[UIControl class]]
                ? (UIControl *)v
                : ([v.superview isKindOfClass:[UIControl class]]
                   ? (UIControl *)v.superview : nil);
            static NSMutableSet *tapped = nil;
            if (!tapped) tapped = [NSMutableSet set];
            if (c && !c.selected &&
                ![tapped containsObject:@((uintptr_t)c)]) {
                [tapped addObject:@((uintptr_t)c)];
                [c sendActionsForControlEvents:
                    UIControlEventTouchUpInside];
            }
        }
        // Disable double-tap like / sidebar swipe / home retap gestures.
        {
            static NSMutableSet *disabledByUs = nil;
            if (!disabledByUs) disabledByUs = [NSMutableSet set];
            for (UIGestureRecognizer *g in v.gestureRecognizers) {
                BOOL wantOff =
                    (DY3On("gesture.disableDoubleLike") &&
                     [g isKindOfClass:[UITapGestureRecognizer class]] &&
                     ((UITapGestureRecognizer *)g).numberOfTapsRequired == 2 &&
                     !DY3IsOurs(v)) ||
                    (DY3On("gesture.disableSidebarSwipe") &&
                     [g isKindOfClass:
                         [UIScreenEdgePanGestureRecognizer class]]);
                if (wantOff) {
                    if (g.enabled) {
                        [disabledByUs addObject:g]; g.enabled = NO;
                    }
                } else if ([disabledByUs containsObject:g]) {
                    [disabledByUs removeObject:g]; g.enabled = YES;
                }
            }
        }
    }
    DY3ApplyOverlays(views, size);
    DY3MaybeSkip(views);
    // Status bar: best-effort via top VC appearance update; host VC may
    // override prefersStatusBarHidden, then this has no visible effect.
    if (DY3On("layout.hideStatusBar"))
        [DYLTopVC() setNeedsStatusBarAppearanceUpdate];
}

#pragma mark - Actions (download / copy / tap host buttons)

static void DY3Haptic(void) {
    if (DY3On("guard.haptic"))
        [[[UINotificationFeedbackGenerator alloc] init]
            notificationOccurred:UINotificationFeedbackTypeSuccess];
}
static NSString *DY3URLFrom(id v) {
    if ([v isKindOfClass:[NSString class]] &&
        [(NSString *)v hasPrefix:@"http"]) return v;
    if ([v isKindOfClass:[NSURL class]]) return [v absoluteString];
    if ([v isKindOfClass:[NSArray class]])
        for (id x in (NSArray *)v) { NSString *s = DY3URLFrom(x); if (s) return s; }
    if (v && ![v isKindOfClass:[NSNumber class]])
        return DY3URLFrom(DY3Probe(v, @[@"urlList", @"url_list", @"urls",
                                        @"url", @"uri"]));
    return nil;
}
static NSString *DY3MediaURL(id m, BOOL audio) {
    if (audio) {
        id music = DY3Probe(m, @[@"music", @"musicInfo"]);
        return DY3URLFrom(DY3Probe(music, @[@"playUrl", @"play_url",
                                            @"audioUrl", @"url"]));
    }
    id video = DY3Probe(m, @[@"video"]);
    NSString *u = DY3URLFrom(DY3Probe(video, @[@"playAddr", @"play_addr",
        @"downloadAddr", @"download_addr"]));
    if (!u) { // highest bitrate entry if present
        id list = DY3Probe(video, @[@"bitRateList", @"bit_rate_list",
                                    @"bitRate"]);
        long best = -1;
        for (id e in ([list isKindOfClass:[NSArray class]] ? list : @[])) {
            long br = [DY3Probe(e, @[@"bitRate", @"bit_rate"]) longValue];
            NSString *cand = DY3URLFrom(DY3Probe(e, @[@"playAddr",
                @"play_addr", @"url"]));
            if (cand && br > best) { best = br; u = cand; }
        }
    }
    if (!u) u = DY3URLFrom(DY3Probe(m, @[@"images", @"imageList",
                                         @"cover", @"originCover"]));
    return u;
}
static void DY3SaveURL(NSString *urlStr, BOOL shareOnly) {
    NSURL *url = [NSURL URLWithString:urlStr ?: @""];
    if (!url) { DYLToast(@"未探测到媒体地址"); return; }
    DYLToast(@"下载中…");
    NSURLSessionConfiguration *cfg =
        [NSURLSessionConfiguration ephemeralSessionConfiguration];
    [[[NSURLSession sessionWithConfiguration:cfg]
        downloadTaskWithURL:url
        completionHandler:^(NSURL *loc, NSURLResponse *resp, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (err || !loc) { DYLToast(@"下载失败"); return; }
            NSString *ext = url.pathExtension.length ? url.pathExtension
                                                     : @"mp4";
            NSURL *tmp = [NSURL fileURLWithPath:[NSTemporaryDirectory()
                stringByAppendingPathComponent:
                [NSString stringWithFormat:@"dylite-dyyy.%@", ext]]];
            [NSFileManager.defaultManager removeItemAtURL:tmp error:nil];
            [NSFileManager.defaultManager copyItemAtURL:loc toURL:tmp
                                                  error:nil];
            BOOL isVideo = [@[@"mp4", @"mov", @"m4v"]
                containsObject:ext.lowercaseString];
            BOOL isImage = [@[@"jpg", @"jpeg", @"png", @"webp", @"heic"]
                containsObject:ext.lowercaseString];
            if (shareOnly || (!isVideo && !isImage)) {
                UIActivityViewController *vc =
                    [[UIActivityViewController alloc]
                        initWithActivityItems:@[tmp] applicationActivities:nil];
                [DYLTopVC() presentViewController:vc animated:YES
                                       completion:nil];
                DY3Haptic(); return;
            }
            [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
                if (isVideo)
                    [PHAssetChangeRequest
                        creationRequestForAssetFromVideoAtFileURL:tmp];
                else
                    [PHAssetChangeRequest
                        creationRequestForAssetFromImageAtFileURL:tmp];
            } completionHandler:^(BOOL ok, NSError *e) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    DYLToast(ok ? @"已保存到相册" : @"保存失败（相册权限？）");
                    if (ok) DY3Haptic();
                });
            }];
        });
    }] resume];
}
static BOOL DY3TapHostButton(NSArray<NSString *> *labels) {
    for (UIView *v in DY3AllViews()) {
        if (DY3IsOurs(v)) continue;
        NSString *t = DY3ViewText(v);
        for (NSString *label in labels)
            if ([t isEqualToString:label] ||
                [v.accessibilityLabel isEqualToString:label]) {
                UIControl *c = [v isKindOfClass:[UIControl class]]
                    ? (UIControl *)v
                    : ([v.superview isKindOfClass:[UIControl class]]
                       ? (UIControl *)v.superview : nil);
                if (c) {
                    [c sendActionsForControlEvents:
                        UIControlEventTouchUpInside];
                    return YES;
                }
            }
    }
    return NO;
}
static void DY3DoAction(NSString *action) {
    NSArray *views = DY3AllViews();
    id m = DY3CurrentModel(views);
    if ([action isEqualToString:@"save"]) DY3SaveURL(DY3MediaURL(m, NO), NO);
    else if ([action isEqualToString:@"audio"])
        DY3SaveURL(DY3MediaURL(m, YES), YES);
    else if ([action isEqualToString:@"interface"]) {
        // User-configured parser from DYLiteDownload (tool.parserURL) is
        // honoured by that module; here we only offer quality choices
        // found on the model itself, no built-in endpoint.
        id video = DY3Probe(m, @[@"video"]);
        id list = DY3Probe(video, @[@"bitRateList", @"bit_rate_list"]);
        NSMutableArray *urls = [NSMutableArray array];
        for (id e in ([list isKindOfClass:[NSArray class]] ? list : @[])) {
            NSString *u = DY3URLFrom(DY3Probe(e, @[@"playAddr",
                @"play_addr", @"url"]));
            if (u) [urls addObject:u];
        }
        if (DY3On("guard.showAllQuality") && urls.count > 1) {
            UIAlertController *a = [UIAlertController
                alertControllerWithTitle:@"选择清晰度" message:nil
                preferredStyle:UIAlertControllerStyleActionSheet];
            [urls enumerateObjectsUsingBlock:^(NSString *u, NSUInteger i,
                                               BOOL *stop) {
                [a addAction:[UIAlertAction
                    actionWithTitle:[NSString stringWithFormat:@"档位 %lu",
                                     (unsigned long)i + 1]
                    style:UIAlertActionStyleDefault
                    handler:^(UIAlertAction *x) { DY3SaveURL(u, NO); }]];
            }];
            [a addAction:[UIAlertAction actionWithTitle:@"取消"
                style:UIAlertActionStyleCancel handler:nil]];
            [DYLTopVC() presentViewController:a animated:YES completion:nil];
        } else DY3SaveURL(DY3MediaURL(m, NO), NO);
    }
    else if ([action isEqualToString:@"copyDesc"]) {
        NSString *d = DY3ProbeString(m, @[@"descriptionString", @"desc",
                                          @"title"]);
        if (d.length) { UIPasteboard.generalPasteboard.string = d;
                        DYLToast(@"文案已复制"); }
        else DYLToast(@"未探测到文案");
    }
    else if ([action isEqualToString:@"copyLink"]) {
        NSString *u = DY3ProbeString(m, @[@"shareURL", @"shareUrl",
                                          @"awemeUrl", @"url"]);
        if (!u && DY3ModelID(m).length)
            u = [@"https://www.douyin.com/video/"
                 stringByAppendingString:DY3ModelID(m)];
        if (u) { UIPasteboard.generalPasteboard.string = u;
                 DYLToast(@"链接已复制"); }
        else DYLToast(@"未探测到链接");
    }
    else if ([action isEqualToString:@"comment"]) {
        if (!DY3TapHostButton(@[@"评论"])) DYLToast(@"未找到评论按钮");
    }
    else if ([action isEqualToString:@"like"]) {
        if (!DY3TapHostButton(@[@"点赞", @"喜欢"])) DYLToast(@"未找到点赞按钮");
    }
    else if ([action isEqualToString:@"share"]) {
        if (!DY3TapHostButton(@[@"分享"])) DYLToast(@"未找到分享按钮");
    }
    else if ([action isEqualToString:@"panel"]) {
        // Ask host for its long-press panel by long-pressing centre; if
        // the host ignores synthetic touches, show our own menu instead.
        DYLToast(@"请在视频上长按打开面板");
    }
    else if ([action isEqualToString:@"saveVisibleImage"]) {
        UIImageView *best = nil; CGFloat area = 0;
        for (UIView *v in views) {
            if (![v isKindOfClass:[UIImageView class]] || DY3IsOurs(v))
                continue;
            UIImageView *iv = (UIImageView *)v;
            CGFloat a = iv.bounds.size.width * iv.bounds.size.height;
            if (iv.image && a > area && !iv.hidden) { area = a; best = iv; }
        }
        if (best.image) {
            UIImageWriteToSavedPhotosAlbum(best.image, nil, nil, nil);
            DYLToast(@"已保存可见图片（评论图/表情同理）"); DY3Haptic();
        } else DYLToast(@"未找到可见图片");
    }
}
static void DY3ShowDoubleMenu(void) {
    struct { const char *key, *title, *action; } items[] = {
        {"gesture.dmSave","保存视频/图片","save"},
        {"gesture.dmAudio","保存音频","audio"},
        {"gesture.dmInterface","接口保存","interface"},
        {"gesture.dmCopyDesc","复制文案","copyDesc"},
        {"gesture.dmCopyLink","复制链接","copyLink"},
        {"gesture.dmComment","打开评论","comment"},
        {"gesture.dmLike","点赞视频","like"},
        {"gesture.dmShare","分享视频","share"},
        {"gesture.dmPanel","长按面板","panel"},
    };
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:@"快捷菜单" message:nil
        preferredStyle:UIAlertControllerStyleActionSheet];
    int shown = 0;
    for (int i = 0; i < 9; i++) {
        if (!DY3On(items[i].key)) continue;
        shown++;
        NSString *act = @(items[i].action);
        [a addAction:[UIAlertAction actionWithTitle:@(items[i].title)
            style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *x) { DY3DoAction(act); }]];
    }
    if (!shown) { DYLToast(@"双击菜单子项全关，请在面板开启"); return; }
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [DYLTopVC() presentViewController:a animated:YES completion:nil];
}

#pragma mark - Floating buttons

@interface DY3FloatTarget : NSObject
@end
@implementation DY3FloatTarget
- (void)speedTap:(UIButton *)b {
    static const float rates[] = {0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 3.0};
    AVPlayer *p = DY3CurrentPlayer(DY3AllViews());
    if (!p) { DYLToast(@"未找到播放器"); return; }
    float cur = p.rate > 0 ? p.rate : 1.0;
    float next = rates[0];
    for (int i = 0; i < 7; i++)
        if (rates[i] > cur + 0.01) { next = rates[i]; break; }
    p.rate = next;
    [b setTitle:[NSString stringWithFormat:@"%.2gx", next]
       forState:UIControlStateNormal];
}
- (void)clearTap:(UIButton *)b {
    gClearActive = !gClearActive;
    [b setTitle:gClearActive ? @"恢复" : @"清屏"
       forState:UIControlStateNormal];
    if (!gClearActive) DY3RestoreAll(DY3AllViews());
    DY3Scan();
}
- (void)drag:(UIPanGestureRecognizer *)g {
    UIView *v = g.view;
    NSString *lockKey = v.tag == kTagSpeedBtn ? @"float.speedLocked"
                                              : @"float.clearLocked";
    if (DYLBool(DY3Key(lockKey.UTF8String), NO)) return;
    CGPoint t = [g translationInView:v.superview];
    v.center = CGPointMake(v.center.x + t.x, v.center.y + t.y);
    [g setTranslation:CGPointZero inView:v.superview];
    if (g.state == UIGestureRecognizerStateEnded) {
        NSString *px = v.tag == kTagSpeedBtn ? @"float.speedX" : @"float.clearX";
        NSString *py = v.tag == kTagSpeedBtn ? @"float.speedY" : @"float.clearY";
        DYLSetDouble(DY3Key(px.UTF8String), v.center.x);
        DYLSetDouble(DY3Key(py.UTF8String), v.center.y);
    }
}
- (void)lock:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSString *lockKey = g.view.tag == kTagSpeedBtn ? @"float.speedLocked"
                                                   : @"float.clearLocked";
    BOOL now = !DYLBool(DY3Key(lockKey.UTF8String), NO);
    DYLSetBool(DY3Key(lockKey.UTF8String), now);
    DYLToast(now ? @"按钮已锁定" : @"按钮已解锁");
}
@end
static DY3FloatTarget *gFloatTarget = nil;
static void DY3SyncFloatButtons(void) {
    UIWindow *w = DY3KeyWindow();
    if (!w) return;
    if (!gFloatTarget) gFloatTarget = [[DY3FloatTarget alloc] init];
    struct { NSInteger tag; const char *onKey, *xKey, *yKey, *title;
             SEL action; } defs[2] = {
        {kTagSpeedBtn, "float.speed", "float.speedX", "float.speedY",
         "1.0x", @selector(speedTap:)},
        {kTagClearBtn, "float.clear", "float.clearX", "float.clearY",
         "清屏", @selector(clearTap:)},
    };
    for (int i = 0; i < 2; i++) {
        UIButton *b = (UIButton *)[w viewWithTag:defs[i].tag];
        if (!DY3On(defs[i].onKey)) { [b removeFromSuperview]; continue; }
        CGFloat size = i == 0 ? MIN(MAX(DY3Num("float.speedSize", 44), 32), 72)
                              : 44;
        if (!b) {
            b = [UIButton buttonWithType:UIButtonTypeCustom];
            b.tag = defs[i].tag;
            b.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
            b.layer.cornerRadius = size / 2;
            b.titleLabel.font = [UIFont boldSystemFontOfSize:13];
            [b setTitleColor:UIColor.whiteColor
                    forState:UIControlStateNormal];
            [b setTitle:@(defs[i].title) forState:UIControlStateNormal];
            [b addTarget:gFloatTarget action:defs[i].action
                forControlEvents:UIControlEventTouchUpInside];
            [b addGestureRecognizer:[[UIPanGestureRecognizer alloc]
                initWithTarget:gFloatTarget action:@selector(drag:)]];
            [b addGestureRecognizer:[[UILongPressGestureRecognizer alloc]
                initWithTarget:gFloatTarget action:@selector(lock:)]];
            double x = DY3Num(defs[i].xKey, 0), y = DY3Num(defs[i].yKey, 0);
            b.center = x > 0 ? CGPointMake(x, y)
                : CGPointMake(w.bounds.size.width - 40,
                              w.bounds.size.height * (i == 0 ? 0.55 : 0.65));
            [w addSubview:b];
        }
        b.bounds = CGRectMake(0, 0, size, size);
        b.layer.cornerRadius = size / 2;
        b.alpha = i == 0 ? MIN(MAX(DY3Num("float.speedAlpha", 0.9), 0.2), 1)
                         : 0.9;
        b.hidden = gClearActive && i == 0 && DY3On("clear.speedBtn");
        [w bringSubviewToFront:b];
    }
}

#pragma mark - Window gestures

@interface DY3GestureTarget : NSObject <UIGestureRecognizerDelegate>
@end
@implementation DY3GestureTarget
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g
    shouldRecognizeSimultaneouslyWithGestureRecognizer:
        (UIGestureRecognizer *)o { return YES; }
- (void)doubleTap:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded) return;
    if (DY3IsOurs([g.view hitTest:[g locationInView:g.view]
                         withEvent:nil])) return;
    if (DY3On("gesture.doubleMenu")) DY3ShowDoubleMenu();
    else if (DY3On("gesture.doubleComment")) DY3DoAction(@"comment");
}
- (void)longSlide:(UILongPressGestureRecognizer *)g {
    static float baseRate = 1.0; static CGPoint start;
    AVPlayer *p = DY3CurrentPlayer(DY3AllViews());
    if (!p) return;
    if (g.state == UIGestureRecognizerStateBegan) {
        baseRate = p.rate > 0 ? p.rate : 1.0;
        start = [g locationInView:g.view];
    } else if (g.state == UIGestureRecognizerStateChanged) {
        CGFloat dy = start.y - [g locationInView:g.view].y;
        p.rate = MIN(MAX(baseRate + dy / 120.0, 0.25), 4.0);
    } else if (g.state == UIGestureRecognizerStateEnded ||
               g.state == UIGestureRecognizerStateCancelled) {
        p.rate = baseRate;
    }
}
- (void)landscapePan:(UIPanGestureRecognizer *)g {
    UIWindow *w = (UIWindow *)g.view;
    if (w.bounds.size.width <= w.bounds.size.height) return;
    static CGPoint start; static float startVol; static CGFloat startBright;
    AVPlayer *p = DY3CurrentPlayer(DY3AllViews());
    if (g.state == UIGestureRecognizerStateBegan) {
        start = [g locationInView:w];
        startBright = UIScreen.mainScreen.brightness;
        startVol = AVAudioSession.sharedInstance.outputVolume;
    } else if (g.state == UIGestureRecognizerStateChanged) {
        CGPoint now = [g locationInView:w];
        CGFloat dx = now.x - start.x, dy = start.y - now.y;
        if (fabs(dx) > fabs(dy)) return; // seek on end
        if (start.x < w.bounds.size.width / 2)
            UIScreen.mainScreen.brightness =
                MIN(MAX(startBright + dy / 300.0, 0), 1);
        else {
            // System volume via MPVolumeView slider (public API).
            static MPVolumeView *vv = nil;
            if (!vv) { vv = [[MPVolumeView alloc] initWithFrame:
                CGRectMake(-100, -100, 10, 10)]; [w addSubview:vv]; }
            for (UIView *sub in vv.subviews)
                if ([sub isKindOfClass:[UISlider class]])
                    ((UISlider *)sub).value =
                        MIN(MAX(startVol + dy / 300.0, 0), 1);
        }
    } else if (g.state == UIGestureRecognizerStateEnded && p) {
        CGFloat dx = [g locationInView:w].x - start.x;
        CGFloat dy = fabs([g locationInView:w].y - start.y);
        if (fabs(dx) > 40 && fabs(dx) > dy) {
            double cur = CMTimeGetSeconds(p.currentTime);
            [p seekToTime:CMTimeMakeWithSeconds(cur + dx / 10.0, 600)
                toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
        }
    }
}
- (void)twoFingerLong:(UILongPressGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateBegan)
        DYLiteExtraDYYYPresentPanel();
}
@end
static DY3GestureTarget *gGestureTarget = nil;
static void DY3InstallGestures(void) {
    UIWindow *w = DY3KeyWindow();
    if (!w) return;
    if (!gGestureTarget) gGestureTarget = [[DY3GestureTarget alloc] init];
    static __weak UIWindow *installedOn = nil;
    if (installedOn == w) return;
    installedOn = w;
    UITapGestureRecognizer *dt = [[UITapGestureRecognizer alloc]
        initWithTarget:gGestureTarget action:@selector(doubleTap:)];
    dt.numberOfTapsRequired = 2; dt.cancelsTouchesInView = NO;
    dt.delegate = gGestureTarget; [w addGestureRecognizer:dt];
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc]
        initWithTarget:gGestureTarget action:@selector(longSlide:)];
    lp.minimumPressDuration = 0.4; lp.cancelsTouchesInView = NO;
    lp.delegate = gGestureTarget;
    // Only enabled while its switch is on (checked in refresh).
    lp.enabled = DY3On("gesture.longPressSlideSpeed");
    lp.name = @"dy3.longSlide"; [w addGestureRecognizer:lp];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc]
        initWithTarget:gGestureTarget action:@selector(landscapePan:)];
    pan.cancelsTouchesInView = NO; pan.delegate = gGestureTarget;
    pan.enabled = DY3On("gesture.landscape");
    pan.name = @"dy3.landscape"; [w addGestureRecognizer:pan];
    UILongPressGestureRecognizer *tf = [[UILongPressGestureRecognizer alloc]
        initWithTarget:gGestureTarget action:@selector(twoFingerLong:)];
    tf.numberOfTouchesRequired = 2; tf.minimumPressDuration = 0.6;
    tf.cancelsTouchesInView = NO; tf.delegate = gGestureTarget;
    [w addGestureRecognizer:tf];
}
static void DY3SyncGestures(void) {
    UIWindow *w = DY3KeyWindow();
    for (UIGestureRecognizer *g in w.gestureRecognizers) {
        if ([g.name isEqualToString:@"dy3.longSlide"])
            g.enabled = DY3On("gesture.longPressSlideSpeed");
        if ([g.name isEqualToString:@"dy3.landscape"])
            g.enabled = DY3On("gesture.landscape");
    }
    // Home retap: disable tap gestures on the 首页 tab item only.
    if (DY3On("gesture.disableHomeRefresh")) {
        for (UIView *v in DY3AllViews()) {
            if (![DY3ViewText(v) isEqualToString:@"首页"]) continue;
            UIView *t = v.superview ?: v;
            for (UIGestureRecognizer *g in t.gestureRecognizers)
                if ([g isKindOfClass:[UITapGestureRecognizer class]])
                    g.enabled = NO;
        }
    }
}

#pragma mark - Custom tab icons

static NSString *DY3IconDir(void) {
    NSString *dir = [NSSearchPathForDirectoriesInDomains(
        NSLibraryDirectory, NSUserDomainMask, YES).firstObject
        stringByAppendingPathComponent:@"DYLiteExtraDYYY/icons"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir
        withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}
static void DY3ApplyIcons(NSArray<UIView *> *views, CGSize win) {
    double scale = DY3Num("icon.scale", 1);
    NSMutableArray<UIImageView *> *icons = [NSMutableArray array];
    for (UIView *v in views) {
        if (DY3IsOurs(v) || ![v isKindOfClass:[UIImageView class]]) continue;
        CGRect f = [v convertRect:v.bounds toView:nil];
        if (CGRectGetMinY(f) > win.height - 110 &&
            v.bounds.size.width >= 18 && v.bounds.size.width <= 44)
            [icons addObject:(UIImageView *)v];
    }
    [icons sortUsingComparator:^NSComparisonResult(UIImageView *a,
                                                   UIImageView *b) {
        CGFloat ax = [a convertRect:a.bounds toView:nil].origin.x;
        CGFloat bx = [b convertRect:b.bounds toView:nil].origin.x;
        return ax < bx ? NSOrderedAscending : NSOrderedDescending;
    }];
    // Dedupe near-identical x (badge overlays etc.), keep first five.
    NSMutableArray *slots = [NSMutableArray array];
    for (UIImageView *iv in icons) {
        CGFloat x = [iv convertRect:iv.bounds toView:nil].origin.x;
        BOOL dup = NO;
        for (UIImageView *s in slots)
            if (fabs([s convertRect:s.bounds toView:nil].origin.x - x) < 20)
                dup = YES;
        if (!dup) [slots addObject:iv];
        if (slots.count >= 5) break;
    }
    [slots enumerateObjectsUsingBlock:^(UIImageView *iv, NSUInteger i,
                                        BOOL *stop) {
        NSString *path = [DY3IconDir() stringByAppendingPathComponent:
            [NSString stringWithFormat:@"slot%lu.png", (unsigned long)i]];
        UIImage *img = [UIImage imageWithContentsOfFile:path];
        if (img) {
            if (!objc_getAssociatedObject(iv, &kOrigImage))
                objc_setAssociatedObject(iv, &kOrigImage,
                    iv.image ?: (id)[NSNull null], OBJC_ASSOCIATION_RETAIN);
            DY3Mark(iv); iv.image = img;
        }
        if (fabs(scale - 1) > 0.001)
            DY3SetTransform(iv, CGAffineTransformMakeScale(
                MIN(MAX(scale, 0.5), 2), MIN(MAX(scale, 0.5), 2)), NO);
    }];
    // Tab bar height delta (frame nudge, restored by scan-off path below).
    double delta = DY3Num("layout.tabBarHeightDelta", 0);
    if (delta != 0)
        for (UIView *v in views)
            if ([v isKindOfClass:[UITabBar class]]) {
                if (!objc_getAssociatedObject(v, &kOrigFrame))
                    objc_setAssociatedObject(v, &kOrigFrame,
                        [NSValue valueWithCGRect:v.frame],
                        OBJC_ASSOCIATION_RETAIN);
                CGRect orig = [objc_getAssociatedObject(v, &kOrigFrame)
                               CGRectValue];
                v.frame = CGRectMake(orig.origin.x, orig.origin.y - delta,
                    orig.size.width, orig.size.height + delta);
            }
}

#pragma mark - Config export / import / remote (own keys only)

static NSArray<NSString *> *DY3AllKeys(void) {
    NSMutableArray *keys = [NSMutableArray array];
    for (NSUInteger i = 0; i < kBoolCount; i++)
        [keys addObject:DY3Key(kBoolRows[i].key)];
    for (NSUInteger i = 0; i < kHideCount; i++)
        [keys addObject:DY3Key([@"hide." stringByAppendingString:
                                @(kHideRules[i].key)].UTF8String)];
    for (NSUInteger i = 0; i < kChannelCount; i++)
        [keys addObject:DY3Key([@"channel." stringByAppendingString:
                                @(kChannelKeys[i])].UTF8String)];
    for (NSUInteger i = 0; i < kValCount; i++)
        [keys addObject:DY3Key(kValRows[i].key)];
    return keys;
}
static NSString *DY3ExportConfig(void) {
    NSMutableDictionary *data = [NSMutableDictionary dictionary];
    for (NSString *k in DY3AllKeys()) {
        id v = [DYLDefaults() objectForKey:k];
        if (v) data[k] = v;
    }
    NSData *json = [NSJSONSerialization dataWithJSONObject:
        @{@"mode": @"patch", @"data": data} options:0 error:nil];
    return [[NSString alloc] initWithData:json
                                 encoding:NSUTF8StringEncoding];
}
static NSInteger DY3ApplyConfig(NSDictionary *payload) {
    NSDictionary *data = payload[@"data"];
    if (![data isKindOfClass:[NSDictionary class]]) return -1;
    BOOL replace = [payload[@"mode"] isEqualToString:@"replace"];
    if (replace)
        for (NSString *k in DY3AllKeys()) [DYLDefaults() removeObjectForKey:k];
    NSInteger n = 0;
    for (NSString *k in data) {
        if (![k hasPrefix:@"extra.dyyy."]) continue; // own keys only
        id v = data[k];
        if ([v isKindOfClass:[NSNumber class]] ||
            [v isKindOfClass:[NSString class]]) {
            [DYLDefaults() setObject:v forKey:k]; n++;
        }
    }
    DYLPostSettingsChanged(nil);
    return n;
}
static void DY3FetchRemote(void) {
    NSString *urlStr = DY3Str("config.remoteURL");
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!DY3On("config.remoteOn") || !url ||
        ![url.scheme isEqualToString:@"https"]) {
        DYLToast(@"远程配置未开启或地址非 https"); return;
    }
    [[[NSURLSession sessionWithConfiguration:
        NSURLSessionConfiguration.ephemeralSessionConfiguration]
        dataTaskWithURL:url completionHandler:^(NSData *d,
            NSURLResponse *r, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            NSDictionary *payload = d ? [NSJSONSerialization
                JSONObjectWithData:d options:0 error:nil] : nil;
            NSInteger n = [payload isKindOfClass:[NSDictionary class]]
                ? DY3ApplyConfig(payload) : -1;
            DYLToast(n >= 0 ? [NSString stringWithFormat:
                        @"远程配置已应用 %ld 项（仅本模块）", (long)n]
                            : @"远程配置拉取失败");
        });
    }] resume];
}

#pragma mark - Shake view-tree / confirm hooks / timer close

static IMP gOrigMotionEnded = NULL, gOrigSendActions = NULL;
static BOOL gConfirmBypass = NO;
static void DY3MotionEnded(id self, SEL _cmd, UIEventSubtype motion,
                           UIEvent *event) {
    if (motion == UIEventSubtypeMotionShake && DY3On("gesture.shakeTree")) {
        NSMutableString *dump = [NSMutableString string];
        for (UIView *v in DY3AllViews()) {
            NSString *t = DY3ViewText(v);
            [dump appendFormat:@"%@ %@ %@\n", NSStringFromClass(v.class),
             NSStringFromCGRect(v.frame), t];
            if (dump.length > 200000) break;
        }
        NSString *path = [NSTemporaryDirectory()
            stringByAppendingPathComponent:@"dylite-viewtree.txt"];
        [dump writeToFile:path atomically:YES
                 encoding:NSUTF8StringEncoding error:nil];
        UIActivityViewController *vc = [[UIActivityViewController alloc]
            initWithActivityItems:@[[NSURL fileURLWithPath:path]]
            applicationActivities:nil];
        [DYLTopVC() presentViewController:vc animated:YES completion:nil];
    }
    if (gOrigMotionEnded)
        ((void (*)(id, SEL, UIEventSubtype, UIEvent *))gOrigMotionEnded)
            (self, _cmd, motion, event);
}
static void DY3SendActions(id self, SEL _cmd, UIControlEvents events) {
    // Partial by design: only UIButton-path taps can be intercepted this
    // way; host custom UIControls bypass it (documented in header).
    if (!gConfirmBypass && (events & UIControlEventTouchUpInside) &&
        [self isKindOfClass:[UIButton class]]) {
        NSString *t = ((UIButton *)self).currentTitle
            ?: ((UIView *)self).accessibilityLabel ?: @"";
        BOOL follow = DY3On("guard.followConfirm") &&
            ([t isEqualToString:@"关注"] || [t containsString:@"关注"]);
        BOOL collect = DY3On("guard.collectConfirm") &&
            [t containsString:@"收藏"];
        if (follow || collect) {
            UIAlertController *a = [UIAlertController
                alertControllerWithTitle:follow ? @"确认关注？" : @"确认收藏？"
                message:nil preferredStyle:UIAlertControllerStyleAlert];
            __weak id weakSelf = self;
            [a addAction:[UIAlertAction actionWithTitle:@"确认"
                style:UIAlertActionStyleDefault
                handler:^(UIAlertAction *x) {
                    gConfirmBypass = YES;
                    [weakSelf sendActionsForControlEvents:events];
                    gConfirmBypass = NO;
                }]];
            [a addAction:[UIAlertAction actionWithTitle:@"取消"
                style:UIAlertActionStyleCancel handler:nil]];
            [DYLTopVC() presentViewController:a animated:YES completion:nil];
            return;
        }
    }
    if (gOrigSendActions)
        ((void (*)(id, SEL, UIControlEvents))gOrigSendActions)
            (self, _cmd, events);
}
static NSTimer *gCloseTimer = nil;
static void DY3SyncTimerClose(void) {
    [gCloseTimer invalidate]; gCloseTimer = nil;
    double mins = DY3Num("gesture.timerMinutes", 0);
    if (mins <= 0) return;
    gCloseTimer = [NSTimer scheduledTimerWithTimeInterval:mins * 60
        repeats:NO block:^(NSTimer *t) {
            UIAlertController *a = [UIAlertController
                alertControllerWithTitle:@"定时关闭" message:@"现在退出抖音？"
                preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:@"退出"
                style:UIAlertActionStyleDestructive
                handler:^(UIAlertAction *x) { exit(0); }]];
            [a addAction:[UIAlertAction actionWithTitle:@"取消"
                style:UIAlertActionStyleCancel handler:nil]];
            [DYLTopVC() presentViewController:a animated:YES completion:nil];
        }];
}

#pragma mark - Panel

@interface DY3PanelVC : UITableViewController
    <UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@property (nonatomic, strong) NSArray<NSDictionary *> *sections;
@property (nonatomic, assign) NSInteger iconSlot;
@end
@implementation DY3PanelVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"DYYY对照补齐";
    self.view.tag = kTagPanel;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(close)];
    NSMutableDictionary<NSString *, NSMutableArray *> *groups =
        [NSMutableDictionary dictionary];
    NSMutableArray<NSString *> *order = [NSMutableArray array];
    void (^add)(NSString *, NSDictionary *) =
        ^(NSString *g, NSDictionary *row) {
            if (!groups[g]) { groups[g] = [NSMutableArray array];
                              [order addObject:g]; }
            [groups[g] addObject:row];
        };
    for (NSUInteger i = 0; i < kBoolCount; i++)
        add(@(kBoolRows[i].group),
            @{@"key": DY3Key(kBoolRows[i].key),
              @"title": @(kBoolRows[i].title), @"kind": @"bool"});
    for (NSUInteger i = 0; i < kHideCount; i++)
        add(@"界面隐藏",
            @{@"key": DY3Key([@"hide." stringByAppendingString:
                              @(kHideRules[i].key)].UTF8String),
              @"title": @(kHideRules[i].title), @"kind": @"bool"});
    for (NSUInteger i = 0; i < kChannelCount; i++)
        add(@"频道移除",
            @{@"key": DY3Key([@"channel." stringByAppendingString:
                              @(kChannelKeys[i])].UTF8String),
              @"title": [@"移除" stringByAppendingString:@(kChannels[i])],
              @"kind": @"bool"});
    for (NSUInteger i = 0; i < kValCount; i++)
        add(@(kValRows[i].group),
            @{@"key": DY3Key(kValRows[i].key),
              @"title": @(kValRows[i].title),
              @"kind": @(kValRows[i].kind), @"hint": @(kValRows[i].hint)});
    NSArray *iconTitles = @[@"图标·首页", @"图标·朋友", @"图标·加号",
                            @"图标·消息", @"图标·我的", @"图标·恢复默认"];
    for (NSString *t in iconTitles)
        add(@"图标", @{@"title": t, @"kind": @"action", @"action": t});
    for (NSString *t in @[@"保存可见图片/评论图/表情", @"导出本模块配置",
                          @"从剪贴板导入配置", @"拉取远程配置",
                          @"清除本模块配置", @"关于（致谢 DYYY）"])
        add(@"动作", @{@"title": t, @"kind": @"action", @"action": t});
    NSMutableArray *sections = [NSMutableArray array];
    for (NSString *g in order)
        [sections addObject:@{@"title": g, @"rows": groups[g]}];
    self.sections = sections;
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv {
    return self.sections.count;
}
- (NSString *)tableView:(UITableView *)tv
    titleForHeaderInSection:(NSInteger)s {
    return self.sections[s][@"title"];
}
- (NSInteger)tableView:(UITableView *)tv
    numberOfRowsInSection:(NSInteger)s {
    return [self.sections[s][@"rows"] count];
}
- (UITableViewCell *)tableView:(UITableView *)tv
    cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"c"] ?:
        [[UITableViewCell alloc] initWithStyle:
            UITableViewCellStyleValue1 reuseIdentifier:@"c"];
    NSDictionary *row = self.sections[ip.section][@"rows"][ip.row];
    c.textLabel.text = row[@"title"];
    c.textLabel.font = [UIFont systemFontOfSize:14];
    NSString *kind = row[@"kind"];
    if ([kind isEqualToString:@"bool"]) {
        UISwitch *sw = [[UISwitch alloc] init];
        sw.on = DYLBool(row[@"key"], NO);
        sw.accessibilityIdentifier = row[@"key"];
        [sw addTarget:self action:@selector(toggle:)
            forControlEvents:UIControlEventValueChanged];
        c.accessoryView = sw; c.detailTextLabel.text = nil;
    } else {
        c.accessoryView = nil;
        c.detailTextLabel.text = [kind isEqualToString:@"action"] ? @"›"
            : ([DYLDefaults() objectForKey:row[@"key"]]
               ? [NSString stringWithFormat:@"%@",
                  [DYLDefaults() objectForKey:row[@"key"]]]
               : row[@"hint"]);
    }
    return c;
}
- (void)toggle:(UISwitch *)sw {
    DYLSetBool(sw.accessibilityIdentifier, sw.on);
    DYLPostSettingsChanged(sw.accessibilityIdentifier);
}
- (void)tableView:(UITableView *)tv
    didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *row = self.sections[ip.section][@"rows"][ip.row];
    NSString *kind = row[@"kind"];
    if ([kind isEqualToString:@"bool"]) return;
    if ([kind isEqualToString:@"action"]) {
        [self runAction:row[@"action"]]; return;
    }
    BOOL isNum = [kind isEqualToString:@"d"];
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:row[@"title"]
        message:row[@"hint"] preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        id cur = [DYLDefaults() objectForKey:row[@"key"]];
        tf.text = cur ? [NSString stringWithFormat:@"%@", cur] : @"";
        tf.placeholder = row[@"hint"];
        if (isNum) tf.keyboardType = UIKeyboardTypeDecimalPad;
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"保存"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            NSString *v = a.textFields.firstObject.text ?: @"";
            if (isNum) DYLSetDouble(row[@"key"], v.doubleValue);
            else DYLSetString(row[@"key"], v.length ? v : nil);
            DYLPostSettingsChanged(row[@"key"]);
            [self.tableView reloadData];
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)runAction:(NSString *)action {
    if ([action hasPrefix:@"图标·"] &&
        ![action isEqualToString:@"图标·恢复默认"]) {
        NSArray *titles = @[@"图标·首页", @"图标·朋友", @"图标·加号",
                            @"图标·消息", @"图标·我的"];
        self.iconSlot = [titles indexOfObject:action];
        UIImagePickerController *p = [[UIImagePickerController alloc] init];
        p.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
        p.delegate = self;
        [self presentViewController:p animated:YES completion:nil];
    } else if ([action isEqualToString:@"图标·恢复默认"]) {
        for (int i = 0; i < 5; i++)
            [NSFileManager.defaultManager removeItemAtPath:
                [DY3IconDir() stringByAppendingPathComponent:
                 [NSString stringWithFormat:@"slot%d.png", i]] error:nil];
        DY3RestoreAll(DY3AllViews()); DYLiteExtraDYYYRefresh();
        DYLToast(@"图标已恢复默认");
    } else if ([action isEqualToString:@"保存可见图片/评论图/表情"]) {
        [self close]; DY3DoAction(@"saveVisibleImage");
    } else if ([action isEqualToString:@"导出本模块配置"]) {
        UIPasteboard.generalPasteboard.string = DY3ExportConfig();
        DYLToast(@"配置 JSON 已复制");
    } else if ([action isEqualToString:@"从剪贴板导入配置"]) {
        NSData *d = [UIPasteboard.generalPasteboard.string
                     dataUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *payload = d ? [NSJSONSerialization
            JSONObjectWithData:d options:0 error:nil] : nil;
        NSInteger n = [payload isKindOfClass:[NSDictionary class]]
            ? DY3ApplyConfig(payload) : -1;
        DYLToast(n >= 0 ? [NSString stringWithFormat:@"已导入 %ld 项",
                           (long)n] : @"剪贴板不是有效配置");
        [self.tableView reloadData];
    } else if ([action isEqualToString:@"拉取远程配置"]) {
        DY3FetchRemote();
    } else if ([action isEqualToString:@"清除本模块配置"]) {
        for (NSString *k in DY3AllKeys())
            [DYLDefaults() removeObjectForKey:k];
        DYLPostSettingsChanged(nil);
        [self.tableView reloadData]; DYLToast(@"本模块配置已清除");
    } else if ([action isEqualToString:@"关于（致谢 DYYY）"]) {
        UIAlertController *a = [UIAlertController
            alertControllerWithTitle:@"关于"
            message:@"功能清单对照 DYYY（MIT，Copyright (c) 2024 huami），"
                    @"致谢其开源清单；本模块为自写实现，未复制其代码。"
                    @"全部开关默认关，键前缀 extra.dyyy.。"
            preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"好"
            style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
    }
}
- (void)imagePickerController:(UIImagePickerController *)p
    didFinishPickingMediaWithInfo:(NSDictionary *)info {
    UIImage *img = info[UIImagePickerControllerOriginalImage];
    [p dismissViewControllerAnimated:YES completion:nil];
    if (!img) return;
    NSString *path = [DY3IconDir() stringByAppendingPathComponent:
        [NSString stringWithFormat:@"slot%ld.png", (long)self.iconSlot]];
    [UIImagePNGRepresentation(img) writeToFile:path atomically:YES];
    DYLiteExtraDYYYRefresh();
    DYLToast(@"图标已保存");
}
- (void)imagePickerControllerDidCancel:(UIImagePickerController *)p {
    [p dismissViewControllerAnimated:YES completion:nil];
}
@end

#pragma mark - Install / refresh / present

static void DY3RefreshInternal(void) {
    if (!gInstalled) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        DY3InstallGestures();
        DY3SyncGestures();
        DY3SyncFloatButtons();
        DY3SyncTimerClose();
        BOOL any = DY3AnyOn() || gClearActive;
        if (any && !gTimer) {
            gTimer = [NSTimer scheduledTimerWithTimeInterval:0.5
                repeats:YES block:^(NSTimer *t) {
                    DY3Scan();
                    DY3SyncFloatButtons();
                    NSArray *views = DY3AllViews();
                    UIWindow *w = DY3KeyWindow();
                    DY3ApplyIcons(views, w ? w.bounds.size
                        : UIScreen.mainScreen.bounds.size);
                }];
        } else if (!any && gTimer) {
            [gTimer invalidate]; gTimer = nil;
            DY3RestoreAll(DY3AllViews());
        }
        if (any) DY3Scan();
    });
}
void DYLiteExtraDYYYInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gInstalled = YES;
        gSkippedIDs = [NSMutableSet set];
        DYLHook([UIWindow class], @selector(motionEnded:withEvent:),
                (IMP)DY3MotionEnded, &gOrigMotionEnded);
        DYLHook([UIButton class],
                @selector(sendActionsForControlEvents:),
                (IMP)DY3SendActions, &gOrigSendActions);
        [[NSNotificationCenter defaultCenter] addObserverForName:
            DYLiteSettingsChangedNotification object:nil
            queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *n) { DY3RefreshInternal(); }];
        DY3RefreshInternal();
    });
}
void DYLiteExtraDYYYRefresh(void) { DY3RefreshInternal(); }
void DYLiteExtraDYYYPresentPanel(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top || [top isKindOfClass:[DY3PanelVC class]]) return;
        DY3PanelVC *panel = [[DY3PanelVC alloc]
            initWithStyle:UITableViewStyleInsetGrouped];
        UINavigationController *nav = [[UINavigationController alloc]
            initWithRootViewController:panel];
        [top presentViewController:nav animated:YES completion:nil];
    });
}
