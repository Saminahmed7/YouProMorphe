#import "YouMorphePrefs.h"
#import "YouMorpheSponsorBlock.h"
#import <objc/runtime.h>
#import <mach-o/dyld.h>
#import <UIKit/UIKit.h>

NSString * const kYMPrefsSuiteDomain = @"com.youmorphe.tweak";

// Player
NSString * const kYMPreventAutoFullscreen       = @"player.preventAutoFullscreen";
NSString * const kYMAutoFullscreenGuardSeconds  = @"player.autoFullscreenGuardSeconds";
NSString * const kYMPortraitFullscreen          = @"player.portraitFullscreen";
NSString * const kYMForceLandscapeRight         = @"player.forceLandscapeRight";
NSString * const kYMDisableDoubleTapSeek        = @"player.disableDoubleTapSeek";
NSString * const kYMDisableTwoFingerChapterSeek = @"player.disableTwoFingerChapterSeek";
NSString * const kYMHideEndscreenCards          = @"player.hideEndscreenCards";
NSString * const kYMHideFullscreenActions       = @"player.hideFullscreenActions";
NSString * const kYMHideRelatedOnFinish         = @"player.hideRelatedOnFinish";
NSString * const kYMHidePaidPromotionCards      = @"player.hidePaidPromotionCards";
NSString * const kYMPersistentProgressBar       = @"player.persistentProgressBar";

// Video & Playback
NSString * const kYMDisableAutoplay             = @"video.disableAutoplay";
NSString * const kYMDefaultPlaybackSpeed        = @"video.defaultPlaybackSpeed";
NSString * const kYMDisableAutoCaptions         = @"video.disableAutoCaptions";
NSString * const kYMHideAutoplaySwitch          = @"video.hideAutoplaySwitch";
NSString * const kYMHideSubtitlesButton         = @"video.hideSubtitlesButton";
NSString * const kYMHideChannelWatermark        = @"video.hideChannelWatermark";
NSString * const kYMClassicPerVideoQuality      = @"video.classicPerVideoQuality";
NSString * const kYMFixChannelTabTouches        = @"layout.fixChannelTabTouches";
NSString * const kYMDisableLiquidGlass          = @"layout.disableLiquidGlass";
NSString * const kYMHidePlayables               = @"layout.hidePlayables";

// Shorts
NSString * const kYMHideShortsTab               = @"shorts.hideTab";
NSString * const kYMHideShortsInFeed            = @"shorts.hideInFeed";
NSString * const kYMOpenShortsAsRegularVideo    = @"shorts.openAsRegular";

// Feed & Layout
NSString * const kYMHideCreateTab               = @"layout.hideCreateTab";
NSString * const kYMHideCastButton              = @"layout.hideCastButton";
NSString * const kYMHideNotificationsButton     = @"layout.hideNotificationsButton";
NSString * const kYMHideSearchButton            = @"layout.hideSearchButton";
NSString * const kYMHideVoiceSearchButton       = @"layout.hideVoiceSearchButton";
NSString * const kYMHideHUDMessages             = @"layout.hideHUDMessages";

// A/B Control
NSString * const kYMHideRawABSection            = @"ab.hideRawSection";
NSString * const kYMCuratedFlagsKey             = @"ab.curatedOverrides";
NSString * const kYMCustomFlagsKey              = @"ab.customOverrides";

// SponsorBlock
NSString * const kYMSBEnabled                   = @"sb.enabled";
NSString * const kYMSBPrivateLookup             = @"sb.privateLookup";
NSString * const kYMSBShowSkipToast             = @"sb.showSkipToast";
NSString * const kYMSBMinDuration               = @"sb.minDuration";
NSString * const kYMSBToastDuration             = @"sb.toastDuration";
NSString * const kYMSBBehaviorsKey              = @"sb.behaviors";

// Diagnostics
NSString * const kYMLogFullscreenCalls          = @"diagnostics.logFullscreenCalls";

static NSString * const kYMDefaultsKeyPrefix = @"YM_";
static const NSUInteger kYMMaxFullscreenLogs = 80;

@implementation YMCuratedFlag

- (instancetype)initWithClassName:(NSString *)className
                     selectorName:(NSString *)selectorName
                            title:(NSString *)title
                          summary:(NSString *)summary
                         category:(NSString *)category
                  requiresRestart:(BOOL)requiresRestart {
    if ((self = [super init])) {
        _classNameStr = [className copy];
        _selectorName = [selectorName copy];
        _fullKey = [[NSString stringWithFormat:@"%@.%@", className, selectorName] copy];
        _title = [title copy];
        _summary = [summary copy];
        _category = [category copy];
        _requiresRestart = requiresRestart;
    }
    return self;
}

@end

@interface YouMorphePrefs ()
@property (nonatomic, strong) NSUserDefaults *defaults;
@property (nonatomic, strong) NSDictionary<NSString *, id> *registeredDefaults;
@property (nonatomic, strong) NSArray<YMCuratedFlag *> *cachedCuratedFlags;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *runtimeFlagDefaults;
@property (nonatomic, strong) NSMutableArray<NSString *> *logBuffer;
@property (nonatomic, strong) NSLock *lock;
@end

@implementation YouMorphePrefs

+ (instancetype)shared {
    static YouMorphePrefs *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[YouMorphePrefs alloc] init];
    });
    return instance;
}

- (instancetype)init {
    if ((self = [super init])) {
        _defaults = [NSUserDefaults standardUserDefaults];
        _lock = [[NSLock alloc] init];
        _runtimeFlagDefaults = [NSMutableDictionary dictionary];
        _logBuffer = [NSMutableArray array];

        _registeredDefaults = @{
            // Player — auto-fullscreen prevention ON by default per user issue
            kYMPreventAutoFullscreen: @YES,
            kYMAutoFullscreenGuardSeconds: @2.5,
            kYMPortraitFullscreen: @NO,
            kYMForceLandscapeRight: @NO,
            kYMDisableDoubleTapSeek: @NO,
            kYMDisableTwoFingerChapterSeek: @NO,
            kYMHideEndscreenCards: @NO,
            kYMHideFullscreenActions: @NO,
            kYMHideRelatedOnFinish: @NO,
            kYMHidePaidPromotionCards: @NO,
            kYMPersistentProgressBar: @NO,

            // Video & Playback
            kYMDisableAutoplay: @NO,
            kYMDefaultPlaybackSpeed: @0.0, // 0 = App default (do not override)
            kYMDisableAutoCaptions: @NO,
            kYMHideAutoplaySwitch: @NO,
            kYMHideSubtitlesButton: @NO,
            kYMHideChannelWatermark: @NO,
            kYMClassicPerVideoQuality: @YES,

            // Shorts
            kYMHideShortsTab: @NO,
            kYMHideShortsInFeed: @NO,
            kYMOpenShortsAsRegularVideo: @NO,

            // Feed & Layout
            kYMFixChannelTabTouches: @YES,
            kYMDisableLiquidGlass: @YES,
            kYMHidePlayables: @YES,
            kYMHideCreateTab: @NO,
            kYMHideCastButton: @NO,
            kYMHideNotificationsButton: @NO,
            kYMHideSearchButton: @NO,
            kYMHideVoiceSearchButton: @NO,
            kYMHideHUDMessages: @NO,

            // SponsorBlock (Morphe defaults)
            kYMSBEnabled: @YES,
            kYMSBPrivateLookup: @YES,
            kYMSBShowSkipToast: @YES,
            kYMSBMinDuration: @1.0,
            kYMSBToastDuration: @4.0,

            // A/B Control — hide raw cryptic YTABConfig menu by default
            kYMHideRawABSection: @YES,

            // Diagnostics
            kYMLogFullscreenCalls: @NO,
        };

        _cachedCuratedFlags = @[
            // Verified [OK] in YouTube 21.51.1 on iPadOS 27.2.1
            [[YMCuratedFlag alloc] initWithClassName:@"YTColdConfig"
                                        selectorName:@"removeNextPaddleForSingletonVideos"
                                               title:@"Hide Next Button on Single Videos"
                                             summary:@"Hides the disabled Next button when you are not in a playlist."
                                            category:@"Player Controls"
                                     requiresRestart:YES],
            [[YMCuratedFlag alloc] initWithClassName:@"YTColdConfig"
                                        selectorName:@"removePreviousPaddleForSingletonVideos"
                                               title:@"Hide Previous Button on Single Videos"
                                             summary:@"Hides the disabled Previous button when you are not in a playlist."
                                            category:@"Player Controls"
                                     requiresRestart:YES],
            [[YMCuratedFlag alloc] initWithClassName:@"YTColdConfig"
                                        selectorName:@"replaceNextPaddleWithFastForwardButtonForSingletonVods"
                                               title:@"Replace Next with Fast-Forward"
                                             summary:@"Turns the Next button into a quick forward skip button on regular videos."
                                            category:@"Player Controls"
                                     requiresRestart:YES],
            [[YMCuratedFlag alloc] initWithClassName:@"YTColdConfig"
                                        selectorName:@"replacePreviousPaddleWithRewindButtonForSingletonVods"
                                               title:@"Replace Previous with Rewind"
                                             summary:@"Turns the Previous button into a quick rewind button on regular videos."
                                            category:@"Player Controls"
                                     requiresRestart:YES],
            [[YMCuratedFlag alloc] initWithClassName:@"YTColdConfig"
                                        selectorName:@"queueClientGlobalConfigEnableFloatingPlaylistMinibar"
                                               title:@"Floating Playlist Minibar"
                                             summary:@"Turn Off to restore the older docked playlist bar instead of floating UI."
                                            category:@"Player Controls"
                                     requiresRestart:YES],

            // Interface & Comments
            [[YMCuratedFlag alloc] initWithClassName:@"YTColdConfig"
                                        selectorName:@"mainAppCoreClientEnableCairoSettings"
                                               title:@"Grouped Settings Layout (Cairo)"
                                             summary:@"Controls YouTube's newer grouped settings menu layout. Restart to apply."
                                            category:@"Interface"
                                     requiresRestart:YES],
            [[YMCuratedFlag alloc] initWithClassName:@"YTColdConfig"
                                        selectorName:@"enableHideChipsInTheCommentsHeaderOnScrollIos"
                                               title:@"Hide Comment Sort Chips on Scroll"
                                             summary:@"Turn Off to keep comment sort chips pinned while scrolling."
                                            category:@"Comments"
                                     requiresRestart:YES],
        ];
    }
    return self;
}

- (NSString *)storageKeyForKey:(NSString *)key {
    return [kYMDefaultsKeyPrefix stringByAppendingString:key];
}

- (BOOL)boolForKey:(NSString *)key {
    NSString *sKey = [self storageKeyForKey:key];
    id val = [self.defaults objectForKey:sKey];
    if (val != nil && [val respondsToSelector:@selector(boolValue)]) {
        return [val boolValue];
    }
    id fallback = self.registeredDefaults[key];
    return fallback ? [fallback boolValue] : NO;
}

- (void)setBool:(BOOL)value forKey:(NSString *)key {
    [self.defaults setBool:value forKey:[self storageKeyForKey:key]];
}

- (double)doubleForKey:(NSString *)key {
    NSString *sKey = [self storageKeyForKey:key];
    id val = [self.defaults objectForKey:sKey];
    if (val != nil && [val respondsToSelector:@selector(doubleValue)]) {
        return [val doubleValue];
    }
    id fallback = self.registeredDefaults[key];
    return fallback ? [fallback doubleValue] : 0.0;
}

- (void)setDouble:(double)value forKey:(NSString *)key {
    [self.defaults setDouble:value forKey:[self storageKeyForKey:key]];
}

- (NSArray<NSNumber *> *)speedOptions {
    return @[@0.0, @0.5, @0.75, @1.0, @1.25, @1.5, @1.75, @2.0, @2.5, @3.0, @3.5, @4.0, @5.0];
}

- (NSArray<NSNumber *> *)guardWindowOptions {
    return @[@1.0, @2.0, @2.5, @4.0, @6.0];
}

- (NSArray<NSNumber *> *)sbMinDurationOptions {
    return @[@0.0, @0.5, @1.0, @2.0, @3.0, @5.0];
}

- (NSArray<NSNumber *> *)sbToastDurationOptions {
    return @[@2.0, @3.0, @4.0, @6.0, @8.0];
}

- (NSInteger)sponsorActionForCategory:(NSString *)categoryID {
    if (categoryID.length == 0) return YMSponsorActionDisabled;
    NSDictionary *dict = [self mutableDictForKey:kYMSBBehaviorsKey];
    id val = dict[categoryID];
    if ([val isKindOfClass:[NSNumber class]]) {
        NSInteger raw = [val integerValue];
        if (raw >= YMSponsorActionAutoSkip && raw <= YMSponsorActionDisabled) {
            return raw;
        }
    }
    YMSponsorCategoryDef *def = [YouMorpheSponsorBlock definitionForCategory:categoryID];
    return def ? def.defaultAction : YMSponsorActionDisabled;
}

- (void)setSponsorAction:(NSInteger)action forCategory:(NSString *)categoryID {
    if (categoryID.length == 0) return;
    NSMutableDictionary *dict = [self mutableDictForKey:kYMSBBehaviorsKey];
    NSInteger clamped = MAX((NSInteger)YMSponsorActionAutoSkip, MIN((NSInteger)YMSponsorActionDisabled, action));
    dict[categoryID] = @(clamped);
    [self.defaults setObject:dict forKey:[self storageKeyForKey:kYMSBBehaviorsKey]];
    [[YouMorpheSponsorBlock shared] refreshAllBars];
}

- (NSArray<YMCuratedFlag *> *)curatedFlags {
    return self.cachedCuratedFlags;
}

- (NSMutableDictionary<NSString *, NSNumber *> *)mutableDictForKey:(NSString *)key {
    id raw = [self.defaults objectForKey:[self storageKeyForKey:key]];
    if ([raw isKindOfClass:[NSDictionary class]]) {
        return [raw mutableCopy];
    }
    return [NSMutableDictionary dictionary];
}

- (YMFlagOverrideState)overrideStateForFlag:(NSString *)fullKey isCustom:(BOOL)isCustom {
    NSDictionary *dict = [self mutableDictForKey:(isCustom ? kYMCustomFlagsKey : kYMCuratedFlagsKey)];
    id val = dict[fullKey];
    if ([val isKindOfClass:[NSNumber class]]) {
        return [val boolValue] ? YMFlagOverrideOn : YMFlagOverrideOff;
    }
    return YMFlagOverrideDefault;
}

- (void)setOverrideState:(YMFlagOverrideState)state forFlag:(NSString *)fullKey isCustom:(BOOL)isCustom {
    if (fullKey.length == 0) return;
    NSString *storageKey = isCustom ? kYMCustomFlagsKey : kYMCuratedFlagsKey;
    NSMutableDictionary *dict = [self mutableDictForKey:storageKey];
    if (state == YMFlagOverrideDefault) {
        [dict removeObjectForKey:fullKey];
    } else {
        dict[fullKey] = @(state == YMFlagOverrideOn);
    }
    [self.defaults setObject:dict forKey:[self storageKeyForKey:storageKey]];
}

- (void)removeCustomFlag:(NSString *)fullKey {
    if (fullKey.length == 0) return;
    NSMutableDictionary *dict = [self mutableDictForKey:kYMCustomFlagsKey];
    [dict removeObjectForKey:fullKey];
    [self.defaults setObject:dict forKey:[self storageKeyForKey:kYMCustomFlagsKey]];
}

- (NSDictionary<NSString *, NSNumber *> *)allActiveFlagOverrides {
    NSMutableDictionary *merged = [NSMutableDictionary dictionary];
    NSDictionary *curated = [self mutableDictForKey:kYMCuratedFlagsKey];
    NSDictionary *custom = [self mutableDictForKey:kYMCustomFlagsKey];
    [merged addEntriesFromDictionary:curated];
    [merged addEntriesFromDictionary:custom];
    return [merged copy];
}

- (BOOL)isSelectorAvailableForFlag:(NSString *)fullKey {
    NSArray<NSString *> *parts = [fullKey componentsSeparatedByString:@"."];
    if (parts.count != 2) return NO;
    Class cls = objc_getClass(parts[0].UTF8String);
    if (!cls) return NO;
    SEL sel = NSSelectorFromString(parts[1]);
    if (!sel) return NO;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NO;
    const char *enc = method_getTypeEncoding(m);
    return (enc != NULL && strcmp(enc, "B16@0:8") == 0);
}

- (nullable NSNumber *)runtimeDefaultForFlag:(NSString *)fullKey {
    [self.lock lock];
    NSNumber *n = self.runtimeFlagDefaults[fullKey];
    [self.lock unlock];
    return n;
}

- (void)recordRuntimeDefault:(BOOL)value forFlag:(NSString *)fullKey {
    if (fullKey.length == 0) return;
    [self.lock lock];
    if (!self.runtimeFlagDefaults[fullKey]) {
        self.runtimeFlagDefaults[fullKey] = @(value);
    }
    [self.lock unlock];
}

#pragma mark - Morphe-style JSON Backup / Restore

- (NSString *)exportSettingsJSON {
    NSMutableDictionary *settings = [NSMutableDictionary dictionary];
    for (NSString *key in self.registeredDefaults.allKeys) {
        id fallback = self.registeredDefaults[key];
        if ([key isEqualToString:kYMDefaultPlaybackSpeed] ||
            [key isEqualToString:kYMAutoFullscreenGuardSeconds] ||
            [key isEqualToString:kYMSBMinDuration] ||
            [key isEqualToString:kYMSBToastDuration]) {
            settings[key] = @([self doubleForKey:key]);
        } else {
            settings[key] = @([self boolForKey:key]);
        }
        (void)fallback;
    }

    NSDictionary *payload = @{
        @"schema": @"youmorphe.settings.v1",
        @"tweakVersion": @(YOUMORPHE_VERSION),
        @"exportedAt": [[[NSISO8601DateFormatter alloc] init] stringFromDate:[NSDate date]] ?: @"",
        @"settings": settings,
        @"sponsorBlockBehaviors": [self mutableDictForKey:kYMSBBehaviorsKey],
        @"curatedABOverrides": [self mutableDictForKey:kYMCuratedFlagsKey],
        @"customABOverrides": [self mutableDictForKey:kYMCustomFlagsKey],
    };

    NSError *err = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:payload
                                                   options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys
                                                     error:&err];
    if (err || !data) {
        return @"{}";
    }
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"{}";
}

- (BOOL)importSettingsJSON:(NSString *)jsonString
             appliedCount:(NSUInteger * _Nullable)appliedCount
             errorMessage:(NSString * _Nullable * _Nullable)errorMessage {
    if (jsonString.length == 0) {
        if (errorMessage) *errorMessage = @"Clipboard or input text is empty.";
        return NO;
    }
    NSData *data = [jsonString dataUsingEncoding:NSUTF8StringEncoding];
    if (!data) {
        if (errorMessage) *errorMessage = @"Text could not be decoded as UTF-8.";
        return NO;
    }
    NSError *err = nil;
    id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:&err];
    if (err || ![parsed isKindOfClass:[NSDictionary class]]) {
        if (errorMessage) *errorMessage = err.localizedDescription ?: @"Invalid JSON format.";
        return NO;
    }

    NSDictionary *root = (NSDictionary *)parsed;
    NSUInteger count = 0;

    id settingsObj = root[@"settings"];
    if ([settingsObj isKindOfClass:[NSDictionary class]]) {
        NSDictionary *settings = (NSDictionary *)settingsObj;
        for (NSString *key in settings) {
            if (!self.registeredDefaults[key]) continue;
            id val = settings[key];
            if (![val isKindOfClass:[NSNumber class]]) continue;
            if ([key isEqualToString:kYMDefaultPlaybackSpeed] ||
                [key isEqualToString:kYMAutoFullscreenGuardSeconds] ||
                [key isEqualToString:kYMSBMinDuration] ||
                [key isEqualToString:kYMSBToastDuration]) {
                [self setDouble:[val doubleValue] forKey:key];
            } else {
                [self setBool:[val boolValue] forKey:key];
            }
            count++;
        }
    }

    id sbObj = root[@"sponsorBlockBehaviors"];
    if ([sbObj isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *clean = [NSMutableDictionary dictionary];
        for (id k in (NSDictionary *)sbObj) {
            id v = sbObj[k];
            if ([k isKindOfClass:[NSString class]] && [v isKindOfClass:[NSNumber class]]) {
                NSInteger clamped = MAX((NSInteger)YMSponsorActionAutoSkip, MIN((NSInteger)YMSponsorActionDisabled, [v integerValue]));
                clean[k] = @(clamped);
                count++;
            }
        }
        [self.defaults setObject:clean forKey:[self storageKeyForKey:kYMSBBehaviorsKey]];
    }

    id curatedObj = root[@"curatedABOverrides"];
    if ([curatedObj isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *clean = [NSMutableDictionary dictionary];
        for (id k in (NSDictionary *)curatedObj) {
            id v = curatedObj[k];
            if ([k isKindOfClass:[NSString class]] && [v isKindOfClass:[NSNumber class]]) {
                clean[k] = @([v boolValue]);
                count++;
            }
        }
        [self.defaults setObject:clean forKey:[self storageKeyForKey:kYMCuratedFlagsKey]];
    }

    id customObj = root[@"customABOverrides"];
    if ([customObj isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *clean = [NSMutableDictionary dictionary];
        for (id k in (NSDictionary *)customObj) {
            id v = customObj[k];
            if ([k isKindOfClass:[NSString class]] && [v isKindOfClass:[NSNumber class]]) {
                clean[k] = @([v boolValue]);
                count++;
            }
        }
        [self.defaults setObject:clean forKey:[self storageKeyForKey:kYMCustomFlagsKey]];
    }

    if (count == 0) {
        if (errorMessage) *errorMessage = @"Valid JSON, but no YouMorphe setting keys were found.";
        return NO;
    }
    if (appliedCount) *appliedCount = count;
    return YES;
}

- (void)resetAllSettings {
    for (NSString *key in self.registeredDefaults.allKeys) {
        [self.defaults removeObjectForKey:[self storageKeyForKey:key]];
    }
    [self.defaults removeObjectForKey:[self storageKeyForKey:kYMSBBehaviorsKey]];
    [self.defaults removeObjectForKey:[self storageKeyForKey:kYMCuratedFlagsKey]];
    [self.defaults removeObjectForKey:[self storageKeyForKey:kYMCustomFlagsKey]];
}

#pragma mark - Diagnostics & Fullscreen Logging

- (void)logFullscreenEvent:(NSString *)event {
    if (![self boolForKey:kYMLogFullscreenCalls]) return;
    static NSDateFormatter *fmt = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        fmt = [[NSDateFormatter alloc] init];
        fmt.dateFormat = @"HH:mm:ss.SSS";
    });
    NSString *line = [NSString stringWithFormat:@"[%@] %@", [fmt stringFromDate:[NSDate date]], event];
    [self.lock lock];
    [self.logBuffer insertObject:line atIndex:0];
    while (self.logBuffer.count > kYMMaxFullscreenLogs) {
        [self.logBuffer removeLastObject];
    }
    [self.lock unlock];
}

- (NSArray<NSString *> *)fullscreenLogs {
    [self.lock lock];
    NSArray<NSString *> *copy = [self.logBuffer copy];
    [self.lock unlock];
    return copy;
}

- (void)clearFullscreenLogs {
    [self.lock lock];
    [self.logBuffer removeAllObjects];
    [self.lock unlock];
}

- (NSArray<NSString *> *)loadedDylibNames {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSString *bundlePath = [[NSBundle mainBundle] bundlePath];
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *cName = _dyld_get_image_name(i);
        if (!cName) continue;
        NSString *path = [NSString stringWithUTF8String:cName];
        if ([path hasPrefix:bundlePath] && [path hasSuffix:@".dylib"]) {
            [names addObject:path.lastPathComponent];
        }
    }
    [names sortUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    return names;
}

- (NSString *)diagnosticsReport {
    NSMutableString *report = [NSMutableString string];
    NSString *appVersion = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"unknown";
    NSString *buildVersion = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleVersion"] ?: @"unknown";
    NSString *iosVersion = [[UIDevice currentDevice] systemVersion] ?: @"unknown";
    NSString *deviceModel = [[UIDevice currentDevice] model] ?: @"unknown";
    id designCompat = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"UIDesignRequiresCompatibility"];

    [report appendFormat:@"YouMorphe v%s\n", YOUMORPHE_VERSION];
    [report appendFormat:@"YouTube: %@ (%@)\n", appVersion, buildVersion];
    [report appendFormat:@"Device: %@ / iOS %@\n", deviceModel, iosVersion];
    [report appendFormat:@"UIDesignRequiresCompatibility (Liquid Glass opt-out): %@\n",
     designCompat ? ([designCompat boolValue] ? @"YES" : @"NO") : @"unset"];
    [report appendFormat:@"%@\n", [[YouMorpheSponsorBlock shared] diagnosticsLine]];
    extern NSString *ym_getUIOverrideDiag(void);
    [report appendFormat:@"%@\n\n", ym_getUIOverrideDiag() ?: @"UI: none"];

    [report appendString:@"--- Bundled Dylibs ---\n"];
    NSArray<NSString *> *dylibs = [self loadedDylibNames];
    if (dylibs.count == 0) {
        [report appendString:@"(none detected inside app bundle)\n"];
    } else {
        for (NSString *d in dylibs) {
            [report appendFormat:@"• %@\n", d];
        }
    }

    [report appendString:@"\n--- Curated A/B Availability ---\n"];
    for (YMCuratedFlag *flag in self.curatedFlags) {
        BOOL avail = [self isSelectorAvailableForFlag:flag.fullKey];
        YMFlagOverrideState st = [self overrideStateForFlag:flag.fullKey isCustom:NO];
        NSString *stStr = st == YMFlagOverrideOn ? @"ON" : (st == YMFlagOverrideOff ? @"OFF" : @"Default");
        [report appendFormat:@"• %@ [%@] (%@)\n", flag.fullKey, avail ? @"OK" : @"MISSING", stStr];
    }

    NSArray<NSString *> *logs = [self fullscreenLogs];
    if (logs.count > 0) {
        [report appendString:@"\n--- Recent Fullscreen Calls ---\n"];
        for (NSString *l in logs) {
            [report appendFormat:@"%@\n", l];
        }
    }

    return report;
}

#pragma mark - Active Player Per-Video Quality Picker (Weak Bridges in Tweak.x)

extern NSArray<NSString *> *ym_getCurrentVideoQualityLabels(void);
extern NSString * _Nullable ym_getCurrentVideoSelectedQualityLabel(void);
extern BOOL ym_applyCurrentVideoQualityLabel(NSString * _Nullable label);

- (NSArray<NSString *> *)currentVideoQualityLabels {
    return ym_getCurrentVideoQualityLabels() ?: @[];
}

- (nullable NSString *)currentVideoSelectedQualityLabel {
    return ym_getCurrentVideoSelectedQualityLabel();
}

- (BOOL)selectCurrentVideoQualityLabel:(nullable NSString *)label {
    return ym_applyCurrentVideoQualityLabel(label);
}

@end
