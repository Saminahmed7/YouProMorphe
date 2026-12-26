#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const kYMPrefsSuiteDomain;

// Setting Keys — Player
FOUNDATION_EXPORT NSString * const kYMPreventAutoFullscreen;
FOUNDATION_EXPORT NSString * const kYMAutoFullscreenGuardSeconds;
FOUNDATION_EXPORT NSString * const kYMPortraitFullscreen;
FOUNDATION_EXPORT NSString * const kYMForceLandscapeRight;
FOUNDATION_EXPORT NSString * const kYMDisableDoubleTapSeek;
FOUNDATION_EXPORT NSString * const kYMDisableTwoFingerChapterSeek;
FOUNDATION_EXPORT NSString * const kYMHideEndscreenCards;
FOUNDATION_EXPORT NSString * const kYMHideFullscreenActions;
FOUNDATION_EXPORT NSString * const kYMHideRelatedOnFinish;
FOUNDATION_EXPORT NSString * const kYMHidePaidPromotionCards;
FOUNDATION_EXPORT NSString * const kYMPersistentProgressBar;

// Setting Keys — Video & Playback
FOUNDATION_EXPORT NSString * const kYMDisableAutoplay;
FOUNDATION_EXPORT NSString * const kYMDefaultPlaybackSpeed;
FOUNDATION_EXPORT NSString * const kYMDisableAutoCaptions;
FOUNDATION_EXPORT NSString * const kYMHideAutoplaySwitch;
FOUNDATION_EXPORT NSString * const kYMHideSubtitlesButton;
FOUNDATION_EXPORT NSString * const kYMHideChannelWatermark;
FOUNDATION_EXPORT NSString * const kYMClassicPerVideoQuality;
FOUNDATION_EXPORT NSString * const kYMFixChannelTabTouches;
FOUNDATION_EXPORT NSString * const kYMDisableLiquidGlass;
FOUNDATION_EXPORT NSString * const kYMHidePlayables;

// Setting Keys — Shorts
FOUNDATION_EXPORT NSString * const kYMHideShortsTab;
FOUNDATION_EXPORT NSString * const kYMHideShortsInFeed;
FOUNDATION_EXPORT NSString * const kYMOpenShortsAsRegularVideo;

// Setting Keys — Feed & Layout
FOUNDATION_EXPORT NSString * const kYMHideCreateTab;
FOUNDATION_EXPORT NSString * const kYMHideCastButton;
FOUNDATION_EXPORT NSString * const kYMHideNotificationsButton;
FOUNDATION_EXPORT NSString * const kYMHideSearchButton;
FOUNDATION_EXPORT NSString * const kYMHideVoiceSearchButton;
FOUNDATION_EXPORT NSString * const kYMHideHUDMessages;

// Setting Keys — A/B Control
FOUNDATION_EXPORT NSString * const kYMHideRawABSection;
FOUNDATION_EXPORT NSString * const kYMCuratedFlagsKey;        // NSDictionary<NSString *("Class.method"), NSNumber *(1=ON, 0=OFF)>
FOUNDATION_EXPORT NSString * const kYMCustomFlagsKey;         // NSDictionary<NSString *("Class.method"), NSNumber *(1=ON, 0=OFF)>

// Setting Keys — SponsorBlock
FOUNDATION_EXPORT NSString * const kYMSBEnabled;
FOUNDATION_EXPORT NSString * const kYMSBPrivateLookup;
FOUNDATION_EXPORT NSString * const kYMSBShowSkipToast;
FOUNDATION_EXPORT NSString * const kYMSBMinDuration;
FOUNDATION_EXPORT NSString * const kYMSBToastDuration;
FOUNDATION_EXPORT NSString * const kYMSBBehaviorsKey;          // NSDictionary<NSString *(categoryID), NSNumber *(YMSponsorAction)>

// Setting Keys — Diagnostics
FOUNDATION_EXPORT NSString * const kYMLogFullscreenCalls;

// Runtime A/B Override State
typedef NS_ENUM(NSInteger, YMFlagOverrideState) {
    YMFlagOverrideDefault = -1,
    YMFlagOverrideOff = 0,
    YMFlagOverrideOn = 1,
};

@interface YMCuratedFlag : NSObject
@property (nonatomic, copy, readonly) NSString *fullKey;       // e.g. "YTColdConfig.mainAppCoreClientEnableCairoSettings"
@property (nonatomic, copy, readonly) NSString *classNameStr;  // e.g. "YTColdConfig"
@property (nonatomic, copy, readonly) NSString *selectorName;  // e.g. "mainAppCoreClientEnableCairoSettings"
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, copy, readonly) NSString *summary;
@property (nonatomic, copy, readonly) NSString *category;
@property (nonatomic, assign, readonly) BOOL requiresRestart;
- (instancetype)initWithClassName:(NSString *)className
                     selectorName:(NSString *)selectorName
                            title:(NSString *)title
                          summary:(NSString *)summary
                         category:(NSString *)category
                  requiresRestart:(BOOL)requiresRestart;
@end

@interface YouMorphePrefs : NSObject

+ (instancetype)shared;

// Typed getters / setters
- (BOOL)boolForKey:(NSString *)key;
- (void)setBool:(BOOL)value forKey:(NSString *)key;
- (double)doubleForKey:(NSString *)key;
- (void)setDouble:(double)value forKey:(NSString *)key;
- (NSArray<NSNumber *> *)speedOptions;
- (NSArray<NSNumber *> *)guardWindowOptions;
- (NSArray<NSNumber *> *)sbMinDurationOptions;
- (NSArray<NSNumber *> *)sbToastDurationOptions;

// SponsorBlock per-category behavior (0=Auto-skip, 1=Skip button, 2=Seekbar only, 3=Disabled)
- (NSInteger)sponsorActionForCategory:(NSString *)categoryID;
- (void)setSponsorAction:(NSInteger)action forCategory:(NSString *)categoryID;

// Curated & custom A/B flag overrides (3-state: Default / Force Off / Force On)
- (NSArray<YMCuratedFlag *> *)curatedFlags;
- (YMFlagOverrideState)overrideStateForFlag:(NSString *)fullKey isCustom:(BOOL)isCustom;
- (void)setOverrideState:(YMFlagOverrideState)state forFlag:(NSString *)fullKey isCustom:(BOOL)isCustom;
- (void)removeCustomFlag:(NSString *)fullKey;
- (NSDictionary<NSString *, NSNumber *> *)allActiveFlagOverrides;
- (BOOL)isSelectorAvailableForFlag:(NSString *)fullKey;
- (nullable NSNumber *)runtimeDefaultForFlag:(NSString *)fullKey;
- (void)recordRuntimeDefault:(BOOL)value forFlag:(NSString *)fullKey;

// Morphe-style JSON Backup / Restore
- (NSString *)exportSettingsJSON;
- (BOOL)importSettingsJSON:(NSString *)jsonString
             appliedCount:(NSUInteger * _Nullable)appliedCount
             errorMessage:(NSString * _Nullable * _Nullable)errorMessage;
- (void)resetAllSettings;

// Diagnostics & Fullscreen Call Log
- (void)logFullscreenEvent:(NSString *)event;
- (NSArray<NSString *> *)fullscreenLogs;
- (void)clearFullscreenLogs;
- (NSString *)diagnosticsReport;
- (NSArray<NSString *> *)loadedDylibNames;

// Active Player Per-Video Quality Picker (bulletproof fallback)
- (NSArray<NSString *> *)currentVideoQualityLabels;
- (nullable NSString *)currentVideoSelectedQualityLabel;
- (BOOL)selectCurrentVideoQualityLabel:(nullable NSString *)label;

@end

NS_ASSUME_NONNULL_END
