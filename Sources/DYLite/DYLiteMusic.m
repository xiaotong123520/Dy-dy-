// DYLiteMusic.m — online music via the public Meting API.
// Privacy: requests carry only the search keyword / song id. No account,
// no cookies (ephemeral session, cookie storage disabled).
#import "DYLiteMusic.h"
#import "DYLiteCore.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>

static NSString *const kMusic = @"tool.music";
static NSString *const kFavorites = @"tool.music.favorites";  // JSON array
static NSString *const kRecent = @"tool.music.recent";        // JSON array
static NSString *const kServer = @"tool.music.server";        // netease/tencent/…
static NSString *const kAPIBase = @"https://api.i-meto.com/meting/api";

#pragma mark - Song store (favorites / recent, JSON in config suite)

static NSArray<NSDictionary *> *DYLLoadSongs(NSString *key) {
    NSString *json = DYLString(key);
    if (!json.length) return @[];
    id obj = [NSJSONSerialization JSONObjectWithData:
              [json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    return [obj isKindOfClass:[NSArray class]] ? obj : @[];
}

static void DYLSaveSongs(NSString *key, NSArray<NSDictionary *> *songs) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:songs
                                                   options:0 error:nil];
    DYLSetString(key, data ? [[NSString alloc] initWithData:data
                                                    encoding:NSUTF8StringEncoding]
                           : @"[]");
}

static NSString *DYLSongKey(NSDictionary *song) {
    return [NSString stringWithFormat:@"%@|%@",
            song[@"server"] ?: @"", song[@"id"] ?: song[@"title"] ?: @""];
}

static BOOL DYLIsFavorite(NSDictionary *song) {
    NSString *key = DYLSongKey(song);
    for (NSDictionary *s in DYLLoadSongs(kFavorites)) {
        if ([DYLSongKey(s) isEqualToString:key]) return YES;
    }
    return NO;
}

static void DYLToggleFavorite(NSDictionary *song) {
    NSMutableArray *list = [DYLLoadSongs(kFavorites) mutableCopy];
    NSString *key = DYLSongKey(song);
    NSUInteger idx = [list indexOfObjectPassingTest:^BOOL(NSDictionary *s,
                                                          NSUInteger i, BOOL *stop) {
        return [DYLSongKey(s) isEqualToString:key];
    }];
    if (idx != NSNotFound) [list removeObjectAtIndex:idx];
    else [list insertObject:song atIndex:0];
    DYLSaveSongs(kFavorites, list);
}

static void DYLPushRecent(NSDictionary *song) {
    NSMutableArray *list = [DYLLoadSongs(kRecent) mutableCopy];
    NSString *key = DYLSongKey(song);
    [list filterUsingPredicate:[NSPredicate predicateWithBlock:
        ^BOOL(NSDictionary *s, NSDictionary *bindings) {
            return ![DYLSongKey(s) isEqualToString:key];
        }]];
    [list insertObject:song atIndex:0];
    while (list.count > 50) [list removeLastObject];
    DYLSaveSongs(kRecent, list);
}

#pragma mark - Meting API

static NSURLSession *DYLMusicSession(void) {
    static NSURLSession *session = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *config =
            [NSURLSessionConfiguration ephemeralSessionConfiguration];
        config.HTTPCookieStorage = nil;
        config.HTTPCookieAcceptPolicy = NSHTTPCookieAcceptPolicyNever;
        config.timeoutIntervalForRequest = 20;
        session = [NSURLSession sessionWithConfiguration:config];
    });
    return session;
}

static NSString *DYLMusicServer(void) {
    NSString *server = DYLString(kServer);
    return server.length ? server : @"netease";
}

/// type = search | song | url | pic | lrc ; value = keyword or song id.
static NSURL *DYLMetingURL(NSString *type, NSString *value) {
    NSURLComponents *c = [NSURLComponents componentsWithString:kAPIBase];
    c.queryItems = @[
        [NSURLQueryItem queryItemWithName:@"server" value:DYLMusicServer()],
        [NSURLQueryItem queryItemWithName:@"type" value:type],
        [NSURLQueryItem queryItemWithName:@"id" value:value ?: @""],
    ];
    return c.URL;
}

static NSDictionary *DYLNormalizeSong(NSDictionary *raw) {
    if (![raw isKindOfClass:[NSDictionary class]]) return nil;
    NSString *title = raw[@"title"] ?: raw[@"name"] ?: @"未知歌曲";
    NSString *author = raw[@"author"] ?: raw[@"artist"] ?: @"未知歌手";
    NSMutableDictionary *song = [@{
        @"title": [title description],
        @"author": [author description],
        @"server": DYLMusicServer(),
    } mutableCopy];
    for (NSString *field in @[@"id", @"url", @"pic", @"lrc"]) {
        id v = raw[field];
        if ([v isKindOfClass:[NSString class]] && [v length]) song[field] = v;
        else if ([v isKindOfClass:[NSNumber class]]) song[field] = [v stringValue];
    }
    // Meting search results embed ready-to-use url/pic/lrc endpoints that
    // carry only the song id; synthesize them when only an id came back.
    if (song[@"id"]) {
        if (!song[@"url"]) song[@"url"] = DYLMetingURL(@"url", song[@"id"]).absoluteString;
        if (!song[@"pic"]) song[@"pic"] = DYLMetingURL(@"pic", song[@"id"]).absoluteString;
        if (!song[@"lrc"]) song[@"lrc"] = DYLMetingURL(@"lrc", song[@"id"]).absoluteString;
    }
    return song;
}

static void DYLSearchSongs(NSString *keyword,
                           void (^done)(NSArray<NSDictionary *> *songs,
                                        NSError *error)) {
    NSURL *url = DYLMetingURL(@"search", keyword);
    [[DYLMusicSession() dataTaskWithURL:url
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSMutableArray *songs = [NSMutableArray array];
        if (data && !error) {
            id obj = [NSJSONSerialization JSONObjectWithData:data
                                                     options:0 error:&error];
            NSArray *rows = [obj isKindOfClass:[NSArray class]] ? obj
                          : [obj isKindOfClass:[NSDictionary class]] ? @[obj] : @[];
            for (id row in rows) {
                NSDictionary *song = DYLNormalizeSong(row);
                if (song) [songs addObject:song];
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{ done(songs, error); });
    }] resume];
}

#pragma mark - Lyrics (LRC)

@interface DYLLyricLine : NSObject
@property (nonatomic) NSTimeInterval time;
@property (nonatomic, copy) NSString *text;
@end
@implementation DYLLyricLine
@end

static NSArray<DYLLyricLine *> *DYLParseLRC(NSString *lrc) {
    NSMutableArray *lines = [NSMutableArray array];
    NSRegularExpression *re = [NSRegularExpression
        regularExpressionWithPattern:@"\\[(\\d+):(\\d+(?:\\.\\d+)?)\\]"
                             options:0 error:nil];
    for (NSString *raw in [lrc componentsSeparatedByCharactersInSet:
                           NSCharacterSet.newlineCharacterSet]) {
        NSArray<NSTextCheckingResult *> *matches =
            [re matchesInString:raw options:0 range:NSMakeRange(0, raw.length)];
        if (!matches.count) continue;
        NSString *text = [[re stringByReplacingMatchesInString:raw options:0
            range:NSMakeRange(0, raw.length) withTemplate:@""]
            stringByTrimmingCharactersInSet:
                NSCharacterSet.whitespaceCharacterSet];
        for (NSTextCheckingResult *m in matches) {
            DYLLyricLine *line = [DYLLyricLine new];
            line.time = [raw substringWithRange:[m rangeAtIndex:1]].doubleValue * 60 +
                        [raw substringWithRange:[m rangeAtIndex:2]].doubleValue;
            line.text = text;
            [lines addObject:line];
        }
    }
    [lines sortUsingComparator:^NSComparisonResult(DYLLyricLine *a, DYLLyricLine *b) {
        return a.time < b.time ? NSOrderedAscending
             : a.time > b.time ? NSOrderedDescending : NSOrderedSame;
    }];
    return lines;
}

#pragma mark - Player + floating capsule

@class DYLMusicCapsule;
@interface DYLMusicPlayer : NSObject
@property (nonatomic, strong) AVPlayer *player;
@property (nonatomic, copy) NSDictionary *currentSong;
@property (nonatomic, copy) NSArray<DYLLyricLine *> *lyrics;
@property (nonatomic, strong) DYLMusicCapsule *capsule;
+ (instancetype)shared;
- (void)playSong:(NSDictionary *)song;
- (void)toggle;
- (BOOL)isPlaying;
- (NSTimeInterval)currentTime;
- (NSTimeInterval)duration;
- (void)seekToFraction:(double)fraction;
- (NSString *)lyricAtCurrentTime;
@end

@interface DYLMusicCapsule : UIView
- (void)refresh;
@end

@implementation DYLMusicCapsule {
    UILabel *_titleLabel;
    UIButton *_playButton;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        UIVisualEffectView *glass = [[UIVisualEffectView alloc] initWithEffect:
            [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
        glass.frame = self.bounds;
        glass.autoresizingMask =
            UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        glass.layer.cornerRadius = frame.size.height / 2;
        glass.layer.cornerCurve = kCACornerCurveContinuous;
        glass.clipsToBounds = YES;
        glass.userInteractionEnabled = NO;
        [self addSubview:glass];
        self.layer.shadowColor = UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = 0.18;
        self.layer.shadowRadius = 12;
        self.layer.shadowOffset = CGSizeMake(0, 4);

        _playButton = [UIButton buttonWithType:UIButtonTypeSystem];
        _playButton.frame = CGRectMake(6, 4, 40, 40);
        _playButton.titleLabel.font = [UIFont systemFontOfSize:18];
        [_playButton addTarget:self action:@selector(playTapped)
              forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_playButton];

        _titleLabel = [[UILabel alloc] initWithFrame:
            CGRectMake(50, 0, frame.size.width - 62, frame.size.height)];
        _titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
        _titleLabel.textColor = UIColor.labelColor;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _titleLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [self addSubview:_titleLabel];

        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
            initWithTarget:self action:@selector(openPlayer)];
        [self addGestureRecognizer:tap];
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc]
            initWithTarget:self action:@selector(dragged:)];
        [self addGestureRecognizer:pan];
        [self refresh];
    }
    return self;
}
- (void)refresh {
    DYLMusicPlayer *p = [DYLMusicPlayer shared];
    NSDictionary *song = p.currentSong;
    _titleLabel.text = song
        ? [NSString stringWithFormat:@"%@ · %@", song[@"title"], song[@"author"]]
        : @"在线音乐";
    [_playButton setTitle:p.isPlaying ? @"⏸" : @"▶" forState:UIControlStateNormal];
}
- (void)playTapped { [[DYLMusicPlayer shared] toggle]; }
- (void)openPlayer { DYLiteMusicPresent(); }
- (void)dragged:(UIPanGestureRecognizer *)g {
    CGPoint delta = [g translationInView:self.superview];
    self.center = CGPointMake(self.center.x + delta.x, self.center.y + delta.y);
    [g setTranslation:CGPointZero inView:self.superview];
    if (g.state == UIGestureRecognizerStateEnded && self.superview) {
        CGRect bounds = self.superview.bounds;
        CGFloat x = MIN(MAX(self.center.x, 90), bounds.size.width - 90);
        CGFloat y = MIN(MAX(self.center.y, 80), bounds.size.height - 90);
        [UIView animateWithDuration:0.25 animations:^{
            self.center = CGPointMake(x, y);
        }];
    }
}
@end

@implementation DYLMusicPlayer {
    id _timeObserver;
}
+ (instancetype)shared {
    static DYLMusicPlayer *instance = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [DYLMusicPlayer new]; });
    return instance;
}
- (void)playSong:(NSDictionary *)song {
    NSString *urlString = song[@"url"];
    NSURL *url = urlString.length ? [NSURL URLWithString:urlString] : nil;
    if (!url) return;
    self.currentSong = song;
    self.lyrics = @[];
    DYLPushRecent(song);
    [[AVAudioSession sharedInstance]
        setCategory:AVAudioSessionCategoryPlayback error:nil];
    [[AVAudioSession sharedInstance] setActive:YES error:nil];
    if (_timeObserver) {
        [self.player removeTimeObserver:_timeObserver];
        _timeObserver = nil;
    }
    self.player = [AVPlayer playerWithURL:url];
    __weak typeof(self) weakSelf = self;
    _timeObserver = [self.player addPeriodicTimeObserverForInterval:
        CMTimeMakeWithSeconds(0.5, NSEC_PER_SEC)
        queue:dispatch_get_main_queue()
        usingBlock:^(CMTime time) { [weakSelf.capsule refresh]; }];
    [self.player play];
    [self showCapsule];
    [self.capsule refresh];
    [self fetchLyricsForSong:song];
}
- (void)fetchLyricsForSong:(NSDictionary *)song {
    NSString *lrcString = song[@"lrc"];
    NSURL *url = lrcString.length ? [NSURL URLWithString:lrcString] : nil;
    if (!url) return;
    __weak typeof(self) weakSelf = self;
    [[DYLMusicSession() dataTaskWithURL:url
        completionHandler:^(NSData *data, NSURLResponse *r, NSError *e) {
        if (!data) return;
        NSString *text = [[NSString alloc] initWithData:data
                                               encoding:NSUTF8StringEncoding];
        // Some Meting deployments wrap lyrics as JSON {"lyric": "..."}.
        if ([text hasPrefix:@"{"]) {
            id obj = [NSJSONSerialization JSONObjectWithData:data
                                                     options:0 error:nil];
            if ([obj isKindOfClass:[NSDictionary class]] &&
                [obj[@"lyric"] isKindOfClass:[NSString class]]) {
                text = obj[@"lyric"];
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([DYLSongKey(weakSelf.currentSong) isEqualToString:DYLSongKey(song)]) {
                weakSelf.lyrics = DYLParseLRC(text ?: @"");
            }
        });
    }] resume];
}
- (void)toggle {
    if (!self.player) { DYLiteMusicPresent(); return; }
    if (self.isPlaying) [self.player pause];
    else [self.player play];
    [self.capsule refresh];
}
- (BOOL)isPlaying { return self.player.rate > 0; }
- (NSTimeInterval)currentTime {
    CMTime t = self.player.currentTime;
    return CMTIME_IS_NUMERIC(t) ? CMTimeGetSeconds(t) : 0;
}
- (NSTimeInterval)duration {
    CMTime d = self.player.currentItem.duration;
    return CMTIME_IS_NUMERIC(d) ? CMTimeGetSeconds(d) : 0;
}
- (void)seekToFraction:(double)fraction {
    NSTimeInterval d = self.duration;
    if (d <= 0) return;
    [self.player seekToTime:CMTimeMakeWithSeconds(d * MIN(MAX(fraction, 0), 1),
                                                   NSEC_PER_SEC)];
}
- (NSString *)lyricAtCurrentTime {
    NSTimeInterval now = self.currentTime;
    NSString *current = @"";
    for (DYLLyricLine *line in self.lyrics) {
        if (line.time <= now) current = line.text;
        else break;
    }
    return current;
}
- (void)showCapsule {
    if (!DYLBool(kMusic, NO)) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *window = nil;
        for (UIWindow *w in UIApplication.sharedApplication.windows) {
            if (w.isKeyWindow) { window = w; break; }
        }
        window = window ?: UIApplication.sharedApplication.windows.firstObject;
        if (!window) return;
        if (!self.capsule) {
            CGFloat width = MIN(window.bounds.size.width - 48, 300);
            self.capsule = [[DYLMusicCapsule alloc] initWithFrame:CGRectMake(
                (window.bounds.size.width - width) / 2,
                window.bounds.size.height - 150, width, 48)];
            self.capsule.autoresizingMask =
                UIViewAutoresizingFlexibleLeftMargin |
                UIViewAutoresizingFlexibleRightMargin |
                UIViewAutoresizingFlexibleTopMargin;
        }
        if (self.capsule.superview != window) [window addSubview:self.capsule];
        [window bringSubviewToFront:self.capsule];
        [self.capsule refresh];
    });
}
@end

#pragma mark - Music page

@interface DYLMusicVC : UIViewController <UITableViewDataSource,
    UITableViewDelegate, UISearchBarDelegate>
@end

@implementation DYLMusicVC {
    UISearchBar *_searchBar;
    UISegmentedControl *_tabs;        // 搜索 / 收藏 / 最近
    UITableView *_table;
    NSArray<NSDictionary *> *_results;
    UIImageView *_cover;
    UILabel *_nowTitle;
    UILabel *_lyricLabel;
    UISlider *_progress;
    UIButton *_playButton;
    UIButton *_favoriteButton;
    NSTimer *_timer;
    BOOL _scrubbing;
}
- (instancetype)init {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        self.title = @"在线音乐";
        _results = @[];
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                             target:self action:@selector(close)];

    _searchBar = [[UISearchBar alloc] init];
    _searchBar.placeholder = @"搜索歌曲 / 歌手";
    _searchBar.delegate = self;
    _searchBar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_searchBar];

    _tabs = [[UISegmentedControl alloc] initWithItems:@[@"搜索", @"收藏", @"最近"]];
    _tabs.selectedSegmentIndex = 0;
    _tabs.translatesAutoresizingMaskIntoConstraints = NO;
    [_tabs addTarget:self action:@selector(tabChanged)
    forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:_tabs];

    _table = [[UITableView alloc] initWithFrame:CGRectZero
                                          style:UITableViewStylePlain];
    _table.dataSource = self;
    _table.delegate = self;
    _table.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_table];

    UIView *playerBar = [self buildPlayerBar];
    playerBar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:playerBar];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_searchBar.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_searchBar.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_searchBar.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_tabs.topAnchor constraintEqualToAnchor:_searchBar.bottomAnchor constant:6],
        [_tabs.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [_tabs.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [_table.topAnchor constraintEqualToAnchor:_tabs.bottomAnchor constant:6],
        [_table.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_table.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_table.bottomAnchor constraintEqualToAnchor:playerBar.topAnchor],
        [playerBar.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [playerBar.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [playerBar.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [playerBar.heightAnchor constraintEqualToConstant:150],
    ]];
    [self refreshPlayerUI];
}
- (UIView *)buildPlayerBar {
    UIView *bar = [[UIView alloc] init];
    bar.backgroundColor = UIColor.secondarySystemBackgroundColor;
    _cover = [[UIImageView alloc] initWithFrame:CGRectMake(16, 14, 56, 56)];
    _cover.layer.cornerRadius = 10;
    _cover.clipsToBounds = YES;
    _cover.backgroundColor = UIColor.tertiarySystemFillColor;
    _cover.contentMode = UIViewContentModeScaleAspectFill;
    [bar addSubview:_cover];

    _nowTitle = [[UILabel alloc] initWithFrame:CGRectMake(84, 14, 220, 24)];
    _nowTitle.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _nowTitle.textColor = UIColor.labelColor;
    [bar addSubview:_nowTitle];

    _lyricLabel = [[UILabel alloc] initWithFrame:CGRectMake(84, 40, 220, 32)];
    _lyricLabel.font = [UIFont systemFontOfSize:13];
    _lyricLabel.textColor = UIColor.secondaryLabelColor;
    _lyricLabel.numberOfLines = 2;
    [bar addSubview:_lyricLabel];

    _favoriteButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _favoriteButton.frame = CGRectMake(312, 18, 44, 44);
    _favoriteButton.titleLabel.font = [UIFont systemFontOfSize:22];
    [_favoriteButton addTarget:self action:@selector(favoriteTapped)
              forControlEvents:UIControlEventTouchUpInside];
    [bar addSubview:_favoriteButton];

    _progress = [[UISlider alloc] initWithFrame:CGRectMake(16, 84, 280, 30)];
    [_progress addTarget:self action:@selector(scrubBegan)
        forControlEvents:UIControlEventTouchDown];
    [_progress addTarget:self action:@selector(scrubEnded)
        forControlEvents:UIControlEventTouchUpInside |
                         UIControlEventTouchUpOutside];
    [bar addSubview:_progress];

    _nowTitle.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _lyricLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _favoriteButton.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    _progress.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _playButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _playButton.frame = CGRectMake(308, 82, 52, 44);
    _playButton.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    _playButton.titleLabel.font = [UIFont systemFontOfSize:26];
    [_playButton addTarget:self action:@selector(playTapped)
          forControlEvents:UIControlEventTouchUpInside];
    [bar addSubview:_playButton];
    return bar;
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _timer = [NSTimer scheduledTimerWithTimeInterval:0.5 target:self
        selector:@selector(refreshPlayerUI) userInfo:nil repeats:YES];
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_timer invalidate];
    _timer = nil;
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (NSArray<NSDictionary *> *)visibleSongs {
    switch (_tabs.selectedSegmentIndex) {
        case 1: return DYLLoadSongs(kFavorites);
        case 2: return DYLLoadSongs(kRecent);
        default: return _results;
    }
}
- (void)tabChanged { [_table reloadData]; }
- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    NSString *keyword = [searchBar.text stringByTrimmingCharactersInSet:
                         NSCharacterSet.whitespaceCharacterSet];
    [searchBar resignFirstResponder];
    if (!keyword.length) return;
    _tabs.selectedSegmentIndex = 0;
    __weak typeof(self) weakSelf = self;
    DYLSearchSongs(keyword, ^(NSArray<NSDictionary *> *songs, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self->_results = songs;
        [self->_table reloadData];
        if (error || !songs.count) {
            UIAlertController *alert = [UIAlertController
                alertControllerWithTitle:@"没有结果"
                message:error.localizedDescription ?: @"换个关键词试试"
                          preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"好"
                style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
        }
    });
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return [self visibleSongs].count;
}
- (UITableViewCell *)tableView:(UITableView *)tv
         cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"song"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                               reuseIdentifier:@"song"];
    NSDictionary *song = [self visibleSongs][ip.row];
    cell.textLabel.text = song[@"title"];
    cell.detailTextLabel.text = song[@"author"];
    BOOL playing = [DYLSongKey([DYLMusicPlayer shared].currentSong)
                    isEqualToString:DYLSongKey(song)];
    cell.accessoryType = playing ? UITableViewCellAccessoryCheckmark
                                 : UITableViewCellAccessoryNone;
    return cell;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    [[DYLMusicPlayer shared] playSong:[self visibleSongs][ip.row]];
    [self refreshPlayerUI];
    [_table reloadData];
}
- (void)playTapped {
    [[DYLMusicPlayer shared] toggle];
    [self refreshPlayerUI];
}
- (void)favoriteTapped {
    NSDictionary *song = [DYLMusicPlayer shared].currentSong;
    if (!song) return;
    DYLToggleFavorite(song);
    [self refreshPlayerUI];
    if (_tabs.selectedSegmentIndex == 1) [_table reloadData];
}
- (void)scrubBegan { _scrubbing = YES; }
- (void)scrubEnded {
    _scrubbing = NO;
    [[DYLMusicPlayer shared] seekToFraction:_progress.value];
}
- (void)refreshPlayerUI {
    DYLMusicPlayer *p = [DYLMusicPlayer shared];
    NSDictionary *song = p.currentSong;
    _nowTitle.text = song
        ? [NSString stringWithFormat:@"%@ · %@", song[@"title"], song[@"author"]]
        : @"未播放";
    _lyricLabel.text = song ? p.lyricAtCurrentTime : @"搜索一首歌开始播放";
    [_playButton setTitle:p.isPlaying ? @"⏸" : @"▶"
                 forState:UIControlStateNormal];
    [_favoriteButton setTitle:(song && DYLIsFavorite(song)) ? @"♥" : @"♡"
                     forState:UIControlStateNormal];
    if (!_scrubbing && p.duration > 0) {
        _progress.value = (float)(p.currentTime / p.duration);
    }
    NSString *pic = song[@"pic"];
    if (pic.length && ![pic isEqualToString:
            objc_getAssociatedObject(self, (const void *)sel_getUid("refreshPlayerUI"))]) {
        objc_setAssociatedObject(self, (const void *)sel_getUid("refreshPlayerUI"), pic,
                                 OBJC_ASSOCIATION_COPY_NONATOMIC);
        __weak typeof(self) weakSelf = self;
        [[DYLMusicSession() dataTaskWithURL:[NSURL URLWithString:pic]
            completionHandler:^(NSData *data, NSURLResponse *r, NSError *e) {
            UIImage *image = data ? [UIImage imageWithData:data] : nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (strongSelf) strongSelf->_cover.image = image;
            });
        }] resume];
    }
}
@end

#pragma mark - Entry points

void DYLiteMusicInstall(void) {
    if (!DYLBool(kMusic, NO)) return;   // default off
    // Capsule appears once a track plays; nothing to hook at install time.
}

void DYLiteMusicPresent(void) {
    UIViewController *top = DYLTopVC();
    if (!top) return;
    DYLMusicVC *vc = [[DYLMusicVC alloc] init];
    UINavigationController *nav =
        [[UINavigationController alloc] initWithRootViewController:vc];
    [top presentViewController:nav animated:YES completion:nil];
}

void DYLiteMusicTogglePlayback(void) {
    [[DYLMusicPlayer shared] toggle];
}
