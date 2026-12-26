#import "YouMorpheSponsorBlock.h"
#import "YouMorphePrefs.h"
#import <CommonCrypto/CommonDigest.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <math.h>

static const void *kYMSBMarkerContainerKey = &kYMSBMarkerContainerKey;
static const void *kYMSBMarkerLastSigKey = &kYMSBMarkerLastSigKey;

@implementation YMSponsorCategoryDef

- (instancetype)initWithID:(NSString *)categoryID
                     title:(NSString *)title
                shortLabel:(NSString *)shortLabel
                   summary:(NSString *)summary
                  hexColor:(NSString *)hexColor
             defaultAction:(YMSponsorAction)defaultAction {
    if ((self = [super init])) {
        _categoryID = [categoryID copy];
        _title = [title copy];
        _shortLabel = [shortLabel copy];
        _summary = [summary copy];
        _hexColor = [hexColor copy];
        _defaultAction = defaultAction;
        _color = [YouMorpheSponsorBlock colorFromHex:hexColor];
    }
    return self;
}

@end

@implementation YMSponsorSegment

- (instancetype)initWithUUID:(NSString *)uuid
                    category:(NSString *)category
                  actionType:(NSString *)actionType
                   startTime:(double)startTime
                     endTime:(double)endTime {
    if ((self = [super init])) {
        _uuid = [uuid copy];
        _category = [category copy];
        _actionType = [actionType copy];
        _startTime = startTime;
        _endTime = endTime;
    }
    return self;
}

@end

#pragma mark - Safe Runtime Helpers

static id ym_sb_objMsg(id target, NSString *selName) {
    if (!target || !selName) return nil;
    SEL sel = NSSelectorFromString(selName);
    if (![target respondsToSelector:sel]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(target, sel);
}

static double ym_sb_doubleMsg(id target, NSArray<NSString *> *selNames) {
    if (!target) return 0.0;
    for (NSString *name in selNames) {
        SEL sel = NSSelectorFromString(name);
        if (![target respondsToSelector:sel]) continue;
        Method m = class_getInstanceMethod([target class], sel);
        if (!m) continue;
        const char *enc = method_getTypeEncoding(m);
        if (!enc || (enc[0] != 'd' && enc[0] != 'f')) continue;
        if (enc[0] == 'd') {
            return ((double (*)(id, SEL))objc_msgSend)(target, sel);
        }
        return (double)((float (*)(id, SEL))objc_msgSend)(target, sel);
    }
    return 0.0;
}

static void ym_sb_seekPlayer(id player, double targetTime) {
    if (!player || !isfinite(targetTime) || targetTime < 0.0) return;
    SEL sel = NSSelectorFromString(@"seekToTime:");
    if (![player respondsToSelector:sel]) return;
    Method m = class_getInstanceMethod([player class], sel);
    if (!m) return;
    const char *enc = method_getTypeEncoding(m);
    if (!enc || strcmp(enc, "v24@0:8d16") != 0) return;
    ((void (*)(id, SEL, double))objc_msgSend)(player, sel, targetTime);
}

static BOOL ym_sb_isWatchPlayer(UIViewController *player) {
    if (!player || ![player isKindOfClass:[UIViewController class]]) return NO;
    UIViewController *parent = player.parentViewController;
    while (parent) {
        NSString *clsName = NSStringFromClass([parent class]);
        if ([clsName containsString:@"ShortsPlayer"] ||
            [clsName containsString:@"Reel"] ||
            [clsName containsString:@"InlineMuted"]) {
            return NO;
        }
        parent = parent.parentViewController;
    }
    if (player.isViewLoaded) {
        UIView *sv = player.view.superview;
        for (int i = 0; sv && i < 4; i++) {
            NSString *sn = NSStringFromClass([sv class]);
            if ([sn containsString:@"InlineMuted"] || [sn containsString:@"ShortsPlayer"] || [sn containsString:@"Reel"]) {
                return NO;
            }
            sv = sv.superview;
        }
    }
    return YES;
}

static UIViewController *ym_sb_findPlayerVCFromView(UIView *view) {
    Class playerCls = NSClassFromString(@"YTPlayerViewController");
    if (!playerCls) return nil;
    UIResponder *r = view;
    int steps = 0;
    while (r && steps < 40) {
        if ([r isKindOfClass:playerCls]) {
            return (UIViewController *)r;
        }
        r = r.nextResponder;
        steps++;
    }
    return nil;
}

static UIView *ym_sb_findModularBarView(UIView *bar) {
    if (!bar) return nil;
    // Direct 21.51.1 getters verified from YouTube Mach-O binary
    id ctrl = ym_sb_objMsg(bar, @"modularPlayerBarController");
    if (ctrl) {
        id pv = ym_sb_objMsg(ctrl, @"playerBarView");
        if ([pv isKindOfClass:[UIView class]]) return (UIView *)pv;
    }
    id direct = ym_sb_objMsg(bar, @"modularPlayerBar");
    if ([direct isKindOfClass:[UIView class]]) return (UIView *)direct;
    if ([direct isKindOfClass:NSClassFromString(@"YTModularPlayerBarController")]) {
        id pv = ym_sb_objMsg(direct, @"playerBarView");
        if ([pv isKindOfClass:[UIView class]]) return (UIView *)pv;
    }
    // BFS fallback (handles deeper wrapping in 21.51+)
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:bar];
    NSUInteger visited = 0;
    while (queue.count > 0 && visited < 40) {
        UIView *v = queue.firstObject;
        [queue removeObjectAtIndex:0];
        visited++;
        NSString *cn = NSStringFromClass([v class]);
        if ([cn isEqualToString:@"YTModularPlayerBarView"] ||
            [cn isEqualToString:@"YTSegmentableInlinePlayerBarView"] ||
            [cn isEqualToString:@"YTInlinePlayerBarView"]) {
            return v;
        }
        [queue addObjectsFromArray:v.subviews];
    }
    return bar;
}

static double ym_sb_totalTimeFromBarOrPlayer(UIView *bar, UIView *target, UIViewController *player) {
    if (player) {
        double d = ym_sb_doubleMsg(player, @[@"currentVideoTotalMediaTime", @"currentVideoDuration", @"totalMediaTime"]);
        if (isfinite(d) && d > 0.5) return d;
    }
    double bd = ym_sb_doubleMsg(target, @[@"totalTime", @"duration"]);
    if (isfinite(bd) && bd > 0.5) return bd;
    bd = ym_sb_doubleMsg(bar, @[@"totalTime", @"duration"]);
    if (isfinite(bd) && bd > 0.5) return bd;
    @try {
        id model = [target valueForKey:@"_model"];
        id state = model ? [model valueForKey:@"playingState"] : nil;
        id totalObj = state ? [state valueForKey:@"totalTimeSec"] : nil;
        if ([totalObj respondsToSelector:@selector(doubleValue)]) {
            double d = [totalObj doubleValue];
            if (isfinite(d) && d > 0.5) return d;
        }
    } @catch (NSException *ex) {}
    return 0.0;
}

static NSString *ym_sb_sha256Prefix(NSString *videoID) {
    NSData *data = [videoID dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    return [NSString stringWithFormat:@"%02x%02x", digest[0], digest[1]];
}

#pragma mark - Banner View (Morphe-Style Floating Capsule)

@interface YMSponsorBannerView : UIView
@property (nonatomic, strong) UIView *colorDot;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *actionButton;
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, copy, nullable) void (^onAction)(void);
@property (nonatomic, copy, nullable) void (^onClose)(void);
@property (nonatomic, assign) BOOL isManualPrompt;
@property (nonatomic, copy, nullable) NSString *segmentKey;
@end

@implementation YMSponsorBannerView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.layer.cornerRadius = 18.0;
        self.layer.borderWidth = 0.75;
        self.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.20].CGColor;
        self.clipsToBounds = NO;
        self.layer.shadowColor = [UIColor blackColor].CGColor;
        self.layer.shadowOpacity = 0.35;
        self.layer.shadowOffset = CGSizeMake(0, 4);
        self.layer.shadowRadius = 10.0;

        UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark];
        UIVisualEffectView *bg = [[UIVisualEffectView alloc] initWithEffect:blur];
        bg.translatesAutoresizingMaskIntoConstraints = NO;
        bg.layer.cornerRadius = 18.0;
        bg.clipsToBounds = YES;
        bg.userInteractionEnabled = NO;
        [self addSubview:bg];

        UIStackView *stack = [[UIStackView alloc] init];
        stack.translatesAutoresizingMaskIntoConstraints = NO;
        stack.axis = UILayoutConstraintAxisHorizontal;
        stack.alignment = UIStackViewAlignmentCenter;
        stack.spacing = 8.0;
        [self addSubview:stack];

        _colorDot = [[UIView alloc] init];
        _colorDot.translatesAutoresizingMaskIntoConstraints = NO;
        _colorDot.layer.cornerRadius = 4.5;
        [stack addArrangedSubview:_colorDot];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
        _titleLabel.textColor = [UIColor whiteColor];
        _titleLabel.userInteractionEnabled = NO;
        [stack addArrangedSubview:_titleLabel];

        _actionButton = [UIButton buttonWithType:UIButtonTypeSystem];
        _actionButton.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightBold];
        [_actionButton setTitleColor:[UIColor blackColor] forState:UIControlStateNormal];
        _actionButton.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.92];
        _actionButton.layer.cornerRadius = 12.0;
        _actionButton.contentEdgeInsets = UIEdgeInsetsMake(4, 10, 4, 10);
        [_actionButton addTarget:self action:@selector(handleActionTap) forControlEvents:UIControlEventTouchUpInside];
        [stack addArrangedSubview:_actionButton];

        _closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_closeButton setTitle:@"✕" forState:UIControlStateNormal];
        _closeButton.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightBold];
        [_closeButton setTitleColor:[UIColor colorWithWhite:1.0 alpha:0.75] forState:UIControlStateNormal];
        _closeButton.contentEdgeInsets = UIEdgeInsetsMake(4, 6, 4, 4);
        [_closeButton addTarget:self action:@selector(handleCloseTap) forControlEvents:UIControlEventTouchUpInside];
        [stack addArrangedSubview:_closeButton];

        // Allow tapping anywhere on the pill in manual skip mode to skip immediately
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleBannerTap:)];
        tap.cancelsTouchesInView = NO;
        [self addGestureRecognizer:tap];

        [NSLayoutConstraint activateConstraints:@[
            [bg.topAnchor constraintEqualToAnchor:self.topAnchor],
            [bg.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [bg.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [bg.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],

            [_colorDot.widthAnchor constraintEqualToConstant:9.0],
            [_colorDot.heightAnchor constraintEqualToConstant:9.0],

            [stack.topAnchor constraintEqualToAnchor:self.topAnchor constant:7.0],
            [stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-7.0],
            [stack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:12.0],
            [stack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-10.0],
            [self.heightAnchor constraintGreaterThanOrEqualToConstant:36.0],
        ]];
    }
    return self;
}

- (void)handleActionTap {
    if (self.onAction) self.onAction();
}

- (void)handleCloseTap {
    if (self.onClose) self.onClose();
}

- (void)handleBannerTap:(UITapGestureRecognizer *)gr {
    if (!self.isManualPrompt) return;
    CGPoint pt = [gr locationInView:self.closeButton];
    if (CGRectContainsPoint(CGRectInset(self.closeButton.bounds, -8, -8), pt)) return;
    if (self.onAction) self.onAction();
}

@end

#pragma mark - SponsorBlock Engine

@interface YouMorpheSponsorBlock ()
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSCache<NSString *, NSArray<YMSponsorSegment *> *> *cache;
@property (nonatomic, strong) NSHashTable<UIView *> *trackedBars;

@property (nonatomic, weak, nullable) UIViewController *activePlayer;
@property (nonatomic, copy, nullable) NSString *activeVideoID;
@property (nonatomic, assign) double activeDuration;
@property (nonatomic, assign) double lastPlaybackTime;
@property (nonatomic, assign) int lastLayout;
@property (nonatomic, copy) NSArray<YMSponsorSegment *> *activeSegments;
@property (nonatomic, strong) NSMutableSet<NSString *> *skippedKeys;
@property (nonatomic, strong) NSMutableSet<NSString *> *undoneKeys;
@property (nonatomic, strong) NSMutableSet<NSString *> *dismissedManualKeys;
@property (nonatomic, assign) BOOL didShowFullLabel;

@property (nonatomic, strong, nullable) YMSponsorBannerView *bannerView;
@property (nonatomic, assign) NSUInteger bannerToken;
@property (nonatomic, copy, nullable) NSString *lastFetchStatus;
@property (nonatomic, copy, nullable) NSString *hookStatus;
@property (nonatomic, assign) NSUInteger timeTickCount;
@end

@implementation YouMorpheSponsorBlock

+ (instancetype)shared {
    static YouMorpheSponsorBlock *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[YouMorpheSponsorBlock alloc] init];
    });
    return instance;
}

- (instancetype)init {
    if ((self = [super init])) {
        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        cfg.timeoutIntervalForRequest = 10.0;
        cfg.timeoutIntervalForResource = 15.0;
        cfg.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        _session = [NSURLSession sessionWithConfiguration:cfg];

        _cache = [[NSCache alloc] init];
        _cache.countLimit = 128;
        _trackedBars = [NSHashTable weakObjectsHashTable];

        _activeSegments = @[];
        _skippedKeys = [NSMutableSet set];
        _undoneKeys = [NSMutableSet set];
        _dismissedManualKeys = [NSMutableSet set];
        _lastLayout = -1;
        _lastFetchStatus = @"idle";
        _hookStatus = @"pending";
        _timeTickCount = 0;
    }
    return self;
}

#pragma mark - Categories & Colors (Morphe Defaults)

+ (NSArray<YMSponsorCategoryDef *> *)allCategories {
    static NSArray<YMSponsorCategoryDef *> *cats = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cats = @[
            [[YMSponsorCategoryDef alloc] initWithID:@"sponsor"
                                               title:@"Sponsor"
                                          shortLabel:@"Sponsor"
                                             summary:@"Paid promotions, paid referrals, and direct ad reads."
                                            hexColor:@"#00D400"
                                       defaultAction:YMSponsorActionAutoSkip],
            [[YMSponsorCategoryDef alloc] initWithID:@"selfpromo"
                                               title:@"Unpaid / Self-Promotion"
                                          shortLabel:@"Self-Promo"
                                             summary:@"Unpaid plugs for merch, Patreon, Discord, or other channels."
                                            hexColor:@"#FFFF00"
                                       defaultAction:YMSponsorActionManual],
            [[YMSponsorCategoryDef alloc] initWithID:@"interaction"
                                               title:@"Interaction Reminder (Subscribe)"
                                          shortLabel:@"Interaction"
                                             summary:@"Short reminders to like, subscribe, or follow mid-video."
                                            hexColor:@"#CC00FF"
                                       defaultAction:YMSponsorActionManual],
            [[YMSponsorCategoryDef alloc] initWithID:@"intro"
                                               title:@"Intermission / Intro Animation"
                                          shortLabel:@"Intro"
                                             summary:@"Pauses, static intro graphics, or repeated opening sequences."
                                            hexColor:@"#00FFFF"
                                       defaultAction:YMSponsorActionManual],
            [[YMSponsorCategoryDef alloc] initWithID:@"outro"
                                               title:@"Endcards / Credits"
                                          shortLabel:@"Outro"
                                             summary:@"Credits, end screens, or closing music after the video ends."
                                            hexColor:@"#0202ED"
                                       defaultAction:YMSponsorActionManual],
            [[YMSponsorCategoryDef alloc] initWithID:@"preview"
                                               title:@"Preview / Recap / Hook"
                                          shortLabel:@"Preview"
                                             summary:@"Recaps of earlier episodes or quick previews of upcoming clips."
                                            hexColor:@"#008FD6"
                                       defaultAction:YMSponsorActionSeekbarOnly],
            [[YMSponsorCategoryDef alloc] initWithID:@"hook"
                                               title:@"Hook / Greetings"
                                          shortLabel:@"Hook"
                                             summary:@"Short opening hooks or greetings before the main topic begins."
                                            hexColor:@"#395699"
                                       defaultAction:YMSponsorActionSeekbarOnly],
            [[YMSponsorCategoryDef alloc] initWithID:@"music_offtopic"
                                               title:@"Music: Non-Music Section"
                                          shortLabel:@"Non-Music"
                                             summary:@"Skits, intros, or talking sections inside official music videos."
                                            hexColor:@"#FF9900"
                                       defaultAction:YMSponsorActionManual],
            [[YMSponsorCategoryDef alloc] initWithID:@"filler"
                                               title:@"Filler Tangent / Jokes"
                                          shortLabel:@"Filler"
                                             summary:@"Tangential side content added just for filler or jokes."
                                            hexColor:@"#7300FF"
                                       defaultAction:YMSponsorActionSeekbarOnly],
            [[YMSponsorCategoryDef alloc] initWithID:@"poi_highlight"
                                               title:@"Highlight"
                                          shortLabel:@"Highlight"
                                             summary:@"Marks the key moment of a video directly on the timeline."
                                            hexColor:@"#FF1684"
                                       defaultAction:YMSponsorActionSeekbarOnly],
        ];
    });
    return cats;
}

+ (nullable YMSponsorCategoryDef *)definitionForCategory:(NSString *)categoryID {
    for (YMSponsorCategoryDef *def in [self allCategories]) {
        if ([def.categoryID isEqualToString:categoryID]) return def;
    }
    return nil;
}

+ (NSString *)labelForAction:(YMSponsorAction)action {
    switch (action) {
        case YMSponsorActionAutoSkip:    return @"Auto-skip";
        case YMSponsorActionManual:      return @"Skip button";
        case YMSponsorActionSeekbarOnly: return @"Seekbar only";
        case YMSponsorActionDisabled:    return @"Disabled";
    }
    return @"Disabled";
}

+ (UIColor *)colorFromHex:(NSString *)hex {
    NSString *clean = [[hex ?: @"" stringByReplacingOccurrencesOfString:@"#" withString:@""] uppercaseString];
    if (clean.length != 6) return [UIColor systemGreenColor];
    unsigned int rgb = 0;
    [[NSScanner scannerWithString:clean] scanHexInt:&rgb];
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0
                           alpha:1.0];
}

- (NSArray<NSString *> *)enabledCategoryIDs {
    YouMorphePrefs *prefs = [YouMorphePrefs shared];
    NSMutableArray<NSString *> *ids = [NSMutableArray array];
    for (YMSponsorCategoryDef *def in [YouMorpheSponsorBlock allCategories]) {
        if ([prefs sponsorActionForCategory:def.categoryID] != YMSponsorActionDisabled) {
            [ids addObject:def.categoryID];
        }
    }
    return ids;
}

#pragma mark - Video Activation & Privacy-Preserving Fetch

- (NSString *)keyForSegment:(YMSponsorSegment *)seg {
    if (seg.uuid.length > 0) return seg.uuid;
    return [NSString stringWithFormat:@"%@|%.2f|%.2f", seg.category, seg.startTime, seg.endTime];
}

- (void)resetStateForNewVideo:(nullable NSString *)videoID player:(nullable UIViewController *)player {
    self.activePlayer = player;
    self.activeVideoID = videoID;
    self.activeSegments = @[];
    self.activeDuration = 0.0;
    self.lastPlaybackTime = 0.0;
    self.didShowFullLabel = NO;
    [self.skippedKeys removeAllObjects];
    [self.undoneKeys removeAllObjects];
    [self.dismissedManualKeys removeAllObjects];
    [self hideBannerAnimated:NO];
    [self refreshAllBars];
}

- (void)player:(UIViewController *)player didActivateVideoID:(nullable NSString *)videoID {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self player:player didActivateVideoID:videoID];
        });
        return;
    }

    if (!ym_sb_isWatchPlayer(player)) {
        return;
    }

    if (![[YouMorphePrefs shared] boolForKey:kYMSBEnabled] || videoID.length == 0) {
        [self resetStateForNewVideo:nil player:player];
        self.lastFetchStatus = [[YouMorphePrefs shared] boolForKey:kYMSBEnabled] ? @"no-video-id" : @"disabled";
        return;
    }

    // Avoid redundant reset/refetch when both loadWithPlayerTransition and didActivateVideo fire for the same ID
    if ([self.activeVideoID isEqualToString:videoID] && self.activePlayer == player) {
        return;
    }

    [self resetStateForNewVideo:videoID player:player];
    double dur = ym_sb_doubleMsg(player, @[@"currentVideoTotalMediaTime", @"currentVideoDuration", @"totalMediaTime"]);
    if (isfinite(dur) && dur > 0.0) {
        self.activeDuration = dur;
    }

    NSArray<NSString *> *categories = [self enabledCategoryIDs];
    if (categories.count == 0) {
        self.lastFetchStatus = @"no-categories";
        return;
    }

    [self fetchSegmentsForVideoID:videoID categories:categories];
}

- (void)fetchSegmentsForVideoID:(NSString *)videoID categories:(NSArray<NSString *> *)categories {
    NSString *cacheKey = [NSString stringWithFormat:@"%@|%@", videoID, [categories componentsJoinedByString:@","]];
    NSArray<YMSponsorSegment *> *cached = [self.cache objectForKey:cacheKey];
    if (cached) {
        if ([self.activeVideoID isEqualToString:videoID]) {
            self.activeSegments = cached;
            self.lastFetchStatus = [NSString stringWithFormat:@"cached:%lu", (unsigned long)cached.count];
            [self refreshAllBars];
        }
        return;
    }

    BOOL privateLookup = [[YouMorphePrefs shared] boolForKey:kYMSBPrivateLookup];
    NSString *base = @"https://sponsor.ajay.app/api/skipSegments";
    if (privateLookup) {
        base = [base stringByAppendingFormat:@"/%@", ym_sb_sha256Prefix(videoID)];
    }

    NSURLComponents *comp = [NSURLComponents componentsWithString:base];
    NSData *catJSONData = [NSJSONSerialization dataWithJSONObject:categories options:0 error:nil];
    NSString *catJSON = catJSONData ? [[NSString alloc] initWithData:catJSONData encoding:NSUTF8StringEncoding] : @"[]";

    NSMutableArray<NSURLQueryItem *> *items = [NSMutableArray arrayWithArray:@[
        [NSURLQueryItem queryItemWithName:@"categories" value:catJSON],
        [NSURLQueryItem queryItemWithName:@"actionTypes" value:@"[\"skip\",\"poi\",\"full\"]"],
    ]];
    if (!privateLookup) {
        [items insertObject:[NSURLQueryItem queryItemWithName:@"videoID" value:videoID] atIndex:0];
    }
    comp.queryItems = items;
    NSURL *url = comp.URL;
    if (!url) return;

    self.lastFetchStatus = [NSString stringWithFormat:@"fetching:%@", videoID];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"GET";
    [req setValue:@"application/json" forHTTPHeaderField:@"Accept"];

    __weak typeof(self) weakSelf = self;
    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSHTTPURLResponse *http = [resp isKindOfClass:[NSHTTPURLResponse class]] ? (NSHTTPURLResponse *)resp : nil;
        NSMutableArray<YMSponsorSegment *> *parsed = [NSMutableArray array];
        BOOL cacheable = NO;

        if (!err && http.statusCode == 404) {
            cacheable = YES;
        } else if (!err && http.statusCode == 200 && data.length > 0 && data.length <= 1024 * 1024) {
            cacheable = YES;
            id root = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            NSArray *rawSegs = nil;
            if (!privateLookup && [root isKindOfClass:[NSArray class]]) {
                rawSegs = root;
            } else if (privateLookup && [root isKindOfClass:[NSArray class]]) {
                for (id entry in (NSArray *)root) {
                    if ([entry isKindOfClass:[NSDictionary class]] &&
                        [entry[@"videoID"] isEqual:videoID] &&
                        [entry[@"segments"] isKindOfClass:[NSArray class]]) {
                        rawSegs = entry[@"segments"];
                        break;
                    }
                }
            }
            NSSet<NSString *> *allowedCats = [NSSet setWithArray:categories];
            for (id item in rawSegs) {
                if (![item isKindOfClass:[NSDictionary class]]) continue;
                NSString *cat = item[@"category"];
                NSString *act = [item[@"actionType"] isKindOfClass:[NSString class]] ? item[@"actionType"] : @"skip";
                NSArray *bounds = item[@"segment"];
                if (![cat isKindOfClass:[NSString class]] || ![allowedCats containsObject:cat]) continue;
                if (![@[@"skip", @"poi", @"full"] containsObject:act]) continue;
                if (![bounds isKindOfClass:[NSArray class]] || bounds.count != 2) continue;
                if (![bounds[0] isKindOfClass:[NSNumber class]] || ![bounds[1] isKindOfClass:[NSNumber class]]) continue;

                double start = [bounds[0] doubleValue];
                double end = [bounds[1] doubleValue];
                BOOL isFull = [act isEqualToString:@"full"];
                BOOL isPOI = [act isEqualToString:@"poi"];
                if (!isfinite(start) || !isfinite(end) || start < 0.0) continue;
                if (!isFull && !isPOI && end <= start) continue;
                if (isFull) { start = 0.0; end = 0.0; }
                if (isPOI) { end = start; }

                NSString *uuid = [item[@"UUID"] isKindOfClass:[NSString class]] ? item[@"UUID"] : @"";
                [parsed addObject:[[YMSponsorSegment alloc] initWithUUID:uuid
                                                                category:cat
                                                              actionType:act
                                                               startTime:start
                                                                 endTime:end]];
            }
            [parsed sortUsingComparator:^NSComparisonResult(YMSponsorSegment *a, YMSponsorSegment *b) {
                if (a.startTime < b.startTime) return NSOrderedAscending;
                if (a.startTime > b.startTime) return NSOrderedDescending;
                return NSOrderedSame;
            }];
        }

        NSArray<YMSponsorSegment *> *finalSegs = [parsed copy];
        if (cacheable) {
            [weakSelf.cache setObject:finalSegs forKey:cacheKey];
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || ![strongSelf.activeVideoID isEqualToString:videoID]) return;
            strongSelf.activeSegments = finalSegs;
            strongSelf.lastFetchStatus = err
                ? [NSString stringWithFormat:@"err:%ld", (long)err.code]
                : [NSString stringWithFormat:@"http:%ld segs:%lu", (long)http.statusCode, (unsigned long)finalSegs.count];
            [strongSelf refreshAllBars];
            [strongSelf maybeShowFullVideoNotice];
        });
    }];
    [task resume];
}

#pragma mark - Playback Time Evaluation

- (void)player:(UIViewController *)player didChangeLayout:(int)layout {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self player:player didChangeLayout:layout];
        });
        return;
    }
    self.lastLayout = layout;
    if (layout == 0) {
        [self hideBannerAnimated:NO];
    } else if (layout == 1) {
        [self hideBannerAnimated:NO];
        [self refreshAllBars];
    } else if (self.bannerView && self.bannerView.superview) {
        [self positionBanner:self.bannerView inPlayer:player];
    }
}

- (void)maybeShowFullVideoNotice {
    if (self.didShowFullLabel || ![[YouMorphePrefs shared] boolForKey:kYMSBShowSkipToast]) return;
    if (self.lastLayout == 0 || self.lastLayout == 1) return;
    for (YMSponsorSegment *seg in self.activeSegments) {
        if (![seg.actionType isEqualToString:@"full"]) continue;
        YMSponsorCategoryDef *def = [YouMorpheSponsorBlock definitionForCategory:seg.category];
        if (!def) continue;
        self.didShowFullLabel = YES;
        [self showToastWithText:[NSString stringWithFormat:@"Whole video: %@", def.shortLabel]
                          color:def.color
                    actionTitle:nil
                       duration:[[YouMorphePrefs shared] doubleForKey:kYMSBToastDuration]
                       onAction:nil];
        return;
    }
}

- (void)player:(UIViewController *)player didUpdateTime:(double)time duration:(double)duration {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self player:player didUpdateTime:time duration:duration];
        });
        return;
    }
    if (![[YouMorphePrefs shared] boolForKey:kYMSBEnabled]) return;
    if (!ym_sb_isWatchPlayer(player)) return;
    if (!isfinite(time) || time < 0.0) return;

    // Fallback: pick up videoID if didActivateVideo fired before our hook or wasn't matched
    id vidObj = ym_sb_objMsg(player, @"contentVideoID");
    NSString *vid = [vidObj isKindOfClass:[NSString class]] ? vidObj : nil;
    if (vid.length > 0 && ![vid isEqualToString:self.activeVideoID]) {
        [self player:player didActivateVideoID:vid];
    }

    self.activePlayer = player;
    self.lastPlaybackTime = time;
    self.timeTickCount++;

    if (isfinite(duration) && duration > 1.0 && fabs(duration - self.activeDuration) > 0.5) {
        self.activeDuration = duration;
        [self refreshAllBars];
    } else if (self.activeDuration <= 0.5) {
        double fallbackDur = ym_sb_doubleMsg(player, @[@"currentVideoTotalMediaTime", @"currentVideoDuration", @"totalMediaTime"]);
        if (isfinite(fallbackDur) && fallbackDur > 1.0) {
            self.activeDuration = fallbackDur;
            [self refreshAllBars];
        }
    }

    if (self.activeSegments.count == 0) return;

    YouMorphePrefs *prefs = [YouMorphePrefs shared];
    double minDur = [prefs doubleForKey:kYMSBMinDuration];

    YMSponsorSegment *manualPromptSeg = nil;
    NSString *manualPromptKey = nil;

    for (YMSponsorSegment *seg in self.activeSegments) {
        if (![seg.actionType isEqualToString:@"skip"]) continue;
        double segLen = seg.endTime - seg.startTime;
        if (segLen < minDur) continue;

        YMSponsorAction action = [prefs sponsorActionForCategory:seg.category];
        if (action == YMSponsorActionDisabled || action == YMSponsorActionSeekbarOnly) continue;

        NSString *key = [self keyForSegment:seg];

        // If the user scrubbed clearly back before a previously auto-skipped segment, re-arm it
        // (unless the user explicitly tapped Undo on that segment).
        if (time < seg.startTime - 1.5 && ![self.undoneKeys containsObject:key]) {
            [self.skippedKeys removeObject:key];
            [self.dismissedManualKeys removeObject:key];
        }

        BOOL inside = (time >= seg.startTime && time < seg.endTime - 0.35);
        if (!inside) continue;

        if (action == YMSponsorActionAutoSkip) {
            if ([self.skippedKeys containsObject:key] || [self.undoneKeys containsObject:key]) {
                continue;
            }
            [self.skippedKeys addObject:key];
            double preSkipTime = time;
            double target = seg.endTime;
            if (self.activeDuration > 0.0 && target >= self.activeDuration - 0.25) {
                target = MAX(0.0, self.activeDuration - 0.2);
            }
            ym_sb_seekPlayer(player, target);
            YMSponsorCategoryDef *def = [YouMorpheSponsorBlock definitionForCategory:seg.category];
            if ([prefs boolForKey:kYMSBShowSkipToast] && self.lastLayout != 0 && self.lastLayout != 1) {
                __weak typeof(self) weakSelf = self;
                __weak UIViewController *weakPlayer = player;
                [self showToastWithText:[NSString stringWithFormat:@"Skipped %@", def.shortLabel ?: @"segment"]
                                  color:def.color ?: [UIColor systemGreenColor]
                            actionTitle:@"Undo"
                               duration:[prefs doubleForKey:kYMSBToastDuration]
                               onAction:^{
                    __strong typeof(weakSelf) strongSelf = weakSelf;
                    UIViewController *strongPlayer = weakPlayer;
                    if (!strongSelf || !strongPlayer) return;
                    [strongSelf.undoneKeys addObject:key];
                    ym_sb_seekPlayer(strongPlayer, MAX(0.0, preSkipTime));
                    [strongSelf hideBannerAnimated:YES];
                }];
            }
            return;
        }

        if (action == YMSponsorActionManual &&
            ![self.dismissedManualKeys containsObject:key] &&
            ![self.skippedKeys containsObject:key]) {
            manualPromptSeg = seg;
            manualPromptKey = key;
            break;
        }
    }

    // Update or hide manual Skip button
    if (manualPromptSeg && self.lastLayout != 0 && self.lastLayout != 1) {
        if (!self.bannerView || !self.bannerView.isManualPrompt || ![self.bannerView.segmentKey isEqualToString:manualPromptKey]) {
            YMSponsorCategoryDef *def = [YouMorpheSponsorBlock definitionForCategory:manualPromptSeg.category];
            double target = manualPromptSeg.endTime;
            if (self.activeDuration > 0.0 && target >= self.activeDuration - 0.25) {
                target = MAX(0.0, self.activeDuration - 0.2);
            }
            double preSkipTime = time;
            __weak typeof(self) weakSelf = self;
            __weak UIViewController *weakPlayer = player;
            [self showManualSkipForKey:manualPromptKey
                                 title:[NSString stringWithFormat:@"Skip %@", def.shortLabel ?: @"segment"]
                                 color:def.color ?: [UIColor systemGreenColor]
                              onSkip:^{
                __strong typeof(weakSelf) strongSelf = weakSelf;
                UIViewController *strongPlayer = weakPlayer;
                if (!strongSelf || !strongPlayer) return;
                [strongSelf.skippedKeys addObject:manualPromptKey];
                ym_sb_seekPlayer(strongPlayer, target);
                if ([prefs boolForKey:kYMSBShowSkipToast]) {
                    [strongSelf showToastWithText:[NSString stringWithFormat:@"Skipped %@", def.shortLabel ?: @"segment"]
                                            color:def.color ?: [UIColor systemGreenColor]
                                      actionTitle:@"Undo"
                                         duration:[prefs doubleForKey:kYMSBToastDuration]
                                         onAction:^{
                        [strongSelf.undoneKeys addObject:manualPromptKey];
                        ym_sb_seekPlayer(strongPlayer, MAX(0.0, preSkipTime));
                        [strongSelf hideBannerAnimated:YES];
                    }];
                } else {
                    [strongSelf hideBannerAnimated:YES];
                }
            } onDismiss:^{
                [weakSelf.dismissedManualKeys addObject:manualPromptKey];
                [weakSelf hideBannerAnimated:YES];
            }];
        }
    } else if (self.bannerView && self.bannerView.isManualPrompt) {
        [self hideBannerAnimated:YES];
    }
}

#pragma mark - Floating Morphe-Style Banner UI

- (void)positionBanner:(YMSponsorBannerView *)banner inPlayer:(UIViewController *)player {
    if (!banner || !player || !player.isViewLoaded) return;
    UIView *host = player.view;
    if (banner.superview != host) {
        [banner removeFromSuperview];
        [host addSubview:banner];
        CGFloat bottomOffset = (self.lastLayout == 3) ? -72.0 : -52.0;
        [NSLayoutConstraint activateConstraints:@[
            [banner.trailingAnchor constraintEqualToAnchor:host.safeAreaLayoutGuide.trailingAnchor constant:-16.0],
            [banner.bottomAnchor constraintEqualToAnchor:host.safeAreaLayoutGuide.bottomAnchor constant:bottomOffset],
            [banner.leadingAnchor constraintGreaterThanOrEqualToAnchor:host.safeAreaLayoutGuide.leadingAnchor constant:16.0],
        ]];
    } else {
        for (NSLayoutConstraint *c in host.constraints) {
            if ((c.firstItem == banner && c.firstAttribute == NSLayoutAttributeBottom) ||
                (c.secondItem == banner && c.secondAttribute == NSLayoutAttributeBottom)) {
                c.constant = (self.lastLayout == 3) ? -72.0 : -52.0;
            }
        }
    }
    [host bringSubviewToFront:banner];
}

- (void)showManualSkipForKey:(NSString *)segKey
                       title:(NSString *)title
                       color:(UIColor *)color
                      onSkip:(void (^)(void))onSkip
                   onDismiss:(void (^)(void))onDismiss {
    UIViewController *player = self.activePlayer;
    if (!player || !player.isViewLoaded) return;

    self.bannerToken++;
    [self hideBannerAnimated:NO];

    YMSponsorBannerView *banner = [[YMSponsorBannerView alloc] initWithFrame:CGRectZero];
    banner.translatesAutoresizingMaskIntoConstraints = NO;
    banner.colorDot.backgroundColor = color;
    banner.titleLabel.text = title;
    [banner.actionButton setTitle:@"Skip" forState:UIControlStateNormal];
    banner.isManualPrompt = YES;
    banner.segmentKey = segKey;
    banner.onAction = onSkip;
    banner.onClose = onDismiss;
    banner.alpha = 0.0;
    banner.transform = CGAffineTransformMakeTranslation(0, 8);

    self.bannerView = banner;
    [self positionBanner:banner inPlayer:player];

    [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
        banner.alpha = 1.0;
        banner.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)showToastWithText:(NSString *)text
                    color:(UIColor *)color
              actionTitle:(nullable NSString *)actionTitle
                 duration:(double)duration
                 onAction:(nullable void (^)(void))onAction {
    UIViewController *player = self.activePlayer;
    if (!player || !player.isViewLoaded) return;

    self.bannerToken++;
    NSUInteger token = self.bannerToken;
    [self hideBannerAnimated:NO];

    YMSponsorBannerView *banner = [[YMSponsorBannerView alloc] initWithFrame:CGRectZero];
    banner.translatesAutoresizingMaskIntoConstraints = NO;
    banner.colorDot.backgroundColor = color;
    banner.titleLabel.text = text;
    banner.isManualPrompt = NO;

    if (actionTitle.length > 0 && onAction) {
        [banner.actionButton setTitle:actionTitle forState:UIControlStateNormal];
        banner.actionButton.hidden = NO;
        banner.onAction = onAction;
    } else {
        banner.actionButton.hidden = YES;
    }
    __weak typeof(self) weakSelf = self;
    banner.onClose = ^{
        [weakSelf hideBannerAnimated:YES];
    };

    banner.alpha = 0.0;
    banner.transform = CGAffineTransformMakeTranslation(0, 8);
    self.bannerView = banner;
    [self positionBanner:banner inPlayer:player];

    [UIView animateWithDuration:0.20 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
        banner.alpha = 1.0;
        banner.transform = CGAffineTransformIdentity;
    } completion:nil];

    double delay = MAX(1.5, duration);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.bannerToken != token) return;
        [strongSelf hideBannerAnimated:YES];
    });
}

- (void)hideBannerAnimated:(BOOL)animated {
    YMSponsorBannerView *banner = self.bannerView;
    if (!banner) return;
    self.bannerView = nil;
    if (!animated) {
        [banner removeFromSuperview];
        return;
    }
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseIn animations:^{
        banner.alpha = 0.0;
        banner.transform = CGAffineTransformMakeTranslation(0, 6);
    } completion:^(BOOL finished) {
        [banner removeFromSuperview];
    }];
}

#pragma mark - Timeline / Seekbar Colored Markers (YT 21.51.1 Safe CALayer Renderer)

static BOOL ym_sb_detectTrackGeometry(UIView *target, CGFloat *outThickness, CGFloat *outOffsetY) {
    CGFloat width = CGRectGetWidth(target.bounds);
    if (width <= 20.0) return NO;

    // 1) Prefer YouTube 21.51.1's exact bar track decoration views (same as iSponsorBlock #136)
    Class rectCls = NSClassFromString(@"YTPlayerBarRectangleDecorationView");
    Class progCls = NSClassFromString(@"YTPlayerBarProgressDecorationView");
    for (UIView *sub in target.subviews) {
        if ((rectCls && [sub isKindOfClass:rectCls]) || (progCls && [sub isKindOfClass:progCls])) {
            CGRect f = sub.frame;
            if (CGRectGetWidth(f) >= width * 0.25 && CGRectGetHeight(f) >= 1.0 && CGRectGetHeight(f) <= 12.0) {
                *outThickness = MAX(3.0, MIN(CGRectGetHeight(f), 6.0));
                *outOffsetY = CGRectGetMinY(f) + (CGRectGetHeight(f) - *outThickness) * 0.5;
                return YES;
            }
        }
    }

    // 2) Fallback BFS for wide thin bar view inside target
    CGFloat bestWidth = 0.0;
    CGFloat bestHeight = 0.0;
    CGFloat bestY = 0.0;
    BOOL found = NO;

    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:target];
    NSUInteger visited = 0;
    while (queue.count > 0 && visited < 60) {
        UIView *node = queue.firstObject;
        [queue removeObjectAtIndex:0];
        visited++;

        if (node != target && !node.hidden && node.alpha > 0.05) {
            CGRect f = [node convertRect:node.bounds toView:target];
            CGFloat nw = CGRectGetWidth(f);
            CGFloat nh = CGRectGetHeight(f);
            if (nw >= width * 0.55 && nh > 0.5 && nh <= 16.0) {
                BOOL better = !found;
                if (!better && nw > bestWidth + 2.0) {
                    better = YES;
                } else if (!better && nw >= bestWidth - 2.0) {
                    if (CGRectGetMinY(f) > bestY + 0.5) {
                        better = YES;
                    } else if (fabs(CGRectGetMinY(f) - bestY) <= 0.5 && nh > bestHeight) {
                        better = YES;
                    }
                }
                if (better) {
                    bestWidth = nw;
                    bestHeight = nh;
                    bestY = CGRectGetMinY(f);
                    found = YES;
                }
            }
        }
        [queue addObjectsFromArray:node.subviews];
    }

    if (!found) return NO;
    *outThickness = MAX(3.0, MIN(bestHeight, 6.0));
    *outOffsetY = bestY + (bestHeight - *outThickness) * 0.5;
    return YES;
}

- (void)registerAndLayoutBar:(UIView *)bar fullHeight:(BOOL)fullHeight {
    if (!bar) return;
    [self.trackedBars addObject:bar];

    UIView *target = fullHeight ? bar : ym_sb_findModularBarView(bar);

    CALayer *container = objc_getAssociatedObject(bar, kYMSBMarkerContainerKey);
    if (!container) {
        container = [CALayer layer];
        container.name = @"YouMorpheSponsorMarkers";
        container.zPosition = 50.0;
        objc_setAssociatedObject(bar, kYMSBMarkerContainerKey, container, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    if (container.superlayer != target.layer) {
        [container removeFromSuperlayer];
        [target.layer addSublayer:container];
        objc_setAssociatedObject(bar, kYMSBMarkerLastSigKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
    }

    YouMorphePrefs *prefs = [YouMorphePrefs shared];
    BOOL enabled = [prefs boolForKey:kYMSBEnabled];

    // If we have a bar but haven't discovered the active player/video yet, resolve from responder chain
    if (!self.activePlayer && !fullHeight) {
        UIViewController *owner = ym_sb_findPlayerVCFromView(bar);
        if (owner && ym_sb_isWatchPlayer(owner)) {
            self.activePlayer = owner;
            id vidObj = ym_sb_objMsg(owner, @"currentVideoID") ?: ym_sb_objMsg(owner, @"contentVideoID");
            if ([vidObj isKindOfClass:[NSString class]] && [vidObj length] > 0 && !self.activeVideoID) {
                [self player:owner didActivateVideoID:(NSString *)vidObj];
            }
        }
    }

    double duration = self.activeDuration;
    if (duration <= 0.5) {
        duration = ym_sb_totalTimeFromBarOrPlayer(bar, target, self.activePlayer);
        if (duration > 0.5) {
            self.activeDuration = duration;
        }
    }
    CGFloat width = CGRectGetWidth(target.bounds);
    CGFloat height = CGRectGetHeight(target.bounds);

    if (!enabled || duration <= 0.5 || width <= 10.0 || height <= 0.5 || self.activeSegments.count == 0) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        container.hidden = YES;
        container.sublayers = nil;
        [CATransaction commit];
        objc_setAssociatedObject(bar, kYMSBMarkerLastSigKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
        return;
    }

    CGFloat trackH = fullHeight ? MAX(height, 2.0) : 3.0;
    CGFloat trackY = fullHeight ? 0.0 : MAX(0.0, (height - trackH) * 0.5);
    if (!fullHeight) {
        CGFloat detectedH = 0.0, detectedY = 0.0;
        if (ym_sb_detectTrackGeometry(target, &detectedH, &detectedY)) {
            trackH = detectedH;
            trackY = detectedY;
        }
    }

    // Filter to drawable segments based on user's per-category setting
    double minDur = [prefs doubleForKey:kYMSBMinDuration];
    NSMutableArray<YMSponsorSegment *> *drawable = [NSMutableArray array];
    for (YMSponsorSegment *seg in self.activeSegments) {
        if ([seg.actionType isEqualToString:@"full"]) continue;
        if ([prefs sponsorActionForCategory:seg.category] == YMSponsorActionDisabled) continue;
        BOOL isPOI = [seg.actionType isEqualToString:@"poi"];
        if (!isPOI && (seg.endTime - seg.startTime) < minDur) continue;
        [drawable addObject:seg];
    }

    if (drawable.count == 0) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        container.hidden = YES;
        container.sublayers = nil;
        [CATransaction commit];
        objc_setAssociatedObject(bar, kYMSBMarkerLastSigKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
        return;
    }

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    container.hidden = NO;
    container.frame = target.bounds;

    // Rebuild sublayers only when segment list or count changed
    NSString *sig = [NSString stringWithFormat:@"%@|%lu", self.activeVideoID ?: @"", (unsigned long)drawable.count];
    NSString *prevSig = objc_getAssociatedObject(bar, kYMSBMarkerLastSigKey);
    if (![sig isEqualToString:prevSig] || container.sublayers.count != drawable.count) {
        NSMutableArray<CALayer *> *layers = [NSMutableArray arrayWithCapacity:drawable.count];
        for (YMSponsorSegment *seg in drawable) {
            YMSponsorCategoryDef *def = [YouMorpheSponsorBlock definitionForCategory:seg.category];
            CALayer *m = [CALayer layer];
            m.backgroundColor = (def.color ?: [UIColor systemGreenColor]).CGColor;
            m.opacity = 0.90;
            m.cornerRadius = [seg.actionType isEqualToString:@"poi"] ? 2.0 : 0.0;
            [layers addObject:m];
        }
        container.sublayers = layers;
        objc_setAssociatedObject(bar, kYMSBMarkerLastSigKey, sig, OBJC_ASSOCIATION_COPY_NONATOMIC);
    }

    for (NSUInteger i = 0; i < drawable.count; i++) {
        YMSponsorSegment *seg = drawable[i];
        CALayer *m = container.sublayers[i];
        BOOL isPOI = [seg.actionType isEqualToString:@"poi"];
        if (isPOI) {
            CGFloat cx = (CGFloat)(MAX(0.0, MIN(seg.startTime, duration)) / duration) * width;
            CGFloat pw = fullHeight ? 3.0 : 4.0;
            CGFloat ph = fullHeight ? MAX(height, 2.0) : (trackH + 4.0);
            CGFloat py = fullHeight ? 0.0 : MAX(0.0, trackY - 2.0);
            m.frame = CGRectMake(MAX(0.0, MIN(width - pw, cx - pw * 0.5)), py, pw, ph);
        } else {
            double s = MAX(0.0, MIN(seg.startTime, duration));
            double e = MAX(s, MIN(seg.endTime, duration));
            if (e <= s) {
                m.hidden = YES;
                continue;
            }
            m.hidden = NO;
            CGFloat x = (CGFloat)(s / duration) * width;
            CGFloat w = MAX(1.5, (CGFloat)((e - s) / duration) * width);
            m.frame = CGRectMake(x, trackY, MIN(w, MAX(0.0, width - x)), trackH);
        }
    }
    [CATransaction commit];
}

- (void)refreshAllBars {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self refreshAllBars];
        });
        return;
    }
    for (UIView *bar in self.trackedBars.allObjects) {
        BOOL fullH = [NSStringFromClass([bar class]) isEqualToString:@"YTWatchFloatingMiniplayerProgressBarView"];
        [self registerAndLayoutBar:bar fullHeight:fullH];
    }
}

- (void)setHookStatus:(NSString *)status {
    _hookStatus = [status copy];
}

- (NSString *)diagnosticsLine {
    return [NSString stringWithFormat:@"SB: vid=%@ t=%.1f/%.0fs ticks=%lu segs=%lu bars=%lu (%@) hooks=[%@]",
            self.activeVideoID ?: @"none",
            self.lastPlaybackTime,
            self.activeDuration,
            (unsigned long)self.timeTickCount,
            (unsigned long)self.activeSegments.count,
            (unsigned long)self.trackedBars.count,
            self.lastFetchStatus ?: @"idle",
            self.hookStatus ?: @"none"];
}

@end
