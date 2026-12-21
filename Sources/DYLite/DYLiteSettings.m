// DYLiteSettings.m
// Settings UI per user-supplied "DYLite 设置页.html": #F4F5F7 backdrop,
// white circular back button, centred 84pt avatar / 22pt nickname / ID /
// green-dot authorization line, white pill search (搜索设置项), 13pt grey
// group titles, white radius-22 cards, 52pt rows with 36pt #F1F2F5 icon
// tiles, dark-grey icons, tag pills, chevrons, #1F6B52 switches. Account
// header reads the live Douyin login (skeleton + logged-out states).
// No liquid glass. UI only: keys, group data and callbacks are unchanged.

#import "DYLiteSettings.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import "DYLiteCore.h"
#import "DYLiteAuth.h"
#import "DYLiteServices.h"
#import "DYLiteGapCards.h"
#import "DYLiteGapDYYYAction.h"
#import "DYLiteGapDYYYHide.h"
#import "DYLiteGapDylix.h"
#import "DYLiteGapKiller.h"
#import "DYLiteGapMedia.h"
#import "DYLiteGapVexCove.h"
#import "DYLiteGapVisual.h"
#import "DYLiteGapWtrwx.h"
#import "DYLiteVisual.h"
#import "DYLiteMusic.h"
#import "DYLiteExtraDYYY.h"
#import "DYLiteExtraMedia.h"
#import "DYLiteExtraTools.h"
#import "DYLiteXuuZEntry.h"
#import "DYLiteXuuZSecret.h"
#import "DYLiteXuuZVoice.h"
#import "DYLiteXuuZReply.h"
#import "DYLiteXuuZDisplay.h"
#import "DYLiteXuuZComment.h"
#import "DYLiteXuuZPlayback.h"
#import "DYLiteXuuZChat.h"
#import "DYLiteXuuZMedia.h"
#import "DYLiteXuuZConfig.h"
#import "DY778MergedEntry.h"

#pragma mark - Models

typedef NS_ENUM(NSInteger, DYLiteItemKind) {
    DYLiteItemKindSwitch,
    DYLiteItemKindSlider,
    DYLiteItemKindText,
    DYLiteItemKindAction,
};

@interface DYLiteItem : NSObject
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) DYLiteItemKind kind;
@property (nonatomic, assign) BOOL defaultBool;
@property (nonatomic, assign) double defaultDouble;
@property (nonatomic, assign) double minimumValue;
@property (nonatomic, assign) double maximumValue;
@property (nonatomic, copy) void (^action)(void);
+ (instancetype)switchItemWithKey:(NSString *)key title:(NSString *)title;
+ (instancetype)switchItemWithKey:(NSString *)key title:(NSString *)title defaultValue:(BOOL)defaultValue;
+ (instancetype)sliderItemWithKey:(NSString *)key title:(NSString *)title
                              min:(double)min max:(double)max defaultValue:(double)defaultValue;
+ (instancetype)textItemWithKey:(NSString *)key title:(NSString *)title;
+ (instancetype)actionItemWithTitle:(NSString *)title action:(void (^)(void))action;
@end

@implementation DYLiteItem
+ (instancetype)switchItemWithKey:(NSString *)key title:(NSString *)title {
    return [self switchItemWithKey:key title:title defaultValue:NO];
}
+ (instancetype)switchItemWithKey:(NSString *)key title:(NSString *)title defaultValue:(BOOL)defaultValue {
    DYLiteItem *item = [[self alloc] init];
    item.key = key;
    item.title = title;
    item.kind = DYLiteItemKindSwitch;
    item.defaultBool = defaultValue;
    return item;
}
+ (instancetype)sliderItemWithKey:(NSString *)key title:(NSString *)title
                              min:(double)min max:(double)max defaultValue:(double)defaultValue {
    DYLiteItem *item = [[self alloc] init];
    item.key = key;
    item.title = title;
    item.kind = DYLiteItemKindSlider;
    item.minimumValue = min;
    item.maximumValue = max;
    item.defaultDouble = defaultValue;
    return item;
}
+ (instancetype)textItemWithKey:(NSString *)key title:(NSString *)title {
    DYLiteItem *item = [[self alloc] init];
    item.key = key;
    item.title = title;
    item.kind = DYLiteItemKindText;
    return item;
}
+ (instancetype)actionItemWithTitle:(NSString *)title action:(void (^)(void))action {
    DYLiteItem *item = [[self alloc] init];
    item.title = title;
    item.kind = DYLiteItemKindAction;
    item.action = action;
    return item;
}
@end

@interface DYLiteGroup : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *symbolName;
@property (nonatomic, copy) NSArray<DYLiteItem *> *items;
+ (instancetype)groupWithTitle:(NSString *)title subtitle:(NSString *)subtitle
                    symbolName:(NSString *)symbolName items:(NSArray<DYLiteItem *> *)items;
@end

@implementation DYLiteGroup
+ (instancetype)groupWithTitle:(NSString *)title subtitle:(NSString *)subtitle
                    symbolName:(NSString *)symbolName items:(NSArray<DYLiteItem *> *)items {
    DYLiteGroup *group = [[self alloc] init];
    group.title = title;
    group.subtitle = subtitle;
    group.symbolName = symbolName;
    group.items = items;
    return group;
}
@end

static NSArray<DYLiteGroup *> *DYLiteAllGroups(void) {
    static NSArray<DYLiteGroup *> *groups = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        groups = @[
            [DYLiteGroup groupWithTitle:@"视觉与美化"
                               subtitle:@"装扮、样式与界面元素"
                             symbolName:@"paintpalette"
                                  items:@[
                [DYLiteItem switchItemWithKey:@"visual.skin" title:@"DySkin装扮"],
                [DYLiteItem switchItemWithKey:@"visual.glass" title:@"液态玻璃" defaultValue:YES],
                [DYLiteItem switchItemWithKey:@"visual.ins" title:@"Ins样式"],
                [DYLiteItem switchItemWithKey:@"visual.x" title:@"X样式"],
                [DYLiteItem switchItemWithKey:@"visual.orbit" title:@"环绕收纳"],
                [DYLiteItem switchItemWithKey:@"visual.hideLike" title:@"隐藏点赞"],
                [DYLiteItem switchItemWithKey:@"visual.hideComment" title:@"隐藏评论按钮"],
                [DYLiteItem switchItemWithKey:@"visual.hideShare" title:@"隐藏分享"],
                [DYLiteItem switchItemWithKey:@"visual.hideCollect" title:@"隐藏收藏"],
                [DYLiteItem switchItemWithKey:@"visual.hideMusic" title:@"隐藏音乐转盘"],
                [DYLiteItem switchItemWithKey:@"visual.hideAvatar" title:@"隐藏头像"],
                [DYLiteItem switchItemWithKey:@"visual.hideFollow" title:@"隐藏关注加号"],
                [DYLiteItem sliderItemWithKey:@"visual.alpha" title:@"界面透明度"
                                          min:0.2 max:1.0 defaultValue:1.0],
            ]],
            [DYLiteGroup groupWithTitle:@"工具与下载"
                               subtitle:@"下载、倍速与播放工具"
                             symbolName:@"wrench.and.screwdriver"
                                  items:@[
                [DYLiteItem switchItemWithKey:@"tool.download" title:@"下载视频"],
                [DYLiteItem sliderItemWithKey:@"tool.speed" title:@"倍速"
                                          min:0.5 max:3.0 defaultValue:1.0],
                [DYLiteItem switchItemWithKey:@"tool.progress" title:@"进度条常显"],
                [DYLiteItem switchItemWithKey:@"tool.clearscreen" title:@"两指双击清屏"],
                [DYLiteItem switchItemWithKey:@"tool.music" title:@"在线音乐"],
                [DYLiteItem switchItemWithKey:@"tool.liveRecord" title:@"直播录制"],
            ]],
            [DYLiteGroup groupWithTitle:@"净化与过滤"
                               subtitle:@"广告与内容过滤"
                             symbolName:@"shield"
                                  items:@[
                [DYLiteItem switchItemWithKey:@"filter.ad" title:@"过滤广告"],
                [DYLiteItem switchItemWithKey:@"filter.live" title:@"过滤直播"],
                [DYLiteItem switchItemWithKey:@"filter.image" title:@"过滤图文"],
                [DYLiteItem switchItemWithKey:@"filter.keywordOn" title:@"关键词过滤"],
                [DYLiteItem textItemWithKey:@"filter.keyword" title:@"关键词"],
            ]],
            [DYLiteGroup groupWithTitle:@"插件与服务"
                               subtitle:@"聊天、评论与直播增强"
                             symbolName:@"puzzlepiece.extension"
                                  items:@[
                [DYLiteItem switchItemWithKey:@"chat.antirecall" title:@"防撤回"],
                [DYLiteItem switchItemWithKey:@"chat.autospark" title:@"自动续火花"],
                [DYLiteItem switchItemWithKey:@"comment.copy" title:@"评论复制"],
                [DYLiteItem switchItemWithKey:@"comment.time" title:@"评论精确时间"],
                [DYLiteItem switchItemWithKey:@"live.bag" title:@"福袋提醒"],
                [DYLiteItem switchItemWithKey:@"service.backup" title:@"配置备份"],
                [DYLiteItem switchItemWithKey:@"service.feedback" title:@"反馈建议"],
            ]],
            // ---- ExtraLive 直播/粉丝（DYLiteExtraLive.h，29 键）----
            [DYLiteGroup groupWithTitle:@"直播补齐"
                               subtitle:@"观看时长、隐藏干扰、提醒与粉丝"
                             symbolName:@"play.tv"
                                  items:@[
                [DYLiteItem switchItemWithKey:@"extra.live.clock" title:@"观看时长胶囊"],  // 本次进入直播间起计时，可拖动
                [DYLiteItem textItemWithKey:@"extra.live.clockPrefix" title:@"观看胶囊前缀"],  // 默认「观看」
                [DYLiteItem sliderItemWithKey:@"extra.live.clockScale" title:@"观看胶囊缩放"
                                          min:0.75 max:1.5 defaultValue:1],  // 钳制 0.75~1.5
                [DYLiteItem textItemWithKey:@"extra.live.clockColor" title:@"观看胶囊文字颜色"],  // hex，默认 #FFFFFF
                [DYLiteItem switchItemWithKey:@"extra.live.infoRecord" title:@"直播信息记录"],  // 在线/人气/点赞等可见文本快照
                [DYLiteItem switchItemWithKey:@"extra.live.pkBar" title:@"PK 比分悬浮条"],  // 显示可见 PK/领先/落后文本
                [DYLiteItem switchItemWithKey:@"extra.live.hidePK" title:@"隐藏 PK 条"],
                [DYLiteItem switchItemWithKey:@"extra.live.hideSeat" title:@"隐藏连线席位区"],
                [DYLiteItem switchItemWithKey:@"extra.live.hideEnterBanner" title:@"隐藏进房/欢迎横幅"],
                [DYLiteItem switchItemWithKey:@"extra.live.hideLikeHeart" title:@"隐藏点赞飘心动画"],
                [DYLiteItem switchItemWithKey:@"extra.live.hideShopping" title:@"隐藏购物/小黄车入口"],
                [DYLiteItem switchItemWithKey:@"extra.live.hideFollowPrompt" title:@"隐藏关注引导"],
                [DYLiteItem switchItemWithKey:@"extra.live.hideDanmaku" title:@"隐藏弹幕层"],  // 类名含 Danmaku/Barrage
                [DYLiteItem switchItemWithKey:@"extra.live.commentFilter" title:@"直播评论关键词屏蔽"],  // 隐藏命中评论标签
                [DYLiteItem textItemWithKey:@"extra.live.commentKeywords" title:@"直播评论屏蔽关键词"],  // 逗号/换行分隔
                [DYLiteItem switchItemWithKey:@"extra.live.drawReminder" title:@"福袋/红包开奖倒计时提醒"],  // 只提醒，不参与
                [DYLiteItem sliderItemWithKey:@"extra.live.drawWarnSeconds" title:@"开奖提前提醒秒数"
                                          min:5 max:300 defaultValue:30],  // 钳制 5~300
                [DYLiteItem switchItemWithKey:@"extra.live.bagRecord" title:@"福袋/红包出现台账"],  // 计数+最近记录，不参与
                [DYLiteItem switchItemWithKey:@"extra.live.superBagReminder" title:@"超级/团购福袋提醒"],  // 只提醒，不参与
                [DYLiteItem switchItemWithKey:@"extra.live.pointsReminder" title:@"直播积分任务提醒"],  // 只提醒，不自动领取
                [DYLiteItem switchItemWithKey:@"extra.live.giftRecord" title:@"礼物文本台账"],  // 最近 20 条可见送礼文本
                [DYLiteItem switchItemWithKey:@"extra.live.audienceRecord" title:@"观众/贡献榜快照"],  // 可见文本快照
                [DYLiteItem switchItemWithKey:@"extra.live.roomHistory" title:@"直播间历史"],  // 时间+信息行，最近 30 条
                [DYLiteItem switchItemWithKey:@"extra.live.fansBadge" title:@"粉丝灯牌/等级高亮"],
                [DYLiteItem textItemWithKey:@"extra.live.fansColor" title:@"粉丝高亮颜色"],  // hex，默认 #FFD60A
                [DYLiteItem switchItemWithKey:@"extra.live.fansLibraryHit" title:@"主播库命中提醒"],  // 进入库内主播直播间时提示
                [DYLiteItem textItemWithKey:@"extra.live.fansLibrary" title:@"主播库昵称列表"],  // 逗号/换行分隔，本地
                [DYLiteItem switchItemWithKey:@"extra.live.fansCheckin" title:@"粉丝团签到提醒"],  // 每日一次，只提醒手动签到
                [DYLiteItem switchItemWithKey:@"extra.live.dock" title:@"直播工具悬浮入口"],  // 点开本地数据面板，可拖动
            ]],

            // ---- ExtraMedia 下载/媒体/音乐（DYLiteExtraMedia.h，20 键）----
            [DYLiteGroup groupWithTitle:@"下载与媒体补齐"
                               subtitle:@"图文、实况、分享栏、缓存与音乐定时"
                             symbolName:@"arrow.down.circle"
                                  items:@[
                [DYLiteItem switchItemWithKey:@"extra.media.images" title:@"图文批量保存"],
                [DYLiteItem switchItemWithKey:@"extra.media.livePhoto" title:@"实况配对保存"],
                [DYLiteItem switchItemWithKey:@"extra.media.avatar" title:@"作者头像原图"],
                [DYLiteItem switchItemWithKey:@"extra.media.infoCard" title:@"作品解析信息卡"],  // 作者/文案/时间/IP/统计点按复制等
                [DYLiteItem switchItemWithKey:@"extra.media.shareMenu" title:@"分享栏按钮管理"],
                [DYLiteItem textItemWithKey:@"extra.media.shareHidden" title:@"分享栏隐藏按钮"],  // 逗号分隔按钮名
                [DYLiteItem textItemWithKey:@"extra.media.shareOrder" title:@"分享栏按钮顺序"],  // 逗号分隔期望顺序
                [DYLiteItem switchItemWithKey:@"extra.media.hideCreateGroup" title:@"分享防误建群"],  // 隐藏建群入口
                [DYLiteItem switchItemWithKey:@"extra.media.audioBoost" title:@"声音增强"],
                [DYLiteItem sliderItemWithKey:@"extra.media.audioBoostPercent" title:@"声音增强百分比"
                                          min:0 max:300 defaultValue:0],  // +30%…+300%；<30 视为未启用档位
                [DYLiteItem switchItemWithKey:@"extra.media.backgroundMix" title:@"后台音频共播"],  // MixWithOthers
                [DYLiteItem switchItemWithKey:@"extra.media.hideNowPlaying" title:@"屏蔽灵动岛/锁屏播放信息"],
                [DYLiteItem switchItemWithKey:@"extra.media.cacheAuto" title:@"缓存自动整理"],  // 按容量/时间整理
                [DYLiteItem switchItemWithKey:@"extra.media.cacheOnLaunch" title:@"启动时清理缓存"],
                [DYLiteItem switchItemWithKey:@"extra.media.cacheOnReturn" title:@"回前台清理缓存"],
                [DYLiteItem sliderItemWithKey:@"extra.media.cacheMaxMB" title:@"缓存容量上限(MB)"
                                          min:0 max:5000 defaultValue:0],  // 0=不限
                [DYLiteItem sliderItemWithKey:@"extra.media.cacheMaxAgeHours" title:@"缓存最长存放(小时)"
                                          min:0 max:720 defaultValue:0],  // 0=不按时间
                [DYLiteItem switchItemWithKey:@"extra.media.recordLong" title:@"延长拍摄"],  // 上限探针 99999 秒
                [DYLiteItem switchItemWithKey:@"extra.media.musicSleep" title:@"音乐睡眠定时"],
                [DYLiteItem sliderItemWithKey:@"extra.media.musicSleepMinutes" title:@"音乐睡眠分钟数"
                                          min:0 max:180 defaultValue:0],  // 默认 0=不启动
            ]],

            // ---- ExtraPlayback 播放/信息流（DYLiteExtraPlayback.h，35 键）----
            [DYLiteGroup groupWithTitle:@"播放与信息流补齐"
                               subtitle:@"过滤、连播、手势、底栏与比例"
                             symbolName:@"play.rectangle"
                                  items:@[
                [DYLiteItem switchItemWithKey:@"extra.play.lowLikes" title:@"推荐低赞过滤"],  // 自动跳过，可下滑回看
                [DYLiteItem sliderItemWithKey:@"extra.play.lowLikesMin" title:@"低赞过滤最低点赞数"
                                          min:0 max:10000 defaultValue:1000],  // <=0 时按 1000
                [DYLiteItem switchItemWithKey:@"extra.play.suspectedAd" title:@"跳过疑似广告"],  // 启发式，自动跳过一次，可回看
                [DYLiteItem switchItemWithKey:@"extra.play.seenFilter" title:@"不再推荐看过的视频"],  // 本机记录作品 ID
                [DYLiteItem switchItemWithKey:@"extra.play.pauseAtEnd" title:@"播完自动暂停"],  // 连播开启时以连播优先
                [DYLiteItem switchItemWithKey:@"extra.play.autoNextRecommend" title:@"自动播放·推荐页"],  // 播完切下一条
                [DYLiteItem switchItemWithKey:@"extra.play.autoNextSearch" title:@"自动播放·搜索页"],
                [DYLiteItem switchItemWithKey:@"extra.play.autoNextProfile" title:@"自动播放·个人主页"],
                [DYLiteItem sliderItemWithKey:@"extra.play.liveCardStay" title:@"直播卡片停留时间(秒)"
                                          min:0 max:15 defaultValue:0],  // 0=关，钳制 3~15
                [DYLiteItem switchItemWithKey:@"extra.play.skipAdChapter" title:@"自动跳过广告章节"],  // 章节标题含「广告」
                [DYLiteItem switchItemWithKey:@"extra.play.longPressSpeedOn" title:@"自定义长按倍速"],  // 总开关
                [DYLiteItem sliderItemWithKey:@"extra.play.longPressSpeed" title:@"长按倍速速度"
                                          min:1 max:3 defaultValue:2],  // <=0 按 2.0；tool.speed 优先
                [DYLiteItem sliderItemWithKey:@"extra.play.volumeBoost" title:@"播放音量增强(%)"
                                          min:100 max:300 defaultValue:100],  // 0/<=100=关，钳制 101~300
                [DYLiteItem switchItemWithKey:@"extra.play.backgroundMix" title:@"后台音频共播"],  // 混音，不打断其他 App
                [DYLiteItem switchItemWithKey:@"extra.play.hideNowPlaying" title:@"屏蔽灵动岛播放信息"],  // 锁屏同步隐藏
                [DYLiteItem switchItemWithKey:@"extra.play.tagNoJump" title:@"文案标签禁止跳转搜索"],
                [DYLiteItem switchItemWithKey:@"extra.play.homeRetapKeep" title:@"首页重按保留作品"],
                [DYLiteItem switchItemWithKey:@"extra.play.disablePullRefresh" title:@"禁用下拉刷新推荐频道"],
                [DYLiteItem switchItemWithKey:@"extra.play.singleColumn" title:@"首页保持单列"],  // 隐藏双列入口
                [DYLiteItem switchItemWithKey:@"extra.play.noAutoLive" title:@"禁止自动进入直播"],  // 禁用进房提示点击，尽力而为
                [DYLiteItem switchItemWithKey:@"extra.play.hideLiveEnter" title:@"隐藏进入直播提示"],
                [DYLiteItem switchItemWithKey:@"extra.play.pinchLock" title:@"放大浏览时锁定作品"],  // 捏合期间禁止上下滑切条
                [DYLiteItem sliderItemWithKey:@"extra.play.swipeTopMode" title:@"上半屏左滑模式"
                                          min:0 max:2 defaultValue:0],  // 0=关 1=切换导航栏 2=进入作者主页
                [DYLiteItem sliderItemWithKey:@"extra.play.swipeBottomMode" title:@"下半屏左滑模式"
                                          min:0 max:2 defaultValue:0],  // 同上
                [DYLiteItem switchItemWithKey:@"extra.play.fullscreen" title:@"全屏播放"],  // 隐藏底栏延伸画面
                [DYLiteItem switchItemWithKey:@"extra.play.tabBarClear" title:@"底栏背景透明"],
                [DYLiteItem switchItemWithKey:@"extra.play.hideTabBadge" title:@"隐藏底栏红点"],
                [DYLiteItem switchItemWithKey:@"extra.play.tabTextHide" title:@"底栏文字隐身"],  // 仍可点击
                [DYLiteItem textItemWithKey:@"extra.play.tabTextRename" title:@"底栏文字改名"],  // 格式「首页=主页,消息=私信」
                [DYLiteItem switchItemWithKey:@"extra.play.scaleOn" title:@"播放界面比例"],  // 总开关
                [DYLiteItem sliderItemWithKey:@"extra.play.scaleRight" title:@"右侧栏比例(%)"
                                          min:50 max:150 defaultValue:100],  // 0/100=原始，钳制 50~150
                [DYLiteItem sliderItemWithKey:@"extra.play.scaleNick" title:@"昵称比例(%)"
                                          min:50 max:150 defaultValue:100],  // 同上
                [DYLiteItem sliderItemWithKey:@"extra.play.scaleDesc" title:@"文案比例(%)"
                                          min:50 max:150 defaultValue:100],  // 同上
                [DYLiteItem switchItemWithKey:@"extra.play.blockViewHistory" title:@"阻止上传浏览记录"],  // 拦截相关 NSURLSession 请求，尽力而为
                [DYLiteItem switchItemWithKey:@"extra.play.blockVisitor" title:@"禁止上传访客记录"],  // 同上
            ]],

            // ---- ExtraSocial 评论/聊天/社交（DYLiteExtraSocial.h，39 键）----
            [DYLiteGroup groupWithTitle:@"评论聊天与社交补齐"
                               subtitle:@"评论、聊天、主页与粉丝团"
                             symbolName:@"bubble.left.and.bubble.right"
                                  items:@[
                [DYLiteItem switchItemWithKey:@"extra.social.comment.expand" title:@"长评论自动展开"],  // 自动点「展开」
                [DYLiteItem switchItemWithKey:@"extra.social.comment.keywordFilter" title:@"评论关键词屏蔽"],  // 命中评论变淡
                [DYLiteItem textItemWithKey:@"extra.social.comment.keywords" title:@"评论屏蔽关键词"],  // 逗号/换行分隔
                [DYLiteItem switchItemWithKey:@"extra.social.comment.textStyle" title:@"评论文字样式"],  // 自定义字号/颜色
                [DYLiteItem sliderItemWithKey:@"extra.social.comment.fontSize" title:@"评论字号"
                                          min:10 max:24 defaultValue:15],  // 默认 15，范围 10~24
                [DYLiteItem textItemWithKey:@"extra.social.comment.textColor" title:@"评论文字颜色"],  // hex，如 #333333
                [DYLiteItem switchItemWithKey:@"extra.social.comment.sortList" title:@"评论按点赞排序按钮"],  // 手动按钮，只读排序已加载评论
                [DYLiteItem switchItemWithKey:@"extra.social.comment.confirmLike" title:@"评论点赞/点踩前确认"],
                [DYLiteItem switchItemWithKey:@"extra.social.comment.blueText" title:@"评论蓝字包裹按钮"],  // 手动包裹，绝不自动发送
                [DYLiteItem textItemWithKey:@"extra.social.comment.blueMark" title:@"蓝字标记对"],  // 默认空
                [DYLiteItem switchItemWithKey:@"extra.social.comment.ai" title:@"评论 AI 草稿按钮"],  // 手动生成，插入输入框不发送
                [DYLiteItem textItemWithKey:@"extra.social.comment.aiEndpoint" title:@"评论 AI 接口地址"],  // OpenAI 兼容 base URL 或 /chat/completions
// TODO(secure):                 [DYLiteItem textItemWithKey:@"extra.social.comment.aiKey" title:@"评论 AI API Key"],  // 明文 text 行会暴露 Key，加 secureTextEntry 行后再启用
                [DYLiteItem textItemWithKey:@"extra.social.comment.aiModel" title:@"评论 AI 模型名"],
                [DYLiteItem textItemWithKey:@"extra.social.comment.aiPersona" title:@"评论 AI 人设提示"],  // 可选
                [DYLiteItem switchItemWithKey:@"extra.social.comment.draft" title:@"保留未发送评论草稿"],
                [DYLiteItem switchItemWithKey:@"extra.social.comment.visibility" title:@"发评论后可见性提醒"],  // 提醒手动检查，不下结论
                [DYLiteItem switchItemWithKey:@"extra.social.chat.timeLabel" title:@"聊天消息精确时间"],
                [DYLiteItem switchItemWithKey:@"extra.social.chat.recallNotify" title:@"撤回消息提醒"],  // 基于既有 chat.recallArchive 数据
                [DYLiteItem switchItemWithKey:@"extra.social.chat.recallArchiveUI" title:@"聊天内查看撤回存档按钮"],
                [DYLiteItem switchItemWithKey:@"extra.social.chat.editHistory" title:@"保留消息编辑历史"],  // 本地保留可见消息旧版本
                [DYLiteItem switchItemWithKey:@"extra.social.chat.retention" title:@"聊天文本本地存档"],  // 有上限，最新在前
                [DYLiteItem switchItemWithKey:@"extra.social.chat.bubbleColor" title:@"聊天泡泡染色"],
                [DYLiteItem textItemWithKey:@"extra.social.chat.bubbleHex" title:@"聊天泡泡颜色"],  // hex，默认 #DCEBFF
                [DYLiteItem switchItemWithKey:@"extra.social.chat.sparkRename" title:@"火花标签本地改名"],
                [DYLiteItem textItemWithKey:@"extra.social.chat.sparkOldName" title:@"火花原名"],  // 默认「火花」
                [DYLiteItem textItemWithKey:@"extra.social.chat.sparkNewName" title:@"火花新名"],  // 替换文本
                [DYLiteItem switchItemWithKey:@"extra.social.chat.newGroupMute" title:@"新群自动免打扰"],  // 见入群提示+免打扰开关时自动打开
                [DYLiteItem switchItemWithKey:@"extra.social.chat.foldedNotify" title:@"折叠消息有人@我提醒"],  // 出现「[有人@我]」时 toast
                [DYLiteItem switchItemWithKey:@"extra.social.chat.hideCreateGroup" title:@"隐藏分享建群并发送"],
                [DYLiteItem switchItemWithKey:@"extra.social.social.confirmFollow" title:@"关注前确认"],
                [DYLiteItem switchItemWithKey:@"extra.social.social.profilePrivacy" title:@"阻止主页访问记录上传"],  // 匹配 URL 任务不恢复
                [DYLiteItem switchItemWithKey:@"extra.social.social.profileWorks" title:@"主页默认打开作品页"],
                [DYLiteItem switchItemWithKey:@"extra.social.social.profileCopy" title:@"主页数字点按复制"],
                [DYLiteItem switchItemWithKey:@"extra.social.social.fansBadge" title:@"粉丝团等级徽标"],  // 屏上找到才显示
                [DYLiteItem switchItemWithKey:@"extra.social.fans.checkin" title:@"粉丝团签到"],  // 可见签到按钮每日自动点一次，否则只提醒
                [DYLiteItem sliderItemWithKey:@"extra.social.fans.checkinHour" title:@"粉丝团签到小时"
                                          min:0 max:23 defaultValue:9],  // 默认 9，范围 0~23
                [DYLiteItem switchItemWithKey:@"extra.social.fans.followClear" title:@"关注清理预览"],  // 仅本地预览，不执行取关
                [DYLiteItem textItemWithKey:@"extra.social.fans.followExclude" title:@"关注清理排除名单"],  // 互关/特别关注，逗号/换行分隔
            ]],

            // ---- ExtraTools 工具/服务/账号（DYLiteExtraTools.h，22 键）----
            [DYLiteGroup groupWithTitle:@"工具与账号补齐"
                               subtitle:@"缓存、备份、快捷入口、AI 草稿与账号"
                             symbolName:@"gearshape.2"
                                  items:@[
                [DYLiteItem switchItemWithKey:@"extra.tool.cache" title:@"缓存扫描与自动清理"],  // 手动+自动清理
                [DYLiteItem sliderItemWithKey:@"extra.tool.cache.maxMB" title:@"缓存自动清理阈值(MB)"
                                          min:0 max:5000 defaultValue:500],  // 默认 500
                [DYLiteItem sliderItemWithKey:@"extra.tool.cache.maxAgeDays" title:@"缓存保留天数"
                                          min:0 max:365 defaultValue:30],  // 删除早于 N 天，默认 30
                [DYLiteItem switchItemWithKey:@"extra.tool.cache.includeTmp" title:@"缓存清理包含临时目录"],  // NSTemporaryDirectory
                [DYLiteItem switchItemWithKey:@"extra.tool.backupPlus" title:@"完整配置备份/快照/清除"],
                [DYLiteItem switchItemWithKey:@"extra.tool.search" title:@"设置搜索与快捷面板"],  // 可搜索设置目录
                [DYLiteItem switchItemWithKey:@"extra.tool.quickEntry" title:@"三指双击打开快捷面板"],
                [DYLiteItem switchItemWithKey:@"extra.tool.quickButton" title:@"悬浮按钮打开快捷面板"],  // 可拖动
                [DYLiteItem switchItemWithKey:@"extra.tool.aiComment" title:@"AI 评论草稿"],  // 手动发送，绝不自动发
                [DYLiteItem textItemWithKey:@"extra.tool.ai.endpoint" title:@"AI 接口地址"],  // 用户自备 OpenAI 兼容 base URL
                [DYLiteItem textItemWithKey:@"extra.tool.ai.model" title:@"AI 模型名"],
// TODO(secure):                 [DYLiteItem textItemWithKey:@"extra.tool.ai.apiKey" title:@"AI API Key"],  // 明文 text 行会暴露 Key，加 secureTextEntry 行后再启用
                [DYLiteItem textItemWithKey:@"extra.tool.ai.persona" title:@"AI 人设/风格提示"],
                [DYLiteItem sliderItemWithKey:@"extra.tool.ai.temperature" title:@"AI 采样温度"
                                          min:0 max:2 defaultValue:0.8],  // 默认 0.8
                [DYLiteItem switchItemWithKey:@"extra.tool.ai.localTemplate" title:@"AI 本地模板草稿"],  // 无 API 时离线模板
                [DYLiteItem switchItemWithKey:@"extra.tool.account" title:@"账号备注/主页/隐私清单"],
                [DYLiteItem textItemWithKey:@"extra.tool.account.notes" title:@"账号备注"],  // 自由文本，勿填凭据
                [DYLiteItem textItemWithKey:@"extra.tool.account.homepage" title:@"本人主页链接"],  // 供复制/打开
                [DYLiteItem switchItemWithKey:@"extra.tool.listPlan" title:@"名单清理规划"],  // 仅规划，不做宿主操作
                [DYLiteItem switchItemWithKey:@"extra.tool.confirm" title:@"工具动作额外确认"],
                [DYLiteItem switchItemWithKey:@"extra.tool.quiet" title:@"静默本模块提示"],  // 抑制 toast
                [DYLiteItem switchItemWithKey:@"extra.tool.storage" title:@"沙盒存储占用查看"],  // 只读明细
            ]],

            // ---- ExtraVisual 视觉/皮肤/主页（DYLiteExtraVisual.h，11 键）----
            [DYLiteGroup groupWithTitle:@"视觉补齐"
                               subtitle:@"底栏、强调色、主页与界面比例"
                             symbolName:@"paintbrush"
                                  items:@[
                [DYLiteItem sliderItemWithKey:@"extra.visual.tabBarStyle" title:@"底栏背景样式"
                                          min:0 max:2 defaultValue:0],  // 0=默认 1=透明 2=毛玻璃；visual.glass/x 开时跳过
                [DYLiteItem switchItemWithKey:@"extra.visual.tabLabelsHide" title:@"隐藏底栏文字"],  // 仍可点击
                [DYLiteItem textItemWithKey:@"extra.visual.tabLabelsRename" title:@"底栏文字改名"],  // 格式「首页=主页,消息=私信」
                [DYLiteItem switchItemWithKey:@"extra.visual.tabBadgesHide" title:@"隐藏底栏红点/角标"],  // 仅视图，未读状态不变
                [DYLiteItem switchItemWithKey:@"extra.visual.accent" title:@"全局强调色"],  // tint 颜色
                [DYLiteItem textItemWithKey:@"extra.visual.accentColor" title:@"强调色颜色"],  // #RRGGBB，accent 开时使用
                [DYLiteItem switchItemWithKey:@"extra.visual.profileDefaultWorks" title:@"主页默认打开作品页"],  // 每页实例点一次作品 tab
                [DYLiteItem switchItemWithKey:@"extra.visual.quietShare" title:@"隐藏分享建群并发送"],
                [DYLiteItem sliderItemWithKey:@"extra.visual.scaleNickname" title:@"昵称缩放"
                                          min:0.5 max:2 defaultValue:1],  // 1.0=关，0.5~2.0
                [DYLiteItem sliderItemWithKey:@"extra.visual.scaleCaption" title:@"文案缩放"
                                          min:0.5 max:2 defaultValue:1],  // 1.0=关
                [DYLiteItem sliderItemWithKey:@"extra.visual.scaleRight" title:@"右侧按钮列缩放"
                                          min:0.5 max:2 defaultValue:1],  // 1.0=关
            ]],

            // ---- ExtraKiller 净化/外观/交互（DYLiteExtraKiller.h，50 键）----
            [DYLiteGroup groupWithTitle:@"净化与外观补齐"
                               subtitle:@"页面净化、透明度、弹幕与倍速浮钮"
                             symbolName:@"sparkles"
                                  items:@[
                [DYLiteItem switchItemWithKey:@"extra.killer.commentSurvey" title:@"隐藏评论氛围评价卡"],  // 评论「氛围是否满意」评价卡
                [DYLiteItem sliderItemWithKey:@"extra.killer.commentBottomBar" title:@"评论回复底栏模式"
                                          min:0 max:2 defaultValue:0],  // 0关/1隐形可点/2移除
                [DYLiteItem switchItemWithKey:@"extra.killer.searchClean" title:@"搜索页区块净化"],  // 历史/猜你想搜/热榜区块
                [DYLiteItem switchItemWithKey:@"extra.killer.searchCamera" title:@"隐藏搜索页相机入口"],
                [DYLiteItem switchItemWithKey:@"extra.killer.friendRecommend" title:@"隐藏朋友推荐卡"],  // 朋友页推荐卡+限时日常胶囊
                [DYLiteItem switchItemWithKey:@"extra.killer.messageClean" title:@"消息页入口净化"],  // 互动消息/限时日常入口行
                [DYLiteItem switchItemWithKey:@"extra.killer.profileGuide" title:@"隐藏主页发布引导横幅"],
                [DYLiteItem switchItemWithKey:@"extra.killer.profileService" title:@"隐藏主页服务行"],  // 观看历史/全部功能服务行
                [DYLiteItem textItemWithKey:@"extra.killer.profileTabs" title:@"主页隐藏分页名"],  // 逗号分隔
                [DYLiteItem switchItemWithKey:@"extra.killer.playbackAnchors" title:@"隐藏播放页锚点/贴纸"],  // 锚点/话题贴纸
                [DYLiteItem textItemWithKey:@"extra.killer.anchorTexts" title:@"额外锚点文案"],  // 逗号分隔
                [DYLiteItem switchItemWithKey:@"extra.killer.playbackBottom" title:@"隐藏播放页底部栏目"],  // 相关搜索/相关视频/合集等
                [DYLiteItem switchItemWithKey:@"extra.killer.doubleColumnAI" title:@"隐藏双列流 AI 按钮"],  // AI/Copilot 按钮
                [DYLiteItem textItemWithKey:@"extra.killer.topChannels" title:@"顶栏隐藏频道名"],  // 逗号分隔
                [DYLiteItem switchItemWithKey:@"extra.killer.topBadge" title:@"隐藏顶栏红点"],
                [DYLiteItem switchItemWithKey:@"extra.killer.sideBadge" title:@"隐藏侧栏红点"],
                [DYLiteItem sliderItemWithKey:@"extra.killer.topBarAlpha" title:@"顶栏透明度(%)"
                                          min:0 max:100 defaultValue:0],  // 0/>=100=关
                [DYLiteItem switchItemWithKey:@"extra.killer.hidePlus" title:@"底栏拍摄键隐形"],  // 仍可点
                [DYLiteItem switchItemWithKey:@"extra.killer.avatarRing" title:@"隐藏头像外环装饰"],
                [DYLiteItem switchItemWithKey:@"extra.killer.chatTopClean" title:@"隐藏聊天顶栏文案"],  // 在线/火花文案
                [DYLiteItem switchItemWithKey:@"extra.killer.chatInputClean" title:@"隐藏聊天输入区入口"],  // 表情建议/相册入口
                [DYLiteItem switchItemWithKey:@"extra.killer.noteTopClean" title:@"隐藏图文详情分段控件"],  // 图文详情顶部分段控件
                [DYLiteItem switchItemWithKey:@"extra.killer.detailClean" title:@"详情页净化"],  // 详情页底栏/搜索入口
                [DYLiteItem textItemWithKey:@"extra.killer.menuHideTexts" title:@"长按菜单隐藏项文案"],  // 要隐藏的菜单项文案
                [DYLiteItem switchItemWithKey:@"extra.killer.splashSkip" title:@"开屏广告自动跳过"],  // 自动点「跳过」，仅开屏类名/文案
                [DYLiteItem switchItemWithKey:@"extra.killer.categorySkip" title:@"特殊卡片自动跳过"],  // 下滑可回看
                [DYLiteItem textItemWithKey:@"extra.killer.categoryWords" title:@"特殊卡片类别词"],  // 逗号分隔，默认内置词表
                [DYLiteItem sliderItemWithKey:@"extra.killer.interactionOffsetY" title:@"右侧互动列上移(pt)"
                                          min:0 max:80 defaultValue:0],  // 0=关
                [DYLiteItem sliderItemWithKey:@"extra.killer.infoOffsetY" title:@"昵称/文案上移(pt)"
                                          min:0 max:80 defaultValue:0],
                [DYLiteItem sliderItemWithKey:@"extra.killer.progressOffsetY" title:@"进度条上移(pt)"
                                          min:0 max:80 defaultValue:0],
                [DYLiteItem sliderItemWithKey:@"extra.killer.nicknameAlpha" title:@"昵称透明度(%)"
                                          min:0 max:100 defaultValue:0],  // 0/>=100=关
                [DYLiteItem sliderItemWithKey:@"extra.killer.captionAlpha" title:@"文案透明度(%)"
                                          min:0 max:100 defaultValue:0],
                [DYLiteItem switchItemWithKey:@"extra.killer.danmakuColor" title:@"弹幕改色"],  // 固定色
                [DYLiteItem textItemWithKey:@"extra.killer.danmakuHex" title:@"弹幕颜色"],  // #RRGGBB，默认 #FFD60A
                [DYLiteItem switchItemWithKey:@"extra.killer.danmakuRainbow" title:@"弹幕彩虹"],  // 每条按文本哈希取色
                [DYLiteItem switchItemWithKey:@"extra.killer.publishInfo" title:@"发布时间/地区悬浮"],  // 模型探测，探不到不显示
                [DYLiteItem switchItemWithKey:@"extra.killer.progressTime" title:@"已播/总时长悬浮标签"],  // 读 AVPlayer
                [DYLiteItem switchItemWithKey:@"extra.killer.glassSurfaces" title:@"面板毛玻璃背板"],  // 评论/分享/聊天输入/图文/听抖音面板
                [DYLiteItem sliderItemWithKey:@"extra.killer.iconStyle" title:@"互动图标样式"
                                          min:0 max:2 defaultValue:0],  // 0关/1描边SF/2填充SF
                [DYLiteItem sliderItemWithKey:@"extra.killer.plusStyle" title:@"拍摄键图标样式"
                                          min:0 max:2 defaultValue:0],  // 0关/1相机SF/2加号SF
                [DYLiteItem switchItemWithKey:@"extra.killer.cardFit" title:@"视频层 AspectFit"],  // 不裁切
                [DYLiteItem switchItemWithKey:@"extra.killer.doubleTapComment" title:@"双击打开评论"],  // 同时可能触发点赞，慎开
                [DYLiteItem switchItemWithKey:@"extra.killer.longPressCopy" title:@"长按昵称/文案复制"],
                [DYLiteItem switchItemWithKey:@"extra.killer.commentCopyStrip" title:@"复制评论去用户名前缀"],  // 去掉开头「@用户名:」
                [DYLiteItem switchItemWithKey:@"extra.dyyy.gesture.copyBio" title:@"长按简介复制简介"],
                [DYLiteItem switchItemWithKey:@"extra.dyyy.gesture.copyDesc" title:@"长按文案复制文案"],
                [DYLiteItem switchItemWithKey:@"extra.dyyy.gesture.copyMusic" title:@"点击音乐名复制"],
                [DYLiteItem textItemWithKey:@"extra.dyyy.ip.geoUser" title:@"国外解析账号/接口URL"],
                [DYLiteItem switchItemWithKey:@"extra.killer.speedFloat" title:@"倍速悬浮按钮"],  // 可拖动，点按循环档位
                [DYLiteItem textItemWithKey:@"extra.killer.speedFloatList" title:@"倍速浮钮档位"],  // 逗号分隔，默认 1,1.5,2,3
                [DYLiteItem sliderItemWithKey:@"extra.killer.speedFloatAlpha" title:@"倍速浮钮透明度(%)"
                                          min:0 max:100 defaultValue:0],  // 0=默认85
                [DYLiteItem switchItemWithKey:@"extra.killer.speedSticky" title:@"倍速持续"],  // 扫描重申当前档位到新视频
                [DYLiteItem switchItemWithKey:@"extra.killer.stickerSave" title:@"面板保存表情/评论图"],  // 保存到相册
                [DYLiteItem switchItemWithKey:@"extra.killer.saveHaptic" title:@"保存成功震动"],
            ]],

            // ---- ExtraIns Ins/X 样式细节（DYLiteExtraIns.h，29 键）----
            [DYLiteGroup groupWithTitle:@"Ins/X 样式补齐"
                               subtitle:@"Ins 顶栏/光环与 X 底栏细节"
                             symbolName:@"camera.filters"
                                  items:@[
                [DYLiteItem switchItemWithKey:@"extra.ins.homeTop" title:@"Ins 首页顶栏玻璃胶囊"],
                [DYLiteItem switchItemWithKey:@"extra.ins.playbackTop" title:@"Ins 播放页顶栏渐变条"],
                [DYLiteItem switchItemWithKey:@"extra.ins.likeFX" title:@"Ins 双击爱心迸发"],
                [DYLiteItem switchItemWithKey:@"extra.ins.repostFX" title:@"Ins 转发箭头迸发"],  // 点分享/转发触发
                [DYLiteItem switchItemWithKey:@"extra.ins.repostCount" title:@"Ins 转发计数徽标"],  // 镜像可见分享数
                [DYLiteItem switchItemWithKey:@"extra.ins.avatarRing" title:@"Ins 头像光环"],  // 独立于 visual.ins
                [DYLiteItem sliderItemWithKey:@"extra.ins.ringStyle" title:@"头像光环样式"
                                          min:0 max:2 defaultValue:0],  // 0渐变/1粉色实色/2单色
                [DYLiteItem sliderItemWithKey:@"extra.ins.ringWidth" title:@"头像光环宽度(pt)"
                                          min:1 max:6 defaultValue:3],  // 默认 3，范围 1~6
                [DYLiteItem switchItemWithKey:@"extra.ins.commentStyle" title:@"Ins 评论玻璃圆角"],
                [DYLiteItem switchItemWithKey:@"extra.ins.profileSelf" title:@"Ins 本人主页样式"],  // 顶栏渐变+网格圆角
                [DYLiteItem switchItemWithKey:@"extra.ins.profileOther" title:@"Ins 他人主页样式"],  // 顶栏渐变+网格圆角
                [DYLiteItem sliderItemWithKey:@"extra.ins.liquidComment" title:@"评论面板液态玻璃"
                                          min:0 max:2 defaultValue:0],  // 0关/1标准/2清透
                [DYLiteItem sliderItemWithKey:@"extra.ins.liquidPage" title:@"弹出页液态玻璃"
                                          min:0 max:2 defaultValue:0],  // 0关/1标准/2清透
                [DYLiteItem sliderItemWithKey:@"extra.ins.xBottomLiquid" title:@"X 底栏液态玻璃"
                                          min:0 max:2 defaultValue:0],  // 0关/1标准/2清透
                [DYLiteItem sliderItemWithKey:@"extra.ins.xIconStyle" title:@"X 图标样式"
                                          min:0 max:2 defaultValue:0],  // 0默认/1极简tint/2强调tint
                [DYLiteItem textItemWithKey:@"extra.ins.xCustomIcons" title:@"X 自定义图标"],  // 如 like=heart,comment=message，SF 符号名
                [DYLiteItem textItemWithKey:@"extra.ins.xActionOrder" title:@"X 底栏按钮顺序"],  // 如 like,comment,collect,share
                [DYLiteItem textItemWithKey:@"extra.ins.xActionHide" title:@"X 底栏隐藏按钮"],  // 逗号列表 like/comment/collect/share/music
                [DYLiteItem sliderItemWithKey:@"extra.ins.xAuthorHide" title:@"X 作者信息隐藏级别"
                                          min:0 max:3 defaultValue:0],  // 0显示/1昵称/2+文案/3全部
                [DYLiteItem sliderItemWithKey:@"extra.ins.xAudioPos" title:@"X 音乐转盘位置"
                                          min:0 max:3 defaultValue:0],  // 0默认/1关注旁/2左下/3隐藏
                [DYLiteItem sliderItemWithKey:@"extra.ins.xVerified" title:@"X 认证徽标模式"
                                          min:0 max:2 defaultValue:0],  // 0默认/1隐藏/2金色tint
                [DYLiteItem textItemWithKey:@"extra.ins.xVerifiedSymbol" title:@"X 认证徽标符号"],  // 替代徽标的 SF 符号名
                [DYLiteItem switchItemWithKey:@"extra.ins.xAvatarRing" title:@"X 样式下 Ins 光环"],
                [DYLiteItem sliderItemWithKey:@"extra.ins.xCapsuleInset" title:@"X 胶囊水平内缩(pt)"
                                          min:0 max:40 defaultValue:14],  // 默认 14
                [DYLiteItem sliderItemWithKey:@"extra.ins.xIconScale" title:@"X 按钮图标缩放"
                                          min:0.7 max:1.4 defaultValue:1],  // 默认 1，范围 0.7~1.4
                [DYLiteItem sliderItemWithKey:@"extra.ins.xBottomOffset" title:@"X 底栏纵向偏移(pt)"
                                          min:-50 max:50 defaultValue:0],  // 默认 0
                [DYLiteItem textItemWithKey:@"extra.ins.heroNickname" title:@"设置页 Hero 昵称"],  // 面板预览
                [DYLiteItem textItemWithKey:@"extra.ins.heroDouyinID" title:@"设置页 Hero 抖音号"],  // 面板预览
                [DYLiteItem textItemWithKey:@"extra.ins.heroBio" title:@"设置页 Hero 简介"],  // 面板预览
            ]],
            [DYLiteGroup groupWithTitle:@"全部功能补齐"
                               subtitle:@"DY778/DYYY/DYKiller/DYins/Wtrwx/VexCove/Dylix 对照补齐面板"
                             symbolName:@"square.grid.2x2"
                                  items:@[
                [DYLiteItem actionItemWithTitle:@"补齐·卡片工具音乐" action:^{ DYLiteGapCardsPresentPanel(); }],
                [DYLiteItem actionItemWithTitle:@"补齐·DYYY交互手势" action:^{ DYLiteGapDYYYActionPresentPanel(); }],
                [DYLiteItem actionItemWithTitle:@"补齐·DYYY界面隐藏" action:^{ DYLiteGapDYYYHidePresentPanel(); }],
                [DYLiteItem actionItemWithTitle:@"补齐·Dylix工作台" action:^{ DYLiteGapDylixPresentPanel(); }],
                [DYLiteItem actionItemWithTitle:@"补齐·DYKiller" action:^{ DYLiteGapKillerPresentPanel(); }],
                [DYLiteItem actionItemWithTitle:@"补齐·下载媒体" action:^{ DYLiteGapMediaPresentPanel(); }],
                [DYLiteItem actionItemWithTitle:@"补齐·VexCove DYYY" action:^{ DYLiteGapVexCovePresentPanel(); }],
                [DYLiteItem actionItemWithTitle:@"补齐·视觉皮肤" action:^{ DYLiteGapVisualPresentPanel(); }],
                [DYLiteItem actionItemWithTitle:@"补齐·Wtrwx DYYY" action:^{ DYLiteGapWtrwxPresentPanel(); }],
                [DYLiteItem actionItemWithTitle:@"插件服务·备份反馈更新" action:^{ DYLiteServicesPresentMenu(); }],
                [DYLiteItem switchItemWithKey:@"tool.autoplay" title:@"自动连播"],
                [DYLiteItem switchItemWithKey:@"tool.background" title:@"后台播放"],
                [DYLiteItem switchItemWithKey:@"tool.parser" title:@"自定义解析"],
                [DYLiteItem textItemWithKey:@"tool.parserURL" title:@"解析接口模板"],
                [DYLiteItem switchItemWithKey:@"comment.sort" title:@"评论排序"],
                [DYLiteItem switchItemWithKey:@"comment.blur" title:@"评论模糊"],
                [DYLiteItem textItemWithKey:@"chat.sparkTargets" title:@"续火花名单"],
                [DYLiteItem textItemWithKey:@"chat.sparkText" title:@"续火花文案"],
                [DYLiteItem switchItemWithKey:@"live.danmaku" title:@"直播弹幕样式"],
                [DYLiteItem switchItemWithKey:@"live.hideGift" title:@"隐藏直播礼物"],
                [DYLiteItem switchItemWithKey:@"live.sleep" title:@"直播睡眠定时"],
                [DYLiteItem switchItemWithKey:@"visual.bubbleWall" title:@"气泡墙"],
                [DYLiteItem textItemWithKey:@"service.baseURL" title:@"服务接口地址"],
                [DYLiteItem textItemWithKey:@"tool.music.server" title:@"音乐接口地址"],
                [DYLiteItem switchItemWithKey:@"gap.playback.adChapterTyped" title:@"补齐播放·adChapterTyped"],
                [DYLiteItem switchItemWithKey:@"gap.playback.autoMaster" title:@"补齐播放·autoMaster"],
                [DYLiteItem switchItemWithKey:@"gap.playback.autoProfile" title:@"补齐播放·autoProfile"],
                [DYLiteItem switchItemWithKey:@"gap.playback.autoRecommend" title:@"补齐播放·autoRecommend"],
                [DYLiteItem switchItemWithKey:@"gap.playback.autoSearch" title:@"补齐播放·autoSearch"],
                [DYLiteItem switchItemWithKey:@"gap.playback.backgroundMixScoped" title:@"补齐播放·backgroundMixScoped"],
                [DYLiteItem switchItemWithKey:@"gap.playback.blockViewHistory" title:@"补齐播放·blockViewHistory"],
                [DYLiteItem switchItemWithKey:@"gap.playback.blockVisitor" title:@"补齐播放·blockVisitor"],
                [DYLiteItem switchItemWithKey:@"gap.playback.defaultRateOn" title:@"补齐播放·defaultRateOn"],
                [DYLiteItem switchItemWithKey:@"gap.playback.fullscreenExtend" title:@"补齐播放·fullscreenExtend"],
                [DYLiteItem switchItemWithKey:@"gap.playback.hideNowPlayingStrict" title:@"补齐播放·hideNowPlayingStrict"],
                [DYLiteItem switchItemWithKey:@"gap.playback.lowLikes" title:@"补齐播放·lowLikes"],
                [DYLiteItem switchItemWithKey:@"gap.playback.noAutoLiveStrict" title:@"补齐播放·noAutoLiveStrict"],
                [DYLiteItem switchItemWithKey:@"gap.playback.pauseAtEnd" title:@"补齐播放·pauseAtEnd"],
                [DYLiteItem switchItemWithKey:@"gap.playback.pinchLockHold" title:@"补齐播放·pinchLockHold"],
                [DYLiteItem switchItemWithKey:@"gap.playback.pullRefreshOff" title:@"补齐播放·pullRefreshOff"],
                [DYLiteItem switchItemWithKey:@"gap.playback.seenPerAccount" title:@"补齐播放·seenPerAccount"],
                [DYLiteItem switchItemWithKey:@"gap.playback.seenReset" title:@"补齐播放·seenReset"],
                [DYLiteItem switchItemWithKey:@"gap.playback.singleColumnForce" title:@"补齐播放·singleColumnForce"],
                [DYLiteItem switchItemWithKey:@"gap.playback.swipeOn" title:@"补齐播放·swipeOn"],
                [DYLiteItem switchItemWithKey:@"gap.playback.tagKeepExpand" title:@"补齐播放·tagKeepExpand"],
                [DYLiteItem switchItemWithKey:@"gap.live.cardInfo" title:@"补齐直播·cardInfo"],
                [DYLiteItem switchItemWithKey:@"gap.live.audienceTrend" title:@"补齐直播·audienceTrend"],
                [DYLiteItem switchItemWithKey:@"gap.live.giftTally" title:@"补齐直播·giftTally"],
                [DYLiteItem switchItemWithKey:@"gap.live.pkDiff" title:@"补齐直播·pkDiff"],
                [DYLiteItem switchItemWithKey:@"gap.live.seatCounts" title:@"补齐直播·seatCounts"],
                [DYLiteItem switchItemWithKey:@"gap.live.bagFilter" title:@"补齐直播·bagFilter"],
                [DYLiteItem switchItemWithKey:@"gap.live.bagResult" title:@"补齐直播·bagResult"],
                [DYLiteItem switchItemWithKey:@"gap.live.drawSchedule" title:@"补齐直播·drawSchedule"],
                [DYLiteItem switchItemWithKey:@"gap.live.likeCounter" title:@"补齐直播·likeCounter"],
                [DYLiteItem switchItemWithKey:@"gap.live.lightboard" title:@"补齐直播·lightboard"],
                [DYLiteItem switchItemWithKey:@"gap.live.pointsChecklist" title:@"补齐直播·pointsChecklist"],
                [DYLiteItem switchItemWithKey:@"gap.live.fansRoster" title:@"补齐直播·fansRoster"],
                [DYLiteItem switchItemWithKey:@"gap.live.fansLevelLog" title:@"补齐直播·fansLevelLog"],
                [DYLiteItem switchItemWithKey:@"gap.live.libraryLog" title:@"补齐直播·libraryLog"],
                [DYLiteItem switchItemWithKey:@"gap.live.entryDim" title:@"补齐直播·entryDim"],
                [DYLiteItem switchItemWithKey:@"gap.live.panel" title:@"补齐直播·panel"],
                [DYLiteItem switchItemWithKey:@"gap.live.danmakuPresets" title:@"补齐直播·danmakuPresets"],
                [DYLiteItem switchItemWithKey:@"gap.live.batchPlan" title:@"补齐直播·batchPlan"],
                [DYLiteItem switchItemWithKey:@"gap.live.presets" title:@"补齐直播·presets"],
                [DYLiteItem switchItemWithKey:@"gap.live.roomReturn" title:@"补齐直播·roomReturn"],
                [DYLiteItem switchItemWithKey:@"gap.social.comment.sortModes" title:@"补齐社交·comment.sortModes"],
                [DYLiteItem switchItemWithKey:@"gap.social.comment.bluePresets" title:@"补齐社交·comment.bluePresets"],
                [DYLiteItem switchItemWithKey:@"gap.social.comment.toolbar" title:@"补齐社交·comment.toolbar"],
                [DYLiteItem switchItemWithKey:@"gap.social.comment.visibilityCheck" title:@"补齐社交·comment.visibilityCheck"],
                [DYLiteItem switchItemWithKey:@"gap.social.comment.aiKeyEntry" title:@"补齐社交·comment.aiKeyEntry"],
                [DYLiteItem switchItemWithKey:@"gap.social.comment.aiModels" title:@"补齐社交·comment.aiModels"],
                [DYLiteItem switchItemWithKey:@"gap.social.chat.retentionScope" title:@"补齐社交·chat.retentionScope"],
                [DYLiteItem switchItemWithKey:@"gap.social.chat.archiveSearch" title:@"补齐社交·chat.archiveSearch"],
                [DYLiteItem switchItemWithKey:@"gap.social.chat.editNotify" title:@"补齐社交·chat.editNotify"],
                [DYLiteItem switchItemWithKey:@"gap.social.chat.sparkCustom" title:@"补齐社交·chat.sparkCustom"],
                [DYLiteItem switchItemWithKey:@"gap.social.chat.timeStyle" title:@"补齐社交·chat.timeStyle"],
                [DYLiteItem switchItemWithKey:@"gap.social.chat.foldedOwner" title:@"补齐社交·chat.foldedOwner"],
                [DYLiteItem switchItemWithKey:@"gap.social.social.specialWatch" title:@"补齐社交·social.specialWatch"],
                [DYLiteItem switchItemWithKey:@"gap.social.social.confirmCollect" title:@"补齐社交·social.confirmCollect"],
                [DYLiteItem actionItemWithTitle:@"DYYY 全部功能面板" action:^{ DYLiteExtraDYYYPresentPanel(); }],
                [DYLiteItem actionItemWithTitle:@"在线音乐播放器" action:^{ DYLiteMusicPresent(); }],
                [DYLiteItem actionItemWithTitle:@"工具面板·缓存备份AI" action:^{ DYLiteExtraToolsPresentPanel(); }],
                [DYLiteItem actionItemWithTitle:@"媒体信息卡与保存" action:^{ DYLiteExtraMediaPresent(); }],
                [DYLiteItem actionItemWithTitle:@"媒体缓存管理" action:^{ DYLiteExtraMediaPresentCache(); }],
                [DYLiteItem actionItemWithTitle:@"DySkin 皮肤设置" action:^{ DYLiteVisualPresentSkinSettings(); }],
                [DYLiteItem switchItemWithKey:@"batch.clear" title:@"批量清理总开关"],
                [DYLiteItem switchItemWithKey:@"fans.special" title:@"特别关注上线提醒"],
                [DYLiteItem switchItemWithKey:@"gap.social.social.profileSnapshots" title:@"主页快照记录"],
                [DYLiteItem switchItemWithKey:@"gap.social.social.profileTimeline" title:@"主页时间线"],
                [DYLiteItem switchItemWithKey:@"live.hideRank" title:@"隐藏直播排行榜"],
                [DYLiteItem switchItemWithKey:@"live.lightboard" title:@"直播灯牌记录"],
                [DYLiteItem switchItemWithKey:@"live.redpacket" title:@"直播红包提醒"],
                [DYLiteItem switchItemWithKey:@"tool.highQuality" title:@"最高画质优先"],
                [DYLiteItem switchItemWithKey:@"tool.qualityHint" title:@"画质提示"],
                [DYLiteItem sliderItemWithKey:@"batch.clearInterval" title:@"批量清理间隔(秒)" min:1 max:60 defaultValue:5],
                [DYLiteItem sliderItemWithKey:@"batch.clearLimit" title:@"批量清理上限" min:1 max:500 defaultValue:50],
                [DYLiteItem sliderItemWithKey:@"comment.blurAlpha" title:@"评论模糊透明度" min:0 max:1 defaultValue:0.5],
                [DYLiteItem sliderItemWithKey:@"gap.live.audienceMax" title:@"直播观众上限过滤" min:0 max:100000 defaultValue:0],
                [DYLiteItem sliderItemWithKey:@"gap.live.audienceMin" title:@"直播观众下限过滤" min:0 max:100000 defaultValue:0],
                [DYLiteItem sliderItemWithKey:@"gap.live.batchChunk" title:@"直播批量分片" min:1 max:100 defaultValue:10],
                [DYLiteItem sliderItemWithKey:@"gap.live.drawWarnMinutes" title:@"开奖提前提醒(分)" min:0 max:60 defaultValue:5],
                [DYLiteItem sliderItemWithKey:@"gap.live.fansCheckinHour" title:@"粉丝签到小时" min:0 max:23 defaultValue:9],
                [DYLiteItem sliderItemWithKey:@"gap.live.panelEdge" title:@"直播面板贴边" min:0 max:3 defaultValue:0],
                [DYLiteItem sliderItemWithKey:@"gap.live.panelOpacity" title:@"直播面板透明度" min:0 max:1 defaultValue:0.9],
                [DYLiteItem sliderItemWithKey:@"gap.playback.boostScoped" title:@"音量增强倍率(%)" min:100 max:300 defaultValue:100],
                [DYLiteItem sliderItemWithKey:@"gap.playback.defaultRate" title:@"默认倍速" min:0.5 max:3 defaultValue:1.25],
                [DYLiteItem sliderItemWithKey:@"gap.playback.lowLikesMin" title:@"低赞过滤阈值" min:0 max:100000 defaultValue:1000],
                [DYLiteItem sliderItemWithKey:@"gap.playback.swipeTopMode" title:@"左滑上区模式" min:0 max:2 defaultValue:0],
                [DYLiteItem sliderItemWithKey:@"gap.playback.swipeBottomMode" title:@"左滑下区模式" min:0 max:2 defaultValue:0],
                [DYLiteItem sliderItemWithKey:@"gap.social.chat.sparkDays" title:@"续火花天数" min:0 max:365 defaultValue:0],
                [DYLiteItem sliderItemWithKey:@"gap.social.chat.timePosition" title:@"聊天时间位置" min:0 max:2 defaultValue:0],
                [DYLiteItem sliderItemWithKey:@"live.danmakuAlpha" title:@"弹幕透明度" min:0 max:1 defaultValue:0.85],
                [DYLiteItem sliderItemWithKey:@"live.sleepDuration" title:@"睡眠定时时长(分)" min:0 max:240 defaultValue:30],
                [DYLiteItem sliderItemWithKey:@"live.sleepMinutes" title:@"睡眠定时分钟" min:0 max:240 defaultValue:30],
                [DYLiteItem textItemWithKey:@"batch.clearItems" title:@"批量清理名单"],
                [DYLiteItem textItemWithKey:@"batch.clearType" title:@"批量清理类型"],
                [DYLiteItem textItemWithKey:@"comment.timeFormat" title:@"评论时间格式"],
                [DYLiteItem textItemWithKey:@"fans.specialList" title:@"特别关注名单"],
                [DYLiteItem textItemWithKey:@"fans.specialTargets" title:@"特别关注目标"],
                [DYLiteItem textItemWithKey:@"gap.live.bagKeywords" title:@"福袋关键词"],
                [DYLiteItem textItemWithKey:@"gap.live.batchCandidates" title:@"直播批量候选"],
                [DYLiteItem textItemWithKey:@"gap.live.batchExclude" title:@"直播批量排除"],
                [DYLiteItem textItemWithKey:@"gap.live.batchType" title:@"直播批量类型"],
                [DYLiteItem textItemWithKey:@"gap.live.danmakuPresetList" title:@"弹幕预设列表"],
                [DYLiteItem textItemWithKey:@"gap.live.drawScheduleList" title:@"开奖时刻表"],
                [DYLiteItem textItemWithKey:@"gap.live.fansRosterList" title:@"粉丝名册"],
                [DYLiteItem textItemWithKey:@"gap.live.libraryList" title:@"主播库名单"],
                [DYLiteItem textItemWithKey:@"gap.live.panelTitle" title:@"直播面板标题"],
                [DYLiteItem textItemWithKey:@"gap.social.chat.retentionList" title:@"聊天保留名单"],
                [DYLiteItem textItemWithKey:@"gap.social.chat.timeColor" title:@"聊天时间颜色"],
                [DYLiteItem textItemWithKey:@"gap.social.chat.timeFormat" title:@"聊天时间格式"],
                [DYLiteItem textItemWithKey:@"gap.social.comment.blueMark" title:@"评论蓝字标记"],
                [DYLiteItem textItemWithKey:@"gap.social.comment.symbolPairs" title:@"评论符号对"],
                [DYLiteItem textItemWithKey:@"gap.social.comment.toolbarHide" title:@"评论工具栏隐藏"],
                [DYLiteItem textItemWithKey:@"gap.social.comment.toolbarOrder" title:@"评论工具栏顺序"],
                [DYLiteItem textItemWithKey:@"gap.social.social.specialList" title:@"特别关注名单(补齐)"],
                [DYLiteItem textItemWithKey:@"live.danmakuColor" title:@"弹幕颜色"],
            ]],
            [DYLiteGroup groupWithTitle:@"抖音助手对照"
                               subtitle:@"XuuZ 2.3.4 功能对照补齐，默认关"
                             symbolName:@"wand.and.stars"
                                  items:@[
                [DYLiteItem switchItemWithKey:@"xuuz.entry.longPressVideo" title:@"长按视频调出设置"],
                [DYLiteItem switchItemWithKey:@"xuuz.entry.chatPlus" title:@"聊天长按+快捷面板"],
                [DYLiteItem switchItemWithKey:@"xuuz.entry.longPressMessageTab" title:@"长按消息调出关键词回复"],
                [DYLiteItem switchItemWithKey:@"xuuz.entry.longPressMeTab" title:@"长按我调出设置"],
                [DYLiteItem switchItemWithKey:@"xuuz.secret.enabled" title:@"密友隐藏聊天"],
                [DYLiteItem textItemWithKey:@"xuuz.secret.names" title:@"密友名单(逗号分隔)"],
                [DYLiteItem textItemWithKey:@"xuuz.secret.password" title:@"密友解锁密码(本地)"],
                [DYLiteItem actionItemWithTitle:@"密友管理" action:^{ DYLiteXuuZSecretPresentManager(); }],
                [DYLiteItem switchItemWithKey:@"xuuz.voice.random" title:@"随机语音"],
                [DYLiteItem switchItemWithKey:@"xuuz.voice.liveDanmaku" title:@"直播语音弹幕"],
                [DYLiteItem actionItemWithTitle:@"文字转语音/语音包" action:^{ DYLiteXuuZVoicePresentPanel(); }],
                [DYLiteItem switchItemWithKey:@"xuuz.reply.enabled" title:@"关键词回复草稿(手动发送)"],
                [DYLiteItem actionItemWithTitle:@"关键词回复配置" action:^{ DYLiteXuuZReplyPresentPanel(); }],
                [DYLiteItem switchItemWithKey:@"xuuz.display.sparkDays" title:@"火花天数本地显示"],
                [DYLiteItem sliderItemWithKey:@"xuuz.display.sparkDaysValue" title:@"火花天数显示值" min:0 max:9999 defaultValue:0],
                [DYLiteItem switchItemWithKey:@"xuuz.display.fansLevel" title:@"粉丝团等级本地显示"],
                [DYLiteItem sliderItemWithKey:@"xuuz.display.fansLevelValue" title:@"粉丝团等级显示值" min:0 max:99 defaultValue:0],
                [DYLiteItem switchItemWithKey:@"xuuz.comment.enabled" title:@"评论颜色总开关"],
                [DYLiteItem switchItemWithKey:@"xuuz.comment.bluePresets" title:@"多类型蓝字预设"],
                [DYLiteItem switchItemWithKey:@"xuuz.comment.colorPreview" title:@"评论字体颜色预览"],
                [DYLiteItem switchItemWithKey:@"xuuz.comment.confirmBeforeSend" title:@"评论发送前确认"],
                [DYLiteItem actionItemWithTitle:@"评论颜色面板" action:^{ DYLiteXuuZCommentPresentPanel(); }],
                [DYLiteItem switchItemWithKey:@"xuuz.play.noAutoLive" title:@"禁止自动进直播间"],
                [DYLiteItem switchItemWithKey:@"xuuz.play.noProfileShop" title:@"禁止资料页自动橱窗"],
                [DYLiteItem switchItemWithKey:@"xuuz.play.hideLiveClose" title:@"隐藏直播间关闭按钮"],
                [DYLiteItem switchItemWithKey:@"xuuz.play.hideClearExit" title:@"隐藏退出清屏按钮"],
                [DYLiteItem switchItemWithKey:@"xuuz.play.hqSaveHint" title:@"保存高画质提示"],
                [DYLiteItem switchItemWithKey:@"xuuz.chat.enabled" title:@"聊天小工具"],
                [DYLiteItem actionItemWithTitle:@"骰子猜拳/卡片配置" action:^{ DYLiteXuuZChatPresentPanel(); }],
                [DYLiteItem switchItemWithKey:@"xuuz.media.batchImages" title:@"一键下载全部图片"],
                [DYLiteItem actionItemWithTitle:@"批量图片/失败重试" action:^{ DYLiteXuuZMediaPresentPanel(); }],
                [DYLiteItem switchItemWithKey:@"xuuz.config.enabled" title:@"设置导出恢复/图标映射"],
                [DYLiteItem actionItemWithTitle:@"配置导出恢复面板" action:^{ DYLiteXuuZConfigPresentPanel(); }],
            ]],
        ];
    });
    return groups;
}

#pragma mark - Minimal styling

// Palette (user HTML): #F4F5F7 backdrop, white cards, #1F6B52 accent.
static UIColor *DYLiteAccentColor(void) {
    return [UIColor colorWithRed:0.122 green:0.420 blue:0.322 alpha:1.0]; // #1F6B52
}
/// Dark ink for icons / bar tint.
static UIColor *DYLiteAccentDeepColor(void) {
    return [UIColor colorWithRed:0.067 green:0.067 blue:0.067 alpha:1.0]; // #111111
}
static UIColor *DYLiteBaseColor(void) {
    return [UIColor colorWithRed:0.957 green:0.961 blue:0.969 alpha:1.0]; // #F4F5F7
}
static UIColor *DYLiteTextPrimaryColor(void) {
    return [UIColor colorWithRed:0.067 green:0.067 blue:0.067 alpha:1.0]; // #111111
}
static UIColor *DYLiteTextSecondaryColor(void) {
    return [UIColor colorWithRed:0.373 green:0.404 blue:0.447 alpha:1.0]; // #5F6772
}
/// 36pt #F1F2F5 rounded tile with a centred dark-grey symbol (HTML .ic).
static UIImage *DYLiteTileIcon(NSString *symbolName) {
    static NSMutableDictionary<NSString *, UIImage *> *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ cache = [NSMutableDictionary dictionary]; });
    UIImage *cached = cache[symbolName ?: @""];
    if (cached) return cached;
    CGSize size = CGSizeMake(36.0, 36.0);
    UIGraphicsBeginImageContextWithOptions(size, NO, 0.0);
    UIColor *tile = [UIColor colorWithRed:0.945 green:0.949 blue:0.961 alpha:1.0]; // #F1F2F5
    [tile setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 36, 36)
                                cornerRadius:10.0] fill];
    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *configuration =
            [UIImageSymbolConfiguration configurationWithPointSize:20.0
                                                            weight:UIImageSymbolWeightRegular];
        UIImage *symbol = [UIImage systemImageNamed:symbolName
                                  withConfiguration:configuration];
        symbol = [symbol imageWithTintColor:
            [UIColor colorWithRed:0.169 green:0.184 blue:0.212 alpha:1.0] // #2B2F36
                              renderingMode:UIImageRenderingModeAlwaysOriginal];
        CGRect rect = CGRectMake((36.0 - symbol.size.width) / 2.0,
                                 (36.0 - symbol.size.height) / 2.0,
                                 symbol.size.width, symbol.size.height);
        [symbol drawInRect:rect];
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    if (image) cache[symbolName ?: @""] = image;
    return image;
}
/// Tag pill + chevron accessory (HTML .tag/.ch); tag may be nil.
static UIView *DYLiteTagChevronAccessory(NSString *tag) {
    UILabel *chevron = [[UILabel alloc] init];
    chevron.text = @"›";
    chevron.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightMedium];
    chevron.textColor = [UIColor colorWithRed:0.702 green:0.722 blue:0.757 alpha:1.0]; // #B3B8C1
    [chevron sizeToFit];
    if (!tag.length) return chevron;
    UILabel *pill = [[UILabel alloc] init];
    pill.text = tag;
    pill.font = [UIFont systemFontOfSize:12.0];
    pill.textColor = [UIColor colorWithRed:0.310 green:0.341 blue:0.384 alpha:1.0]; // #4F5762
    pill.backgroundColor = [UIColor colorWithRed:0.933 green:0.941 blue:0.953 alpha:1.0]; // #EEF0F3
    pill.layer.cornerRadius = 10.0;
    pill.clipsToBounds = YES;
    pill.textAlignment = NSTextAlignmentCenter;
    [pill sizeToFit];
    pill.frame = CGRectMake(0, 0, CGRectGetWidth(pill.frame) + 20.0, 20.0);
    UIView *container = [[UIView alloc] initWithFrame:
        CGRectMake(0, 0, CGRectGetWidth(pill.frame) + 14.0 + CGRectGetWidth(chevron.frame), 20.0)];
    pill.center = CGPointMake(CGRectGetWidth(pill.frame) / 2.0, 10.0);
    chevron.center = CGPointMake(CGRectGetWidth(container.frame) - CGRectGetWidth(chevron.frame) / 2.0, 10.0);
    [container addSubview:pill];
    [container addSubview:chevron];
    return container;
}
static UIColor *DYLiteTextTertiaryColor(void) {
    return [UIColor colorWithRed:0.780 green:0.780 blue:0.800 alpha:1.0]; // #C7C7CC
}

static const CGFloat kDYLiteCardCornerRadius = 22.0; // HTML .card
static const CGFloat kDYLiteHeroCornerRadius = 20.0;
static const CGFloat kDYLiteHeroHeight = 306.0; // back + profile + pill search (HTML)

/// Plain light-grey backdrop (kept as a view so layout code is unchanged).
@interface DYLiteBackdropView : UIView
@end

@implementation DYLiteBackdropView
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = DYLiteBaseColor();
        self.autoresizingMask =
            UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    }
    return self;
}
@end

/// Solid white card surface, no blur/glass. Kept returning a
/// UIVisualEffectView (nil effect) so callers' contentView use is unchanged.
static UIVisualEffectView *DYLiteMakeGlassView(CGFloat cornerRadius, BOOL liquid) {
    (void)liquid;
    UIVisualEffectView *view = [[UIVisualEffectView alloc] initWithEffect:nil];
    view.backgroundColor = [UIColor whiteColor];
    view.layer.cornerRadius = cornerRadius;
    if (@available(iOS 13.0, *)) {
        view.layer.cornerCurve = kCACornerCurveContinuous;
    }
    view.clipsToBounds = YES;
    return view;
}

/// No-op border view (minimal UI has no flowing border); kept so the
/// header layout/animation calls stay unchanged.
@interface DYLiteFlowBorderView : UIView
- (instancetype)initWithCornerRadius:(CGFloat)cornerRadius;
- (void)startAnimating;
- (void)stopAnimating;
@end

@implementation DYLiteFlowBorderView
- (instancetype)initWithCornerRadius:(CGFloat)cornerRadius {
    (void)cornerRadius;
    self = [super initWithFrame:CGRectZero];
    if (self) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        self.hidden = YES;
    }
    return self;
}
- (void)startAnimating {}
- (void)stopAnimating {}
@end

static UITableViewStyle DYLiteTableStyle(void) {
    if (@available(iOS 13.0, *)) return UITableViewStyleInsetGrouped;
    return UITableViewStyleGrouped;
}

/// Shared page chrome: forced light appearance, blue tint, grey base, no large title and
/// a plain back title, matching a conventional settings page.
static void DYLiteApplyLightAppearance(UIViewController *viewController) {
    if (@available(iOS 13.0, *)) {
        viewController.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
    }
    viewController.edgesForExtendedLayout = UIRectEdgeNone;
    viewController.view.backgroundColor = DYLiteBaseColor();
    viewController.view.tintColor = DYLiteAccentDeepColor();
    viewController.navigationItem.backButtonTitle = @"返回";
    if (@available(iOS 11.0, *)) {
        viewController.navigationItem.largeTitleDisplayMode =
            UINavigationItemLargeTitleDisplayModeNever;
    }
}

/// Rows in a section form one white card; the table draws no separators,
/// each cell carries an inset hairline except the last row.
static void DYLiteStyleTableView(UITableView *tableView) {
    tableView.backgroundColor = [UIColor clearColor];
    tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    tableView.separatorColor = [UIColor clearColor];
    tableView.showsVerticalScrollIndicator = NO;
    tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    if (@available(iOS 15.0, *)) {
        tableView.sectionHeaderTopPadding = 6.0;
    }
}

/// Section header/footer: grey semibold header, grey footer, on grey base.
static void DYLiteStyleHeaderFooterView(UIView *view, BOOL isHeader) {
    if (![view isKindOfClass:[UITableViewHeaderFooterView class]]) return;
    UITableViewHeaderFooterView *headerFooter = (UITableViewHeaderFooterView *)view;
    headerFooter.contentView.backgroundColor = [UIColor clearColor];
    UILabel *label = headerFooter.textLabel;
    if (isHeader) {
        label.textColor = DYLiteTextSecondaryColor();
        label.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular]; // HTML .gt
    } else {
        label.textColor = DYLiteTextSecondaryColor();
        label.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular];
    }
}

/// Opaque light-grey navigation bar, no shadow, black title, blue tint.
static void DYLiteStyleNavigationBar(UIViewController *viewController) {
    UINavigationBar *bar = viewController.navigationController.navigationBar;
    bar.tintColor = DYLiteAccentDeepColor();
    bar.barStyle = UIBarStyleDefault;
    bar.translucent = NO;
    if (@available(iOS 13.0, *)) {
        UINavigationBarAppearance *appearance = [[UINavigationBarAppearance alloc] init];
        [appearance configureWithOpaqueBackground];
        appearance.backgroundColor = DYLiteBaseColor();
        appearance.shadowColor = [UIColor clearColor];
        appearance.titleTextAttributes = @{
            NSForegroundColorAttributeName: DYLiteTextPrimaryColor(),
            NSFontAttributeName: [UIFont systemFontOfSize:17.0 weight:UIFontWeightSemibold],
        };
        appearance.largeTitleTextAttributes = @{
            NSForegroundColorAttributeName: DYLiteTextPrimaryColor(),
            NSFontAttributeName: [UIFont systemFontOfSize:28.0 weight:UIFontWeightBold],
        };
        bar.standardAppearance = appearance;
        bar.scrollEdgeAppearance = appearance;
        bar.compactAppearance = appearance;
    } else {
        bar.barTintColor = DYLiteBaseColor();
        bar.shadowImage = [[UIImage alloc] init];
        bar.titleTextAttributes =
            @{NSForegroundColorAttributeName: DYLiteTextPrimaryColor()};
    }
}

#pragma mark - Card cell

/// One row of a white card: only first/last rows round outer corners,
/// every row but the last carries an inset hairline.
@interface DYLiteGlassCell : UITableViewCell
- (void)applyCardPositionForRow:(NSInteger)row count:(NSInteger)count;
@end

@implementation DYLiteGlassCell {
    UIView *_separatorView;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    // Subtitle style so detailTextLabel exists for group/auth subtitles;
    // registerClass would otherwise create Default-style cells.
    self = [super initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor whiteColor];
        self.contentView.backgroundColor = [UIColor whiteColor];
        self.backgroundView = DYLiteMakeGlassView(kDYLiteCardCornerRadius, NO);
        UIView *selected = [[UIView alloc] init];
        selected.backgroundColor = [UIColor colorWithRed:0.914 green:0.914 blue:0.922 alpha:1.0];
        selected.layer.cornerRadius = kDYLiteCardCornerRadius;
        if (@available(iOS 13.0, *)) {
            selected.layer.cornerCurve = kCACornerCurveContinuous;
        }
        self.selectedBackgroundView = selected;
        _separatorView = [[UIView alloc] init];
        _separatorView.backgroundColor = [UIColor colorWithRed:0.925 green:0.933 blue:0.945 alpha:1.0]; // #ECEEF1
        _separatorView.userInteractionEnabled = NO;
        [self addSubview:_separatorView];
        self.textLabel.textColor = DYLiteTextPrimaryColor();
        self.detailTextLabel.textColor = DYLiteTextSecondaryColor();
        self.tintColor = DYLiteAccentDeepColor();
        self.preservesSuperviewLayoutMargins = NO;
        self.layoutMargins = UIEdgeInsetsMake(0.0, 20.0, 0.0, 16.0);
        self.contentView.layoutMargins = self.layoutMargins;
        if (@available(iOS 11.0, *)) {
            self.contentView.directionalLayoutMargins =
                NSDirectionalEdgeInsetsMake(0.0, 20.0, 0.0, 16.0);
        }
    }
    return self;
}

- (void)applyCardPositionForRow:(NSInteger)row count:(NSInteger)count {
    BOOL isFirst = (row == 0);
    BOOL isLast = (row == count - 1);
    CACornerMask corners = 0;
    if (isFirst) corners |= kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    if (isLast) corners |= kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    for (UIView *surface in @[self.backgroundView, self.selectedBackgroundView]) {
        surface.layer.cornerRadius = corners ? kDYLiteCardCornerRadius : 0.0;
        if (@available(iOS 11.0, *)) {
            surface.layer.maskedCorners = corners;
        }
    }
    _separatorView.hidden = isLast;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.backgroundView.frame = self.bounds;
    self.selectedBackgroundView.frame = self.bounds;
    CGFloat hairline = 1.0; // HTML 1px separator
    _separatorView.frame = CGRectMake(64.0, CGRectGetHeight(self.bounds) - hairline,
                                      MAX(CGRectGetWidth(self.bounds) - 64.0, 0.0),
                                      hairline); // HTML row separator inset
    [self bringSubviewToFront:_separatorView];
}

- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated {
    [super setHighlighted:highlighted animated:animated];
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.accessoryView = nil;
    self.accessoryType = UITableViewCellAccessoryNone;
    self.imageView.image = nil;
    self.textLabel.text = nil;
    self.detailTextLabel.text = nil;
    self.textLabel.textColor = DYLiteTextPrimaryColor();
    self.detailTextLabel.textColor = DYLiteTextSecondaryColor();
    [self applyCardPositionForRow:0 count:1];
    for (UIView *subview in [self.contentView.subviews copy]) {
        if (subview != self.textLabel && subview != self.detailTextLabel &&
            subview != self.imageView) {
            [subview removeFromSuperview];
        }
    }
}

@end

#pragma mark - Group page

@interface DYLiteGroupViewController : UIViewController <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate>
- (instancetype)initWithGroup:(DYLiteGroup *)group;
- (instancetype)initWithGroup:(DYLiteGroup *)group highlightTitle:(NSString *)highlightTitle;
- (UIView *)makePageHeaderForCategory:(UIViewController *)owner;
@end

@interface DYLiteGroupViewController ()
@property (nonatomic, strong) DYLiteGroup *group;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) DYLiteBackdropView *backdropView;
@property (nonatomic, copy) NSString *highlightTitle;
@end

@implementation DYLiteGroupViewController

- (instancetype)initWithGroup:(DYLiteGroup *)group {
    return [self initWithGroup:group highlightTitle:nil];
}
- (instancetype)initWithGroup:(DYLiteGroup *)group highlightTitle:(NSString *)highlightTitle {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _group = group;
        _highlightTitle = [highlightTitle copy];
        self.title = group.title;
    }
    return self;
}
- (void)backTapped { [self.navigationController popViewControllerAnimated:YES]; }
- (UIView *)makePageHeader {
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 124)];
    header.backgroundColor = DYLiteBaseColor();
    UIButton *back = [UIButton buttonWithType:UIButtonTypeCustom];
    back.backgroundColor = [UIColor whiteColor];
    back.layer.cornerRadius = 22.0;
    back.accessibilityLabel = @"返回";
    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:15.0 weight:UIImageSymbolWeightSemibold];
        [back setImage:[[UIImage systemImageNamed:@"chevron.left" withConfiguration:cfg] imageWithTintColor:DYLiteTextPrimaryColor() renderingMode:UIImageRenderingModeAlwaysOriginal] forState:UIControlStateNormal];
    }
    [back addTarget:self action:@selector(backTapped) forControlEvents:UIControlEventTouchUpInside];
    back.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:back];
    UILabel *title = [[UILabel alloc] init];
    title.text = self.group.title;
    title.font = [UIFont systemFontOfSize:28.0 weight:UIFontWeightBold]; // HTML .ph
    title.textColor = DYLiteTextPrimaryColor();
    title.numberOfLines = 1;
    title.lineBreakMode = NSLineBreakByTruncatingTail;
    title.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:title];
    [NSLayoutConstraint activateConstraints:@[
        [back.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:16],
        [back.topAnchor constraintEqualToAnchor:header.topAnchor constant:16],
        [back.widthAnchor constraintEqualToConstant:44],
        [back.heightAnchor constraintEqualToConstant:44],
        [title.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:24],
        [title.trailingAnchor constraintLessThanOrEqualToAnchor:header.trailingAnchor constant:-16],
        [title.topAnchor constraintEqualToAnchor:back.bottomAnchor constant:12],
        [title.heightAnchor constraintEqualToConstant:36],
    ]];
    return header;
}
- (UIView *)makePageHeaderForCategory:(UIViewController *)owner {
    UIView *header = [self makePageHeader];
    for (UIView *sub in header.subviews) {
        if ([sub isKindOfClass:[UIButton class]]) {
            [(UIButton *)sub removeTarget:nil action:NULL forControlEvents:UIControlEventTouchUpInside];
            [(UIButton *)sub addTarget:owner action:@selector(backTapped) forControlEvents:UIControlEventTouchUpInside];
        }
    }
    return header;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    DYLiteApplyLightAppearance(self);
    self.backdropView = [[DYLiteBackdropView alloc] initWithFrame:self.view.bounds];
    [self.view addSubview:self.backdropView];

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:DYLiteTableStyle()];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    DYLiteStyleTableView(self.tableView);
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.tableView registerClass:[DYLiteGlassCell class] forCellReuseIdentifier:@"DYLiteCell"];
    self.tableView.tableHeaderView = [self makePageHeader];
    [self.view addSubview:self.tableView];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    DYLiteStyleNavigationBar(self);
    [self.navigationController setNavigationBarHidden:YES animated:animated];
    // Re-enable edge swipe back while the bar is hidden.
    self.navigationController.interactivePopGestureRecognizer.enabled = YES;
    self.navigationController.interactivePopGestureRecognizer.delegate = nil;
    [self.tableView reloadData];
    if (self.highlightTitle.length) {
        for (NSUInteger i = 0; i < self.group.items.count; i++) {
            if ([self.group.items[i].title isEqualToString:self.highlightTitle]) {
                NSIndexPath *path = [NSIndexPath indexPathForRow:(NSInteger)i inSection:0];
                dispatch_async(dispatch_get_main_queue(), ^{
                    [self.tableView scrollToRowAtIndexPath:path atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
                    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:path];
                    cell.selected = YES;
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ cell.selected = NO; });
                });
                break;
            }
        }
    }
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.backdropView.frame = self.view.bounds;
    CGFloat width = CGRectGetWidth(self.tableView.bounds);
    UIView *header = self.tableView.tableHeaderView;
    if (width > 0 && header && fabs(CGRectGetWidth(header.frame) - width) > 0.5) {
        header.frame = CGRectMake(0, 0, width, 124);
        self.tableView.tableHeaderView = header;
    }
}

#pragma mark Data source

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.group.items.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    NSString *subtitle = self.group.subtitle ?: @"";
    return subtitle.length ? subtitle : nil;
}

- (void)tableView:(UITableView *)tableView
    willDisplayHeaderView:(UIView *)view forSection:(NSInteger)section {
    DYLiteStyleHeaderFooterView(view, YES);
}

- (void)tableView:(UITableView *)tableView
    willDisplayFooterView:(UIView *)view forSection:(NSInteger)section {
    DYLiteStyleHeaderFooterView(view, NO);
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    if (@available(iOS 13.0, *)) return UIStatusBarStyleDarkContent;
    return UIStatusBarStyleDefault;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    DYLiteItem *item = self.group.items[(NSUInteger)indexPath.row];
    switch (item.kind) {
        case DYLiteItemKindSlider: return 84.0;
        case DYLiteItemKindText: return 60.0;
        case DYLiteItemKindSwitch: return 52.0;
        case DYLiteItemKindAction: return 52.0;
    }
    return 52.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    DYLiteItem *item = self.group.items[(NSUInteger)indexPath.row];
    DYLiteGlassCell *cell = (DYLiteGlassCell *)[tableView dequeueReusableCellWithIdentifier:@"DYLiteCell"
                                                            forIndexPath:indexPath];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightRegular];
    cell.contentView.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(8, 16, 8, 16);
    cell.imageView.image = DYLiteTileIcon(self.group.symbolName ?: @"gearshape");
    [cell applyCardPositionForRow:indexPath.row
                            count:(NSInteger)self.group.items.count];

    switch (item.kind) {
        case DYLiteItemKindSwitch: {
            cell.textLabel.text = item.title;
            UISwitch *toggle = [[UISwitch alloc] init];
            toggle.on = DYLBool(item.key, item.defaultBool);
            toggle.onTintColor = DYLiteAccentColor();
            toggle.tintColor = [UIColor colorWithRed:0.827 green:0.839 blue:0.863 alpha:1.0] /* #D3D6DC */;
            toggle.thumbTintColor = [UIColor whiteColor];
            toggle.accessibilityIdentifier = item.key;
            [toggle addTarget:self action:@selector(switchChanged:)
             forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
            break;
        }
        case DYLiteItemKindSlider: {
            [self configureSliderCell:cell item:item];
            break;
        }
        case DYLiteItemKindText: {
            [self configureTextCell:cell item:item];
            break;
        }
        case DYLiteItemKindAction: {
            cell.textLabel.text = item.title;
            cell.accessoryView = DYLiteTagChevronAccessory(nil);
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
            break;
        }
    }
    return cell;
}

- (NSString *)valueTextForItem:(DYLiteItem *)item value:(double)value {
    if ([item.key isEqualToString:@"visual.alpha"]) {
        return [NSString stringWithFormat:@"%.0f%%", value * 100.0];
    }
    if ([item.key isEqualToString:@"tool.speed"]) {
        return [NSString stringWithFormat:@"%.2fx", value];
    }
    return [NSString stringWithFormat:@"%.2f", value];
}

- (void)configureSliderCell:(DYLiteGlassCell *)cell item:(DYLiteItem *)item {
    cell.textLabel.text = nil;
    double value = DYLDouble(item.key, item.defaultDouble);
    value = MIN(MAX(value, item.minimumValue), item.maximumValue);

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = item.title;
    titleLabel.textColor = DYLiteTextPrimaryColor();
    titleLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightRegular];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:titleLabel];

    UILabel *valueLabel = [[UILabel alloc] init];
    valueLabel.text = [self valueTextForItem:item value:value];
    valueLabel.textColor = DYLiteAccentDeepColor();
    valueLabel.font = [UIFont monospacedDigitSystemFontOfSize:15.0 weight:UIFontWeightRegular];
    valueLabel.textAlignment = NSTextAlignmentRight;
    valueLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:valueLabel];

    UISlider *slider = [[UISlider alloc] init];
    slider.minimumValue = (float)item.minimumValue;
    slider.maximumValue = (float)item.maximumValue;
    slider.value = (float)value;
    slider.minimumTrackTintColor = DYLiteAccentColor();
    slider.maximumTrackTintColor = [UIColor colorWithRed:0.827 green:0.839 blue:0.863 alpha:1.0] /* #D3D6DC */;
    slider.thumbTintColor = [UIColor whiteColor];
    slider.accessibilityIdentifier = item.key;
    slider.translatesAutoresizingMaskIntoConstraints = NO;
    [slider addTarget:self action:@selector(sliderChanged:)
     forControlEvents:UIControlEventValueChanged];
    [cell.contentView addSubview:slider];

    UILayoutGuide *guide = cell.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [titleLabel.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:12.0],
        [titleLabel.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor constant:48.0],
        [valueLabel.topAnchor constraintEqualToAnchor:titleLabel.topAnchor],
        [valueLabel.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor],
        [valueLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:titleLabel.trailingAnchor constant:12.0],
        [slider.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:8.0],
        [slider.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor constant:48.0],
        [slider.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor],
        [slider.bottomAnchor constraintLessThanOrEqualToAnchor:cell.contentView.bottomAnchor constant:-8.0],
    ]];
}

- (void)configureTextCell:(DYLiteGlassCell *)cell item:(DYLiteItem *)item {
    cell.textLabel.text = nil;

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = item.title;
    titleLabel.textColor = DYLiteTextPrimaryColor();
    titleLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightRegular];
    [titleLabel setContentHuggingPriority:UILayoutPriorityRequired
                                  forAxis:UILayoutConstraintAxisHorizontal];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:titleLabel];

    UITextField *textField = [[UITextField alloc] init];
    textField.text = DYLString(item.key) ?: @"";
    textField.placeholder = @"输入关键词";
    textField.textColor = DYLiteTextPrimaryColor();
    textField.tintColor = DYLiteAccentDeepColor();
    textField.textAlignment = NSTextAlignmentRight;
    textField.font = [UIFont systemFontOfSize:15.0];
    textField.returnKeyType = UIReturnKeyDone;
    textField.autocorrectionType = UITextAutocorrectionTypeNo;
    textField.keyboardAppearance = UIKeyboardAppearanceLight;
    textField.backgroundColor = DYLiteBaseColor();
    textField.layer.cornerRadius = 8.0;
    if (@available(iOS 13.0, *)) {
        textField.layer.cornerCurve = kCACornerCurveContinuous;
    }
    textField.layer.borderWidth = 0.0;
    UIView *fieldPadLeft = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 10.0, 1.0)];
    textField.leftView = fieldPadLeft;
    textField.leftViewMode = UITextFieldViewModeAlways;
    UIView *fieldPadRight = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 10.0, 1.0)];
    textField.rightView = fieldPadRight;
    textField.rightViewMode = UITextFieldViewModeAlways;
    textField.accessibilityIdentifier = item.key;
    textField.delegate = self;
    textField.translatesAutoresizingMaskIntoConstraints = NO;
    if (@available(iOS 13.0, *)) {
        textField.attributedPlaceholder =
            [[NSAttributedString alloc] initWithString:@"输入关键词"
                                            attributes:@{NSForegroundColorAttributeName: DYLiteTextTertiaryColor()}];
    }
    [textField addTarget:self action:@selector(textFieldChanged:)
        forControlEvents:UIControlEventEditingChanged];
    [cell.contentView addSubview:textField];

    UILayoutGuide *guide = cell.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [titleLabel.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor constant:48.0],
        [titleLabel.centerYAnchor constraintEqualToAnchor:cell.contentView.centerYAnchor],
        [textField.leadingAnchor constraintEqualToAnchor:titleLabel.trailingAnchor constant:16.0],
        [textField.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor],
        [textField.centerYAnchor constraintEqualToAnchor:cell.contentView.centerYAnchor],
        [textField.heightAnchor constraintEqualToConstant:34.0],
    ]];
}

#pragma mark Actions

- (void)switchChanged:(UISwitch *)sender {
    NSString *key = sender.accessibilityIdentifier;
    if (key.length == 0) return;
    DYLSetBool(key, sender.isOn);
    DYLPostSettingsChanged(key);
}

- (void)sliderChanged:(UISlider *)sender {
    NSString *key = sender.accessibilityIdentifier;
    if (key.length == 0) return;
    DYLSetDouble(key, sender.value);
    DYLPostSettingsChanged(key);
    // Refresh the value label in the same cell.
    UIView *view = sender;
    while (view && ![view isKindOfClass:[UITableViewCell class]]) {
        view = view.superview;
    }
    if ([view isKindOfClass:[UITableViewCell class]]) {
        NSIndexPath *indexPath = [self.tableView indexPathForCell:(UITableViewCell *)view];
        if (indexPath) {
            DYLiteItem *item = self.group.items[(NSUInteger)indexPath.row];
            for (UIView *subview in ((UITableViewCell *)view).contentView.subviews) {
                if ([subview isKindOfClass:[UILabel class]] &&
                    ((UILabel *)subview).textAlignment == NSTextAlignmentRight) {
                    ((UILabel *)subview).text = [self valueTextForItem:item value:sender.value];
                }
            }
        }
    }
}

- (void)textFieldChanged:(UITextField *)sender {
    NSString *key = sender.accessibilityIdentifier;
    if (key.length == 0) return;
    DYLSetString(key, sender.text ?: @"");
    DYLPostSettingsChanged(key);
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    DYLiteItem *item = self.group.items[(NSUInteger)indexPath.row];
    if (item.kind == DYLiteItemKindAction) { if (item.action) item.action(); return; }
    if (item.kind == DYLiteItemKindText) {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        for (UIView *subview in cell.contentView.subviews) {
            if ([subview isKindOfClass:[UITextField class]]) {
                [(UITextField *)subview becomeFirstResponder];
            }
        }
    }
}

@end

#pragma mark - Category page (new HTML secondary pages)

@interface DYLiteCategoryEntry : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *symbolName;
@property (nonatomic, copy) NSString *tag;
@property (nonatomic, copy) NSString *switchKey;
@property (nonatomic, assign) NSInteger groupIndex;
@property (nonatomic, copy) void (^action)(void);
@end
@implementation DYLiteCategoryEntry
@end

static DYLiteItem *DYLiteItemForKey(NSString *key) {
    for (DYLiteGroup *group in DYLiteAllGroups()) {
        for (DYLiteItem *item in group.items) {
            if ([item.key isEqualToString:key]) return item;
        }
    }
    return nil;
}
static NSArray<NSString *> *DYLiteCategoryTitles(void) {
    return @[@"视觉与美化", @"消息", @"直播", @"视频与互动", @"工具与下载", @"净化"];
}
static NSArray<NSString *> *DYLiteCategorySymbols(void) {
    return @[@"sparkles", @"bubble.left.and.bubble.right", @"dot.radiowaves.left.and.right",
             @"play.fill", @"wrench.and.screwdriver", @"shield"];
}
static NSArray<NSNumber *> *DYLiteCategoryCounts(void) {
    return @[@8, @6, @14, @15, @7, @3]; // HTML secondary-page row counts
}

@interface DYLiteCategoryViewController : UIViewController <UITableViewDataSource, UITableViewDelegate>
- (instancetype)initWithCategoryIndex:(NSInteger)index;
@end
@interface DYLiteCategoryViewController ()
@property (nonatomic, assign) NSInteger categoryIndex;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSArray<NSDictionary *> *sections;
@end

@implementation DYLiteCategoryViewController
- (instancetype)initWithCategoryIndex:(NSInteger)index {
    self = [super initWithNibName:nil bundle:nil];
    if (self) { _categoryIndex = index; self.title = DYLiteCategoryTitles()[(NSUInteger)index]; }
    return self;
}
- (DYLiteCategoryEntry *)entryTitle:(NSString *)title symbol:(NSString *)symbol tag:(NSString *)tag
                          switchKey:(NSString *)key group:(NSInteger)group action:(void (^)(void))action {
    DYLiteCategoryEntry *e = [[DYLiteCategoryEntry alloc] init];
    e.title = title; e.symbolName = symbol; e.tag = tag; e.switchKey = key;
    e.groupIndex = group; e.action = action;
    return e;
}
- (DYLiteCategoryEntry *)nav:(NSString *)t symbol:(NSString *)s group:(NSInteger)g {
    return [self entryTitle:t symbol:s tag:nil switchKey:nil group:g action:nil];
}
- (DYLiteCategoryEntry *)nav:(NSString *)t symbol:(NSString *)s tag:(NSString *)tag group:(NSInteger)g {
    return [self entryTitle:t symbol:s tag:tag switchKey:nil group:g action:nil];
}
- (DYLiteCategoryEntry *)sw:(NSString *)t symbol:(NSString *)s key:(NSString *)k {
    return [self entryTitle:t symbol:s tag:nil switchKey:k group:-1 action:nil];
}
- (DYLiteCategoryEntry *)sw:(NSString *)t symbol:(NSString *)s tag:(NSString *)tag key:(NSString *)k {
    return [self entryTitle:t symbol:s tag:tag switchKey:k group:-1 action:nil];
}
- (void)showInfo:(NSString *)title message:(NSString *)message group:(NSInteger)group {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    if (group >= 0) {
        [alert addAction:[UIAlertAction actionWithTitle:@"打开相关设置" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            DYLiteGroup *g = DYLiteAllGroups()[(NSUInteger)group];
            [weakSelf.navigationController pushViewController:[[DYLiteGroupViewController alloc] initWithGroup:g] animated:YES];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (NSArray<NSDictionary *> *)buildSections {
    NSMutableArray<NSDictionary *> *sections = [NSMutableArray array];
    NSArray<NSNumber *> *allGroups = nil;
    switch (self.categoryIndex) {
        case 0:
            [sections addObject:@{@"title": @"", @"entries": @[
                [self nav:@"界面样式" symbol:@"sparkles" group:0],
                [self nav:@"播放页增强" symbol:@"bolt" group:6],
                [self nav:@"播放页精简" symbol:@"eye.slash" group:10],
                [self nav:@"外观与点缀色" symbol:@"circle.lefthalf.filled" group:9],
                [self nav:@"播放界面比例" symbol:@"rectangle" group:6],
                [self nav:@"底栏与播放信息" symbol:@"dock.rectangle" group:9],
                [self nav:@"数字自定义" symbol:@"number" group:11],
                [self sw:@"环绕收纳" symbol:@"circle.circle" key:@"visual.orbit"],
            ]}];
            allGroups = @[@0, @9, @11];
            break;
        case 1:
            [sections addObject:@{@"title": @"", @"entries": @[
                [self sw:@"消息留存" symbol:@"tray" key:@"extra.social.chat.retention"],
                [self sw:@"编辑历史" symbol:@"clock.arrow.circlepath" key:@"extra.social.chat.editHistory"],
                [self nav:@"特别关注" symbol:@"star" group:7],
                [self nav:@"聊天火花" symbol:@"flame" group:13],
                [self sw:@"时间标签" symbol:@"clock" key:@"extra.social.chat.timeLabel"],
                [self nav:@"群消息提醒" symbol:@"bell" group:7],
            ]}];
            allGroups = @[@3, @7, @13];
            break;
        case 2: {
            __weak typeof(self) weakSelf = self;
            [sections addObject:@{@"title": @"信息与入口", @"entries": @[
                [self sw:@"直播信息" symbol:@"info.circle" key:@"extra.live.infoRecord"],
                [self nav:@"直播数据" symbol:@"chart.bar" group:4],
                [self nav:@"直播身份" symbol:@"person.crop.circle" group:4],
                [self nav:@"悬浮入口" symbol:@"circle.dotted" group:4],
                [self sw:@"PK 进度条" symbol:@"chart.bar.fill" key:@"extra.live.pkBar"],
                [self sw:@"连线主播人数" symbol:@"person.2" key:@"gap.live.seatCounts"],
            ]}];
            [sections addObject:@{@"title": @"自动助手", @"entries": @[
                [self entryTitle:@"自动点赞" symbol:@"heart" tag:@"仅提醒" switchKey:nil group:-1 action:^{
                    [weakSelf showInfo:@"自动点赞" message:@"不做自动点赞执行；相关计数与提醒在直播设置里。" group:4];
                }],
                [self sw:@"灯牌助手" symbol:@"lightbulb" tag:@"可能耗钻" key:@"extra.live.fansBadge"],
                [self sw:@"红包助手" symbol:@"gift" tag:@"可能耗钻" key:@"extra.live.drawReminder"],
                [self sw:@"福袋助手" symbol:@"gift" tag:@"可能耗钻" key:@"extra.live.bagRecord"],
                [self sw:@"超级福袋助手" symbol:@"gift.fill" tag:@"可能耗钻" key:@"extra.live.superBagReminder"],
                [self nav:@"直播定时弹幕" symbol:@"text.bubble" group:4],
                [self sw:@"粉丝团自动签到" symbol:@"checkmark.circle" key:@"extra.social.fans.checkin"],
                [self sw:@"直播自动领积分" symbol:@"star" key:@"extra.live.pointsReminder"],
            ]}];
            allGroups = @[@4];
            break;
        }
        case 3: {
            __weak typeof(self) weakSelf = self;
            [sections addObject:@{@"title": @"作品与分享", @"entries": @[
                [self nav:@"作品解析" symbol:@"doc.text.magnifyingglass" group:5],
                [self nav:@"分享栏" symbol:@"square.and.arrow.up" group:5],
            ]}];
            [sections addObject:@{@"title": @"播放", @"entries": @[
                [self nav:@"视频播放" symbol:@"play.fill" group:6],
                [self nav:@"推荐与浏览" symbol:@"rectangle.stack" group:6],
                [self sw:@"声音增强" symbol:@"speaker.wave.2" key:@"extra.media.audioBoost"],
                [self sw:@"后台音频共播" symbol:@"speaker" key:@"extra.media.backgroundMix"],
                [self sw:@"拍摄增强" symbol:@"camera" key:@"extra.media.recordLong"],
                [self nav:@"自动播放" symbol:@"play.circle" group:6],
                [self sw:@"跳过疑似广告" symbol:@"forward" tag:@"测试" key:@"extra.play.suspectedAd"],
            ]}];
            [sections addObject:@{@"title": @"评论与互动", @"entries": @[
                [self nav:@"评论设置" symbol:@"text.bubble" group:7],
                [self nav:@"AI 评论" symbol:@"wand.and.stars" group:7],
                [self nav:@"评论可见性检测" symbol:@"eye" tag:@"测试" group:7],
                [self sw:@"操作确认" symbol:@"checkmark.shield" key:@"extra.social.comment.confirmLike"],
                [self entryTitle:@"星牌查询" symbol:@"star" tag:nil switchKey:nil group:-1 action:^{
                    [weakSelf showInfo:@"星牌查询" message:@"暂无星牌数据源，不显示虚构结果；粉丝团相关设置在社交补齐里。" group:7];
                }],
                [self nav:@"主页与隐私" symbol:@"person.crop.circle" group:7],
            ]}];
            allGroups = @[@6, @12];
            break;
        }
        case 4: {
            __weak typeof(self) weakSelf = self;
            [sections addObject:@{@"title": @"", @"entries": @[
                [self sw:@"下载与保存" symbol:@"arrow.down.circle" key:@"tool.download"],
                [self entryTitle:@"账号切换" symbol:@"person.2" tag:nil switchKey:nil group:-1 action:^{
                    [weakSelf showInfo:@"账号切换" message:@"请在抖音内切换账号；插件不保存登录凭据。账号备注在工具设置里。" group:8];
                }],
                [self nav:@"列表清理" symbol:@"list.bullet" group:8],
                [self nav:@"缓存管理" symbol:@"internaldrive" group:8],
                [self nav:@"快捷设置小窗" symbol:@"rectangle.on.rectangle" group:8],
                [self entryTitle:@"Toast 提示中心" symbol:@"bell" tag:nil switchKey:nil group:-1 action:^{
                    [weakSelf showInfo:@"Toast 提示中心" message:@"提示静默等开关在工具设置里。" group:8];
                }],
                [self nav:@"备份与还原" symbol:@"arrow.clockwise" group:8],
            ]}];
            allGroups = @[@1, @5, @8];
            break;
        }
        default:
            [sections addObject:@{@"title": @"", @"entries": @[
                [self sw:@"去广告" symbol:@"shield" key:@"filter.ad"],
                [self sw:@"去推荐" symbol:@"shield.slash" key:@"extra.killer.categorySkip"],
                [self nav:@"页面精简中心" symbol:@"rectangle.compress.vertical" group:10],
            ]}];
            allGroups = @[@2, @10];
            break;
    }
    NSMutableArray<DYLiteCategoryEntry *> *all = [NSMutableArray array];
    __weak typeof(self) weakCategorySelf = self;
    [all addObject:[self entryTitle:@"DY778 原功能页" symbol:@"square.grid.2x2" tag:@"合并" switchKey:nil group:-1 action:^{
        UIViewController *page = DY778SettingsController();
        if (page) [weakCategorySelf.navigationController pushViewController:page animated:YES];
    }]];
    for (NSNumber *n in allGroups) {
        DYLiteGroup *g = DYLiteAllGroups()[[n unsignedIntegerValue]];
        [all addObject:[self nav:g.title symbol:(g.symbolName ?: @"gearshape") group:[n integerValue]]];
    }
    [sections addObject:@{@"title": @"全部设置", @"entries": all}];
    return sections;
}
- (void)backTapped { [self.navigationController popViewControllerAnimated:YES]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    DYLiteApplyLightAppearance(self);
    [self.view addSubview:[[DYLiteBackdropView alloc] initWithFrame:self.view.bounds]];
    self.sections = [self buildSections];
    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:DYLiteTableStyle()];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    DYLiteStyleTableView(self.tableView);
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.tableView registerClass:[DYLiteGlassCell class] forCellReuseIdentifier:@"DYLiteCell"];
    // Reuse group-page header shape via a synthetic group title.
    DYLiteGroup *titleGroup = [DYLiteGroup groupWithTitle:self.title subtitle:nil symbolName:nil items:@[]];
    DYLiteGroupViewController *tmp = [[DYLiteGroupViewController alloc] initWithGroup:titleGroup];
    self.tableView.tableHeaderView = [tmp makePageHeaderForCategory:self];
    [self.view addSubview:self.tableView];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:animated];
    self.navigationController.interactivePopGestureRecognizer.enabled = YES;
    self.navigationController.interactivePopGestureRecognizer.delegate = nil;
    [self.tableView reloadData];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = CGRectGetWidth(self.tableView.bounds);
    UIView *header = self.tableView.tableHeaderView;
    if (width > 0 && header && fabs(CGRectGetWidth(header.frame) - width) > 0.5) {
        header.frame = CGRectMake(0, 0, width, 124);
        self.tableView.tableHeaderView = header;
    }
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return (NSInteger)self.sections.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[self.sections[(NSUInteger)section][@"entries"] count];
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    NSString *title = self.sections[(NSUInteger)section][@"title"];
    return title.length ? title : nil;
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (self.categoryIndex == 2 && section == 1) {
        return @"助手开关为提醒、台账与本地显示，不自动抢红包/福袋。";
    }
    return nil;
}
- (void)tableView:(UITableView *)tableView willDisplayHeaderView:(UIView *)view forSection:(NSInteger)section {
    DYLiteStyleHeaderFooterView(view, YES);
}
- (void)tableView:(UITableView *)tableView willDisplayFooterView:(UIView *)view forSection:(NSInteger)section {
    DYLiteStyleHeaderFooterView(view, NO);
}
- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath { return 52.0; }
- (DYLiteCategoryEntry *)entryAt:(NSIndexPath *)path {
    return self.sections[(NSUInteger)path.section][@"entries"][(NSUInteger)path.row];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    DYLiteCategoryEntry *entry = [self entryAt:indexPath];
    DYLiteGlassCell *cell = (DYLiteGlassCell *)[tableView dequeueReusableCellWithIdentifier:@"DYLiteCell" forIndexPath:indexPath];
    cell.selectionStyle = entry.switchKey ? UITableViewCellSelectionStyleNone : UITableViewCellSelectionStyleDefault;
    cell.textLabel.font = [UIFont systemFontOfSize:16.0];
    cell.textLabel.text = entry.title;
    cell.contentView.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(8, 16, 8, 16);
    cell.imageView.image = DYLiteTileIcon(entry.symbolName ?: @"gearshape");
    [cell applyCardPositionForRow:indexPath.row count:[self tableView:tableView numberOfRowsInSection:indexPath.section]];
    if (entry.switchKey) {
        DYLiteItem *item = DYLiteItemForKey(entry.switchKey);
        UISwitch *toggle = [[UISwitch alloc] init];
        toggle.on = DYLBool(entry.switchKey, item.defaultBool);
        toggle.onTintColor = DYLiteAccentColor();
        toggle.tintColor = [UIColor colorWithRed:0.827 green:0.839 blue:0.863 alpha:1.0];
        toggle.thumbTintColor = [UIColor whiteColor];
        toggle.accessibilityIdentifier = entry.switchKey;
        [toggle addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
        if (entry.tag) {
            UIView *wrap = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 150, 31)];
            UILabel *pill = [[UILabel alloc] init];
            pill.text = entry.tag;
            pill.font = [UIFont systemFontOfSize:12.0];
            pill.textColor = [UIColor colorWithRed:0.310 green:0.341 blue:0.384 alpha:1.0];
            pill.backgroundColor = [UIColor colorWithRed:0.933 green:0.941 blue:0.953 alpha:1.0];
            pill.layer.cornerRadius = 10.0;
            pill.clipsToBounds = YES;
            pill.textAlignment = NSTextAlignmentCenter;
            [pill sizeToFit];
            pill.frame = CGRectMake(0, 5, CGRectGetWidth(pill.frame) + 20, 20);
            toggle.frame = CGRectMake(CGRectGetWidth(pill.frame) + 12, 0, 51, 31);
            wrap.frame = CGRectMake(0, 0, CGRectGetWidth(pill.frame) + 12 + 51, 31);
            [wrap addSubview:pill];
            [wrap addSubview:toggle];
            cell.accessoryView = wrap;
        } else {
            cell.accessoryView = toggle;
        }
    } else {
        cell.accessoryView = DYLiteTagChevronAccessory(entry.tag);
    }
    return cell;
}
- (void)switchChanged:(UISwitch *)sender {
    NSString *key = sender.accessibilityIdentifier;
    if (!key.length) return;
    DYLSetBool(key, sender.isOn);
    DYLPostSettingsChanged(key);
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    DYLiteCategoryEntry *entry = [self entryAt:indexPath];
    if (entry.switchKey) return;
    if (entry.action) { entry.action(); return; }
    if (entry.groupIndex >= 0) {
        DYLiteGroup *g = DYLiteAllGroups()[(NSUInteger)entry.groupIndex];
        [self.navigationController pushViewController:[[DYLiteGroupViewController alloc] initWithGroup:g] animated:YES];
    }
}
@end

#pragma mark - Root settings page

@interface DYLiteSettingsViewController () <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) DYLiteBackdropView *backdropView;
@property (nonatomic, strong) UIView *heroView;
@property (nonatomic, weak) DYLiteFlowBorderView *heroFlowBorderView;
@property (nonatomic, strong) UILabel *authPillLabel;
@property (nonatomic, strong) UIImageView *profileAvatarView;
@property (nonatomic, strong) UILabel *profileNameLabel;
@property (nonatomic, strong) UILabel *profileIDLabel;
@property (nonatomic, strong) UILabel *profileBioLabel;
@property (nonatomic, strong) UIView *profileSkeletonView;
@property (nonatomic, assign) NSUInteger profileLoadGeneration;
@property (nonatomic, strong) UITextField *featureSearch;
@property (nonatomic, strong) UIView *authDotView;
@property (nonatomic, copy) NSString *featureQuery;
@end

@implementation DYLiteSettingsViewController

#pragma mark Presentation

+ (UIViewController *)topmostViewController {
    UIWindow *keyWindow = nil;
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                if (window.isKeyWindow) keyWindow = window;
            }
        }
    }
    if (!keyWindow) {
        for (UIWindow *window in [UIApplication sharedApplication].windows) {
            if (window.windowLevel == UIWindowLevelNormal && !window.hidden) {
                keyWindow = window;
                break;
            }
        }
    }
    UIViewController *top = keyWindow.rootViewController;
    while (top.presentedViewController) {
        top = top.presentedViewController;
    }
    if ([top isKindOfClass:[UINavigationController class]]) {
        top = ((UINavigationController *)top).visibleViewController ?: top;
    } else if ([top isKindOfClass:[UITabBarController class]]) {
        top = ((UITabBarController *)top).selectedViewController ?: top;
        if ([top isKindOfClass:[UINavigationController class]]) {
            top = ((UINavigationController *)top).visibleViewController ?: top;
        }
    }
    return top;
}

+ (void)present {
    [self presentFromViewController:nil];
}

+ (void)presentFromViewController:(UIViewController *)presenter {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *host = presenter ?: [self topmostViewController];
        if (!host) return;
        if ([host isKindOfClass:[DYLiteSettingsViewController class]] ||
            [host isKindOfClass:[DYLiteGroupViewController class]]) {
            return; // Already on screen.
        }
        DYLiteSettingsViewController *root = [[DYLiteSettingsViewController alloc] init];
        UINavigationController *nav =
            [[UINavigationController alloc] initWithRootViewController:root];
        nav.modalPresentationStyle = UIModalPresentationFullScreen;
        [host presentViewController:nav animated:YES completion:nil];
    });
}

#pragma mark Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"DYLite";
    DYLiteApplyLightAppearance(self);
    self.backdropView = [[DYLiteBackdropView alloc] initWithFrame:self.view.bounds];
    [self.view addSubview:self.backdropView];

    UIBarButtonItem *closeItem = nil;
    if (@available(iOS 13.0, *)) {
        closeItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"xmark.circle.fill"]
                                                     style:UIBarButtonItemStylePlain
                                                    target:self
                                                    action:@selector(closeTapped)];
    } else {
        closeItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                                  target:self
                                                                  action:@selector(closeTapped)];
    }
    self.navigationItem.rightBarButtonItem = closeItem;

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:DYLiteTableStyle()];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    DYLiteStyleTableView(self.tableView);
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.tableView registerClass:[DYLiteGlassCell class] forCellReuseIdentifier:@"DYLiteCell"];
    [self.view addSubview:self.tableView];

    self.heroView = [self makeSearchHeaderView];
    self.tableView.tableHeaderView = self.heroView;
    UILabel *footerLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 50)];
    footerLabel.text = @"DYLite\nVersion 1.0.0";
    footerLabel.textAlignment = NSTextAlignmentCenter;
    footerLabel.font = [UIFont systemFontOfSize:13.0];
    footerLabel.textColor = DYLiteTextSecondaryColor();
    footerLabel.numberOfLines = 2;
    self.tableView.tableFooterView = footerLabel;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    DYLiteStyleNavigationBar(self);
    [self.navigationController setNavigationBarHidden:YES animated:animated];
    [self.heroFlowBorderView startAnimating];
    [self refreshAuthUI];
    if (self.profileNameLabel) [self loadCurrentAccountProfile];
    [self.tableView reloadData];
    // Throttled inside DYLiteAuth; installs features once authorized.
    __weak typeof(self) weakSelf = self;
    [DYLiteAuth checkWithCompletion:^(BOOL authorized) {
        if (authorized) DYLInstallFeatures();
        [weakSelf refreshAuthUI];
        [weakSelf.tableView reloadData];
    }];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.navigationController setNavigationBarHidden:NO animated:animated];
    [self.heroFlowBorderView stopAnimating];
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    if (@available(iOS 13.0, *)) return UIStatusBarStyleDarkContent;
    return UIStatusBarStyleDefault;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.backdropView.frame = self.view.bounds;
    CGFloat width = CGRectGetWidth(self.tableView.bounds);
    if (width > 0 && fabs(CGRectGetWidth(self.heroView.frame) - width) > 0.5) {
        self.heroView.frame = CGRectMake(0.0, 0.0, width, kDYLiteHeroHeight);
        self.tableView.tableHeaderView = self.heroView;
    }
}

- (void)closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark Profile + search header (user screenshot, live account)

/// Safe KVC read: nil on any exception / missing key.
static id DYLiteProfileRead(id object, NSString *key) {
    if (!object || !key.length) return nil;
    if ([object isKindOfClass:[NSDictionary class]]) return ((NSDictionary *)object)[key];
    @try {
        return [object valueForKey:key];
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static NSString *DYLiteProfileString(id object, NSArray<NSString *> *keys) {
    for (NSString *key in keys) {
        id value = DYLiteProfileRead(object, key);
        if ([value isKindOfClass:[NSString class]] && [(NSString *)value length]) {
            return value;
        }
        if ([value isKindOfClass:[NSNumber class]]) return [value stringValue];
    }
    return nil;
}

/// Collects http(s) URL strings from a model value (string / NSURL /
/// array / nested urlList-style object), depth-limited.
static void DYLiteCollectAvatarURLs(id value, NSUInteger depth,
                                    NSMutableOrderedSet<NSString *> *urls) {
    if (!value || depth > 5 || urls.count >= 8) return;
    if ([value isKindOfClass:[NSURL class]]) value = [(NSURL *)value absoluteString];
    if ([value isKindOfClass:[NSString class]]) {
        NSURL *url = [NSURL URLWithString:value];
        NSString *scheme = url.scheme.lowercaseString;
        if (([scheme isEqualToString:@"https"] || [scheme isEqualToString:@"http"]) &&
            url.host.length) {
            [urls addObject:value];
        }
        return;
    }
    if ([value isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)value) DYLiteCollectAvatarURLs(item, depth + 1, urls);
        return;
    }
    for (NSString *key in @[@"urlList", @"URLList", @"url_list", @"originURLList",
                            @"url", @"URL", @"downloadURLList"]) {
        DYLiteCollectAvatarURLs(DYLiteProfileRead(value, key), depth + 1, urls);
    }
}

/// Current logged-in Douyin user model via the host user service, or nil
/// when logged out / unavailable. Read-only KVC; no Cookie/Token touched.
static id DYLiteCurrentLoginUser(void) {
    Class serviceClass = NSClassFromString(@"AWEUserService");
    id service = nil;
    for (NSString *factory in @[@"sharedService", @"sharedInstance", @"sharedManager"]) {
        SEL sel = NSSelectorFromString(factory);
        if (serviceClass && [serviceClass respondsToSelector:sel]) {
            @try {
                service = ((id (*)(id, SEL))objc_msgSend)(serviceClass, sel);
            } @catch (__unused NSException *exception) {
                service = nil;
            }
            if (service) break;
        }
    }
    for (NSString *key in @[@"currentLoginUser", @"currentUser", @"loginUser",
                            @"currentAccountUser"]) {
        id user = DYLiteProfileRead(service, key);
        if (user && ![user isKindOfClass:[NSString class]] &&
            ![user isKindOfClass:[NSNumber class]]) {
            return user;
        }
    }
    Class managerClass = NSClassFromString(@"AWEProfileDataManager");
    id manager = nil;
    for (NSString *factory in @[@"sharedManager", @"sharedInstance", @"sharedService"]) {
        SEL sel = NSSelectorFromString(factory);
        if (managerClass && [managerClass respondsToSelector:sel]) {
            @try {
                manager = ((id (*)(id, SEL))objc_msgSend)(managerClass, sel);
            } @catch (__unused NSException *exception) {
                manager = nil;
            }
            if (manager) break;
        }
    }
    for (NSString *key in @[@"currentUser", @"currentLoginUser", @"loginUser",
                            @"user", @"profile"]) {
        id user = DYLiteProfileRead(manager, key);
        if (user && ![user isKindOfClass:[NSString class]] &&
            ![user isKindOfClass:[NSNumber class]]) {
            return user;
        }
    }
    return nil;
}

- (UIView *)makeSearchHeaderView {
    UIView *container = [[UIView alloc]
        initWithFrame:CGRectMake(0.0, 0.0, 320.0, kDYLiteHeroHeight)];
    container.backgroundColor = DYLiteBaseColor();
    container.opaque = YES;
    container.clipsToBounds = YES;

    // HTML .back: white 44pt circle, dark chevron.
    UIButton *backButton = [UIButton buttonWithType:UIButtonTypeCustom];
    backButton.backgroundColor = [UIColor whiteColor];
    backButton.layer.cornerRadius = 22.0;
    backButton.accessibilityLabel = @"返回";
    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *configuration =
            [UIImageSymbolConfiguration configurationWithPointSize:15.0
                                                            weight:UIImageSymbolWeightSemibold];
        [backButton setImage:[[UIImage systemImageNamed:@"chevron.left"
                                       withConfiguration:configuration]
                              imageWithTintColor:DYLiteTextPrimaryColor()
                                   renderingMode:UIImageRenderingModeAlwaysOriginal]
                    forState:UIControlStateNormal];
    }
    [backButton addTarget:self action:@selector(closeTapped)
         forControlEvents:UIControlEventTouchUpInside];
    backButton.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:backButton];

    UIImageView *avatar = [[UIImageView alloc] init];
    avatar.contentMode = UIViewContentModeScaleAspectFill;
    avatar.backgroundColor = [UIColor colorWithRed:0.902 green:0.910 blue:0.925 alpha:1.0]; // #E6E8EC
    avatar.tintColor = [UIColor colorWithRed:0.541 green:0.569 blue:0.612 alpha:1.0]; // #8A919C
    avatar.layer.cornerRadius = 42.0;
    avatar.layer.borderWidth = 1.0;
    avatar.layer.borderColor =
        [UIColor colorWithRed:0.835 green:0.847 blue:0.867 alpha:1.0].CGColor; // #D5D8DD
    avatar.clipsToBounds = YES;
    avatar.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:avatar];
    self.profileAvatarView = avatar;

    UILabel *nameLabel = [[UILabel alloc] init];
    nameLabel.textAlignment = NSTextAlignmentCenter;
    nameLabel.textColor = DYLiteTextPrimaryColor();
    nameLabel.font = [UIFont systemFontOfSize:22.0 weight:UIFontWeightBold]; // HTML .nick
    nameLabel.numberOfLines = 1;
    nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    nameLabel.adjustsFontSizeToFitWidth = YES;
    nameLabel.minimumScaleFactor = 0.85;
    nameLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:nameLabel];
    self.profileNameLabel = nameLabel;

    UILabel *idLabel = [[UILabel alloc] init];
    idLabel.textAlignment = NSTextAlignmentCenter;
    idLabel.textColor = DYLiteTextSecondaryColor();
    idLabel.font = [UIFont systemFontOfSize:14.0]; // HTML .uid
    idLabel.numberOfLines = 1;
    idLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    idLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:idLabel];
    self.profileIDLabel = idLabel;

    // HTML .auth: 7pt dot + 13pt status line.
    UIView *authDot = [[UIView alloc] init];
    authDot.layer.cornerRadius = 3.5;
    authDot.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:authDot];
    self.authDotView = authDot;

    UILabel *authLabel = [[UILabel alloc] init];
    authLabel.textAlignment = NSTextAlignmentLeft;
    authLabel.font = [UIFont systemFontOfSize:13.0];
    authLabel.numberOfLines = 1;
    authLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    authLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:authLabel];
    self.authPillLabel = authLabel;

    // Loading skeleton over avatar/name/id while the host account resolves.
    UIView *skeleton = [[UIView alloc] init];
    skeleton.userInteractionEnabled = NO;
    skeleton.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:skeleton];
    self.profileSkeletonView = skeleton;
    UIColor *skeletonColor = [UIColor colorWithRed:0.867 green:0.867 blue:0.878 alpha:1.0];
    UIView *skeletonAvatar = [[UIView alloc] init];
    skeletonAvatar.backgroundColor = skeletonColor;
    skeletonAvatar.layer.cornerRadius = 42.0;
    skeletonAvatar.translatesAutoresizingMaskIntoConstraints = NO;
    [skeleton addSubview:skeletonAvatar];
    UIView *skeletonName = [[UIView alloc] init];
    skeletonName.backgroundColor = skeletonColor;
    skeletonName.layer.cornerRadius = 8.0;
    skeletonName.translatesAutoresizingMaskIntoConstraints = NO;
    [skeleton addSubview:skeletonName];
    UIView *skeletonID = [[UIView alloc] init];
    skeletonID.backgroundColor = skeletonColor;
    skeletonID.layer.cornerRadius = 6.0;
    skeletonID.translatesAutoresizingMaskIntoConstraints = NO;
    [skeleton addSubview:skeletonID];

    // HTML .search: white pill, magnifier, 搜索设置项.
    UIView *searchPill = [[UIView alloc] init];
    searchPill.backgroundColor = [UIColor whiteColor];
    searchPill.layer.cornerRadius = 22.0;
    searchPill.layer.shadowColor =
        [UIColor colorWithRed:0.067 green:0.094 blue:0.153 alpha:1.0].CGColor;
    searchPill.layer.shadowOpacity = 0.05;
    searchPill.layer.shadowRadius = 3.0;
    searchPill.layer.shadowOffset = CGSizeMake(0.0, 1.0);
    searchPill.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:searchPill];
    searchPill.userInteractionEnabled = YES;

    UIImageView *searchIcon = [[UIImageView alloc] init];
    searchIcon.tintColor = [UIColor colorWithRed:0.420 green:0.447 blue:0.490 alpha:1.0]; // #6B727D
    searchIcon.contentMode = UIViewContentModeCenter;
    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *configuration =
            [UIImageSymbolConfiguration configurationWithPointSize:15.0
                                                            weight:UIImageSymbolWeightRegular];
        searchIcon.image = [UIImage systemImageNamed:@"magnifyingglass"
                                   withConfiguration:configuration];
    }
    searchIcon.translatesAutoresizingMaskIntoConstraints = NO;
    [searchPill addSubview:searchIcon];

    UITextField *searchField = [[UITextField alloc] init];
    searchField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"搜索设置项" attributes:@{NSForegroundColorAttributeName: [UIColor colorWithRed:0.420 green:0.447 blue:0.490 alpha:1.0], NSFontAttributeName: [UIFont systemFontOfSize:16.0]}];
    searchField.font = [UIFont systemFontOfSize:16.0];
    searchField.textColor = DYLiteTextPrimaryColor();
    searchField.accessibilityLabel = @"搜索DYLite具体功能";
    searchField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    searchField.autocorrectionType = UITextAutocorrectionTypeNo;
    searchField.returnKeyType = UIReturnKeySearch;
    searchField.clearButtonMode = UITextFieldViewModeWhileEditing;
    searchField.delegate = self;
    [searchField addTarget:self action:@selector(featureSearchChanged:)
          forControlEvents:UIControlEventEditingChanged];
    searchField.translatesAutoresizingMaskIntoConstraints = NO;
    [searchPill addSubview:searchField];
    self.featureSearch = searchField;
    UITapGestureRecognizer *searchTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(searchPillTapped)];
    [searchPill addGestureRecognizer:searchTap];
    UITapGestureRecognizer *authTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(authRowTapped)];
    authLabel.userInteractionEnabled = YES;
    [authLabel addGestureRecognizer:authTap];

    [NSLayoutConstraint activateConstraints:@[
        [backButton.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:16.0],
        [backButton.topAnchor constraintEqualToAnchor:container.topAnchor constant:16.0],
        [backButton.widthAnchor constraintEqualToConstant:44.0],
        [backButton.heightAnchor constraintEqualToConstant:44.0],
        [avatar.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [avatar.topAnchor constraintEqualToAnchor:backButton.bottomAnchor constant:8.0],
        [avatar.widthAnchor constraintEqualToConstant:84.0],
        [avatar.heightAnchor constraintEqualToConstant:84.0],
        [nameLabel.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [nameLabel.topAnchor constraintEqualToAnchor:avatar.bottomAnchor constant:12.0],
        [nameLabel.heightAnchor constraintEqualToConstant:28.0],
        [nameLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:container.leadingAnchor constant:24.0],
        [nameLabel.trailingAnchor constraintLessThanOrEqualToAnchor:container.trailingAnchor constant:-24.0],
        [idLabel.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [idLabel.topAnchor constraintEqualToAnchor:nameLabel.bottomAnchor constant:2.0],
        [idLabel.heightAnchor constraintEqualToConstant:20.0],
        [idLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:container.leadingAnchor constant:24.0],
        [idLabel.trailingAnchor constraintLessThanOrEqualToAnchor:container.trailingAnchor constant:-24.0],
        [authLabel.centerXAnchor constraintEqualToAnchor:container.centerXAnchor constant:7.0],
        [authLabel.topAnchor constraintEqualToAnchor:idLabel.bottomAnchor constant:6.0],
        [authLabel.heightAnchor constraintEqualToConstant:18.0],
        [authLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:container.leadingAnchor constant:24.0],
        [authLabel.trailingAnchor constraintLessThanOrEqualToAnchor:container.trailingAnchor constant:-24.0],
        [authDot.trailingAnchor constraintEqualToAnchor:authLabel.leadingAnchor constant:-6.0],
        [authDot.centerYAnchor constraintEqualToAnchor:authLabel.centerYAnchor],
        [authDot.widthAnchor constraintEqualToConstant:7.0],
        [authDot.heightAnchor constraintEqualToConstant:7.0],
        [skeleton.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],
        [skeleton.trailingAnchor constraintEqualToAnchor:container.trailingAnchor],
        [skeleton.topAnchor constraintEqualToAnchor:container.topAnchor],
        [skeleton.bottomAnchor constraintEqualToAnchor:authLabel.bottomAnchor],
        [skeletonAvatar.centerXAnchor constraintEqualToAnchor:skeleton.centerXAnchor],
        [skeletonAvatar.topAnchor constraintEqualToAnchor:avatar.topAnchor],
        [skeletonAvatar.widthAnchor constraintEqualToConstant:84.0],
        [skeletonAvatar.heightAnchor constraintEqualToConstant:84.0],
        [skeletonName.centerXAnchor constraintEqualToAnchor:skeleton.centerXAnchor],
        [skeletonName.centerYAnchor constraintEqualToAnchor:nameLabel.centerYAnchor],
        [skeletonName.widthAnchor constraintEqualToConstant:96.0],
        [skeletonName.heightAnchor constraintEqualToConstant:16.0],
        [skeletonID.centerXAnchor constraintEqualToAnchor:skeleton.centerXAnchor],
        [skeletonID.centerYAnchor constraintEqualToAnchor:idLabel.centerYAnchor],
        [skeletonID.widthAnchor constraintEqualToConstant:120.0],
        [skeletonID.heightAnchor constraintEqualToConstant:12.0],
        [searchPill.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:16.0],
        [searchPill.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-16.0],
        [searchPill.topAnchor constraintEqualToAnchor:authLabel.bottomAnchor constant:20.0],
        [searchPill.heightAnchor constraintEqualToConstant:44.0],
        [searchPill.bottomAnchor constraintEqualToAnchor:container.bottomAnchor constant:-4.0],
        [searchIcon.leadingAnchor constraintEqualToAnchor:searchPill.leadingAnchor constant:16.0],
        [searchIcon.centerYAnchor constraintEqualToAnchor:searchPill.centerYAnchor],
        [searchIcon.widthAnchor constraintEqualToConstant:18.0],
        [searchField.leadingAnchor constraintEqualToAnchor:searchIcon.trailingAnchor constant:8.0],
        [searchField.trailingAnchor constraintEqualToAnchor:searchPill.trailingAnchor constant:-16.0],
        [searchField.topAnchor constraintEqualToAnchor:searchPill.topAnchor],
        [searchField.bottomAnchor constraintEqualToAnchor:searchPill.bottomAnchor],
    ]];
    [self refreshAuthUI];
    [self loadCurrentAccountProfile];
    return container;
}

- (void)searchPillTapped { [self.featureSearch becomeFirstResponder]; }
- (void)refreshAuthUI {
    BOOL authorized = [DYLiteAuth isAuthorized];
    self.authDotView.backgroundColor = authorized
        ? DYLiteAccentColor()
        : [UIColor colorWithRed:0.702 green:0.722 blue:0.757 alpha:1.0];
    NSString *status = authorized ? @"已授权" : @"未授权";
    NSString *suffix = authorized ? @" · 已关注作者 · v1.0.0" : @" · 关注作者解锁 · v1.0.0";
    NSMutableAttributedString *authText = [[NSMutableAttributedString alloc] initWithString:[status stringByAppendingString:suffix]];
    [authText addAttribute:NSForegroundColorAttributeName value:(authorized ? DYLiteAccentColor() : DYLiteTextSecondaryColor()) range:NSMakeRange(0, status.length)];
    [authText addAttribute:NSForegroundColorAttributeName value:DYLiteTextSecondaryColor() range:NSMakeRange(status.length, suffix.length)];
    [authText addAttribute:NSFontAttributeName value:[UIFont systemFontOfSize:13.0] range:NSMakeRange(0, authText.length)];
    self.authPillLabel.attributedText = authText;
}

- (void)finishProfileLoading {
    UIView *skeleton = self.profileSkeletonView;
    if (!skeleton) return;
    self.profileSkeletonView = nil;
    [UIView animateWithDuration:0.2 animations:^{
        skeleton.alpha = 0.0;
    } completion:^(__unused BOOL finished) {
        [skeleton removeFromSuperview];
    }];
}

- (void)showLoggedOutProfile {
    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *configuration =
            [UIImageSymbolConfiguration configurationWithPointSize:40.0
                                                            weight:UIImageSymbolWeightRegular];
        self.profileAvatarView.contentMode = UIViewContentModeCenter;
        self.profileAvatarView.image =
            [UIImage systemImageNamed:@"person"
                    withConfiguration:configuration];
    }
    self.profileNameLabel.text = @"未登录";
    self.profileIDLabel.text = @"登录抖音后显示";
    self.profileBioLabel.text = @"";
    [self finishProfileLoading];
}

- (void)loadCurrentAccountProfile {
    NSUInteger generation = ++self.profileLoadGeneration;
    if (self.profileNameLabel.text.length) self.profileSkeletonView.hidden = YES;
    // Skeleton pulse while resolving.
    self.profileSkeletonView.alpha = 1.0;
    [UIView animateWithDuration:0.7
                          delay:0.0
                        options:UIViewAnimationOptionAutoreverse |
                                UIViewAnimationOptionRepeat |
                                UIViewAnimationOptionAllowUserInteraction
                     animations:^{
                         self.profileSkeletonView.alpha = 0.45;
                     } completion:nil];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        id user = DYLiteCurrentLoginUser();
        NSString *nickname = DYLiteProfileString(user, @[@"nickname", @"nickName", @"name"]);
        NSString *douyinID = DYLiteProfileString(user, @[@"uniqueId", @"uniqueID",
                                                         @"shortId", @"shortID",
                                                         @"douyinId", @"displayId"]);
        NSString *bio = DYLiteProfileString(user, @[@"signature", @"bio",
                                                    @"descriptionText", @"desc"]);
        NSMutableOrderedSet<NSString *> *avatarURLs = [NSMutableOrderedSet orderedSet];
        for (NSString *key in @[@"avatarLarger", @"avatar_larger", @"avatarMedium",
                                @"avatar_medium", @"avatarThumb", @"avatar_thumb",
                                @"avatarURL", @"avatar", @"avatarUrl"]) {
            DYLiteCollectAvatarURLs(DYLiteProfileRead(user, key), 0, avatarURLs);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            if (!strongSelf || generation != strongSelf.profileLoadGeneration) return;
            if (!user || (!nickname.length && !douyinID.length)) {
                // Host model may not be ready yet: retry once, then
                // settle on the logged-out state.
                if (generation == 1) {
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                                 (int64_t)(3.0 * NSEC_PER_SEC)),
                                   dispatch_get_main_queue(), ^{
                        typeof(self) retrySelf = weakSelf;
                        if (retrySelf && retrySelf.profileSkeletonView) {
                            [retrySelf loadCurrentAccountProfile];
                        }
                    });
                    return;
                }
                [strongSelf showLoggedOutProfile];
                return;
            }
            strongSelf.profileNameLabel.text = nickname.length ? nickname : @"抖音用户";
            strongSelf.profileIDLabel.text = douyinID.length
                ? douyinID
                : @"抖音号未设置";
            strongSelf.profileBioLabel.text = bio ?: @"";
            [strongSelf finishProfileLoading];
            [strongSelf loadProfileAvatarFromURLs:avatarURLs.array
                                       generation:generation
                                            index:0];
        });
    });
}

- (void)loadProfileAvatarFromURLs:(NSArray<NSString *> *)urls
                       generation:(NSUInteger)generation
                            index:(NSUInteger)index {
    if (index >= urls.count) {
        if (!self.profileAvatarView.image && @available(iOS 13.0, *)) {
            UIImageSymbolConfiguration *configuration =
                [UIImageSymbolConfiguration configurationWithPointSize:40.0
                                                                weight:UIImageSymbolWeightRegular];
            self.profileAvatarView.image =
                [UIImage systemImageNamed:@"person"
                        withConfiguration:configuration];
        }
        return;
    }
    NSURL *url = [NSURL URLWithString:urls[index]];
    if (!url) {
        [self loadProfileAvatarFromURLs:urls generation:generation index:index + 1];
        return;
    }
    NSURLSessionConfiguration *configuration =
        [NSURLSessionConfiguration ephemeralSessionConfiguration];
    configuration.HTTPShouldSetCookies = NO;
    configuration.timeoutIntervalForRequest = 15.0;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:configuration];
    __weak typeof(self) weakSelf = self;
    NSURLSessionDataTask *task = [session dataTaskWithURL:url
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            UIImage *image = nil;
            if (!error && data.length && data.length <= 4 * 1024 * 1024 &&
                [response isKindOfClass:[NSHTTPURLResponse class]] &&
                [(NSHTTPURLResponse *)response statusCode] / 100 == 2) {
                image = [UIImage imageWithData:data];
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                typeof(self) strongSelf = weakSelf;
                if (!strongSelf || generation != strongSelf.profileLoadGeneration) return;
                if (image) {
                    strongSelf.profileAvatarView.contentMode = UIViewContentModeScaleAspectFill;
                    strongSelf.profileAvatarView.image = image;
                } else {
                    [strongSelf loadProfileAvatarFromURLs:urls
                                               generation:generation
                                                    index:index + 1];
                }
            });
            [session finishTasksAndInvalidate];
        }];
    [task resume];
}

#pragma mark Search

- (NSArray<NSDictionary *> *)filteredItems {
    NSString *query = [self.featureQuery stringByTrimmingCharactersInSet:
        [NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    if (!query.length) return @[];
    NSMutableArray<NSDictionary *> *result = [NSMutableArray array];
    for (DYLiteGroup *group in DYLiteAllGroups()) {
        for (DYLiteItem *item in group.items) {
            if ([(item.title ?: @"") rangeOfString:query options:NSCaseInsensitiveSearch].location != NSNotFound ||
                [(group.title ?: @"") rangeOfString:query options:NSCaseInsensitiveSearch].location != NSNotFound) {
                [result addObject:@{@"group": group, @"item": item}];
                if (result.count >= 200) return result;
            }
        }
    }
    return result;
}
- (void)featureSearchChanged:(UITextField *)field {
    self.featureQuery = field.text;
    [self.tableView reloadData];
}
- (BOOL)textFieldShouldReturn:(UITextField *)field {
    [field resignFirstResponder];
    return YES;
}
- (BOOL)textFieldShouldClear:(UITextField *)field {
    self.featureQuery = nil;
    [self.tableView reloadData];
    return YES;
}

#pragma mark Data source (new HTML: 官方社群 / 功能 / 服务)

- (BOOL)isSearching {
    return [[self.featureQuery stringByTrimmingCharactersInSet:
        [NSCharacterSet whitespaceAndNewlineCharacterSet]] length] > 0;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return [self isSearching] ? 1 : 3;
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if ([self isSearching]) return (NSInteger)[self filteredItems].count;
    if (section == 0) return 1;
    if (section == 1) return 6;
    return 3; // 检查更新 / 关于 / 授权状态
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if ([self isSearching]) return @"搜索结果";
    return @[@"官方社群", @"功能", @"服务"][(NSUInteger)section];
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if ([self isSearching] && ![self filteredItems].count) return @"没有匹配的功能，换个关键词试试。";
    return nil;
}
- (void)tableView:(UITableView *)tableView willDisplayHeaderView:(UIView *)view forSection:(NSInteger)section {
    DYLiteStyleHeaderFooterView(view, YES);
}
- (void)tableView:(UITableView *)tableView willDisplayFooterView:(UIView *)view forSection:(NSInteger)section {
    DYLiteStyleHeaderFooterView(view, NO);
}
- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 52.0;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    DYLiteGlassCell *cell = (DYLiteGlassCell *)[tableView dequeueReusableCellWithIdentifier:@"DYLiteCell" forIndexPath:indexPath];
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.textLabel.font = [UIFont systemFontOfSize:16.0];
    cell.detailTextLabel.text = nil;
    cell.contentView.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(8, 16, 8, 16);
    [cell applyCardPositionForRow:indexPath.row
                            count:[self tableView:tableView numberOfRowsInSection:indexPath.section]];
    if ([self isSearching]) {
        NSDictionary *hit = [self filteredItems][(NSUInteger)indexPath.row];
        DYLiteGroup *group = hit[@"group"];
        DYLiteItem *item = hit[@"item"];
        cell.textLabel.text = item.title;
        cell.imageView.image = DYLiteTileIcon(group.symbolName ?: @"gearshape");
        cell.accessoryView = DYLiteTagChevronAccessory(group.title);
        return cell;
    }
    if (indexPath.section == 0) {
        cell.textLabel.text = @"交流与支持";
        cell.imageView.image = DYLiteTileIcon(@"bubble.left.and.bubble.right");
        cell.accessoryView = DYLiteTagChevronAccessory(@"官方群 / 赞助");
    } else if (indexPath.section == 1) {
        NSUInteger i = (NSUInteger)indexPath.row;
        cell.textLabel.text = DYLiteCategoryTitles()[i];
        cell.imageView.image = DYLiteTileIcon(DYLiteCategorySymbols()[i]);
        cell.accessoryView = DYLiteTagChevronAccessory(
            [NSString stringWithFormat:@"%@ 项", DYLiteCategoryCounts()[i]]);
    } else if (indexPath.row == 0) {
        cell.textLabel.text = @"检查更新";
        cell.imageView.image = DYLiteTileIcon(@"arrow.clockwise");
        cell.accessoryView = DYLiteTagChevronAccessory(@"v1.0.0");
    } else if (indexPath.row == 1) {
        cell.textLabel.text = @"关于 DYLite";
        cell.imageView.image = DYLiteTileIcon(@"info.circle");
        cell.accessoryView = DYLiteTagChevronAccessory(nil);
    } else {
        BOOL authorized = [DYLiteAuth isAuthorized];
        cell.textLabel.text = [DYLiteAuth authRowTitle];
        cell.imageView.image = DYLiteTileIcon(authorized ? @"checkmark.shield" : @"person.badge.plus");
        cell.accessoryView = DYLiteTagChevronAccessory(@"v1.0.0");
    }
    return cell;
}

#pragma mark Delegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self.featureSearch resignFirstResponder];
    if ([self isSearching]) {
        NSDictionary *hit = [self filteredItems][(NSUInteger)indexPath.row];
        DYLiteGroup *group = hit[@"group"];
        DYLiteItem *item = hit[@"item"];
        [self.navigationController pushViewController:
            [[DYLiteGroupViewController alloc] initWithGroup:group highlightTitle:item.title] animated:YES];
        return;
    }
    if (indexPath.section == 0) {
        DYLiteServicesPresentMenu();
    } else if (indexPath.section == 1) {
        [self.navigationController pushViewController:
            [[DYLiteCategoryViewController alloc] initWithCategoryIndex:indexPath.row] animated:YES];
    } else if (indexPath.row == 0) {
        DYLiteServicesPresentMenu();
    } else if (indexPath.row == 1) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"关于 DYLite"
            message:@"DYLite v1.0.0\n自己写的抖音界面增强插件。关注作者解锁全部功能。"
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
    } else {
        [self authRowTapped];
    }
}

- (void)authRowTapped {
    __weak typeof(self) weakSelf = self;
    if ([DYLiteAuth isAuthorized]) {
        [DYLiteAuth checkWithCompletion:^(BOOL authorized) {
            if (authorized) DYLInstallFeatures();
            [weakSelf refreshAuthUI];
            [weakSelf.tableView reloadData];
        }];
        return;
    }
    [DYLiteAuth followAuthorWithCompletion:^(BOOL success, NSError *error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (success) DYLInstallFeatures();
        [strongSelf refreshAuthUI];
        [strongSelf.tableView reloadData];
        NSString *message = success
            ? @"已关注作者，全部功能已解锁。"
            : (error.localizedDescription ?: @"关注失败，请稍后重试。");
        UIAlertController *alert =
            [UIAlertController alertControllerWithTitle:success ? @"授权成功" : @"授权未完成"
                                                message:message
                                         preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"好"
                                                  style:UIAlertActionStyleDefault
                                                handler:nil]];
        [strongSelf presentViewController:alert animated:YES completion:nil];
    }];
}

@end
