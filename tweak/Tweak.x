#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <strings.h>

// Minimal zero-conflict companion for YTKACE (v2.0.0):
// 1) Strips our 4th SideStore update-tracking version segment inside YouTube internals
//    (e.g. "21.51.1.30301" -> "21.51.1") so native SideStore Update works on every release.
// 2) Keeps videos inline on open (via shouldPresentFullScreen ONLY) unless the user tapped
//    fullscreen, rotated into landscape, or enabled YTKACE's own Auto-Fullscreen toggle.
// All SponsorBlock, Liquid Glass / Classic Tab Bar, Playables, Shorts, Quality, Speed,
// and Live/HLS features are handled natively by open-source YTKACE.

static CFTimeInterval ym_lastVideoLoadTime = 0;
static CFTimeInterval ym_lastUserFullscreenIntentTime = 0;
static CFTimeInterval ym_lastLandscapeRotationTime = 0;
static UIDeviceOrientation ym_lastOrientation = UIDeviceOrientationUnknown;

%hook YTVersionUtils

+ (NSString *)appVersion {
    NSString *ver = %orig;
    if (!ver) return ver;
    NSArray<NSString *> *parts = [ver componentsSeparatedByString:@"."];
    if (parts.count == 4 && parts[3].length >= 5) {
        return [[parts subarrayWithRange:NSMakeRange(0, 3)] componentsJoinedByString:@"."];
    }
    return ver;
}

%end

%hook UIApplication

- (BOOL)sendAction:(SEL)action to:(id)target from:(id)sender forEvent:(UIEvent *)event {
    if (action) {
        const char *name = sel_getName(action);
        if (name && (strcasestr(name, "fullscreen") || strcasestr(name, "full_screen"))) {
            ym_lastUserFullscreenIntentTime = CACurrentMediaTime();
        }
    }
    return %orig;
}

%end

%hook YTMainAppVideoPlayerOverlayViewController

- (void)didPressFullscreen:(id)sender {
    ym_lastUserFullscreenIntentTime = CACurrentMediaTime();
    %orig;
}

- (void)didPressFullScreen:(id)sender {
    ym_lastUserFullscreenIntentTime = CACurrentMediaTime();
    %orig;
}

- (void)didPressFullscreenButton:(id)sender {
    ym_lastUserFullscreenIntentTime = CACurrentMediaTime();
    %orig;
}

%end

%hook YTPlayerViewController

- (void)loadWithPlayerTransition:(id)arg1 playbackConfig:(id)arg2 {
    ym_lastVideoLoadTime = CACurrentMediaTime();
    %orig;
}

- (void)playbackController:(id)playbackController didActivateVideo:(id)video withPlaybackData:(id)playbackData {
    ym_lastVideoLoadTime = CACurrentMediaTime();
    %orig;
}

%end

%hook YTWatchLayerViewController

- (BOOL)shouldPresentFullScreen {
    BOOL orig = %orig;
    if (!orig) return NO;

    // Step aside completely if the user turned on YTKACE's own Auto-Fullscreen toggle.
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"YTKACE.Preference.Player.AutoFullscreen"]) {
        return YES;
    }

    CFTimeInterval now = CACurrentMediaTime();
    if (ym_lastUserFullscreenIntentTime > 0 && (now - ym_lastUserFullscreenIntentTime) < 2.0) {
        return YES;
    }
    if (ym_lastLandscapeRotationTime >= ym_lastVideoLoadTime &&
        ym_lastLandscapeRotationTime > 0 &&
        (now - ym_lastLandscapeRotationTime) < 2.0) {
        return YES;
    }
    if (ym_lastVideoLoadTime > 0 && (now - ym_lastVideoLoadTime) < 2.5) {
        return NO;
    }
    return YES;
}

%end

%ctor {
    [[UIDevice currentDevice] beginGeneratingDeviceOrientationNotifications];
    ym_lastOrientation = [UIDevice currentDevice].orientation;
    [[NSNotificationCenter defaultCenter] addObserverForName:UIDeviceOrientationDidChangeNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *note) {
        UIDeviceOrientation current = [UIDevice currentDevice].orientation;
        if (UIDeviceOrientationIsValidInterfaceOrientation(current)) {
            if (UIDeviceOrientationIsLandscape(current) && !UIDeviceOrientationIsLandscape(ym_lastOrientation)) {
                ym_lastLandscapeRotationTime = CACurrentMediaTime();
            }
            ym_lastOrientation = current;
        }
    }];
    %init;
}
