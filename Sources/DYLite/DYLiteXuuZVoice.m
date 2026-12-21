// DYLiteXuuZVoice.m — module 3: TTS + phrase pack (see header).
// Clean-room, ARC, DYLiteCore API only, no hooks, no network.
#import "DYLiteXuuZVoice.h"
#import "DYLiteCore.h"
#import <AVFoundation/AVFoundation.h>

static NSString *const kRandom       = @"xuuz.voice.random";
static NSString *const kRandomEvery  = @"xuuz.voice.randomInterval";
static NSString *const kLiveDanmaku  = @"xuuz.voice.liveDanmaku";
static NSString *const kLiveEvery    = @"xuuz.voice.liveInterval";
static NSString *const kRate         = @"xuuz.voice.rate";
static NSString *const kPitch        = @"xuuz.voice.pitch";
static NSString *const kVolume       = @"xuuz.voice.volume";
static NSString *const kCustom       = @"xuuz.voice.customPhrases";
static NSString *const kLastText     = @"xuuz.voice.lastText";

static double DYXVClamp(double v, double lo, double hi) {
    return MIN(MAX(v, lo), hi);
}
static NSString *DYXVTrim(NSString *s) {
    return [s stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
}

/// Built-in phrase pack: original generic lines for this module.
static NSArray<NSString *> *DYXVBuiltinPhrases(void) {
    static NSArray<NSString *> *phrases;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        phrases = @[
            @"大家好，欢迎来到直播间",
            @"欢迎新进来的朋友",
            @"感谢大家的支持",
            @"喜欢的点个关注",
            @"我们马上开始",
            @"稍等一下，马上回来",
            @"这波操作很精彩",
            @"谢谢你的礼物",
            @"一起加油",
            @"今天也要开心",
            @"注意休息，多喝水",
            @"精彩继续，不要走开",
            @"把好运送给大家",
            @"稳住，我们能赢",
            @"恭喜恭喜",
            @"下次见，拜拜",
        ];
    });
    return phrases;
}

static NSArray<NSString *> *DYXVCustomPhrases(void) {
    NSString *raw = DYLString(kCustom);
    if (!raw.length) return @[];
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    for (NSString *line in [raw componentsSeparatedByCharactersInSet:
                            NSCharacterSet.newlineCharacterSet]) {
        NSString *t = DYXVTrim(line);
        if (t.length && ![out containsObject:t]) [out addObject:t];
    }
    return out;
}
static void DYXVSaveCustomPhrases(NSArray<NSString *> *phrases) {
    DYLSetString(kCustom, phrases.count
                 ? [phrases componentsJoinedByString:@"\n"] : nil);
    DYLPostSettingsChanged(kCustom);
}

#pragma mark - Speech engine

typedef NS_ENUM(NSInteger, DYXVSource) {
    DYXVSourceManual = 0,   // panel input / phrase tap: interrupts
    DYXVSourceRandom,       // periodic random: skipped while busy
    DYXVSourceLive,         // live danmaku: queued, capped, rate-limited
};

@interface DYLiteXuuZVoiceEngine : NSObject <AVSpeechSynthesizerDelegate>
+ (instancetype)shared;
- (void)reconcile;
- (void)speakManual:(NSString *)text;
- (void)speakRandomNow;
- (void)stopAll;
@end

@implementation DYLiteXuuZVoiceEngine {
    AVSpeechSynthesizer *_synth;
    NSMutableArray<NSDictionary *> *_queue;     // pending @{text, source}
    NSDictionary *_current;                     // handed to the synth
    NSDictionary *_interruptPending;            // waits for cancel callback
    NSTimer *_randomTimer;
    double _randomTimerInterval;
    NSTimer *_scanTimer;
    NSMutableOrderedSet<NSString *> *_seen;     // danmaku de-dupe, bounded
    BOOL _baselineDone;                         // first live scan recorded
    BOOL _wasLive;
    NSTimeInterval _lastLiveEnqueue;
    NSString *_lastRandom;
}

+ (instancetype)shared {
    static DYLiteXuuZVoiceEngine *engine;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ engine = [[self alloc] init]; });
    return engine;
}

- (instancetype)init {
    if ((self = [super init])) {
        _synth = [[AVSpeechSynthesizer alloc] init];
        _synth.delegate = self;
        _queue = [NSMutableArray array];
        _seen = [NSMutableOrderedSet orderedSet];
    }
    return self;
}

#pragma mark Utterance plumbing (main queue only)

- (void)startUtterance:(NSDictionary *)item {
    // Mix with (and duck) host audio instead of replacing its session
    // outright; deactivated again when our queue drains.
    AVAudioSession *session = AVAudioSession.sharedInstance;
    [session setCategory:AVAudioSessionCategoryPlayback
                    mode:AVAudioSessionModeDefault
                 options:AVAudioSessionCategoryOptionMixWithOthers |
                         AVAudioSessionCategoryOptionDuckOthers
                   error:nil];
    [session setActive:YES error:nil];

    AVSpeechUtterance *u =
        [AVSpeechUtterance speechUtteranceWithString:item[@"text"]];
    u.rate = (float)DYXVClamp(DYLDouble(kRate, AVSpeechUtteranceDefaultSpeechRate),
                              0.30, 0.70);
    u.pitchMultiplier = (float)DYXVClamp(DYLDouble(kPitch, 1.0), 0.5, 2.0);
    u.volume = (float)DYXVClamp(DYLDouble(kVolume, 1.0), 0.1, 1.0);
    u.voice = [AVSpeechSynthesisVoice voiceWithLanguage:@"zh-CN"]
              ?: [AVSpeechSynthesisVoice voiceWithLanguage:
                  AVSpeechSynthesisVoice.currentLanguageCode];
    u.postUtteranceDelay = 0.05;
    [_synth speakUtterance:u];
}

/// Explicit tap: drop anything queued and read this now.
- (void)speakManual:(NSString *)text {
    NSString *t = DYXVTrim(text);
    if (!t.length) return;
    if (t.length > 500) t = [t substringToIndex:500];
    NSDictionary *item = @{@"text": t, @"source": @(DYXVSourceManual)};
    [_queue removeAllObjects];
    if (_current) {
        _interruptPending = item;   // started from the cancel callback
        [_synth stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
    } else {
        _current = item;
        [self startUtterance:item];
    }
}

/// Automatic source: queue behind current speech, capped. NO = dropped.
- (BOOL)enqueue:(NSString *)text source:(DYXVSource)source cap:(NSUInteger)cap {
    NSDictionary *item = @{@"text": text, @"source": @(source)};
    if (!_current && !_interruptPending) {
        _current = item;
        [self startUtterance:item];
        return YES;
    }
    if (_queue.count >= cap) return NO;
    [_queue addObject:item];
    return YES;
}

- (void)stopAll {
    [_queue removeAllObjects];
    _interruptPending = nil;
    if (_current) [_synth stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
}

- (void)advance {
    _current = nil;
    NSDictionary *next = _interruptPending;
    _interruptPending = nil;
    if (!next && _queue.count) {
        next = _queue.firstObject;
        [_queue removeObjectAtIndex:0];
    }
    if (next) {
        _current = next;
        [self startUtterance:next];
    } else {
        [AVAudioSession.sharedInstance
            setActive:NO
          withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                error:nil];
    }
}

- (void)speechSynthesizer:(AVSpeechSynthesizer *)synth
    didFinishSpeechUtterance:(AVSpeechUtterance *)utterance {
    [self advance];
}
- (void)speechSynthesizer:(AVSpeechSynthesizer *)synth
    didCancelSpeechUtterance:(AVSpeechUtterance *)utterance {
    [self advance];
}

#pragma mark Random phrases

- (NSString *)pickRandomPhrase {
    NSMutableArray<NSString *> *pool =
        [DYXVBuiltinPhrases() mutableCopy];
    [pool addObjectsFromArray:DYXVCustomPhrases()];
    if (!pool.count) return nil;
    NSString *pick = pool[arc4random_uniform((uint32_t)pool.count)];
    if (pool.count > 1 && [pick isEqualToString:_lastRandom]) {
        NSUInteger i = [pool indexOfObject:pick];
        pick = pool[(i + 1) % pool.count];
    }
    _lastRandom = pick;
    return pick;
}

- (void)speakRandomNow {           // panel button: explicit, interrupts
    NSString *phrase = [self pickRandomPhrase];
    if (phrase) [self speakManual:phrase];
}

- (void)randomTimerFired:(NSTimer *)timer {
    if (!DYLBool(kRandom, NO)) return;
    if (_current || _queue.count) return;   // never talk over anything
    NSString *phrase = [self pickRandomPhrase];
    if (phrase) [self enqueue:phrase source:DYXVSourceRandom cap:0];
}

#pragma mark Live danmaku scan

static BOOL DYXVClassHas(NSString *clsLower, NSArray<NSString *> *needles) {
    for (NSString *n in needles)
        if ([clsLower containsString:n]) return YES;
    return NO;
}

/// System / chrome lines that are never worth reading aloud.
static BOOL DYXVIsSystemLine(NSString *t) {
    static NSArray<NSString *> *blocked;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        blocked = @[@"进入直播间", @"关注了主播", @"送出了", @"点亮了",
                    @"欢迎来到", @"分享了直播间", @"正在观看", @"人气",
                    @"说点什么", @"发弹幕", @"送礼物", @"直播中",
                    @"http://", @"https://", @"www."];
    });
    for (NSString *b in blocked)
        if ([t containsString:b]) return YES;
    // Pure numbers / punctuation (counts, timers) carry no speech.
    NSCharacterSet *speechy =
        [NSCharacterSet alphanumericCharacterSet];
    return [t rangeOfCharacterFromSet:speechy].location == NSNotFound;
}

/// "昵称：内容" -> "内容" when the prefix looks like a nickname.
static NSString *DYXVStripNickname(NSString *t) {
    NSRange r = [t rangeOfString:@"："];
    if (r.location == NSNotFound) r = [t rangeOfString:@": "];
    if (r.location != NSNotFound && r.location >= 1 && r.location <= 16) {
        NSString *rest = DYXVTrim([t substringFromIndex:
                                   r.location + r.length]);
        if (rest.length >= 2) return rest;
    }
    return t;
}

typedef struct {
    NSInteger budget;          // remaining nodes to visit
    BOOL liveMarker;           // saw live-room chrome / danmaku container
    NSMutableArray<NSString *> *candidates;
} DYXVScan;

static void DYXVScanView(UIView *view, BOOL inDanmaku, BOOL inChat,
                         NSInteger depth, DYXVScan *scan) {
    if (!view || view.hidden || depth > 40 || scan->budget-- <= 0) return;
    NSString *cls = NSStringFromClass(view.class).lowercaseString;
    if ([cls hasPrefix:@"dylitexuuzvoice"]) return;      // our own panel

    BOOL danmaku = inDanmaku ||
        DYXVClassHas(cls, @[@"danmaku", @"danmu", @"barrage"]);
    BOOL chat = inChat ||
        (([cls containsString:@"live"] || [cls containsString:@"room"]) &&
         DYXVClassHas(cls, @[@"comment", @"chat", @"message", @"msg"])) ||
        DYXVClassHas(cls, @[@"commentcell", @"chatcell", @"messagecell"]);
    if (danmaku || [cls containsString:@"liveroom"] ||
        [cls containsString:@"liveviewcontroller"])
        scan->liveMarker = YES;

    NSString *text = nil;
    if ([view isKindOfClass:[UILabel class]])
        text = ((UILabel *)view).text;
    else if ([view isKindOfClass:[UITextView class]] &&
             !((UITextView *)view).editable)
        text = ((UITextView *)view).text;

    if (text.length) {
        NSString *t = DYXVTrim([text stringByReplacingOccurrencesOfString:@"\n"
                                                               withString:@" "]);
        if ([t isEqualToString:@"说点什么"] || [t isEqualToString:@"发弹幕"] ||
            [t containsString:@"送礼物"])
            scan->liveMarker = YES;
        if ((danmaku || chat) && view.alpha > 0.02 && view.window &&
            t.length >= 2 && t.length <= 80) {
            CGRect inWindow = [view convertRect:view.bounds toView:nil];
            if (CGRectIntersectsRect(inWindow, view.window.bounds))
                [scan->candidates addObject:t];
        }
    }
    for (UIView *sub in view.subviews)
        DYXVScanView(sub, danmaku, chat, depth + 1, scan);
}

- (void)scanTimerFired:(NSTimer *)timer {
    if (!DYLBool(kLiveDanmaku, NO)) return;
    // Never scan our own panel (its phrase list would read itself).
    UIViewController *top = DYLTopVC();
    if ([NSStringFromClass(top.class) hasPrefix:@"DYLiteXuuZVoice"] ||
        ([top isKindOfClass:[UINavigationController class]] &&
         [NSStringFromClass(((UINavigationController *)top)
                             .topViewController.class)
             hasPrefix:@"DYLiteXuuZVoice"]))
        return;

    DYXVScan scan = {6000, NO, [NSMutableArray array]};
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows)
            if (!window.hidden && window.windowLevel == UIWindowLevelNormal)
                DYXVScanView(window, NO, NO, 0, &scan);
    }

    BOOL live = scan.liveMarker || scan.candidates.count > 0;
    if (!live) {
        if (_wasLive) {            // left the room: next entry re-baselines
            _wasLive = NO;
            _baselineDone = NO;
            [_seen removeAllObjects];
        }
        return;
    }
    _wasLive = YES;

    NSMutableArray<NSString *> *fresh = [NSMutableArray array];
    for (NSString *line in scan.candidates) {
        if ([_seen containsObject:line]) continue;
        [_seen addObject:line];
        while (_seen.count > 400) [_seen removeObjectAtIndex:0];
        NSString *spoken = DYXVStripNickname(line);
        if (spoken.length >= 2 && spoken.length <= 60 &&
            !DYXVIsSystemLine(line) && !DYXVIsSystemLine(spoken) &&
            ![fresh containsObject:spoken])
            [fresh addObject:spoken];
    }
    if (!_baselineDone) {          // backlog on entry: record, don't read
        _baselineDone = YES;
        return;
    }
    if (!fresh.count) return;

    // Rate limit: at most one queued line per interval; the rest of this
    // scan is already marked seen and dropped, so no backlog builds up.
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    double interval = DYXVClamp(DYLDouble(kLiveEvery, 4), 2, 30);
    if (now - _lastLiveEnqueue < interval) return;
    if ([self enqueue:fresh.firstObject source:DYXVSourceLive cap:2])
        _lastLiveEnqueue = now;
}

#pragma mark Reconcile timers with config

- (void)reconcile {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self reconcile]; });
        return;
    }
    // Random phrases.
    if (DYLBool(kRandom, NO)) {
        double every = DYXVClamp(DYLDouble(kRandomEvery, 60), 15, 3600);
        if (!_randomTimer || fabs(every - _randomTimerInterval) > 0.5) {
            [_randomTimer invalidate];
            _randomTimerInterval = every;
            _randomTimer = [NSTimer scheduledTimerWithTimeInterval:every
                target:self selector:@selector(randomTimerFired:)
                userInfo:nil repeats:YES];
            _randomTimer.tolerance = MIN(5, every * 0.1);
        }
    } else if (_randomTimer) {
        [_randomTimer invalidate];
        _randomTimer = nil;
        [self dropQueuedSource:DYXVSourceRandom];
    }
    // Live danmaku.
    if (DYLBool(kLiveDanmaku, NO)) {
        if (!_scanTimer) {
            _baselineDone = NO;
            _wasLive = NO;
            [_seen removeAllObjects];
            _scanTimer = [NSTimer scheduledTimerWithTimeInterval:1.5
                target:self selector:@selector(scanTimerFired:)
                userInfo:nil repeats:YES];
            _scanTimer.tolerance = 0.3;
            [self scanTimerFired:_scanTimer];   // baseline right away
        }
    } else if (_scanTimer) {
        [_scanTimer invalidate];
        _scanTimer = nil;
        _baselineDone = NO;
        _wasLive = NO;
        [_seen removeAllObjects];
        [self dropQueuedSource:DYXVSourceLive];
    }
}

/// Turning a source off silences its queued lines, and its current line
/// too -- but never a manual line the user just tapped.
- (void)dropQueuedSource:(DYXVSource)source {
    [_queue filterUsingPredicate:[NSPredicate predicateWithBlock:
        ^BOOL(NSDictionary *item, NSDictionary *bindings) {
            return [item[@"source"] integerValue] != source;
        }]];
    if (_interruptPending &&
        [_interruptPending[@"source"] integerValue] == source)
        _interruptPending = nil;
    if (_current && [_current[@"source"] integerValue] == source)
        [_synth stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
}
@end

#pragma mark - Panel

@interface DYLiteXuuZVoicePanelVC : UITableViewController <UITextViewDelegate>
@end

@implementation DYLiteXuuZVoicePanelVC {
    UITextView *_input;
    UILabel *_placeholder;
    NSArray<NSString *> *_custom;
}

- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        self.title = @"文字转语音";
        _custom = DYXVCustomPhrases();
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                             target:self action:@selector(close)];
    self.tableView.keyboardDismissMode =
        UIScrollViewKeyboardDismissModeInteractive;
    self.tableView.tableHeaderView = [self buildHeader];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    DYLSetString(kLastText, _input.text.length ? _input.text : nil);
}

- (void)close {
    [_input resignFirstResponder];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (UIView *)buildHeader {
    CGFloat width = UIScreen.mainScreen.bounds.size.width;
    UIView *header = [[UIView alloc] initWithFrame:
                      CGRectMake(0, 0, width, 168)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;

    _input = [[UITextView alloc] init];
    _input.font = [UIFont systemFontOfSize:16];
    _input.text = DYLString(kLastText) ?: @"";
    _input.delegate = self;
    _input.layer.cornerRadius = 10;
    _input.layer.borderWidth = 0.5;
    _input.layer.borderColor = UIColor.separatorColor.CGColor;
    _input.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    _input.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:_input];

    _placeholder = [[UILabel alloc] init];
    _placeholder.text = @"输入要朗读的文字…";
    _placeholder.font = [UIFont systemFontOfSize:16];
    _placeholder.textColor = UIColor.placeholderTextColor;
    _placeholder.hidden = _input.text.length > 0;
    _placeholder.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:_placeholder];

    UIButton *(^button)(NSString *, SEL, BOOL) =
        ^(NSString *title, SEL action, BOOL filled) {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
            [b setTitle:title forState:UIControlStateNormal];
            b.titleLabel.font = [UIFont boldSystemFontOfSize:15];
            b.layer.cornerRadius = 9;
            if (filled) {
                b.backgroundColor = UIColor.systemBlueColor;
                [b setTitleColor:UIColor.whiteColor
                        forState:UIControlStateNormal];
            } else {
                b.backgroundColor =
                    UIColor.secondarySystemGroupedBackgroundColor;
            }
            [b addTarget:self action:action
                forControlEvents:UIControlEventTouchUpInside];
            b.translatesAutoresizingMaskIntoConstraints = NO;
            [header addSubview:b];
            return b;
        };
    UIButton *speak  = button(@"朗读", @selector(speakInput), YES);
    UIButton *stop   = button(@"停止", @selector(stopSpeaking), NO);
    UIButton *random = button(@"随机一句", @selector(speakRandom), NO);

    [NSLayoutConstraint activateConstraints:@[
        [_input.topAnchor constraintEqualToAnchor:header.topAnchor
                                         constant:12],
        [_input.leadingAnchor constraintEqualToAnchor:header.leadingAnchor
                                             constant:16],
        [_input.trailingAnchor constraintEqualToAnchor:header.trailingAnchor
                                              constant:-16],
        [_input.heightAnchor constraintEqualToConstant:88],
        [_placeholder.topAnchor constraintEqualToAnchor:_input.topAnchor
                                               constant:8],
        [_placeholder.leadingAnchor
            constraintEqualToAnchor:_input.leadingAnchor constant:5],
        [speak.topAnchor constraintEqualToAnchor:_input.bottomAnchor
                                        constant:10],
        [speak.leadingAnchor constraintEqualToAnchor:header.leadingAnchor
                                            constant:16],
        [speak.heightAnchor constraintEqualToConstant:40],
        [stop.topAnchor constraintEqualToAnchor:speak.topAnchor],
        [stop.leadingAnchor constraintEqualToAnchor:speak.trailingAnchor
                                           constant:10],
        [stop.heightAnchor constraintEqualToAnchor:speak.heightAnchor],
        [stop.widthAnchor constraintEqualToAnchor:speak.widthAnchor],
        [random.topAnchor constraintEqualToAnchor:speak.topAnchor],
        [random.leadingAnchor constraintEqualToAnchor:stop.trailingAnchor
                                             constant:10],
        [random.trailingAnchor constraintEqualToAnchor:header.trailingAnchor
                                              constant:-16],
        [random.heightAnchor constraintEqualToAnchor:speak.heightAnchor],
        [random.widthAnchor constraintEqualToAnchor:speak.widthAnchor],
    ]];
    return header;
}

- (void)textViewDidChange:(UITextView *)textView {
    _placeholder.hidden = textView.text.length > 0;
}

- (void)speakInput {
    NSString *text = DYXVTrim(_input.text);
    if (!text.length) { DYLToast(@"先输入要朗读的文字"); return; }
    DYLSetString(kLastText, _input.text);
    [DYLiteXuuZVoiceEngine.shared speakManual:text];
}
- (void)stopSpeaking { [DYLiteXuuZVoiceEngine.shared stopAll]; }
- (void)speakRandom  { [DYLiteXuuZVoiceEngine.shared speakRandomNow]; }

#pragma mark Table model
// Sections: 0 switches, 1 sliders, 2 built-in pack, 3 custom pack.

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 4; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    switch (s) {
        case 0: return 2;
        case 1: return 4;                       // rate / pitch / volume / reset
        case 2: return (NSInteger)DYXVBuiltinPhrases().count;
        default: return (NSInteger)_custom.count + 1;   // + add row
    }
}

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return @[@"自动朗读（默认关）", @"语速与音调", @"语音包 · 内置短句（点读）",
             @"语音包 · 自定义短句（点读，左滑删除）"][s];
}

- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if (s == 0)
        return @"随机语音：按间隔从语音包随机朗读（间隔键 "
               @"xuuz.voice.randomInterval，默认60秒）。直播语音弹幕："
               @"进直播间后只读新出现的弹幕，进房第一屏不读、重复不读、"
               @"进房/关注/送礼等系统行不读，至少间隔4秒读一条"
               @"（xuuz.voice.liveInterval）。";
    if (s == 3 && !_custom.count)
        return @"还没有自定义短句，点下面添加；随机语音也会从这里抽。";
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section == 0) {
        UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"sw"]
            ?: [[UITableViewCell alloc]
                initWithStyle:UITableViewCellStyleSubtitle
              reuseIdentifier:@"sw"];
        BOOL random = ip.row == 0;
        cell.textLabel.text = random ? @"随机语音" : @"直播语音弹幕";
        cell.detailTextLabel.text = random
            ? @"定时随机朗读语音包短句"
            : @"直播间新弹幕自动朗读（去重限频）";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *sw = [[UISwitch alloc] init];
        sw.on = DYLBool(random ? kRandom : kLiveDanmaku, NO);
        sw.accessibilityLabel = random ? kRandom : kLiveDanmaku;
        [sw addTarget:self action:@selector(toggle:)
            forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        return cell;
    }
    if (ip.section == 1 && ip.row < 3) {
        UITableViewCell *cell =
            [tv dequeueReusableCellWithIdentifier:@"slider"]
            ?: [[UITableViewCell alloc]
                initWithStyle:UITableViewCellStyleDefault
              reuseIdentifier:@"slider"];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.accessoryView = nil;
        for (UIView *v in [cell.contentView.subviews copy])
            if (v.tag == 0x5856 || v.tag == 0x5857) [v removeFromSuperview];

        NSArray<NSString *> *titles = @[@"语速", @"音调", @"音量"];
        NSArray<NSString *> *keys = @[kRate, kPitch, kVolume];
        double lo = ip.row == 0 ? 0.30 : (ip.row == 1 ? 0.50 : 0.10);
        double hi = ip.row == 0 ? 0.70 : (ip.row == 1 ? 2.00 : 1.00);
        double def = ip.row == 0 ? 0.50 : 1.00;
        UILabel *title = [[UILabel alloc] init];
        title.text = titles[ip.row];
        title.font = [UIFont systemFontOfSize:15];
        UILabel *value = [[UILabel alloc] init];
        value.font = [UIFont monospacedDigitSystemFontOfSize:13
                                                      weight:UIFontWeightRegular];
        value.textColor = UIColor.secondaryLabelColor;
        value.textAlignment = NSTextAlignmentRight;
        UISlider *slider = [[UISlider alloc] init];
        slider.minimumValue = (float)lo;
        slider.maximumValue = (float)hi;
        slider.value = (float)DYXVClamp(DYLDouble(keys[ip.row], def), lo, hi);
        slider.accessibilityLabel = keys[ip.row];
        value.text = [NSString stringWithFormat:@"%.2f", slider.value];
        // Live-update the value label while sliding; persist on release
        // and on every change (cheap defaults write, keeps it simple).
        [slider addTarget:self action:@selector(sliderChanged:)
            forControlEvents:UIControlEventValueChanged];
        for (UIView *v in @[title, slider, value]) {
            v.tag = v == value ? 0x5857 : 0x5856;
            v.translatesAutoresizingMaskIntoConstraints = NO;
            [cell.contentView addSubview:v];
        }
        UIView *cv = cell.contentView;
        [NSLayoutConstraint activateConstraints:@[
            [title.leadingAnchor constraintEqualToAnchor:cv.leadingAnchor
                                                constant:16],
            [title.centerYAnchor constraintEqualToAnchor:cv.centerYAnchor],
            [title.widthAnchor constraintEqualToConstant:40],
            [slider.leadingAnchor constraintEqualToAnchor:title.trailingAnchor
                                                 constant:8],
            [slider.centerYAnchor constraintEqualToAnchor:cv.centerYAnchor],
            [value.leadingAnchor constraintEqualToAnchor:slider.trailingAnchor
                                                constant:8],
            [value.trailingAnchor constraintEqualToAnchor:cv.trailingAnchor
                                                 constant:-16],
            [value.centerYAnchor constraintEqualToAnchor:cv.centerYAnchor],
            [value.widthAnchor constraintEqualToConstant:44],
        ]];
        return cell;
    }
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"row"]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                  reuseIdentifier:@"row"];
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.textLabel.textColor = UIColor.labelColor;
    if (ip.section == 1) {                       // reset row
        cell.textLabel.text = @"恢复默认语速/音调/音量";
        cell.textLabel.textColor = UIColor.systemBlueColor;
    } else if (ip.section == 2) {
        cell.textLabel.text = DYXVBuiltinPhrases()[ip.row];
    } else if (ip.row < (NSInteger)_custom.count) {
        cell.textLabel.text = _custom[ip.row];
    } else {
        cell.textLabel.text = @"＋ 添加自定义短句";
        cell.textLabel.textColor = UIColor.systemBlueColor;
    }
    return cell;
}

- (void)toggle:(UISwitch *)sw {
    DYLSetBool(sw.accessibilityLabel, sw.on);
    DYLPostSettingsChanged(sw.accessibilityLabel);
    if (sw.on && [sw.accessibilityLabel isEqualToString:kLiveDanmaku])
        DYLToast(@"直播语音弹幕已开，进直播间后读新弹幕");
    if (sw.on && [sw.accessibilityLabel isEqualToString:kRandom])
        DYLToast(@"随机语音已开，点「随机一句」可立即试听");
}

- (void)sliderChanged:(UISlider *)slider {
    DYLSetDouble(slider.accessibilityLabel, slider.value);
    UILabel *value = (UILabel *)[slider.superview viewWithTag:0x5857];
    value.text = [NSString stringWithFormat:@"%.2f", slider.value];
    // No settings-changed post per tick: rate/pitch/volume are read fresh
    // at every utterance, and timers do not depend on them.
}

- (BOOL)tableView:(UITableView *)tv canEditRowAtIndexPath:(NSIndexPath *)ip {
    return ip.section == 3 && ip.row < (NSInteger)_custom.count;
}

- (void)tableView:(UITableView *)tv
    commitEditingStyle:(UITableViewCellEditingStyle)style
     forRowAtIndexPath:(NSIndexPath *)ip {
    if (style != UITableViewCellEditingStyleDelete) return;
    NSMutableArray<NSString *> *phrases = [_custom mutableCopy];
    [phrases removeObjectAtIndex:(NSUInteger)ip.row];
    _custom = phrases;
    DYXVSaveCustomPhrases(_custom);
    [tv reloadSections:[NSIndexSet indexSetWithIndex:3]
      withRowAnimation:UITableViewRowAnimationAutomatic];
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    [_input resignFirstResponder];
    if (ip.section == 1 && ip.row == 3) {
        DYLSetDouble(kRate, 0.50);
        DYLSetDouble(kPitch, 1.00);
        DYLSetDouble(kVolume, 1.00);
        [tv reloadSections:[NSIndexSet indexSetWithIndex:1]
          withRowAnimation:UITableViewRowAnimationNone];
        [DYLiteXuuZVoiceEngine.shared speakManual:@"语速音调已恢复默认"];
    } else if (ip.section == 2) {
        [DYLiteXuuZVoiceEngine.shared
            speakManual:DYXVBuiltinPhrases()[ip.row]];
    } else if (ip.section == 3 && ip.row < (NSInteger)_custom.count) {
        [DYLiteXuuZVoiceEngine.shared speakManual:_custom[ip.row]];
    } else if (ip.section == 3) {
        [self promptAddPhrase];
    }
}

- (void)promptAddPhrase {
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"添加自定义短句"
                         message:@"保存到语音包，点读；随机语音也会抽到它。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"例如：欢迎来到我的直播间";
        tf.returnKeyType = UIReturnKeyDone;
    }];
    __weak typeof(self) weakSelf = self;
    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"保存并朗读"
        style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            NSString *text = DYXVTrim(weakAlert.textFields.firstObject.text);
            if (!text.length) return;
            if (text.length > 80) text = [text substringToIndex:80];
            NSMutableArray<NSString *> *phrases =
                [DYXVCustomPhrases() mutableCopy];
            if (![phrases containsObject:text]) {
                [phrases addObject:text];
                DYXVSaveCustomPhrases(phrases);
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (strongSelf) strongSelf->_custom = phrases;
                [weakSelf.tableView
                    reloadSections:[NSIndexSet indexSetWithIndex:3]
                  withRowAnimation:UITableViewRowAnimationAutomatic];
            }
            [DYLiteXuuZVoiceEngine.shared speakManual:text];
        }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end

#pragma mark - Entry points

void DYLiteXuuZVoiceInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            DYLiteXuuZVoiceEngine *engine = DYLiteXuuZVoiceEngine.shared;
            [NSNotificationCenter.defaultCenter
                addObserverForName:DYLiteSettingsChangedNotification
                            object:nil
                             queue:NSOperationQueue.mainQueue
                        usingBlock:^(__unused NSNotification *n) {
                            [engine reconcile];
                        }];
            [engine reconcile];
        });
    });
}

void DYLiteXuuZVoicePresentPanel(void) {
    DYLiteXuuZVoiceInstall();
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = DYLTopVC();
        if (!top || [top isKindOfClass:[UIAlertController class]]) return;
        DYLiteXuuZVoicePanelVC *vc = [[DYLiteXuuZVoicePanelVC alloc] init];
        UINavigationController *nav =
            [[UINavigationController alloc] initWithRootViewController:vc];
        [top presentViewController:nav animated:YES completion:nil];
    });
}
