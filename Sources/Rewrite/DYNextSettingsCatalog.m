#import "DYNextSettingsCatalog.h"
NSNotificationName const DYNextConfigDidChangeNotification = @"DYNextConfigDidChangeNotification";
@implementation DYNextSettingsRow
+ (instancetype)rowWithTitle:(NSString *)t subtitle:(NSString *)s configKey:(NSString *)k target:(NSString *)c {
    DYNextSettingsRow *r = [self new]; r.title = t; r.subtitle = s; r.configKey = k; r.targetClassName = c; return r;
}
@end
@implementation DYNextSettingsSection
+ (instancetype)sectionWithTitle:(NSString *)t rows:(NSArray *)rows {
    DYNextSettingsSection *s = [self new]; s.title = t; s.rows = rows; return s;
}
@end
static DYNextSettingsRow *SW(NSString *t, NSString *s, NSString *k) {
    return [DYNextSettingsRow rowWithTitle:t subtitle:s configKey:[@"com.luotong.dynext." stringByAppendingString:k] target:nil];
}
static DYNextSettingsRow *GO(NSString *t, NSString *s, NSString *c) {
    return [DYNextSettingsRow rowWithTitle:t subtitle:s configKey:nil target:c];
}
@implementation DYNextSettingsCatalog
+ (NSUserDefaults *)defaults { return [[NSUserDefaults alloc] initWithSuiteName:@"com.luotong.dynext"]; }
+ (BOOL)boolForKey:(NSString *)key { return [self.defaults boolForKey:key]; }
+ (void)setBool:(BOOL)v forKey:(NSString *)key {
    [self.defaults setBool:v forKey:key];
    [[NSNotificationCenter defaultCenter] postNotificationName:DYNextConfigDidChangeNotification
                                                        object:nil userInfo:@{@"key": key ?: @""}];
}
+ (NSArray<DYNextSettingsSection *> *)allSections {
    return @[
      [DYNextSettingsSection sectionWithTitle:@"工具与下载" rows:@[
        GO(@"增强工具", @"播放、净化与界面增强", @"DYNextEnhancedToolsViewController"),
        GO(@"双击面板", @"双击动作与面板布局", @"DYNextDoubleTapViewController"),
        GO(@"媒体工具", @"保存、解析与格式转换", @"DYNextMediaToolsViewController"),
        GO(@"聊天与隐私", @"防撤回、火花与隐私选项", @"DYNextChatPrivacyViewController"),
        GO(@"直播间工具", @"福袋、红包、灯牌与录制", @"DYNextLiveToolsViewController"),
        GO(@"更多功能", @"实验性与杂项功能", @"DYNextMoreViewController"),
      ]],
      [DYNextSettingsSection sectionWithTitle:@"净化与过滤" rows:@[
        GO(@"内容过滤", @"广告、直播、购物等内容过滤", @"DYNextContentFilterViewController"),
        SW(@"隐藏直播推荐", @"信息流不再出现直播卡片", @"filter.live"),
        SW(@"隐藏广告", @"过滤广告卡片", @"filter.ad"),
      ]],
      [DYNextSettingsSection sectionWithTitle:@"直播间工具" rows:@[
        SW(@"福袋助手", @"直播间福袋提醒与参与", @"live.luckyBag"),
        SW(@"红包助手", @"红包出现时提醒", @"live.redEnvelope"),
        SW(@"灯牌助手", @"粉丝团灯牌签到提醒", @"live.lamp"),
        SW(@"直播结束自动退出", @"主播下播后自动返回", @"live.autoExit"),
        GO(@"睡眠定时", @"到时退出直播间", @"DYNextLiveSleepTimerViewController"),
        GO(@"直播录制", @"本机录屏保存到相册", @"DYNextLiveRecorderViewController"),
      ]],
      [DYNextSettingsSection sectionWithTitle:@"粉丝与关系" rows:@[
        GO(@"粉丝查询", @"查询粉丝团与灯牌信息", @"DYNextFansQueryViewController"),
        GO(@"特别关注", @"开播提醒名单", @"DYNextSpecialFollowViewController"),
        GO(@"批量清理", @"预览后确认，限速执行", @"DYNextBatchClearViewController"),
      ]],
      [DYNextSettingsSection sectionWithTitle:@"插件与服务" rows:@[
        GO(@"配置备份与恢复", @"导出/导入插件设置", @"DYNextBackupViewController"),
        GO(@"反馈 Bug", @"提交问题与日志", @"DYNextFeedbackViewController"),
        GO(@"功能建议", @"提交想要的功能", @"DYNextSuggestionViewController"),
        GO(@"更新日志", @"版本变更记录", @"DYNextChangelogViewController"),
        SW(@"屏蔽插件更新", @"不再提示新版本", @"update.blocked"),
        GO(@"关于插件", @"版本信息与使用须知", @"DYNextAboutViewController"),
      ]],
    ];
}
@end
