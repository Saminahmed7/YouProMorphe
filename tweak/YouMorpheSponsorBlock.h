#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, YMSponsorAction) {
    YMSponsorActionAutoSkip = 0,
    YMSponsorActionManual = 1,
    YMSponsorActionSeekbarOnly = 2,
    YMSponsorActionDisabled = 3,
};

@interface YMSponsorCategoryDef : NSObject
@property (nonatomic, copy, readonly) NSString *categoryID;
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, copy, readonly) NSString *shortLabel;
@property (nonatomic, copy, readonly) NSString *summary;
@property (nonatomic, copy, readonly) NSString *hexColor;
@property (nonatomic, assign, readonly) YMSponsorAction defaultAction;
@property (nonatomic, strong, readonly) UIColor *color;
@end

@interface YMSponsorSegment : NSObject
@property (nonatomic, copy, readonly) NSString *uuid;
@property (nonatomic, copy, readonly) NSString *category;
@property (nonatomic, copy, readonly) NSString *actionType; // "skip", "poi", "full"
@property (nonatomic, assign, readonly) double startTime;
@property (nonatomic, assign, readonly) double endTime;
@end

@interface YouMorpheSponsorBlock : NSObject

+ (instancetype)shared;

// Category definitions & helpers (matches Morphe / SponsorBlock defaults)
+ (NSArray<YMSponsorCategoryDef *> *)allCategories;
+ (nullable YMSponsorCategoryDef *)definitionForCategory:(NSString *)categoryID;
+ (NSString *)labelForAction:(YMSponsorAction)action;
+ (UIColor *)colorFromHex:(NSString *)hex;

// Player lifecycle hooks
- (void)player:(UIViewController *)player didActivateVideoID:(nullable NSString *)videoID;
- (void)player:(UIViewController *)player didUpdateTime:(double)time duration:(double)duration;
- (void)player:(UIViewController *)player didChangeLayout:(int)layout;

// Scrubber / timeline bar marker rendering
- (void)registerAndLayoutBar:(UIView *)bar fullHeight:(BOOL)fullHeight;
- (void)refreshAllBars;

// Diagnostics summary
- (void)setHookStatus:(NSString *)status;
- (NSString *)diagnosticsLine;

@end

NS_ASSUME_NONNULL_END
