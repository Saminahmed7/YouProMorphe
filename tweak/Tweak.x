#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <strings.h>
#import <substrate.h>
#import "YouMorphePrefs.h"
#import "YouMorpheSettingsViewController.h"
#import "YouMorpheSponsorBlock.h"

#pragma mark - Minimal Verified Forward Declarations

static const NSInteger kYouMorpheSectionID = 7788;
static const NSInteger kYTABConfigSectionID = 404;
static const NSUInteger kYouMorpheGroupType = 'ymrp';
static const int kYTIconTune = 530; // YT_TUNE from YouTubeHeader/YTIcon.h

@interface YTIIcon : NSObject
@property (nonatomic, assign, readwrite) int iconType;
@end

@interface YTSettingsCell : UICollectionViewCell
@end

@interface YTSettingsSectionItem : NSObject
+ (instancetype)itemWithTitle:(NSString *)title
             titleDescription:(NSString *)titleDescription
      accessibilityIdentifier:(NSString *)accessibilityIdentifier
              detailTextBlock:(id)detailTextBlock
                  selectBlock:(BOOL (^)(YTSettingsCell *, NSUInteger))selectBlock;
@end

@interface YTSettingsGroupData : NSObject
- (instancetype)initWithGroupType:(NSUInteger)groupType;
@end

@interface YTSettingsViewController : UIViewController
- (void)setSectionItems:(NSMutableArray *)sectionItems
            forCategory:(NSInteger)category
                  title:(NSString *)title
       titleDescription:(NSString *)titleDescription
           headerHidden:(BOOL)headerHidden;
- (void)setSectionItems:(NSMutableArray *)sectionItems
            forCategory:(NSInteger)category
                  title:(NSString *)title
                   icon:(YTIIcon *)icon
       titleDescription:(NSString *)titleDescription
           headerHidden:(BOOL)headerHidden;
@end

@interface YTVersionUtils : NSObject
+ (NSString *)appVersion;
@end

@interface YTAppDelegate : NSObject
@end

@interface YTRightNavigationButtons : UIView
@end

@interface YTSearchViewController : UIViewController
@end

@interface YTSettingsSectionItemManager : NSObject
- (void)ym_updateMorpheSection;
@end

@interface YTPlayerOverlay : NSObject
- (NSString *)overlayIdentifier;
@end

@interface YTMainAppVideoPlayerOverlayViewController : UIViewController
- (void)setPlaybackRate:(CGFloat)rate;
- (BOOL)isFullscreen;
- (void)didPressToggleFullscreen;
@end

@interface MLFormat : NSObject
- (NSString *)qualityLabel;
- (int)singleDimensionResolution;
- (CGFloat)FPS;
@end

@interface MLQuickMenuVideoQualitySettingFormatConstraint : NSObject
- (instancetype)initWithVideoQualitySetting:(int)videoQualitySetting
                      formatSelectionReason:(NSInteger)formatSelectionReason
                               qualityLabel:(NSString *)qualityLabel;
@end

@interface YTSingleVideoController : NSObject
- (NSArray<MLFormat *> *)selectableVideoFormats;
- (MLFormat *)selectedVideoFormat;
- (void)setVideoFormatConstraint:(id)constraint;
@end

@interface YTActionSheetAction : NSObject
@property (nonatomic, copy, readwrite) id handler;
@property (nonatomic, strong, readwrite) UIButton *button;
@end

@interface YTVideoQualitySwitchOriginalController : NSObject
- (instancetype)initWithParentResponder:(id)responder;
- (id)parentResponder;
@end

@interface YTVideoQualitySwitchRedesignedController : NSObject
- (instancetype)initWithServiceRegistryScope:(id)scope parentResponder:(id)responder;
- (NSArray *)addRestrictedFormats:(NSArray<MLFormat *> *)formats;
@end

@interface YTPlayerViewController : UIViewController
- (NSString *)contentVideoID;
- (id)activeVideoPlayerOverlay;
- (YTSingleVideoController *)activeVideo;
- (void)setActiveCaptionTrack:(id)track;
@end

@interface YTWatchLayerViewController : UIViewController
@end

@interface YTWatchViewController : UIViewController
@end

@interface YTWatchController : NSObject
- (void)showFullScreen;
- (void)showSmallScreen;
@end

@interface YTInlinePlayerBarContainerView : UIView
@end

@interface YTWatchFloatingMiniplayerProgressBarView : UIView
@end

@interface YTIPivotBarItemRenderer : NSObject
- (NSString *)pivotIdentifier;
@end

@interface YTIPivotBarSupportedRenderers : NSObject
- (YTIPivotBarItemRenderer *)pivotBarItemRenderer;
- (YTIPivotBarItemRenderer *)pivotBarIconOnlyItemRenderer;
@end

@interface YTIPivotBarRenderer : NSObject
- (NSMutableArray<YTIPivotBarSupportedRenderers *> *)itemsArray;
@end

@interface YTIElementRenderer : NSObject
@end

#pragma mark - Helpers

static UIViewController *ym_topViewController(void) {
    UIWindow *keyWindow = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *ws = (UIWindowScene *)scene;
        if (ws.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *w in ws.windows) {
            if (w.isKeyWindow) {
                keyWindow = w;
                break;
            }
        }
        if (!keyWindow && ws.windows.count > 0) {
            keyWindow = ws.windows.firstObject;
        }
        if (keyWindow) break;
    }
    UIViewController *vc = keyWindow.rootViewController;
    while (vc.presentedViewController) {
        vc = vc.presentedViewController;
    }
    return vc;
}

static void ym_presentMorpheSettings(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *presenter = ym_topViewController();
        if (!presenter) return;
        YouMorpheSettingsViewController *settingsVC = [[YouMorpheSettingsViewController alloc] init];
        settingsVC.presentedModally = YES;
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:settingsVC];
        nav.modalPresentationStyle = UIModalPresentationPageSheet;
        [presenter presentViewController:nav animated:YES completion:nil];
    });
}

#pragma mark - Safe Curated & Custom A/B Config Override Engine

static BOOL ym_returnTrue(id self, SEL _cmd) {
    return YES;
}

static BOOL ym_returnFalse(id self, SEL _cmd) {
    return NO;
}

static long long ym_returnZeroLong(id self, SEL _cmd) {
    return 0;
}

static id ym_returnNil(id self, SEL _cmd) {
    return nil;
}

static id ym_returnNilWithLong(id self, SEL _cmd, long long arg1) {
    return nil;
}

static void ym_overrideBoolMethod(Class cls, const char *selName, BOOL val, BOOL isClassMethod) {
    if (!cls || !selName) return;
    Class target = isClassMethod ? object_getClass(cls) : cls;
    if (!target) return;
    SEL sel = sel_registerName(selName);
    Method m = class_getInstanceMethod(target, sel);
    if (!m) return;
    const char *enc = method_getTypeEncoding(m);
    if (!enc || strcmp(enc, "B16@0:8") != 0) return;
    MSHookMessageEx(target, sel, val ? (IMP)ym_returnTrue : (IMP)ym_returnFalse, NULL);
}

static void ym_overrideLongZero(Class cls, const char *selName) {
    if (!cls || !selName) return;
    SEL sel = sel_registerName(selName);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    const char *enc = method_getTypeEncoding(m);
    if (!enc || strcmp(enc, "q16@0:8") != 0) return;
    MSHookMessageEx(cls, sel, (IMP)ym_returnZeroLong, NULL);
}

static void ym_overrideIdNil(Class cls, const char *selName, const char *expectedEnc, IMP fn) {
    if (!cls || !selName) return;
    SEL sel = sel_registerName(selName);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    const char *enc = method_getTypeEncoding(m);
    if (!enc || strcmp(enc, expectedEnc) != 0) return;
    MSHookMessageEx(cls, sel, fn, NULL);
}

__weak static YTPlayerViewController *ym_activePlayerVC = nil;

static IMP ym_origSingleVideoTimeChangedObj = NULL;
static IMP ym_origMutatedVideoTimeChangedObj = NULL;
static IMP ym_origSingleVideoTimeChangedDbl = NULL;
static IMP ym_origMutatedVideoTimeChangedDbl = NULL;
static IMP ym_origBarSetMediaTime = NULL;
static IMP ym_origCtrlSetMediaTime = NULL;

static double ym_sb_extractTimeFromObject(id timeObj) {
    if (!timeObj) return 0.0;
    SEL sel = NSSelectorFromString(@"time");
    if ([timeObj respondsToSelector:sel]) {
        Method m = class_getInstanceMethod([timeObj class], sel);
        if (m) {
            const char *enc = method_getTypeEncoding(m);
            if (enc && enc[0] == 'd') {
                return ((double (*)(id, SEL))method_getImplementation(m))(timeObj, sel);
            }
            if (enc && enc[0] == 'f') {
                return (double)((float (*)(id, SEL))method_getImplementation(m))(timeObj, sel);
            }
        }
    }
    return 0.0;
}

static double ym_sb_extractPlayerDuration(id player) {
    if (!player) return 0.0;
    NSArray<NSString *> *sels = @[@"currentVideoTotalMediaTime", @"currentVideoDuration", @"totalMediaTime"];
    for (NSString *name in sels) {
        SEL sel = NSSelectorFromString(name);
        if (![player respondsToSelector:sel]) continue;
        Method m = class_getInstanceMethod([player class], sel);
        if (!m) continue;
        const char *enc = method_getTypeEncoding(m);
        if (!enc) continue;
        if (enc[0] == 'd') {
            return ((double (*)(id, SEL))method_getImplementation(m))(player, sel);
        }
        if (enc[0] == 'f') {
            return (double)((float (*)(id, SEL))method_getImplementation(m))(player, sel);
        }
    }
    return 0.0;
}

static double ym_sb_extractCurrentTime(id player, double fallbackTime) {
    if (!player) return fallbackTime;
    SEL sel = NSSelectorFromString(@"currentVideoMediaTime");
    if ([player respondsToSelector:sel]) {
        Method m = class_getInstanceMethod([player class], sel);
        if (m) {
            const char *enc = method_getTypeEncoding(m);
            if (enc && enc[0] == 'd') {
                double t = ((double (*)(id, SEL))method_getImplementation(m))(player, sel);
                if (t > 0.0) return t;
            }
        }
    }
    return fallbackTime;
}

static NSString *ym_sb_extractVideoID(id obj) {
    if (!obj) return nil;
    if ([obj isKindOfClass:[NSString class]]) return obj;
    for (NSString *selName in @[@"contentVideoID", @"videoID", @"videoId", @"currentVideoID"]) {
        SEL sel = NSSelectorFromString(selName);
        if ([obj respondsToSelector:sel]) {
            Method m = class_getInstanceMethod([obj class], sel);
            if (!m) continue;
            const char *enc = method_getTypeEncoding(m);
            if (!enc || enc[0] != '@') continue;
            id val = ((id (*)(id, SEL))method_getImplementation(m))(obj, sel);
            if ([val isKindOfClass:[NSString class]] && [val length] > 0) return val;
        }
    }
    SEL detailsSel = NSSelectorFromString(@"videoDetails");
    if ([obj respondsToSelector:detailsSel]) {
        Method m = class_getInstanceMethod([obj class], detailsSel);
        const char *enc = m ? method_getTypeEncoding(m) : NULL;
        if (enc && enc[0] == '@') {
            id details = ((id (*)(id, SEL))method_getImplementation(m))(obj, detailsSel);
            if (details && details != obj) return ym_sb_extractVideoID(details);
        }
    }
    return nil;
}

static void ym_hookedSingleVideoTimeChangedObj(id self, SEL _cmd, id video, id timeObj) {
    if (ym_origSingleVideoTimeChangedObj) {
        ((void (*)(id, SEL, id, id))ym_origSingleVideoTimeChangedObj)(self, _cmd, video, timeObj);
    }
    if ([self isKindOfClass:[UIViewController class]]) {
        double fallback = ym_sb_extractTimeFromObject(timeObj);
        double t = ym_sb_extractCurrentTime(self, fallback);
        double d = ym_sb_extractPlayerDuration(self);
        [[YouMorpheSponsorBlock shared] player:(UIViewController *)self didUpdateTime:t duration:d];
    }
}

static void ym_hookedMutatedVideoTimeChangedObj(id self, SEL _cmd, id video, id timeObj) {
    if (ym_origMutatedVideoTimeChangedObj) {
        ((void (*)(id, SEL, id, id))ym_origMutatedVideoTimeChangedObj)(self, _cmd, video, timeObj);
    }
    if ([self isKindOfClass:[UIViewController class]]) {
        double fallback = ym_sb_extractTimeFromObject(timeObj);
        double t = ym_sb_extractCurrentTime(self, fallback);
        double d = ym_sb_extractPlayerDuration(self);
        [[YouMorpheSponsorBlock shared] player:(UIViewController *)self didUpdateTime:t duration:d];
    }
}

static void ym_hookedSingleVideoTimeChangedDbl(id self, SEL _cmd, id video, double time) {
    if (ym_origSingleVideoTimeChangedDbl) {
        ((void (*)(id, SEL, id, double))ym_origSingleVideoTimeChangedDbl)(self, _cmd, video, time);
    }
    if ([self isKindOfClass:[UIViewController class]]) {
        double t = ym_sb_extractCurrentTime(self, time);
        double d = ym_sb_extractPlayerDuration(self);
        [[YouMorpheSponsorBlock shared] player:(UIViewController *)self didUpdateTime:t duration:d];
    }
}

static void ym_hookedMutatedVideoTimeChangedDbl(id self, SEL _cmd, id video, double time) {
    if (ym_origMutatedVideoTimeChangedDbl) {
        ((void (*)(id, SEL, id, double))ym_origMutatedVideoTimeChangedDbl)(self, _cmd, video, time);
    }
    if ([self isKindOfClass:[UIViewController class]]) {
        double t = ym_sb_extractCurrentTime(self, time);
        double d = ym_sb_extractPlayerDuration(self);
        [[YouMorpheSponsorBlock shared] player:(UIViewController *)self didUpdateTime:t duration:d];
    }
}

static void ym_hookedBarSetMediaTime(UIView *self, SEL _cmd, double time) {
    if (ym_origBarSetMediaTime) {
        ((void (*)(id, SEL, double))ym_origBarSetMediaTime)(self, _cmd, time);
    }
    [[YouMorpheSponsorBlock shared] registerAndLayoutBar:self fullHeight:NO];
    if (ym_activePlayerVC) {
        double d = ym_sb_extractPlayerDuration(ym_activePlayerVC);
        double t = ym_sb_extractCurrentTime(ym_activePlayerVC, time);
        [[YouMorpheSponsorBlock shared] player:ym_activePlayerVC didUpdateTime:t duration:d];
    }
}

static void ym_hookedCtrlSetMediaTime(id self, SEL _cmd, double time) {
    if (ym_origCtrlSetMediaTime) {
        ((void (*)(id, SEL, double))ym_origCtrlSetMediaTime)(self, _cmd, time);
    }
    if (ym_activePlayerVC) {
        double d = ym_sb_extractPlayerDuration(ym_activePlayerVC);
        double t = ym_sb_extractCurrentTime(ym_activePlayerVC, time);
        [[YouMorpheSponsorBlock shared] player:ym_activePlayerVC didUpdateTime:t duration:d];
    }
}

static void ym_installSponsorBlockTimeHooks(void) {
    NSMutableArray<NSString *> *status = [NSMutableArray array];
    Class playerCls = objc_getClass("YTPlayerViewController");
    if (playerCls) {
        SEL s1 = sel_registerName("singleVideo:currentVideoTimeDidChange:");
        Method m1 = class_getInstanceMethod(playerCls, s1);
        if (m1) {
            const char *enc = method_getTypeEncoding(m1) ?: "";
            if (strcmp(enc, "v32@0:8@16@24") == 0) {
                MSHookMessageEx(playerCls, s1, (IMP)ym_hookedSingleVideoTimeChangedObj, &ym_origSingleVideoTimeChangedObj);
                [status addObject:@"sv:obj"];
            } else if (strcmp(enc, "v32@0:8@16d24") == 0) {
                MSHookMessageEx(playerCls, s1, (IMP)ym_hookedSingleVideoTimeChangedDbl, &ym_origSingleVideoTimeChangedDbl);
                [status addObject:@"sv:dbl"];
            } else {
                [status addObject:[NSString stringWithFormat:@"sv:skip(%s)", enc]];
            }
        }

        SEL s2 = sel_registerName("potentiallyMutatedSingleVideo:currentVideoTimeDidChange:");
        Method m2 = class_getInstanceMethod(playerCls, s2);
        if (m2) {
            const char *enc = method_getTypeEncoding(m2) ?: "";
            if (strcmp(enc, "v32@0:8@16@24") == 0) {
                MSHookMessageEx(playerCls, s2, (IMP)ym_hookedMutatedVideoTimeChangedObj, &ym_origMutatedVideoTimeChangedObj);
                [status addObject:@"pm:obj"];
            } else if (strcmp(enc, "v32@0:8@16d24") == 0) {
                MSHookMessageEx(playerCls, s2, (IMP)ym_hookedMutatedVideoTimeChangedDbl, &ym_origMutatedVideoTimeChangedDbl);
                [status addObject:@"pm:dbl"];
            } else {
                [status addObject:[NSString stringWithFormat:@"pm:skip(%s)", enc]];
            }
        }
    }

    // Verified in YouTube 21.51.1 Mach-O: [v24@0:8d16]
    SEL mtSel = sel_registerName("setMediaTime:");
    Class barCls = objc_getClass("YTInlinePlayerBarContainerView");
    if (barCls) {
        Method bm = class_getInstanceMethod(barCls, mtSel);
        if (bm) {
            const char *enc = method_getTypeEncoding(bm) ?: "";
            if (strcmp(enc, "v24@0:8d16") == 0) {
                MSHookMessageEx(barCls, mtSel, (IMP)ym_hookedBarSetMediaTime, &ym_origBarSetMediaTime);
                [status addObject:@"bar:d"];
            }
        }
    }
    Class ctrlCls = objc_getClass("YTModularPlayerBarController");
    if (ctrlCls) {
        Method cm = class_getInstanceMethod(ctrlCls, mtSel);
        if (cm) {
            const char *enc = method_getTypeEncoding(cm) ?: "";
            if (strcmp(enc, "v24@0:8d16") == 0) {
                MSHookMessageEx(ctrlCls, mtSel, (IMP)ym_hookedCtrlSetMediaTime, &ym_origCtrlSetMediaTime);
                [status addObject:@"ctrl:d"];
            }
        }
    }
    [[YouMorpheSponsorBlock shared] setHookStatus:[status componentsJoinedByString:@","]];
}

static IMP ym_origFloatingAllocWithZone = NULL;
static IMP ym_origClassicMethodSig = NULL;
static IMP ym_origClassicForwardInv = NULL;
static IMP ym_origComboUpdateInset = NULL;
static NSUInteger ym_classicSwapCount = 0;
static NSUInteger ym_frostedOverrideCount = 0;
static BOOL ym_classicSwapHooked = NO;
static NSString *ym_lastHeaderDiag = @"none";
static NSMutableSet<NSString *> *ym_ignoredFloatingSels = nil;

static id ym_hookedFloatingAllocWithZone(id cls, SEL _cmd, struct _NSZone *zone) {
    Class floatingCls = objc_getClass("YTFloatingPivotBarView");
    Class classicCls = objc_getClass("YTPivotBarView");
    if (classicCls && floatingCls && cls == floatingCls && ym_origFloatingAllocWithZone) {
        ym_classicSwapCount++;
        return ((id (*)(id, SEL, struct _NSZone *))ym_origFloatingAllocWithZone)(classicCls, _cmd, zone);
    }
    return ym_origFloatingAllocWithZone
        ? ((id (*)(id, SEL, struct _NSZone *))ym_origFloatingAllocWithZone)(cls, _cmd, zone)
        : nil;
}

static NSMethodSignature *ym_hookedClassicMethodSig(id self, SEL _cmd, SEL selector) {
    Class floatingCls = objc_getClass("YTFloatingPivotBarView");
    if (floatingCls && selector && [floatingCls instancesRespondToSelector:selector]) {
        return [floatingCls instanceMethodSignatureForSelector:selector];
    }
    return ym_origClassicMethodSig
        ? ((NSMethodSignature *(*)(id, SEL, SEL))ym_origClassicMethodSig)(self, _cmd, selector)
        : nil;
}

static void ym_hookedClassicForwardInv(id self, SEL _cmd, NSInvocation *invocation) {
    Class floatingCls = objc_getClass("YTFloatingPivotBarView");
    if (floatingCls && invocation && [floatingCls instancesRespondToSelector:invocation.selector]) {
        if (!ym_ignoredFloatingSels) ym_ignoredFloatingSels = [NSMutableSet set];
        NSString *name = NSStringFromSelector(invocation.selector);
        if (name && ![ym_ignoredFloatingSels containsObject:name]) {
            [ym_ignoredFloatingSels addObject:name];
        }
        return;
    }
    if (ym_origClassicForwardInv) {
        ((void (*)(id, SEL, NSInvocation *))ym_origClassicForwardInv)(self, _cmd, invocation);
    }
}

static void ym_overrideForceBoolArgFalse(Class cls, const char *selName, IMP *origOut, IMP replacement) {
    if (!cls || !selName) return;
    SEL sel = sel_registerName(selName);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    const char *enc = method_getTypeEncoding(m);
    if (!enc || strcmp(enc, "v20@0:8B16") != 0) return;
    MSHookMessageEx(cls, sel, replacement, origOut);
    ym_frostedOverrideCount++;
}

static void ym_overrideForceLongArgZero(Class cls, const char *selName, IMP *origOut, IMP replacement) {
    if (!cls || !selName) return;
    SEL sel = sel_registerName(selName);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    const char *enc = method_getTypeEncoding(m);
    if (!enc || strcmp(enc, "v24@0:8q16") != 0) return;
    MSHookMessageEx(cls, sel, replacement, origOut);
    ym_frostedOverrideCount++;
}

static IMP ym_origPivotSetEnableFloating = NULL;
static IMP ym_origPivotSetFloatingStyle = NULL;
static IMP ym_origFloatSetEnableFloating = NULL;
static IMP ym_origFloatSetFloatingStyle = NULL;
static IMP ym_origComboSetOptIn = NULL;
static IMP ym_origSubSetOptIn = NULL;
static IMP ym_origTabsSetOptIn = NULL;
static IMP ym_origHomeTabsSetOptIn = NULL;

static void ym_forcePivotEnableFloatingNO(id self, SEL _cmd, BOOL v) {
    if (ym_origPivotSetEnableFloating) ((void (*)(id, SEL, BOOL))ym_origPivotSetEnableFloating)(self, _cmd, NO);
}
static void ym_forcePivotFloatingStyleZero(id self, SEL _cmd, long long v) {
    if (ym_origPivotSetFloatingStyle) ((void (*)(id, SEL, long long))ym_origPivotSetFloatingStyle)(self, _cmd, 0);
}
static void ym_forceFloatEnableFloatingNO(id self, SEL _cmd, BOOL v) {
    if (ym_origFloatSetEnableFloating) ((void (*)(id, SEL, BOOL))ym_origFloatSetEnableFloating)(self, _cmd, NO);
}
static void ym_forceFloatFloatingStyleZero(id self, SEL _cmd, long long v) {
    if (ym_origFloatSetFloatingStyle) ((void (*)(id, SEL, long long))ym_origFloatSetFloatingStyle)(self, _cmd, 0);
}
static void ym_forceComboOptInNO(id self, SEL _cmd, BOOL v) {
    if (ym_origComboSetOptIn) ((void (*)(id, SEL, BOOL))ym_origComboSetOptIn)(self, _cmd, NO);
}
static void ym_forceSubOptInNO(id self, SEL _cmd, BOOL v) {
    if (ym_origSubSetOptIn) ((void (*)(id, SEL, BOOL))ym_origSubSetOptIn)(self, _cmd, NO);
}
static void ym_forceTabsOptInNO(id self, SEL _cmd, BOOL v) {
    if (ym_origTabsSetOptIn) ((void (*)(id, SEL, BOOL))ym_origTabsSetOptIn)(self, _cmd, NO);
}
static void ym_forceHomeTabsOptInNO(id self, SEL _cmd, BOOL v) {
    if (ym_origHomeTabsSetOptIn) ((void (*)(id, SEL, BOOL))ym_origHomeTabsSetOptIn)(self, _cmd, NO);
}

static void ym_hookedComboUpdateInset(UIView *self, SEL _cmd) {
    if (ym_origComboUpdateInset) ((void (*)(id, SEL))ym_origComboUpdateInset)(self, _cmd);
    double totalH = 0.0, topInset = 0.0;
    UIView *sub = nil;
    @try {
        SEL thSel = sel_registerName("totalHeaderViewsHeight");
        Method thM = class_getInstanceMethod([self class], thSel);
        if (thM && method_getTypeEncoding(thM)[0] == 'd') {
            totalH = ((double (*)(id, SEL))method_getImplementation(thM))(self, thSel);
        }
        SEL tiSel = sel_registerName("targetCollectionViewTopInset");
        Method tiM = class_getInstanceMethod([self class], tiSel);
        if (tiM && method_getTypeEncoding(tiM)[0] == 'd') {
            topInset = ((double (*)(id, SEL))method_getImplementation(tiM))(self, tiSel);
        }
        SEL svSel = sel_registerName("subheaderView");
        Method svM = class_getInstanceMethod([self class], svSel);
        if (svM && method_getTypeEncoding(svM)[0] == '@') {
            sub = ((id (*)(id, SEL))method_getImplementation(svM))(self, svSel);
        }
    } @catch (NSException *ex) {}
    NSString *subInfo = [sub isKindOfClass:[UIView class]]
        ? [NSString stringWithFormat:@"%@(y=%.0f,h=%.0f)", NSStringFromClass([sub class]), sub.frame.origin.y, sub.frame.size.height]
        : @"nil";
    ym_lastHeaderDiag = [NSString stringWithFormat:@"tot=%.0f inset=%.0f sub=%@", totalH, topInset, subInfo];
}

NSString *ym_getUIOverrideDiag(void) {
    return [NSString stringWithFormat:@"UI: classicSwap=%lu(hook=%d) frostedKills=%lu hdr=[%@]",
            (unsigned long)ym_classicSwapCount,
            ym_classicSwapHooked ? 1 : 0,
            (unsigned long)ym_frostedOverrideCount,
            ym_lastHeaderDiag ?: @"none"];
}

// Installed inside didFinishLaunchingWithOptions (AFTER all dylib ctors, including YouPro.dylib!)
// so YouMorphe ALWAYS wins over YouPro's Liquid Glass & frosted pivot bar overrides.
static void ym_installLateOverrides(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        ym_installSponsorBlockTimeHooks();
        YouMorphePrefs *prefs = [YouMorphePrefs shared];
        Class coldCls = objc_getClass("YTColdConfig");
        Class coldImplCls = objc_getClass("YTColdConfigMainAppCoreClientImpl");

        // 1) Kill YouTube's internal Liquid Glass & floating frosted tab bar (verified in 21.51.1 + YouPro.dylib)
        if ([prefs boolForKey:kYMDisableLiquidGlass]) {
            Class glassCls = objc_getClass("M3CLiquidGlass");
            ym_overrideBoolMethod(glassCls, "isLiquidGlassAvailable", NO, YES);
            ym_overrideBoolMethod(glassCls, "computeIsLiquidGlassAvailable", NO, YES);
            ym_frostedOverrideCount += 2;

            Class floatExpCls = objc_getClass("YTFloatingBarExperiment");
            ym_overrideBoolMethod(floatExpCls, "enableFloatingBottomBar", NO, YES);

            ym_overrideBoolMethod(coldImplCls, "ios27EnableLiquidGlass", NO, NO);
            ym_overrideBoolMethod(coldImplCls, "enableModernIaFrostedPivotBar", NO, NO);
            ym_overrideBoolMethod(coldImplCls, "enableModernIaFrostedPivotBarClipped", NO, NO);
            ym_overrideBoolMethod(coldImplCls, "enableModernIaFrostedPivotBarUpdatedBackdrop", NO, NO);
            ym_overrideBoolMethod(coldImplCls, "enableModernIaFrostedPivotBarInvalidateOnMarginChange", NO, NO);
            ym_overrideBoolMethod(coldImplCls, "scheduleModernIaFrostedPivotBarInitializationAfterStartup", NO, NO);
            ym_overrideBoolMethod(coldImplCls, "iosEnablePositionedFloatyBars", NO, NO);
            ym_overrideBoolMethod(coldImplCls, "iosEnableFloatingBottomBar", NO, NO);
            ym_overrideLongZero(coldImplCls, "iosFloatingBarStyle");

            ym_overrideBoolMethod(coldCls, "mainAppCoreClientIos27EnableLiquidGlass", NO, NO);
            ym_overrideBoolMethod(coldCls, "enableLiquidGlassEffect", NO, NO);
            ym_overrideBoolMethod(coldCls, "mainAppCoreClientIosEnablePositionedFloatyBars", NO, NO);
            ym_overrideBoolMethod(coldCls, "crossPlatformCoreClientGlobalConfigIosEnableFloatingBottomBar", NO, NO);
            ym_overrideBoolMethod(coldCls, "mainAppCoreClientEnableModernIaFrostedPivotBar", NO, NO);
            ym_overrideBoolMethod(coldCls, "mainAppCoreClientEnableModernIaFrostedPivotBarClipped", NO, NO);
            ym_overrideBoolMethod(coldCls, "mainAppCoreClientEnableModernIaFrostedPivotBarUpdatedBackdrop", NO, NO);
            ym_overrideBoolMethod(coldCls, "mainAppCoreClientEnableModernIaFrostedPivotBarInvalidateOnMarginChange", NO, NO);
            ym_overrideBoolMethod(coldCls, "mainAppCoreClientScheduleModernIaFrostedPivotBarInitializationAfterStartup", NO, NO);
            ym_overrideBoolMethod(coldCls, "mainAppCoreClientEnableModernIaOpacityPivotBar", NO, NO);
            ym_overrideLongZero(coldCls, "mainAppCoreClientIosFloatingBarStyle");
            ym_overrideLongZero(coldCls, "liquidGlassEffectStyle");

            Class pivotCtrlCls = objc_getClass("YTPivotBarViewController");
            ym_overrideBoolMethod(pivotCtrlCls, "isFrostedPivotBarPermitted", NO, NO);

            Class pivotCls = objc_getClass("YTPivotBarView");
            ym_overrideIdNil(pivotCls, "liquidGlassEffect", "@16@0:8", (IMP)ym_returnNil);
            ym_overrideIdNil(pivotCls, "liquidGlassEffectForPageStyle:", "@24@0:8q16", (IMP)ym_returnNilWithLong);
            ym_overrideBoolMethod(pivotCls, "enableFloatingBar", NO, NO);
            ym_overrideLongZero(pivotCls, "floatingBarStyle");
            ym_overrideForceBoolArgFalse(pivotCls, "setEnableFloatingBar:", &ym_origPivotSetEnableFloating, (IMP)ym_forcePivotEnableFloatingNO);
            ym_overrideForceLongArgZero(pivotCls, "setFloatingBarStyle:", &ym_origPivotSetFloatingStyle, (IMP)ym_forcePivotFloatingStyleZero);

            Class floatingPivotCls = objc_getClass("YTFloatingPivotBarView");
            ym_overrideIdNil(floatingPivotCls, "liquidGlassEffect", "@16@0:8", (IMP)ym_returnNil);
            ym_overrideIdNil(floatingPivotCls, "liquidGlassEffectForPageStyle:", "@24@0:8q16", (IMP)ym_returnNilWithLong);
            ym_overrideBoolMethod(floatingPivotCls, "enableFloatingBar", NO, NO);
            ym_overrideLongZero(floatingPivotCls, "floatingBarStyle");
            ym_overrideForceBoolArgFalse(floatingPivotCls, "setEnableFloatingBar:", &ym_origFloatSetEnableFloating, (IMP)ym_forceFloatEnableFloatingNO);
            ym_overrideForceLongArgZero(floatingPivotCls, "setFloatingBarStyle:", &ym_origFloatSetFloatingStyle, (IMP)ym_forceFloatFloatingStyleZero);

            // Replace YTFloatingPivotBarView with classic flat YTPivotBarView (ytkace 21.51+ pattern)
            if (floatingPivotCls && pivotCls) {
                Class metaFloating = object_getClass(floatingPivotCls);
                Method allocM = class_getInstanceMethod(metaFloating, sel_registerName("allocWithZone:"));
                Method sigM = class_getInstanceMethod(pivotCls, sel_registerName("methodSignatureForSelector:"));
                Method fwdM = class_getInstanceMethod(pivotCls, sel_registerName("forwardInvocation:"));
                if (allocM && sigM && fwdM && method_getTypeEncoding(allocM)[0] == '@') {
                    MSHookMessageEx(metaFloating, sel_registerName("allocWithZone:"), (IMP)ym_hookedFloatingAllocWithZone, &ym_origFloatingAllocWithZone);
                    MSHookMessageEx(pivotCls, sel_registerName("methodSignatureForSelector:"), (IMP)ym_hookedClassicMethodSig, &ym_origClassicMethodSig);
                    MSHookMessageEx(pivotCls, sel_registerName("forwardInvocation:"), (IMP)ym_hookedClassicForwardInv, &ym_origClassicForwardInv);
                    ym_classicSwapHooked = YES;
                }
            }

            // Disable frosted/gradient headers on channel & browse pages (verified in YouTube 21.51.1)
            Class comboVCCCls = objc_getClass("YTHeaderContentComboViewController");
            ym_overrideBoolMethod(comboVCCCls, "frostedSubheaderEnabled", NO, NO);
            ym_overrideBoolMethod(comboVCCCls, "modernIaFrostedTopBarEnabled", NO, NO);
            ym_overrideBoolMethod(comboVCCCls, "frostedHeaderGhostCardOffsetEnabled", NO, NO);
            ym_overrideBoolMethod(comboVCCCls, "optInToFrostedTopBar", NO, NO);
            ym_overrideBoolMethod(comboVCCCls, "optOutOfFrostedPivotBar", YES, NO);

            Class comboCls = objc_getClass("YTHeaderContentComboView");
            ym_overrideBoolMethod(comboCls, "frostedTopBarEnabled", NO, NO);
            ym_overrideBoolMethod(comboCls, "frostedTopBarProgressiveBlurEnabled", NO, NO);
            ym_overrideBoolMethod(comboCls, "gradientFrostingEnabled", NO, NO);
            ym_overrideBoolMethod(comboCls, "isGradientFrostingActive", NO, NO);
            ym_overrideBoolMethod(comboCls, "foxTabFrostingEnabled", NO, NO);
            ym_overrideBoolMethod(comboCls, "optInToFrostedTopBar", NO, NO);
            ym_overrideForceBoolArgFalse(comboCls, "setOptInToFrostedTopBar:", &ym_origComboSetOptIn, (IMP)ym_forceComboOptInNO);
            if (comboCls) {
                Method upM = class_getInstanceMethod(comboCls, sel_registerName("updateCollectionViewContentInset"));
                if (upM && strcmp(method_getTypeEncoding(upM), "v16@0:8") == 0) {
                    MSHookMessageEx(comboCls, sel_registerName("updateCollectionViewContentInset"), (IMP)ym_hookedComboUpdateInset, &ym_origComboUpdateInset);
                }
            }

            Class subCls = objc_getClass("YTSubheaderContainerView");
            ym_overrideBoolMethod(subCls, "frostedSubheaderEnabled", NO, NO);
            ym_overrideBoolMethod(subCls, "frostedSubheaderFlagEnabled", NO, NO);
            ym_overrideBoolMethod(subCls, "frostedTopBarEnabled", NO, NO);
            ym_overrideBoolMethod(subCls, "optInToFrostedTopBar", NO, NO);
            ym_overrideForceBoolArgFalse(subCls, "setOptInToFrostedTopBar:", &ym_origSubSetOptIn, (IMP)ym_forceSubOptInNO);

            Class tabsCls = objc_getClass("YTTabTitlesView");
            ym_overrideBoolMethod(tabsCls, "frostedSubheaderEnabled", NO, NO);
            ym_overrideBoolMethod(tabsCls, "frostedSubheaderFlagEnabled", NO, NO);
            ym_overrideBoolMethod(tabsCls, "optInToFrostedTopBar", NO, NO);
            ym_overrideForceBoolArgFalse(tabsCls, "setOptInToFrostedTopBar:", &ym_origTabsSetOptIn, (IMP)ym_forceTabsOptInNO);

            Class homeTabsCls = objc_getClass("YTHomeTabTitlesView");
            ym_overrideBoolMethod(homeTabsCls, "frostedSubheaderEnabled", NO, NO);
            ym_overrideBoolMethod(homeTabsCls, "frostedSubheaderFlagEnabled", NO, NO);
            ym_overrideBoolMethod(homeTabsCls, "optInToFrostedTopBar", NO, NO);
            ym_overrideForceBoolArgFalse(homeTabsCls, "setOptInToFrostedTopBar:", &ym_origHomeTabsSetOptIn, (IMP)ym_forceHomeTabsOptInNO);
        }

        // 2) Turn off iPad/landscape auto-fullscreen flag natively (zero flash, zero scrim side effects)
        if ([prefs boolForKey:kYMPreventAutoFullscreen]) {
            ym_overrideBoolMethod(coldCls, "iosEnableElevatedPlayerM2PivotLandscapeFullscreen", NO, NO);
            ym_overrideBoolMethod(coldImplCls, "iosEnableElevatedPlayerM2PivotLandscapeFullscreen", NO, NO);
        }
    });
}

static BOOL ym_readBoolIMP(id target, SEL selector) {
    if (!target || !selector) return NO;
    IMP imp = [target methodForSelector:selector];
    if (!imp) return NO;
    BOOL (*fn)(id, SEL) = (BOOL (*)(id, SEL))imp;
    return fn(target, selector);
}

static void ym_recordDefaultsAndApplyOverrides(id globalConfig, id coldConfig, id hotConfig) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        YouMorphePrefs *prefs = [YouMorphePrefs shared];
        NSDictionary<NSString *, id> *instances = @{
            @"YTGlobalConfig": globalConfig ?: [NSNull null],
            @"YTColdConfig": coldConfig ?: [NSNull null],
            @"YTHotConfig": hotConfig ?: [NSNull null],
        };

        // Record true app defaults for curated flags before applying any overrides.
        for (YMCuratedFlag *flag in prefs.curatedFlags) {
            id inst = instances[flag.classNameStr];
            if (!inst || inst == [NSNull null]) continue;
            SEL sel = NSSelectorFromString(flag.selectorName);
            Method m = class_getInstanceMethod([inst class], sel);
            if (!m) continue;
            const char *enc = method_getTypeEncoding(m);
            if (!enc || strcmp(enc, "B16@0:8") != 0) continue;
            BOOL origVal = ym_readBoolIMP(inst, sel);
            [prefs recordRuntimeDefault:origVal forFlag:flag.fullKey];
        }

        // Hook ONLY explicitly overridden flags (untouched flags remain 100% native).
        NSDictionary<NSString *, NSNumber *> *overrides = [prefs allActiveFlagOverrides];
        for (NSString *fullKey in overrides) {
            NSArray<NSString *> *parts = [fullKey componentsSeparatedByString:@"."];
            if (parts.count != 2) continue;
            Class cls = objc_getClass(parts[0].UTF8String);
            if (!cls) continue;
            SEL sel = NSSelectorFromString(parts[1]);
            if (!sel) continue;
            Method m = class_getInstanceMethod(cls, sel);
            if (!m) continue;
            const char *enc = method_getTypeEncoding(m);
            if (!enc || strcmp(enc, "B16@0:8") != 0) continue;

            BOOL forceOn = [overrides[fullKey] boolValue];
            IMP newImp = forceOn ? (IMP)ym_returnTrue : (IMP)ym_returnFalse;
            MSHookMessageEx(cls, sel, newImp, NULL);
        }
    });
}

%hook YTVersionUtils

+ (NSString *)appVersion {
    NSString *ver = %orig;
    if (!ver) return ver;
    // Strip our 4th SideStore update-tracking segment (e.g. "21.51.1.10301" -> "21.51.1")
    // so YouTube internals and API calls always see the exact official app version.
    NSArray<NSString *> *parts = [ver componentsSeparatedByString:@"."];
    if (parts.count == 4 && parts[3].length >= 5) {
        return [[parts subarrayWithRange:NSMakeRange(0, 3)] componentsJoinedByString:@"."];
    }
    return ver;
}

%end

%hook YTAppDelegate

- (BOOL)application:(id)arg1 didFinishLaunchingWithOptions:(id)arg2 {
    // Install late overrides BEFORE %orig (and AFTER YouPro.dylib's constructor has run)
    // so YouTube initializes its tab bar, headers, and player with our settings active.
    ym_installLateOverrides();
    BOOL ret = %orig;
    id globalConfig = nil;
    id coldConfig = nil;
    id hotConfig = nil;
    @try {
        globalConfig = [self valueForKey:@"_globalConfig"];
        coldConfig = [self valueForKey:@"_coldConfig"];
        hotConfig = [self valueForKey:@"_hotConfig"];
    } @catch (NSException *ex) {
        @try {
            id settings = [self valueForKey:@"_settings"];
            globalConfig = [settings valueForKey:@"_globalConfig"];
            coldConfig = [settings valueForKey:@"_coldConfig"];
            hotConfig = [settings valueForKey:@"_hotConfig"];
        } @catch (NSException *ex2) {
            // Safe fallback: skip runtime default capture if ivars change in future YouTube builds.
        }
    }
    ym_recordDefaultsAndApplyOverrides(globalConfig, coldConfig, hotConfig);
    return ret;
}

%end

#pragma mark - Auto-Fullscreen Guard State

static CFTimeInterval ym_lastVideoLoadTime = 0;
static CFTimeInterval ym_lastUserFullscreenIntentTime = 0;
static CFTimeInterval ym_lastLandscapeRotationTime = 0;
static UIDeviceOrientation ym_lastOrientation = UIDeviceOrientationUnknown;
static int ym_lastPlayerViewLayout = -1;
static BOOL ym_didAutoExitForCurrentVideo = NO;
static CFTimeInterval ym_lastTouchLogTime = 0;
__weak static YTWatchController *ym_activeWatchController = nil;

#pragma mark - Active Player Per-Video Quality Bridges

static NSArray<MLFormat *> *ym_sortedUniqueVideoFormats(void) {
    YTPlayerViewController *player = ym_activePlayerVC;
    if (!player || ![player respondsToSelector:@selector(activeVideo)]) return @[];
    @try {
        YTSingleVideoController *video = [player activeVideo];
        if (!video || ![video respondsToSelector:@selector(selectableVideoFormats)]) return @[];
        NSArray<MLFormat *> *formats = [video selectableVideoFormats];
        if (formats.count == 0) return @[];

        NSMutableDictionary<NSString *, MLFormat *> *byLabel = [NSMutableDictionary dictionary];
        for (MLFormat *fmt in formats) {
            if (![fmt respondsToSelector:@selector(qualityLabel)]) continue;
            NSString *label = [fmt qualityLabel];
            if (label.length == 0) continue;
            if (!byLabel[label]) byLabel[label] = fmt;
        }
        return [byLabel.allValues sortedArrayUsingComparator:^NSComparisonResult(MLFormat *a, MLFormat *b) {
            int ra = [a respondsToSelector:@selector(singleDimensionResolution)] ? [a singleDimensionResolution] : 0;
            int rb = [b respondsToSelector:@selector(singleDimensionResolution)] ? [b singleDimensionResolution] : 0;
            if (ra != rb) return ra > rb ? NSOrderedAscending : NSOrderedDescending;
            CGFloat fa = [a respondsToSelector:@selector(FPS)] ? [a FPS] : 0;
            CGFloat fb = [b respondsToSelector:@selector(FPS)] ? [b FPS] : 0;
            if (fabs(fa - fb) > 0.1) return fa > fb ? NSOrderedAscending : NSOrderedDescending;
            return [[b qualityLabel] compare:[a qualityLabel]];
        }];
    } @catch (NSException *ex) {
        return @[];
    }
}

NSArray<NSString *> *ym_getCurrentVideoQualityLabels(void) {
    NSArray<MLFormat *> *sorted = ym_sortedUniqueVideoFormats();
    NSMutableArray<NSString *> *labels = [NSMutableArray arrayWithCapacity:sorted.count];
    for (MLFormat *fmt in sorted) {
        NSString *lbl = [fmt qualityLabel];
        if (lbl.length > 0) [labels addObject:lbl];
    }
    return labels;
}

NSString *ym_getCurrentVideoSelectedQualityLabel(void) {
    YTPlayerViewController *player = ym_activePlayerVC;
    if (!player || ![player respondsToSelector:@selector(activeVideo)]) return nil;
    @try {
        YTSingleVideoController *video = [player activeVideo];
        if (!video || ![video respondsToSelector:@selector(selectedVideoFormat)]) return nil;
        MLFormat *selected = [video selectedVideoFormat];
        if (selected && [selected respondsToSelector:@selector(qualityLabel)]) {
            return [selected qualityLabel];
        }
    } @catch (NSException *ex) {}
    return nil;
}

BOOL ym_applyCurrentVideoQualityLabel(NSString *label) {
    YTPlayerViewController *player = ym_activePlayerVC;
    if (!player || ![player respondsToSelector:@selector(activeVideo)]) return NO;
    @try {
        YTSingleVideoController *video = [player activeVideo];
        if (!video || ![video respondsToSelector:@selector(setVideoFormatConstraint:)]) return NO;
        Class constraintCls = objc_getClass("MLQuickMenuVideoQualitySettingFormatConstraint");
        if (!constraintCls) return NO;
        MLQuickMenuVideoQualitySettingFormatConstraint *fc = [constraintCls alloc];
        if (![fc respondsToSelector:@selector(initWithVideoQualitySetting:formatSelectionReason:qualityLabel:)]) {
            return NO;
        }
        int mode = label.length > 0 ? 3 : 0; // 3 = exact label, 0 = Auto
        fc = [fc initWithVideoQualitySetting:mode formatSelectionReason:2 qualityLabel:label];
        [video setVideoFormatConstraint:fc];
        return YES;
    } @catch (NSException *ex) {
        return NO;
    }
}

static void ym_orientationChanged(NSNotification *note) {
    UIDeviceOrientation current = [UIDevice currentDevice].orientation;
    if (UIDeviceOrientationIsValidInterfaceOrientation(current)) {
        if (UIDeviceOrientationIsLandscape(current) && !UIDeviceOrientationIsLandscape(ym_lastOrientation)) {
            ym_lastLandscapeRotationTime = CACurrentMediaTime();
            [[YouMorphePrefs shared] logFullscreenEvent:@"deviceRotatedToLandscape"];
        }
        ym_lastOrientation = current;
    }
}

static BOOL ym_shouldBlockFullscreen(NSString *source) {
    YouMorphePrefs *prefs = [YouMorphePrefs shared];
    CFTimeInterval now = CACurrentMediaTime();
    CFTimeInterval elapsed = ym_lastVideoLoadTime > 0 ? (now - ym_lastVideoLoadTime) : 999.0;
    double guard = [prefs doubleForKey:kYMAutoFullscreenGuardSeconds];

    BOOL userIntent = (ym_lastUserFullscreenIntentTime > 0 && (now - ym_lastUserFullscreenIntentTime) < 2.0);
    BOOL rotatedAfterLoad = (ym_lastLandscapeRotationTime >= ym_lastVideoLoadTime &&
                             ym_lastLandscapeRotationTime > 0 &&
                             (now - ym_lastLandscapeRotationTime) < 2.0);

    if (![prefs boolForKey:kYMPreventAutoFullscreen]) {
        [prefs logFullscreenEvent:[NSString stringWithFormat:@"ALLOWED (guard off) %@ (%.2fs after load)", source, elapsed]];
        return NO;
    }

    if (userIntent) {
        [prefs logFullscreenEvent:[NSString stringWithFormat:@"ALLOWED (user tap) %@ (%.2fs after load)", source, elapsed]];
        return NO;
    }

    if (rotatedAfterLoad) {
        [prefs logFullscreenEvent:[NSString stringWithFormat:@"ALLOWED (device rotate) %@ (%.2fs after load)", source, elapsed]];
        return NO;
    }

    if (ym_lastVideoLoadTime > 0 && elapsed < guard) {
        [prefs logFullscreenEvent:[NSString stringWithFormat:@"BLOCKED %@ (%.2fs < %.1fs guard)", source, elapsed, guard]];
        return YES;
    }

    [prefs logFullscreenEvent:[NSString stringWithFormat:@"ALLOWED (past guard) %@ (%.2fs >= %.1fs)", source, elapsed, guard]];
    return NO;
}

#pragma mark - Settings Integration (Classic + Cairo Grouped Settings)

%hook YTAppSettingsPresentationData

+ (NSArray<NSNumber *> *)settingsCategoryOrder {
    NSArray<NSNumber *> *order = %orig;
    if (!order) return order;
    NSMutableArray<NSNumber *> *mutableOrder = [order mutableCopy];

    if ([[YouMorphePrefs shared] boolForKey:kYMHideRawABSection]) {
        [mutableOrder removeObject:@(kYTABConfigSectionID)];
    }

    if (![mutableOrder containsObject:@(kYouMorpheSectionID)]) {
        NSUInteger insertIndex = [mutableOrder indexOfObject:@(1)];
        if (insertIndex != NSNotFound) {
            [mutableOrder insertObject:@(kYouMorpheSectionID) atIndex:insertIndex + 1];
        } else {
            [mutableOrder insertObject:@(kYouMorpheSectionID) atIndex:0];
        }
    }
    return [mutableOrder copy];
}

%end

%hook YTAppSettingsGroupPresentationData

+ (NSArray<YTSettingsGroupData *> *)orderedGroups {
    NSArray<YTSettingsGroupData *> *groups = %orig;
    if (!groups) return groups;
    NSMutableArray<YTSettingsGroupData *> *mutableGroups = [groups mutableCopy];
    Class groupCls = %c(YTSettingsGroupData);
    if (groupCls) {
        BOOL alreadyPresent = NO;
        for (id g in mutableGroups) {
            @try {
                if ([[g valueForKey:@"type"] unsignedIntegerValue] == kYouMorpheGroupType) {
                    alreadyPresent = YES;
                    break;
                }
            } @catch (NSException *ex) {}
        }
        if (!alreadyPresent) {
            YTSettingsGroupData *morpheGroup = [[groupCls alloc] initWithGroupType:kYouMorpheGroupType];
            if (morpheGroup) {
                [mutableGroups insertObject:morpheGroup atIndex:0];
            }
        }
    }
    return [mutableGroups copy];
}

%end

%hook YTSettingsGroupData

- (NSString *)titleForSettingGroupType:(NSUInteger)type {
    if (type == kYouMorpheGroupType) {
        return @"Morphe";
    }
    return %orig;
}

- (NSArray<NSNumber *> *)orderedCategoriesForGroupType:(NSUInteger)type {
    if (type == kYouMorpheGroupType) {
        return @[@(kYouMorpheSectionID)];
    }
    NSArray<NSNumber *> *cats = %orig;
    if (cats && [[YouMorphePrefs shared] boolForKey:kYMHideRawABSection] && [cats containsObject:@(kYTABConfigSectionID)]) {
        NSMutableArray<NSNumber *> *filtered = [cats mutableCopy];
        [filtered removeObject:@(kYTABConfigSectionID)];
        return [filtered copy];
    }
    return cats;
}

%end

%hook YTSettingsSectionItemManager

%new
- (void)ym_updateMorpheSection {
    YTSettingsViewController *delegate = nil;
    @try {
        delegate = [self valueForKey:@"_dataDelegate"];
    } @catch (NSException *ex) {
        return;
    }
    if (!delegate) return;

    Class itemCls = %c(YTSettingsSectionItem);
    if (!itemCls) return;

    YTSettingsSectionItem *openItem = [itemCls itemWithTitle:@"Morphe Settings"
                                            titleDescription:@"Plain-English settings, auto-fullscreen fix, curated A/B & backup"
                                     accessibilityIdentifier:@"YouMorpheSettingsEntry"
                                             detailTextBlock:nil
                                                 selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
                                                     ym_presentMorpheSettings();
                                                     return YES;
                                                 }];
    NSMutableArray *items = openItem ? [NSMutableArray arrayWithObject:openItem] : [NSMutableArray array];

    if ([delegate respondsToSelector:@selector(setSectionItems:forCategory:title:icon:titleDescription:headerHidden:)]) {
        YTIIcon *icon = [%c(YTIIcon) new];
        icon.iconType = kYTIconTune;
        [delegate setSectionItems:items
                      forCategory:kYouMorpheSectionID
                            title:@"Morphe Settings"
                             icon:icon
                 titleDescription:nil
                     headerHidden:NO];
    } else if ([delegate respondsToSelector:@selector(setSectionItems:forCategory:title:titleDescription:headerHidden:)]) {
        [delegate setSectionItems:items
                      forCategory:kYouMorpheSectionID
                            title:@"Morphe Settings"
                 titleDescription:nil
                     headerHidden:NO];
    }
}

- (void)updateSectionForCategory:(NSUInteger)category withEntry:(id)entry {
    if (category == kYouMorpheSectionID) {
        [self ym_updateMorpheSection];
        return;
    }
    if (category == kYTABConfigSectionID && [[YouMorphePrefs shared] boolForKey:kYMHideRawABSection]) {
        YTSettingsViewController *delegate = nil;
        @try {
            delegate = [self valueForKey:@"_dataDelegate"];
        } @catch (NSException *ex) {}
        if ([delegate respondsToSelector:@selector(setSectionItems:forCategory:title:titleDescription:headerHidden:)]) {
            [delegate setSectionItems:[NSMutableArray array]
                          forCategory:kYTABConfigSectionID
                                title:@""
                     titleDescription:nil
                         headerHidden:YES];
        }
        return;
    }
    %orig;
}

%end

#pragma mark - User Fullscreen Action Detection (Version-Resilient)

%hook UIApplication

- (BOOL)sendAction:(SEL)action to:(id)target from:(id)sender forEvent:(UIEvent *)event {
    if (action) {
        const char *name = sel_getName(action);
        if (name && (strcasestr(name, "fullscreen") || strcasestr(name, "full_screen"))) {
            ym_lastUserFullscreenIntentTime = CACurrentMediaTime();
            [[YouMorphePrefs shared] logFullscreenEvent:[NSString stringWithFormat:@"userAction %s", name]];
        }
    }
    return %orig;
}

%end

#pragma mark - Player & Auto-Fullscreen Prevention Hooks

static BOOL ym_isPlayerCurrentlyFullscreen(YTPlayerViewController *player) {
    if (!player) return NO;
    @try {
        id overlay = [player activeVideoPlayerOverlay];
        if (overlay && [overlay respondsToSelector:@selector(isFullscreen)]) {
            return [(YTMainAppVideoPlayerOverlayViewController *)overlay isFullscreen];
        }
    } @catch (NSException *ex) {}
    return (ym_lastPlayerViewLayout == 3);
}

static void ym_safeExitFullscreen(YTPlayerViewController *player, NSString *reason) {
    YouMorphePrefs *prefs = [YouMorphePrefs shared];
    @try {
        id watch = ym_activeWatchController;
        if (!watch && player) {
            @try {
                watch = [player valueForKey:@"_UIDelegate"];
            } @catch (NSException *ex) {}
        }
        if (watch && [watch respondsToSelector:@selector(showSmallScreen)]) {
            [prefs logFullscreenEvent:[NSString stringWithFormat:@"AUTO-EXIT via showSmallScreen (%@)", reason]];
            [(YTWatchController *)watch showSmallScreen];
            return;
        }
        id overlay = player ? [player activeVideoPlayerOverlay] : nil;
        if (overlay && [overlay respondsToSelector:@selector(isFullscreen)] &&
            [(YTMainAppVideoPlayerOverlayViewController *)overlay isFullscreen] &&
            [overlay respondsToSelector:@selector(didPressToggleFullscreen)]) {
            [prefs logFullscreenEvent:[NSString stringWithFormat:@"AUTO-EXIT via overlay.didPressToggleFullscreen (%@)", reason]];
            [(YTMainAppVideoPlayerOverlayViewController *)overlay didPressToggleFullscreen];
            return;
        }
        [prefs logFullscreenEvent:[NSString stringWithFormat:@"AUTO-EXIT skipped: no safe exit selector (%@)", reason]];
    } @catch (NSException *ex) {
        [prefs logFullscreenEvent:[NSString stringWithFormat:@"AUTO-EXIT exception: %@", ex.reason]];
    }
}

%hook YTWatchController

- (void)showFullScreen {
    ym_activeWatchController = self;
    if (ym_shouldBlockFullscreen(@"YTWatchController.showFullScreen")) {
        return;
    }
    %orig;
}

- (void)showSmallScreen {
    ym_activeWatchController = self;
    [[YouMorphePrefs shared] logFullscreenEvent:@"YTWatchController.showSmallScreen"];
    %orig;
}

%end

%hook YTWatchLayerViewController

// Cleanest gatekeeper in YouTube 21.51.1:
// Returning NO here tells YouTube's OWN watch-layer logic not to auto-present fullscreen
// during the video-open guard window — so the dark scrim/zIndex/layout state never gets
// half-initialized (fixing the dark un-minimized player when tapping a channel!).
- (BOOL)shouldPresentFullScreen {
    BOOL orig = %orig;
    if (orig && ym_shouldBlockFullscreen(@"YTWatchLayerViewController.shouldPresentFullScreen")) {
        [[YouMorphePrefs shared] logFullscreenEvent:@"CLEAN GATE shouldPresentFullScreen -> NO"];
        return NO;
    }
    return orig;
}

// Always call %orig on presentFullScreenAnimated: and setFullscreen: so YouTube's
// transition scrim, z-index, and minimize-on-channel-tap state machine never desync!
- (void)presentFullScreenAnimated:(BOOL)animated
                   forceLandscape:(BOOL)forceLandscape
                   buttonBehavior:(long long)buttonBehavior
                       completion:(void (^)(void))completion {
    [[YouMorphePrefs shared] logFullscreenEvent:[NSString stringWithFormat:@"presentFullScreenAnimated:%d forceLand:%d btn:%lld", animated, forceLandscape, buttonBehavior]];
    %orig;
}

- (void)didExpandWatchFlowWithGestureType:(int)gestureType {
    [[YouMorphePrefs shared] logFullscreenEvent:[NSString stringWithFormat:@"YTWatchLayerViewController.didExpandWatchFlowWithGestureType:%d", gestureType]];
    %orig;
}

%end

%hook YTWatchViewController

- (void)setFullscreen:(BOOL)fullscreen {
    [[YouMorphePrefs shared] logFullscreenEvent:[NSString stringWithFormat:@"YTWatchViewController.setFullscreen:%d", fullscreen]];
    %orig;
}

- (NSUInteger)allowedFullScreenOrientations {
    YouMorphePrefs *prefs = [YouMorphePrefs shared];
    if ([prefs boolForKey:kYMPortraitFullscreen]) {
        return UIInterfaceOrientationMaskAllButUpsideDown;
    }
    if ([prefs boolForKey:kYMForceLandscapeRight]) {
        return UIInterfaceOrientationMaskLandscapeRight;
    }
    return %orig;
}

%end

%hook YTPlayerViewController

- (void)loadWithPlayerTransition:(id)arg1 playbackConfig:(id)arg2 {
    %orig;

    ym_activePlayerVC = self;
    ym_lastVideoLoadTime = CACurrentMediaTime();
    ym_didAutoExitForCurrentVideo = NO;
    YouMorphePrefs *prefs = [YouMorphePrefs shared];
    [prefs logFullscreenEvent:@"YTPlayerViewController.loadWithPlayerTransition"];

    double defaultSpeed = [prefs doubleForKey:kYMDefaultPlaybackSpeed];
    if (defaultSpeed > 0.0) {
        [self performSelector:@selector(ym_applyAutoSpeed) withObject:nil afterDelay:0.75];
    }
    if ([prefs boolForKey:kYMDisableAutoCaptions]) {
        [self performSelector:@selector(ym_turnOffCaptions) withObject:nil afterDelay:1.0];
    }
    if ([prefs boolForKey:kYMOpenShortsAsRegularVideo]) {
        [self performSelector:@selector(ym_openShortAsRegular) withObject:nil afterDelay:0.6];
    }

    NSString *vid = ym_sb_extractVideoID(self);
    if (vid.length > 0) {
        [[YouMorpheSponsorBlock shared] player:self didActivateVideoID:vid];
    }
}

- (void)playbackController:(id)playbackController didActivateVideo:(id)video withPlaybackData:(id)playbackData {
    %orig;
    ym_activePlayerVC = self;
    NSString *vid = ym_sb_extractVideoID(self) ?: ym_sb_extractVideoID(video) ?: ym_sb_extractVideoID(playbackData);
    [[YouMorpheSponsorBlock shared] player:self didActivateVideoID:vid];
}

- (void)didPressToggleFullscreen {
    // NEVER block exiting fullscreen!
    if (ym_isPlayerCurrentlyFullscreen(self)) {
        [[YouMorphePrefs shared] logFullscreenEvent:@"ALLOW exit didPressToggleFullscreen"];
        %orig;
        return;
    }
    if (ym_shouldBlockFullscreen(@"YTPlayerViewController.didPressToggleFullscreen")) {
        return;
    }
    %orig;
}

- (void)setPlayerViewLayout:(int)layout {
    YouMorphePrefs *prefs = [YouMorphePrefs shared];
    int prev = ym_lastPlayerViewLayout;

    // ALWAYS call %orig first so YouTube's internal layout state never desyncs
    // (swallowing layout 3 trapped users inside fullscreen in v1.2.1!).
    %orig;
    ym_activePlayerVC = self;
    ym_lastPlayerViewLayout = layout;
    [[YouMorpheSponsorBlock shared] player:self didChangeLayout:layout];
    [prefs logFullscreenEvent:[NSString stringWithFormat:@"YTPlayerViewController.setPlayerViewLayout:%d (prev:%d)", layout, prev]];

    // Verified on YouTube 21.51.1 iPadOS 27.2.1:
    //   0 = hidden/closed, 1 = miniplayer, 2 = inline watch page, 3 = fullscreen
    if (layout == 0 || layout == 1) {
        ym_didAutoExitForCurrentVideo = NO;
        return;
    }

    if ((prev == -1 || prev == 0 || prev == 1) && layout == 2) {
        ym_lastVideoLoadTime = CACurrentMediaTime();
        ym_didAutoExitForCurrentVideo = NO;
        [prefs logFullscreenEvent:[NSString stringWithFormat:@"videoOpened (%d->2)", prev]];
        return;
    }

    if (layout == 3 && !ym_didAutoExitForCurrentVideo) {
        if ((prev == -1 || prev == 0 || prev == 1) && ym_lastVideoLoadTime <= 0) {
            ym_lastVideoLoadTime = CACurrentMediaTime();
        }
        BOOL shouldExit = ym_shouldBlockFullscreen([NSString stringWithFormat:@"setPlayerViewLayout:%d->3", prev]);
        if (shouldExit) {
            ym_didAutoExitForCurrentVideo = YES;
            if ([prefs boolForKey:kYMLogFullscreenCalls]) {
                NSArray<NSString *> *syms = [NSThread callStackSymbols];
                NSUInteger limit = MIN(syms.count, (NSUInteger)6);
                for (NSUInteger i = 1; i < limit; i++) {
                    [prefs logFullscreenEvent:[NSString stringWithFormat:@"  frame%lu: %@", (unsigned long)i, syms[i]]];
                }
            }
            // Wait briefly for YouTube's transition to settle, then exit cleanly using YouTube's own API.
            // ym_didAutoExitForCurrentVideo ensures this fires AT MOST ONCE per video open.
            __weak YTPlayerViewController *weakPlayer = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                YTPlayerViewController *strongPlayer = weakPlayer;
                if (!strongPlayer || ym_lastPlayerViewLayout != 3) return;
                CFTimeInterval now = CACurrentMediaTime();
                if (ym_lastUserFullscreenIntentTime > 0 && (now - ym_lastUserFullscreenIntentTime) < 2.0) return;
                if (ym_lastLandscapeRotationTime >= ym_lastVideoLoadTime &&
                    ym_lastLandscapeRotationTime > 0 &&
                    (now - ym_lastLandscapeRotationTime) < 2.0) return;
                ym_safeExitFullscreen(strongPlayer, [NSString stringWithFormat:@"%d->3", prev]);
            });
        }
    }
}

%new
- (void)ym_applyAutoSpeed {
    @try {
        double speed = [[YouMorphePrefs shared] doubleForKey:kYMDefaultPlaybackSpeed];
        if (speed <= 0.0) return;
        id overlay = [self activeVideoPlayerOverlay];
        if ([overlay isKindOfClass:NSClassFromString(@"YTMainAppVideoPlayerOverlayViewController")] &&
            [self.view.superview isKindOfClass:NSClassFromString(@"YTWatchView")] &&
            [overlay respondsToSelector:@selector(setPlaybackRate:)]) {
            [(YTMainAppVideoPlayerOverlayViewController *)overlay setPlaybackRate:(CGFloat)speed];
        }
    } @catch (NSException *ex) {}
}

%new
- (void)ym_turnOffCaptions {
    @try {
        if ([self.view.superview isKindOfClass:NSClassFromString(@"YTWatchView")] &&
            [self respondsToSelector:@selector(setActiveCaptionTrack:)]) {
            [self setActiveCaptionTrack:nil];
        }
    } @catch (NSException *ex) {}
}

%new
- (void)ym_openShortAsRegular {
    @try {
        NSString *vid = [self contentVideoID];
        if (vid.length > 0 && [self.parentViewController isKindOfClass:NSClassFromString(@"YTShortsPlayerViewController")]) {
            NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"vnd.youtube://%@", vid]];
            if (url && [[UIApplication sharedApplication] canOpenURL:url]) {
                [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
            }
        }
    } @catch (NSException *ex) {}
}

%end

%hook YTMainAppVideoPlayerOverlayViewController

- (BOOL)allowDoubleTapToSeekGestureRecognizer {
    return [[YouMorphePrefs shared] boolForKey:kYMDisableDoubleTapSeek] ? NO : %orig;
}

- (BOOL)allowTwoFingerDoubleTapGestureRecognizer {
    return [[YouMorphePrefs shared] boolForKey:kYMDisableTwoFingerChapterSeek] ? NO : %orig;
}

- (void)didPressFullscreen:(id)sender {
    ym_lastUserFullscreenIntentTime = CACurrentMediaTime();
    [[YouMorphePrefs shared] logFullscreenEvent:@"userTap didPressFullscreen:"];
    %orig;
}

- (void)didPressFullScreen:(id)sender {
    ym_lastUserFullscreenIntentTime = CACurrentMediaTime();
    [[YouMorphePrefs shared] logFullscreenEvent:@"userTap didPressFullScreen:"];
    %orig;
}

- (void)didPressFullscreenButton:(id)sender {
    ym_lastUserFullscreenIntentTime = CACurrentMediaTime();
    [[YouMorphePrefs shared] logFullscreenEvent:@"userTap didPressFullscreenButton:"];
    %orig;
}

- (void)setPaidContentWithPlayerData:(id)data {
    if ([[YouMorphePrefs shared] boolForKey:kYMHidePaidPromotionCards]) return;
    %orig;
}

- (void)playerOverlayProvider:(id)provider didInsertPlayerOverlay:(YTPlayerOverlay *)overlay {
    if ([[YouMorphePrefs shared] boolForKey:kYMHidePaidPromotionCards] &&
        [overlay respondsToSelector:@selector(overlayIdentifier)] &&
        [[overlay overlayIdentifier] isEqualToString:@"player_overlay_paid_content"]) {
        return;
    }
    %orig;
}

%end

%hook YTInlineMutedPlaybackPlayerOverlayViewController

- (void)setPaidContentWithPlayerData:(id)data {
    if ([[YouMorphePrefs shared] boolForKey:kYMHidePaidPromotionCards]) return;
    %orig;
}

%end

%hook YTCreatorEndscreenView

- (void)setHidden:(BOOL)hidden {
    if ([[YouMorphePrefs shared] boolForKey:kYMHideEndscreenCards]) {
        %orig(YES);
        return;
    }
    %orig;
}

%end

%hook YTFullscreenActionsView

- (BOOL)enabled {
    return [[YouMorphePrefs shared] boolForKey:kYMHideFullscreenActions] ? NO : %orig;
}

- (void)setEnabled:(BOOL)enabled {
    if ([[YouMorphePrefs shared] boolForKey:kYMHideFullscreenActions]) {
        %orig(NO);
        return;
    }
    %orig;
}

%end

%hook YTFullscreenEngagementOverlayController

- (void)setRelatedVideosVisible:(BOOL)visible {
    if ([[YouMorphePrefs shared] boolForKey:kYMHideRelatedOnFinish]) {
        %orig(NO);
        return;
    }
    %orig;
}

%end

%hook YTInlinePlayerBarContainerView

- (void)setPlayerBarAlpha:(CGFloat)alpha {
    if ([[YouMorphePrefs shared] boolForKey:kYMPersistentProgressBar]) {
        %orig(1.0);
        return;
    }
    %orig;
}

- (void)layoutSubviews {
    %orig;
    [[YouMorpheSponsorBlock shared] registerAndLayoutBar:self fullHeight:NO];
}

%end

%hook YTWatchFloatingMiniplayerProgressBarView

- (void)layoutSubviews {
    %orig;
    [[YouMorpheSponsorBlock shared] registerAndLayoutBar:self fullHeight:YES];
}

%end

#pragma mark - Video & Playback Hooks

%hook YTPlaybackConfig

- (void)setStartPlayback:(BOOL)startPlayback {
    if ([[YouMorphePrefs shared] boolForKey:kYMDisableAutoplay]) {
        %orig(NO);
        return;
    }
    %orig;
}

%end

%hook YTMainAppControlsOverlayView

- (void)setAutoplaySwitchButtonRenderer:(id)renderer {
    if ([[YouMorphePrefs shared] boolForKey:kYMHideAutoplaySwitch]) return;
    %orig;
}

- (void)setClosedCaptionsOrSubtitlesButtonAvailable:(BOOL)available {
    if ([[YouMorphePrefs shared] boolForKey:kYMHideSubtitlesButton]) {
        %orig(NO);
        return;
    }
    %orig;
}

%end

%hook YTAnnotationsViewController

- (void)loadFeaturedChannelWatermark {
    if ([[YouMorphePrefs shared] boolForKey:kYMHideChannelWatermark]) return;
    %orig;
}

%end

%hook YTMainAppVideoPlayerOverlayView

- (BOOL)isWatermarkEnabled {
    return [[YouMorphePrefs shared] boolForKey:kYMHideChannelWatermark] ? NO : %orig;
}

%end

#pragma mark - Shorts & Navigation / Feed Hooks

static void ym_filterPivotBarRenderer(YTIPivotBarRenderer *renderer) {
    YouMorphePrefs *prefs = [YouMorphePrefs shared];
    BOOL hideShorts = [prefs boolForKey:kYMHideShortsTab];
    BOOL hideCreate = [prefs boolForKey:kYMHideCreateTab];
    if ((!hideShorts && !hideCreate) || !renderer || ![renderer respondsToSelector:@selector(itemsArray)]) {
        return;
    }

    NSMutableArray<YTIPivotBarSupportedRenderers *> *items = [renderer itemsArray];
    if (!items) return;

    NSIndexSet *toRemove = [items indexesOfObjectsPassingTest:^BOOL(YTIPivotBarSupportedRenderers *entry, NSUInteger idx, BOOL *stop) {
        @try {
            NSString *itemPID = [entry respondsToSelector:@selector(pivotBarItemRenderer)]
                ? [[entry pivotBarItemRenderer] pivotIdentifier]
                : nil;
            NSString *iconPID = [entry respondsToSelector:@selector(pivotBarIconOnlyItemRenderer)]
                ? [[entry pivotBarIconOnlyItemRenderer] pivotIdentifier]
                : nil;
            if (hideShorts && ([itemPID isEqualToString:@"FEshorts"] || [iconPID isEqualToString:@"FEshorts"])) {
                return YES;
            }
            if (hideCreate && ([itemPID isEqualToString:@"FEuploads"] || [iconPID isEqualToString:@"FEuploads"])) {
                return YES;
            }
        } @catch (NSException *ex) {}
        return NO;
    }];
    if (toRemove.count > 0) {
        [items removeObjectsAtIndexes:toRemove];
    }
}

%hook YTPivotBarView

- (void)setRenderer:(YTIPivotBarRenderer *)renderer {
    ym_filterPivotBarRenderer(renderer);
    %orig;
}

%end

// YouTube 21.51+ uses YTFloatingPivotBarView (floating glass tab bar) with the same setRenderer: API.
%hook YTFloatingPivotBarView

- (void)setRenderer:(YTIPivotBarRenderer *)renderer {
    ym_filterPivotBarRenderer(renderer);
    %orig;
}

%end

%hook YTIElementRenderer

- (NSData *)elementData {
    YouMorphePrefs *prefs = [YouMorphePrefs shared];
    BOOL hideShorts = [prefs boolForKey:kYMHideShortsInFeed];
    BOOL hidePlayables = [prefs boolForKey:kYMHidePlayables];

    if (hideShorts || hidePlayables) {
        NSString *desc = [self description];
        if (desc) {
            if (hideShorts &&
                ([desc containsString:@"shorts_shelf.eml"] ||
                 [desc containsString:@"shorts_video_cell.eml"] ||
                 [desc containsString:@"6Shorts"]) &&
                ![desc containsString:@"history*"]) {
                return nil;
            }
            if (hidePlayables) {
                NSString *low = desc.lowercaseString;
                static NSArray<NSString *> *playableTokens = nil;
                static dispatch_once_t onceToken;
                dispatch_once(&onceToken, ^{
                    playableTokens = @[
                        @"playables_shelf", @"playableshelf", @"playable_game",
                        @"playablegame", @"horizontal_gaming_shelf", @"mini_game_card",
                        @"playablesshelfrenderer", @"playableitemrenderer",
                        @"compactboxgamerenderer", @"playablegamerenderer",
                        @"gamecardrenderer", @"gamedetailsrenderer"
                    ];
                });
                for (NSString *tok in playableTokens) {
                    if ([low containsString:tok]) {
                        return nil;
                    }
                }
            }
        }
    }
    return %orig;
}

%end

%hook YTSectionListViewController

- (void)loadWithModel:(id)model {
    if ([[YouMorphePrefs shared] boolForKey:kYMHidePlayables] && model) {
        @try {
            NSMutableArray *contents = [model valueForKey:@"contentsArray"];
            if ([contents isKindOfClass:[NSMutableArray class]] && contents.count > 0) {
                NSIndexSet *removeIdx = [contents indexesOfObjectsPassingTest:^BOOL(id item, NSUInteger idx, BOOL *stop) {
                    @try {
                        NSString *low = [item description].lowercaseString;
                        if (!low) return NO;
                        return [low containsString:@"playablesshelfrenderer"] ||
                               [low containsString:@"playables_shelf"] ||
                               [low containsString:@"playableshelf"] ||
                               [low containsString:@"horizontal_gaming_shelf"] ||
                               [low containsString:@"playable_game"] ||
                               [low containsString:@"mini_game_card"];
                    } @catch (NSException *ex) {
                        return NO;
                    }
                }];
                if (removeIdx.count > 0) {
                    [contents removeObjectsAtIndexes:removeIdx];
                }
            }
        } @catch (NSException *ex) {}
    }
    %orig;
}

%end

%hook MDXPlaybackRouteButtonController

- (BOOL)isPersistentCastIconEnabled {
    return [[YouMorphePrefs shared] boolForKey:kYMHideCastButton] ? NO : %orig;
}

- (void)updateRouteButton:(id)arg1 {
    if ([[YouMorphePrefs shared] boolForKey:kYMHideCastButton]) return;
    %orig;
}

- (void)updateAllRouteButtons {
    if ([[YouMorphePrefs shared] boolForKey:kYMHideCastButton]) return;
    %orig;
}

%end

%hook YTSettings

- (void)setDisableMDXDeviceDiscovery:(BOOL)disabled {
    if ([[YouMorphePrefs shared] boolForKey:kYMHideCastButton]) {
        %orig(YES);
        return;
    }
    %orig;
}

%end

%hook YTRightNavigationButtons

- (void)layoutSubviews {
    %orig;
    YouMorphePrefs *prefs = [YouMorphePrefs shared];
    BOOL hideNotifs = [prefs boolForKey:kYMHideNotificationsButton];
    BOOL hideSearch = [prefs boolForKey:kYMHideSearchButton];
    BOOL hideVoice  = [prefs boolForKey:kYMHideVoiceSearchButton];
    BOOL hideCast   = [prefs boolForKey:kYMHideCastButton];

    if (!hideNotifs && !hideSearch && !hideVoice && !hideCast) return;

    @try {
        if (hideNotifs) {
            UIView *btn = [self valueForKey:@"_notificationButton"];
            if ([btn isKindOfClass:[UIView class]]) btn.hidden = YES;
        }
    } @catch (NSException *ex) {}

    @try {
        if (hideSearch) {
            UIView *btn = [self valueForKey:@"_searchButton"];
            if ([btn isKindOfClass:[UIView class]]) btn.hidden = YES;
        }
    } @catch (NSException *ex) {}

    for (UIView *subview in self.subviews) {
        if (hideCast && [subview.accessibilityIdentifier isEqualToString:@"id.mdx.playbackroute.button"]) {
            subview.hidden = YES;
        }
        NSString *voiceAccessLabel = NSLocalizedString(@"search.voice.access", nil);
        if (hideVoice && subview.accessibilityLabel &&
            ([subview.accessibilityLabel isEqualToString:voiceAccessLabel] ||
             [subview.accessibilityLabel localizedCaseInsensitiveContainsString:@"voice search"])) {
            subview.hidden = YES;
        }
    }
}

%end

%hook YTSearchViewController

- (void)viewDidLoad {
    %orig;
    if ([[YouMorphePrefs shared] boolForKey:kYMHideVoiceSearchButton]) {
        @try {
            [self setValue:@NO forKey:@"_isVoiceSearchAllowed"];
        } @catch (NSException *ex) {}
    }
}

%end

%hook YTHUDMessageView

- (id)initWithMessage:(id)arg1 dismissHandler:(id)arg2 {
    if ([[YouMorphePrefs shared] boolForKey:kYMHideHUDMessages]) return nil;
    return %orig;
}

%end

#pragma mark - Classic Per-Video Quality Picker (PoomSmart/YTClassicVideoQuality pattern)

%hook YTIMediaQualitySettingsHotConfig

%new(B@:)
- (BOOL)enableQuickMenuVideoQualitySettings {
    return ![[YouMorphePrefs shared] boolForKey:kYMClassicPerVideoQuality];
}

- (BOOL)enablePersistentVideoQualitySettings {
    if ([[YouMorphePrefs shared] boolForKey:kYMClassicPerVideoQuality]) return NO;
    return %orig;
}

%end

%hook YTVideoQualitySwitchControllerFactory

- (id)videoQualitySwitchControllerWithParentResponder:(id)responder {
    if ([[YouMorphePrefs shared] boolForKey:kYMClassicPerVideoQuality]) {
        Class originalCls = %c(YTVideoQualitySwitchOriginalController);
        if (originalCls) {
            id instance = [originalCls alloc];
            if ([instance respondsToSelector:@selector(initWithParentResponder:)]) {
                return [instance initWithParentResponder:responder];
            }
        }
    }
    return %orig;
}

%end

%hook YTVideoQualitySwitchOriginalController

%property (nonatomic, strong) id ym_redesignedController;

- (void)setUserSelectableFormats:(NSArray<MLFormat *> *)formats {
    if (![[YouMorphePrefs shared] boolForKey:kYMClassicPerVideoQuality]) {
        %orig;
        return;
    }
    NSArray<MLFormat *> *newFormats = formats;
    @try {
        id video = [self valueForKey:@"_video"];
        id redesigned = [self valueForKey:@"ym_redesignedController"];
        if (!redesigned && video) {
            id scope = [video valueForKey:@"_serviceRegistryScope"];
            Class redesignedCls = %c(YTVideoQualitySwitchRedesignedController);
            if (scope && redesignedCls && [self respondsToSelector:@selector(parentResponder)]) {
                id candidate = [redesignedCls alloc];
                if ([candidate respondsToSelector:@selector(initWithServiceRegistryScope:parentResponder:)]) {
                    redesigned = [candidate initWithServiceRegistryScope:scope parentResponder:[(YTVideoQualitySwitchOriginalController *)self parentResponder]];
                    [self setValue:redesigned forKey:@"ym_redesignedController"];
                }
            }
        }
        if (redesigned) {
            [redesigned setValue:video forKey:@"_video"];
            if ([redesigned respondsToSelector:@selector(addRestrictedFormats:)]) {
                NSArray<MLFormat *> *augmented = [(YTVideoQualitySwitchRedesignedController *)redesigned addRestrictedFormats:formats];
                if (augmented.count > 0) newFormats = augmented;
            }
        }
    } @catch (NSException *ex) {
        newFormats = formats;
    }
    %orig(newFormats);
}

- (void)dealloc {
    @try {
        [self setValue:nil forKey:@"ym_redesignedController"];
    } @catch (NSException *ex) {}
    %orig;
}

%end

static id ym_callNoArgId(id target, SEL sel) {
    if (!target || !sel || ![target respondsToSelector:sel]) return nil;
    id (*fn)(id, SEL) = (id (*)(id, SEL))[target methodForSelector:sel];
    return fn ? fn(target, sel) : nil;
}

static void ym_callOneArgVoid(id target, SEL sel, id arg) {
    if (!target || !sel || ![target respondsToSelector:sel]) return;
    void (*fn)(id, SEL, id) = (void (*)(id, SEL, id))[target methodForSelector:sel];
    if (fn) fn(target, sel, arg);
}

%hook YTMenuController

- (NSMutableArray<YTActionSheetAction *> *)actionsForRenderers:(NSMutableArray *)renderers
                                                      fromView:(UIView *)fromView
                                                         entry:(id)entry
                                                shouldLogItems:(BOOL)shouldLogItems
                                                firstResponder:(id)firstResponder {
    NSMutableArray<YTActionSheetAction *> *actions = %orig;
    if (![[YouMorphePrefs shared] boolForKey:kYMClassicPerVideoQuality] || !actions || !renderers) {
        return actions;
    }
    @try {
        NSUInteger index = [renderers indexOfObjectPassingTest:^BOOL(id renderer, NSUInteger idx, BOOL *stop) {
            @try {
                id er = ym_callNoArgId(renderer, @selector(elementRenderer));
                id opts = ym_callNoArgId(er, @selector(compatibilityOptions));
                if (!opts || ![opts respondsToSelector:@selector(messageForFieldNumber:)]) return NO;
                id (*msgFn)(id, SEL, int) = (id (*)(id, SEL, int))[opts methodForSelector:@selector(messageForFieldNumber:)];
                id ext = msgFn(opts, @selector(messageForFieldNumber:), 396644439);
                NSString *ident = ym_callNoArgId(ext, @selector(menuItemIdentifier));
                if ([ident isKindOfClass:[NSString class]] && [ident isEqualToString:@"menu_item_video_quality"]) {
                    *stop = YES;
                    return YES;
                }
            } @catch (NSException *ex) {}
            return NO;
        }];

        if (index != NSNotFound && index < actions.count && [firstResponder respondsToSelector:@selector(didPressVideoQuality:)]) {
            YTActionSheetAction *action = actions[index];
            __weak id weakResponder = firstResponder;
            __weak UIView *weakFromView = fromView;
            action.handler = ^{
                id strongResponder = weakResponder;
                ym_callOneArgVoid(strongResponder, @selector(didPressVideoQuality:), weakFromView);
            };
            @try {
                UIView *elementView = [action.button valueForKey:@"_elementView"];
                if ([elementView isKindOfClass:[UIView class]]) {
                    elementView.userInteractionEnabled = NO;
                }
            } @catch (NSException *ex) {}
        }
    } @catch (NSException *ex) {}
    return actions;
}

%end

#pragma mark - iPadOS Liquid Glass Channel Tab / Playlist Hit-Test Fix

static BOOL ym_inTabHitTest = NO;

static BOOL ym_isFullScreenGlassContainer(UIView *view) {
    if (!view || view.hidden || view.alpha <= 0.05 || !view.userInteractionEnabled) return NO;
    NSString *clsName = NSStringFromClass([view class]);
    if (!clsName) return NO;
    return [clsName isEqualToString:@"_UIFloatingBarContainerView"] ||
           [clsName isEqualToString:@"_UITouchPassthroughView"];
}

static BOOL ym_isLikelyTabOverlayView(UIView *view) {
    if (!view || view.hidden || view.alpha <= 0.05 || !view.userInteractionEnabled) return NO;
    CGRect b = view.bounds;
    if (b.size.height < 20.0 || b.size.height > 260.0 || b.size.width < 60.0) return NO;

    NSString *clsName = NSStringFromClass([view class]);
    if (!clsName) return NO;
    static NSArray<NSString *> *markers = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        markers = @[
            @"TabTitles", @"ChipCloud", @"FeedHeader", @"PageHeader",
            @"PivotBar", @"Segment", @"Glass", @"VisualEffectView",
            @"FloatingTab", @"HeaderView", @"TabBar", @"ScrollEdge",
            @"Capsule", @"Pill", @"Tabs", @"Tab", @"Header", @"Chip", @"Bar"
        ];
    });
    for (NSString *m in markers) {
        if ([clsName rangeOfString:m options:NSCaseInsensitiveSearch].location != NSNotFound) {
            return YES;
        }
    }
    return NO;
}

static BOOL ym_isChannelTabLabel(NSString *text) {
    if (text.length == 0 || text.length > 64) return NO;
    static NSSet<NSString *> *labels = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        labels = [NSSet setWithArray:@[
            @"home", @"videos", @"shorts", @"live", @"playlists",
            @"playlist", @"podcasts", @"releases", @"community", @"posts",
            @"courses", @"store", @"about"
        ]];
    });
    NSString *lower = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;
    if ([labels containsObject:lower]) return YES;
    // Match YouTube accessibility labels like "Playlists, 4 of 6" or "Playlists, tab, 4 of 6" or "Playlists tab"
    for (NSString *prefix in labels) {
        if ([lower hasPrefix:prefix]) {
            if (lower.length == prefix.length) return YES;
            unichar next = [lower characterAtIndex:prefix.length];
            if (next == ',' || next == ' ' || next == '.' || next == ':') {
                return YES;
            }
        }
    }
    return NO;
}

static BOOL ym_isBarLikeAncestor(UIView *view, int maxLevels) {
    UIView *cur = view;
    for (int i = 0; cur && i < maxLevels; i++) {
        CGRect b = cur.bounds;
        if (b.size.height >= 24.0 && b.size.height <= 96.0 && b.size.width >= 80.0) {
            return YES;
        }
        NSString *cn = NSStringFromClass([cur class]);
        if (cn && ([cn rangeOfString:@"Tab" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                   [cn rangeOfString:@"Pivot" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                   [cn rangeOfString:@"Chip" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                   [cn rangeOfString:@"Segment" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                   [cn rangeOfString:@"Glass" options:NSCaseInsensitiveSearch].location != NSNotFound)) {
            return YES;
        }
        cur = cur.superview;
    }
    return NO;
}

static UIView *ym_findInteractiveTabTarget(UIView *root, CGPoint ptInRoot, int depth, BOOL strictTabOnly) {
    if (!root || root.hidden || root.alpha <= 0.05 || depth > 12) return nil;
    if (!CGRectContainsPoint(root.bounds, ptInRoot)) return nil;

    // Inspect children in reverse z-order first so topmost interactive control wins.
    for (UIView *sub in [root.subviews reverseObjectEnumerator]) {
        CGPoint subPt = [sub convertPoint:ptInRoot fromView:root];
        UIView *found = ym_findInteractiveTabTarget(sub, subPt, depth + 1, strictTabOnly);
        if (found) return found;
    }

    if (root.accessibilityLabel && ym_isChannelTabLabel(root.accessibilityLabel) && root.userInteractionEnabled) {
        return root;
    }
    if ([root isKindOfClass:[UILabel class]]) {
        UILabel *lbl = (UILabel *)root;
        if (ym_isChannelTabLabel(lbl.text)) {
            UIView *p = lbl.superview;
            if (p && p.userInteractionEnabled) return p;
        }
    }
    if (!strictTabOnly || ym_isBarLikeAncestor(root, 3)) {
        if ([root isKindOfClass:[UIControl class]] && root.userInteractionEnabled) {
            return root;
        }
        if ([root isKindOfClass:[UICollectionViewCell class]] && root.userInteractionEnabled) {
            return root;
        }
    }
    return nil;
}

%hook UICollectionView

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (ym_inTabHitTest ||
        ![NSThread isMainThread] ||
        !event ||
        event.type != UIEventTypeTouches ||
        !self.window ||
        self.hidden ||
        self.alpha <= 0.05 ||
        ![[YouMorphePrefs shared] boolForKey:kYMFixChannelTabTouches]) {
        return %orig;
    }

    // Never interfere with short horizontal tab-bar collection views themselves.
    if ([self.collectionViewLayout isKindOfClass:[UICollectionViewFlowLayout class]]) {
        UICollectionViewFlowLayout *fl = (UICollectionViewFlowLayout *)self.collectionViewLayout;
        if (fl.scrollDirection == UICollectionViewScrollDirectionHorizontal && self.bounds.size.height < 96.0) {
            return %orig;
        }
    }

    CGPoint ptInWindow = [self convertPoint:point toView:self.window];
    YouMorphePrefs *prefs = [YouMorphePrefs shared];
    BOOL shouldLogTouch = ([prefs boolForKey:kYMLogFullscreenCalls] &&
                           ptInWindow.y < 320.0 &&
                           (CACurrentMediaTime() - ym_lastTouchLogTime) > 0.35);

    UIView *container = self.superview;
    int levels = 0;
    ym_inTabHitTest = YES;
    @try {
        NSMutableArray<NSString *> *debugHits = shouldLogTouch ? [NSMutableArray array] : nil;
        while (container && ![container isKindOfClass:[UIWindow class]] && levels < 14) {
            for (UIView *sibling in [container.subviews reverseObjectEnumerator]) {
                if (sibling == self || [self isDescendantOfView:sibling] || [sibling isDescendantOfView:self]) {
                    continue;
                }
                CGPoint ptInSibling = [sibling convertPoint:point fromView:self];
                if (!CGRectContainsPoint(sibling.bounds, ptInSibling)) continue;

                NSString *sibCls = NSStringFromClass([sibling class]);
                if (shouldLogTouch && !sibling.hidden && sibling.alpha > 0.05) {
                    [debugHits addObject:[NSString stringWithFormat:@"L%d:%@(h=%.0f,uie=%d)",
                                          levels, sibCls, sibling.bounds.size.height, sibling.userInteractionEnabled]];
                }

                // 1) Full-height iPadOS 27 Liquid Glass containers (_UIFloatingBarContainerView, _UITouchPassthroughView)
                if (ym_isFullScreenGlassContainer(sibling)) {
                    UIView *glassHit = ym_findInteractiveTabTarget(sibling, ptInSibling, 0, YES);
                    if (glassHit && glassHit != self && ![glassHit isDescendantOfView:self]) {
                        [prefs logFullscreenEvent:[NSString stringWithFormat:@"tabHitFix GLASS L%d -> %@ (in %@)",
                                                   levels, NSStringFromClass([glassHit class]), sibCls]];
                        return glassHit;
                    }
                    continue;
                }

                // 2) Channel tab strip rendered as a 48pt _ASDisplayView directly above ASCollectionView
                BOOL isASBarStrip = (levels <= 1 &&
                                     !sibling.hidden &&
                                     sibling.alpha > 0.05 &&
                                     sibling.userInteractionEnabled &&
                                     sibling.bounds.size.height >= 28.0 &&
                                     sibling.bounds.size.height <= 80.0 &&
                                     [sibCls isEqualToString:@"_ASDisplayView"]);

                if (!isASBarStrip && !ym_isLikelyTabOverlayView(sibling)) continue;

                UIView *hit = [sibling hitTest:ptInSibling withEvent:event];
                if (hit && hit != sibling && hit != self && ![hit isDescendantOfView:self]) {
                    [prefs logFullscreenEvent:[NSString stringWithFormat:@"tabHitFix L%d -> %@ (in %@)",
                                               levels, NSStringFromClass([hit class]), sibCls]];
                    return hit;
                }
                UIView *fallback = ym_findInteractiveTabTarget(sibling, ptInSibling, 0, NO);
                if (fallback && fallback != self && ![fallback isDescendantOfView:self]) {
                    [prefs logFullscreenEvent:[NSString stringWithFormat:@"tabHitFix fallback L%d -> %@ (in %@)",
                                               levels, NSStringFromClass([fallback class]), sibCls]];
                    return fallback;
                }
            }
            container = container.superview;
            levels++;
        }
        if (shouldLogTouch && debugHits.count > 0) {
            ym_lastTouchLogTime = CACurrentMediaTime();
            NSString *joined = [[debugHits subarrayWithRange:NSMakeRange(0, MIN(debugHits.count, (NSUInteger)6))] componentsJoinedByString:@", "];
            [prefs logFullscreenEvent:[NSString stringWithFormat:@"topTap(y=%.0f) self=%@ ov=[%@]",
                                       ptInWindow.y, NSStringFromClass([self class]), joined]];
        }
    } @finally {
        ym_inTabHitTest = NO;
    }

    return %orig;
}

%end

#pragma mark - Constructor

%ctor {
    [[UIDevice currentDevice] beginGeneratingDeviceOrientationNotifications];
    ym_lastOrientation = [UIDevice currentDevice].orientation;
    [[NSNotificationCenter defaultCenter] addObserverForName:UIDeviceOrientationDidChangeNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *note) {
                                                      ym_orientationChanged(note);
                                                  }];
    %init;
}
