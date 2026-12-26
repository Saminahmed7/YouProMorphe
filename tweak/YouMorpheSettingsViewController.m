#import "YouMorpheSettingsViewController.h"
#import "YouMorphePrefs.h"
#import "YouMorpheSponsorBlock.h"

#pragma mark - Row Model

typedef NS_ENUM(NSInteger, YMRowKind) {
    YMRowKindSwitch,
    YMRowKindPicker,
    YMRowKindAction,
    YMRowKindFlag,
    YMRowKindInfo,
};

@interface YMRow : NSObject
@property (nonatomic, assign) YMRowKind kind;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy, nullable) NSString *subtitle;
@property (nonatomic, copy) NSString *categoryTitle;
@property (nonatomic, copy, nullable) NSString *prefKey;
@property (nonatomic, assign) BOOL requiresRestart;
@property (nonatomic, assign) BOOL destructive;
@property (nonatomic, copy, nullable) NSString * (^detailBlock)(void);
@property (nonatomic, copy, nullable) void (^actionBlock)(UITableViewCell *cell, NSIndexPath *indexPath);
// For flag rows
@property (nonatomic, copy, nullable) NSString *flagFullKey;
@property (nonatomic, assign) BOOL flagIsCustom;
@property (nonatomic, assign) BOOL flagAvailable;
@end

@implementation YMRow
@end

@interface YMSection : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy, nullable) NSString *footer;
@property (nonatomic, strong) NSArray<YMRow *> *rows;
@end

@implementation YMSection
@end

#pragma mark - SponsorBlock Category Modes Sub-Page

@interface YMSponsorCategoriesViewController : UITableViewController
@end

@implementation YMSponsorCategoriesViewController {
    NSArray<YMSponsorCategoryDef *> *_categories;
}

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Segment Categories";
    self.tableView.cellLayoutMarginsFollowReadableWidth = YES;
    _categories = [YouMorpheSponsorBlock allCategories];
}

- (UIImage *)colorDotImage:(UIColor *)color {
    CGSize size = CGSizeMake(18, 18);
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(ctx, color.CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(2, 2, 14, 14));
    CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithWhite:1.0 alpha:0.35].CGColor);
    CGContextSetLineWidth(ctx, 1.0);
    CGContextStrokeEllipseInRect(ctx, CGRectMake(2, 2, 14, 14));
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _categories.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @"Choose how each SponsorBlock segment is handled";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"Colors match Morphe / SponsorBlock on the timeline. Highlights always display as markers on the seekbar and are never skipped.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellId = @"YMSBCatCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellId];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellId];
        cell.textLabel.numberOfLines = 0;
        cell.detailTextLabel.numberOfLines = 0;
    }
    YMSponsorCategoryDef *def = _categories[indexPath.row];
    cell.textLabel.text = def.title;
    cell.detailTextLabel.text = def.summary;
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.imageView.image = [self colorDotImage:def.color];

    YMSponsorAction action = (YMSponsorAction)[[YouMorphePrefs shared] sponsorActionForCategory:def.categoryID];
    UILabel *badge = [[UILabel alloc] init];
    badge.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    badge.text = [YouMorpheSponsorBlock labelForAction:action];
    switch (action) {
        case YMSponsorActionAutoSkip:    badge.textColor = [UIColor systemGreenColor]; break;
        case YMSponsorActionManual:      badge.textColor = [UIColor systemOrangeColor]; break;
        case YMSponsorActionSeekbarOnly: badge.textColor = [UIColor systemBlueColor]; break;
        case YMSponsorActionDisabled:    badge.textColor = [UIColor secondaryLabelColor]; break;
    }
    [badge sizeToFit];
    cell.accessoryView = badge;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    YMSponsorCategoryDef *def = _categories[indexPath.row];
    BOOL isHighlight = [def.categoryID isEqualToString:@"poi_highlight"];
    YMSponsorAction current = (YMSponsorAction)[[YouMorphePrefs shared] sponsorActionForCategory:def.categoryID];

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:def.title
                                                                   message:def.summary
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    NSArray<NSNumber *> *choices = isHighlight
        ? @[@(YMSponsorActionSeekbarOnly), @(YMSponsorActionDisabled)]
        : @[@(YMSponsorActionAutoSkip), @(YMSponsorActionManual), @(YMSponsorActionSeekbarOnly), @(YMSponsorActionDisabled)];
    for (NSNumber *choice in choices) {
        YMSponsorAction act = (YMSponsorAction)choice.integerValue;
        NSString *label = [YouMorpheSponsorBlock labelForAction:act];
        if (act == current) label = [NSString stringWithFormat:@"%@  ✓", label];
        [sheet addAction:[UIAlertAction actionWithTitle:label style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [[YouMorphePrefs shared] setSponsorAction:act forCategory:def.categoryID];
            [weakSelf.tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    sheet.popoverPresentationController.sourceView = cell ?: self.view;
    sheet.popoverPresentationController.sourceRect = cell ? cell.bounds : CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:sheet animated:YES completion:nil];
}

@end

#pragma mark - Curated & Custom A/B Flags Sub-Page

@interface YMCuratedFlagsViewController : UITableViewController
@end

@implementation YMCuratedFlagsViewController {
    NSArray<YMSection *> *_sections;
}

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Curated A/B Features";
    self.tableView.cellLayoutMarginsFollowReadableWidth = YES;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                                                           target:self
                                                                                           action:@selector(promptAddCustomFlag)];
    [self reloadSections];
}

- (void)reloadSections {
    YouMorphePrefs *prefs = [YouMorphePrefs shared];
    NSMutableArray<YMSection *> *result = [NSMutableArray array];

    // Group curated flags preserving order
    NSMutableArray<NSString *> *catOrder = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSMutableArray<YMRow *> *> *buckets = [NSMutableDictionary dictionary];

    for (YMCuratedFlag *flag in prefs.curatedFlags) {
        if (!buckets[flag.category]) {
            [catOrder addObject:flag.category];
            buckets[flag.category] = [NSMutableArray array];
        }
        BOOL avail = [prefs isSelectorAvailableForFlag:flag.fullKey];
        YMRow *row = [[YMRow alloc] init];
        row.kind = YMRowKindFlag;
        row.title = flag.title;
        row.subtitle = avail ? flag.summary : [NSString stringWithFormat:@"Not present in this YouTube version (%@).", flag.fullKey];
        row.categoryTitle = flag.category;
        row.flagFullKey = flag.fullKey;
        row.flagIsCustom = NO;
        row.flagAvailable = avail;
        row.requiresRestart = flag.requiresRestart;
        [buckets[flag.category] addObject:row];
    }

    for (NSString *cat in catOrder) {
        YMSection *sec = [[YMSection alloc] init];
        sec.title = cat;
        sec.rows = buckets[cat];
        [result addObject:sec];
    }

    // Custom user-added flags
    NSDictionary *customDict = [[NSUserDefaults standardUserDefaults] objectForKey:[@"YM_" stringByAppendingString:kYMCustomFlagsKey]];
    if ([customDict isKindOfClass:[NSDictionary class]] && customDict.count > 0) {
        NSMutableArray<YMRow *> *customRows = [NSMutableArray array];
        NSArray<NSString *> *keys = [customDict.allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
        for (NSString *fullKey in keys) {
            BOOL avail = [prefs isSelectorAvailableForFlag:fullKey];
            YMRow *row = [[YMRow alloc] init];
            row.kind = YMRowKindFlag;
            row.title = fullKey;
            row.subtitle = avail ? @"Custom override (swipe left to delete)." : @"Flag not found in this YouTube version.";
            row.categoryTitle = @"Custom Flag Overrides";
            row.flagFullKey = fullKey;
            row.flagIsCustom = YES;
            row.flagAvailable = avail;
            row.requiresRestart = YES;
            [customRows addObject:row];
        }
        YMSection *sec = [[YMSection alloc] init];
        sec.title = @"Custom Flag Overrides";
        sec.footer = @"Only explicitly overridden flags are touched; everything else stays at YouTube's default.";
        sec.rows = customRows;
        [result addObject:sec];
    } else {
        YMSection *sec = [[YMSection alloc] init];
        sec.title = @"Custom Flag Overrides";
        sec.footer = @"Tap + to override a specific flag (format: YTColdConfig.flagName) without enabling the cluttered raw A/B menu.";
        YMRow *hint = [[YMRow alloc] init];
        hint.kind = YMRowKindInfo;
        hint.title = @"No custom overrides added";
        hint.subtitle = @"Verified defaults above stay untouched unless you change them from Default.";
        sec.rows = @[hint];
        [result addObject:sec];
    }

    _sections = result;
    [self.tableView reloadData];
}

- (void)promptAddCustomFlag {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Add Custom Flag Override"
                                                                   message:@"Enter a flag like YTColdConfig.someBooleanFlagName"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"YTColdConfig.flagName";
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Force ON" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf addCustomFlagKey:alert.textFields.firstObject.text state:YMFlagOverrideOn];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Force OFF" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [weakSelf addCustomFlagKey:alert.textFields.firstObject.text state:YMFlagOverrideOff];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)addCustomFlagKey:(NSString *)rawKey state:(YMFlagOverrideState)state {
    NSString *trimmed = [rawKey stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSArray<NSString *> *parts = [trimmed componentsSeparatedByString:@"."];
    if (parts.count != 2 ||
        !([parts[0] isEqualToString:@"YTColdConfig"] || [parts[0] isEqualToString:@"YTHotConfig"] || [parts[0] isEqualToString:@"YTGlobalConfig"]) ||
        parts[1].length == 0) {
        UIAlertController *err = [UIAlertController alertControllerWithTitle:@"Invalid Flag Format"
                                                                     message:@"Use ClassName.methodName where ClassName is YTColdConfig, YTHotConfig, or YTGlobalConfig."
                                                              preferredStyle:UIAlertControllerStyleAlert];
        [err addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:err animated:YES completion:nil];
        return;
    }
    [[YouMorphePrefs shared] setOverrideState:state forFlag:trimmed isCustom:YES];
    [self reloadSections];
    [self showRestartPrompt];
}

- (void)showRestartPrompt {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Restart Recommended"
                                                                   message:@"A/B flag overrides apply the next time YouTube launches."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Later" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Restart Now" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        exit(0);
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return _sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _sections[section].rows.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return _sections[section].title;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return _sections[section].footer;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellId = @"YMFlagCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellId];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellId];
        cell.textLabel.numberOfLines = 0;
        cell.detailTextLabel.numberOfLines = 0;
    }

    YMRow *row = _sections[indexPath.section].rows[indexPath.row];
    cell.textLabel.text = row.title;
    cell.detailTextLabel.text = row.subtitle;
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];

    if (row.kind == YMRowKindInfo) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.accessoryView = nil;
        cell.accessoryType = UITableViewCellAccessoryNone;
        cell.textLabel.textColor = [UIColor secondaryLabelColor];
        return cell;
    }

    cell.textLabel.textColor = row.flagAvailable ? [UIColor labelColor] : [UIColor tertiaryLabelColor];
    cell.selectionStyle = row.flagAvailable ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;

    YMFlagOverrideState state = [[YouMorphePrefs shared] overrideStateForFlag:row.flagFullKey isCustom:row.flagIsCustom];
    UILabel *badge = [[UILabel alloc] init];
    badge.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    if (!row.flagAvailable) {
        badge.text = @"N/A";
        badge.textColor = [UIColor tertiaryLabelColor];
    } else if (state == YMFlagOverrideOn) {
        badge.text = @"Force ON";
        badge.textColor = [UIColor systemGreenColor];
    } else if (state == YMFlagOverrideOff) {
        badge.text = @"Force OFF";
        badge.textColor = [UIColor systemRedColor];
    } else {
        badge.text = @"Default";
        badge.textColor = [UIColor secondaryLabelColor];
    }
    [badge sizeToFit];
    cell.accessoryView = badge;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    YMRow *row = _sections[indexPath.section].rows[indexPath.row];
    if (row.kind != YMRowKindFlag || !row.flagAvailable) return;

    NSNumber *rtDefault = [[YouMorphePrefs shared] runtimeDefaultForFlag:row.flagFullKey];
    NSString *defaultLabel = rtDefault ? [NSString stringWithFormat:@"App Default (currently %@)", rtDefault.boolValue ? @"ON" : @"OFF"] : @"App Default (untouched)";

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:row.title
                                                                   message:row.flagFullKey
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    void (^pick)(YMFlagOverrideState) = ^(YMFlagOverrideState st) {
        [[YouMorphePrefs shared] setOverrideState:st forFlag:row.flagFullKey isCustom:row.flagIsCustom];
        [weakSelf.tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
        [weakSelf showRestartPrompt];
    };

    [sheet addAction:[UIAlertAction actionWithTitle:defaultLabel style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        pick(YMFlagOverrideDefault);
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Force ON" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        pick(YMFlagOverrideOn);
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Force OFF" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        pick(YMFlagOverrideOff);
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];

    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    sheet.popoverPresentationController.sourceView = cell ?: self.view;
    sheet.popoverPresentationController.sourceRect = cell ? cell.bounds : CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:sheet animated:YES completion:nil];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    YMRow *row = _sections[indexPath.section].rows[indexPath.row];
    return (row.kind == YMRowKindFlag && row.flagIsCustom);
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        YMRow *row = _sections[indexPath.section].rows[indexPath.row];
        [[YouMorphePrefs shared] removeCustomFlag:row.flagFullKey];
        [self reloadSections];
    }
}

@end

#pragma mark - Diagnostics Viewer

@interface YMDiagnosticsViewController : UIViewController
@end

@implementation YMDiagnosticsViewController {
    UITextView *_textView;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Diagnostics";
    self.view.backgroundColor = [UIColor systemBackgroundColor];

    UIBarButtonItem *copyItem = [[UIBarButtonItem alloc] initWithTitle:@"Copy"
                                                                 style:UIBarButtonItemStylePlain
                                                                target:self
                                                                action:@selector(copyReport)];
    UIBarButtonItem *clearItem = [[UIBarButtonItem alloc] initWithTitle:@"Clear Log"
                                                                  style:UIBarButtonItemStylePlain
                                                                 target:self
                                                                 action:@selector(clearLogs)];
    self.navigationItem.rightBarButtonItems = @[copyItem, clearItem];

    _textView = [[UITextView alloc] init];
    _textView.translatesAutoresizingMaskIntoConstraints = NO;
    _textView.editable = NO;
    _textView.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    _textView.backgroundColor = [UIColor systemBackgroundColor];
    _textView.textColor = [UIColor labelColor];
    _textView.text = [[YouMorphePrefs shared] diagnosticsReport];
    [self.view addSubview:_textView];

    [NSLayoutConstraint activateConstraints:@[
        [_textView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [_textView.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:8],
        [_textView.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-8],
        [_textView.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor],
    ]];
}

- (void)copyReport {
    [UIPasteboard generalPasteboard].string = _textView.text ?: @"";
    UIAlertController *ok = [UIAlertController alertControllerWithTitle:@"Copied"
                                                                message:@"Diagnostics report copied to clipboard."
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ok addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ok animated:YES completion:nil];
}

- (void)clearLogs {
    [[YouMorphePrefs shared] clearFullscreenLogs];
    _textView.text = [[YouMorphePrefs shared] diagnosticsReport];
}

@end

#pragma mark - Main Morphe-Style Settings Screen

@interface YouMorpheSettingsViewController () <UISearchResultsUpdating>
@property (nonatomic, strong) NSArray<YMSection *> *allSections;
@property (nonatomic, strong) NSArray<YMSection *> *displayedSections;
@property (nonatomic, strong) UISearchController *searchController;
@end

@implementation YouMorpheSettingsViewController

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Morphe Settings";
    self.tableView.cellLayoutMarginsFollowReadableWidth = YES;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;

    if (self.presentedModally) {
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                                                              target:self
                                                                                              action:@selector(dismissSelf)];
    }

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = @"Search settings…";
    self.navigationItem.searchController = self.searchController;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;

    [self buildSections];
    [self applySearchFilter];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (void)dismissSelf {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (YMRow *)switchRowTitle:(NSString *)title
                 subtitle:(NSString *)subtitle
                 category:(NSString *)category
                      key:(NSString *)key
          requiresRestart:(BOOL)requiresRestart {
    YMRow *row = [[YMRow alloc] init];
    row.kind = YMRowKindSwitch;
    row.title = title;
    row.subtitle = subtitle;
    row.categoryTitle = category;
    row.prefKey = key;
    row.requiresRestart = requiresRestart;
    return row;
}

- (void)buildSections {
    YouMorphePrefs *prefs = [YouMorphePrefs shared];
    __weak typeof(self) weakSelf = self;

    // 1. Player
    YMSection *player = [[YMSection alloc] init];
    player.title = @"Player";
    player.footer = @"Auto-fullscreen prevention blocks automatic fullscreen jumps right after a video loads while keeping the fullscreen button and device rotation working normally.";

    YMRow *guardPicker = [[YMRow alloc] init];
    guardPicker.kind = YMRowKindPicker;
    guardPicker.title = @"Auto-Fullscreen Guard Window";
    guardPicker.subtitle = @"How long after starting a video automatic fullscreen calls are blocked.";
    guardPicker.categoryTitle = @"Player";
    guardPicker.detailBlock = ^NSString *{
        double secs = [prefs doubleForKey:kYMAutoFullscreenGuardSeconds];
        return [NSString stringWithFormat:@"%.1fs", secs];
    };
    guardPicker.actionBlock = ^(UITableViewCell *cell, NSIndexPath *indexPath) {
        [weakSelf showDoublePickerTitle:@"Auto-Fullscreen Guard Window"
                                message:@"Choose how many seconds after a new video loads to block automatic fullscreen."
                                options:[prefs guardWindowOptions]
                              formatter:^NSString *(NSNumber *n) { return [NSString stringWithFormat:@"%.1f seconds", n.doubleValue]; }
                                    key:kYMAutoFullscreenGuardSeconds
                             sourceCell:cell];
    };

    player.rows = @[
        [self switchRowTitle:@"Prevent Auto-Fullscreen on New Video"
                    subtitle:@"Keep new videos inline instead of jumping straight to fullscreen."
                    category:@"Player"
                         key:kYMPreventAutoFullscreen
             requiresRestart:NO],
        guardPicker,
        [self switchRowTitle:@"Allow Portrait Fullscreen"
                    subtitle:@"Let fullscreen rotate into portrait mode instead of forcing landscape."
                    category:@"Player"
                         key:kYMPortraitFullscreen
             requiresRestart:NO],
        [self switchRowTitle:@"Force Landscape-Right Fullscreen"
                    subtitle:@"Always open landscape fullscreen facing right."
                    category:@"Player"
                         key:kYMForceLandscapeRight
             requiresRestart:NO],
        [self switchRowTitle:@"Disable Double-Tap to Seek"
                    subtitle:@"Prevent accidental 10-second jumps when tapping the video."
                    category:@"Player"
                         key:kYMDisableDoubleTapSeek
             requiresRestart:NO],
        [self switchRowTitle:@"Disable Two-Finger Chapter Skip"
                    subtitle:@"Prevent accidental chapter jumps on two-finger double-tap."
                    category:@"Player"
                         key:kYMDisableTwoFingerChapterSeek
             requiresRestart:NO],
        [self switchRowTitle:@"Hide Endscreen Cards"
                    subtitle:@"Remove creator video cards that cover the end of videos."
                    category:@"Player"
                         key:kYMHideEndscreenCards
             requiresRestart:NO],
        [self switchRowTitle:@"Hide Fullscreen Action Buttons"
                    subtitle:@"Hide Like/Comment/Share quick actions along the bottom in fullscreen."
                    category:@"Player"
                         key:kYMHideFullscreenActions
             requiresRestart:NO],
        [self switchRowTitle:@"Hide Related Videos at End"
                    subtitle:@"Keep the related videos panel hidden when playback finishes."
                    category:@"Player"
                         key:kYMHideRelatedOnFinish
             requiresRestart:NO],
        [self switchRowTitle:@"Hide Paid Promotion Overlay"
                    subtitle:@"Hide the \"Includes paid promotion\" banner inside the player."
                    category:@"Player"
                         key:kYMHidePaidPromotionCards
             requiresRestart:NO],
        [self switchRowTitle:@"Always Show Progress Bar"
                    subtitle:@"Keep the thin red playback bar visible at the bottom of fullscreen."
                    category:@"Player"
                         key:kYMPersistentProgressBar
             requiresRestart:NO],
    ];

    // 2. Video & Playback
    YMSection *video = [[YMSection alloc] init];
    video.title = @"Video & Playback";
    video.footer = @"Classic Per-Video Quality restores the exact resolution list (1080p, 1440p, 4K, etc.) instead of YouTube's general quality menu. \"Current Video Quality\" is a direct fallback that works even if YouTube redesigns its menu.";

    YMRow *currentQualityRow = [[YMRow alloc] init];
    currentQualityRow.kind = YMRowKindPicker;
    currentQualityRow.title = @"Current Video Quality";
    currentQualityRow.subtitle = @"Pick an exact resolution for the video playing right now.";
    currentQualityRow.categoryTitle = @"Video & Playback";
    currentQualityRow.detailBlock = ^NSString *{
        NSString *sel = [prefs currentVideoSelectedQualityLabel];
        if (sel.length > 0) return sel;
        return prefs.currentVideoQualityLabels.count > 0 ? @"Auto" : @"No video";
    };
    currentQualityRow.actionBlock = ^(UITableViewCell *cell, NSIndexPath *indexPath) {
        [weakSelf showCurrentVideoQualityPickerFromCell:cell];
    };

    YMRow *speedPicker = [[YMRow alloc] init];
    speedPicker.kind = YMRowKindPicker;
    speedPicker.title = @"Default Playback Speed";
    speedPicker.subtitle = @"Automatically set playback speed when a new video starts.";
    speedPicker.categoryTitle = @"Video & Playback";
    speedPicker.detailBlock = ^NSString *{
        double spd = [prefs doubleForKey:kYMDefaultPlaybackSpeed];
        return spd <= 0.0 ? @"Off" : [NSString stringWithFormat:@"%gx", spd];
    };
    speedPicker.actionBlock = ^(UITableViewCell *cell, NSIndexPath *indexPath) {
        [weakSelf showDoublePickerTitle:@"Default Playback Speed"
                                message:@"Choose a speed applied automatically when each video loads."
                                options:[prefs speedOptions]
                              formatter:^NSString *(NSNumber *n) {
                                  return n.doubleValue <= 0.0 ? @"App Default (Off)" : [NSString stringWithFormat:@"%gx", n.doubleValue];
                              }
                                    key:kYMDefaultPlaybackSpeed
                             sourceCell:cell];
    };

    video.rows = @[
        [self switchRowTitle:@"Classic Per-Video Quality Picker"
                    subtitle:@"Open exact resolutions for the current video instead of general quality preferences."
                    category:@"Video & Playback"
                         key:kYMClassicPerVideoQuality
             requiresRestart:YES],
        currentQualityRow,
        speedPicker,
        [self switchRowTitle:@"Disable Autoplay"
                    subtitle:@"Stop YouTube from automatically starting playback when queued."
                    category:@"Video & Playback"
                         key:kYMDisableAutoplay
             requiresRestart:NO],
        [self switchRowTitle:@"Turn Off Auto Captions"
                    subtitle:@"Automatically disable captions when a new video loads."
                    category:@"Video & Playback"
                         key:kYMDisableAutoCaptions
             requiresRestart:NO],
        [self switchRowTitle:@"Hide Autoplay Switch"
                    subtitle:@"Remove the autoplay toggle from the top of the video player."
                    category:@"Video & Playback"
                         key:kYMHideAutoplaySwitch
             requiresRestart:NO],
        [self switchRowTitle:@"Hide Captions (CC) Button"
                    subtitle:@"Remove the CC button from the player overlay."
                    category:@"Video & Playback"
                         key:kYMHideSubtitlesButton
             requiresRestart:NO],
        [self switchRowTitle:@"Hide Channel Watermark"
                    subtitle:@"Hide creator branding badges in the bottom-right corner."
                    category:@"Video & Playback"
                         key:kYMHideChannelWatermark
             requiresRestart:NO],
    ];

    // 3. SponsorBlock (Morphe-style timeline colors, skip button, auto-skip)
    YMSection *sb = [[YMSection alloc] init];
    sb.title = @"SponsorBlock";
    sb.footer = @"Uses the crowdsourced SponsorBlock database with Morphe-style colored timeline markers, a floating Skip pill, and Auto-skip with Undo. Private lookups send only a 4-character SHA-256 hash prefix so your watch history stays private.";

    YMRow *sbCatsRow = [[YMRow alloc] init];
    sbCatsRow.kind = YMRowKindAction;
    sbCatsRow.title = @"Segment Categories & Colors";
    sbCatsRow.subtitle = @"Set Auto-skip, Skip button, Seekbar only, or Disabled per category.";
    sbCatsRow.categoryTitle = @"SponsorBlock";
    sbCatsRow.detailBlock = ^NSString *{
        NSUInteger active = 0;
        for (YMSponsorCategoryDef *def in [YouMorpheSponsorBlock allCategories]) {
            if ([prefs sponsorActionForCategory:def.categoryID] != YMSponsorActionDisabled) active++;
        }
        return [NSString stringWithFormat:@"%lu on", (unsigned long)active];
    };
    sbCatsRow.actionBlock = ^(UITableViewCell *cell, NSIndexPath *indexPath) {
        YMSponsorCategoriesViewController *vc = [[YMSponsorCategoriesViewController alloc] init];
        [weakSelf.navigationController pushViewController:vc animated:YES];
    };

    YMRow *sbMinDurRow = [[YMRow alloc] init];
    sbMinDurRow.kind = YMRowKindPicker;
    sbMinDurRow.title = @"Minimum Segment Duration";
    sbMinDurRow.subtitle = @"Ignore segments shorter than this duration.";
    sbMinDurRow.categoryTitle = @"SponsorBlock";
    sbMinDurRow.detailBlock = ^NSString *{
        return [NSString stringWithFormat:@"%.1fs", [prefs doubleForKey:kYMSBMinDuration]];
    };
    sbMinDurRow.actionBlock = ^(UITableViewCell *cell, NSIndexPath *indexPath) {
        [weakSelf showDoublePickerTitle:@"Minimum Segment Duration"
                                message:@"Segments shorter than this will not be drawn or skipped."
                                options:[prefs sbMinDurationOptions]
                              formatter:^NSString *(NSNumber *n) {
                                  return n.doubleValue <= 0.0 ? @"No minimum (0.0s)" : [NSString stringWithFormat:@"%.1f seconds", n.doubleValue];
                              }
                                    key:kYMSBMinDuration
                             sourceCell:cell];
    };

    YMRow *sbToastDurRow = [[YMRow alloc] init];
    sbToastDurRow.kind = YMRowKindPicker;
    sbToastDurRow.title = @"Undo Toast Duration";
    sbToastDurRow.subtitle = @"How long the \"Skipped · Undo\" pill stays visible.";
    sbToastDurRow.categoryTitle = @"SponsorBlock";
    sbToastDurRow.detailBlock = ^NSString *{
        return [NSString stringWithFormat:@"%.0fs", [prefs doubleForKey:kYMSBToastDuration]];
    };
    sbToastDurRow.actionBlock = ^(UITableViewCell *cell, NSIndexPath *indexPath) {
        [weakSelf showDoublePickerTitle:@"Undo Toast Duration"
                                message:@"Choose how long the Undo toast stays on screen after skipping."
                                options:[prefs sbToastDurationOptions]
                              formatter:^NSString *(NSNumber *n) { return [NSString stringWithFormat:@"%.0f seconds", n.doubleValue]; }
                                    key:kYMSBToastDuration
                             sourceCell:cell];
    };

    sb.rows = @[
        [self switchRowTitle:@"Enable SponsorBlock"
                    subtitle:@"Color sponsors, self-promos, intros, and more on the timeline and skip them."
                    category:@"SponsorBlock"
                         key:kYMSBEnabled
             requiresRestart:NO],
        sbCatsRow,
        [self switchRowTitle:@"Private Lookups (SHA-256 Prefix)"
                    subtitle:@"Send only 4 hex characters of the hashed video ID to protect privacy."
                    category:@"SponsorBlock"
                         key:kYMSBPrivateLookup
             requiresRestart:NO],
        [self switchRowTitle:@"Show \"Skipped · Undo\" Toast"
                    subtitle:@"Show a brief floating pill so you can jump back if a skip wasn't wanted."
                    category:@"SponsorBlock"
                         key:kYMSBShowSkipToast
             requiresRestart:NO],
        sbMinDurRow,
        sbToastDurRow,
    ];

    // 4. Shorts
    YMSection *shorts = [[YMSection alloc] init];
    shorts.title = @"Shorts";
    shorts.rows = @[
        [self switchRowTitle:@"Hide Shorts Tab"
                    subtitle:@"Remove the Shorts button from the bottom navigation bar."
                    category:@"Shorts"
                         key:kYMHideShortsTab
             requiresRestart:YES],
        [self switchRowTitle:@"Hide Shorts from Feeds"
                    subtitle:@"Filter Shorts shelves and video cells out of Home and Search."
                    category:@"Shorts"
                         key:kYMHideShortsInFeed
             requiresRestart:YES],
        [self switchRowTitle:@"Open Shorts as Regular Videos"
                    subtitle:@"Automatically open Shorts in the normal full video player."
                    category:@"Shorts"
                         key:kYMOpenShortsAsRegularVideo
             requiresRestart:NO],
    ];

    // 4. Feed & Layout
    YMSection *layout = [[YMSection alloc] init];
    layout.title = @"Feed & Layout";
    layout.footer = @"Disable YouTube Liquid Glass turns off YouTube's internal iOS/iPadOS 27 glass engine and floating frosted bottom pill (even when YouPro enables them). Restart after changing it.";
    layout.rows = @[
        [self switchRowTitle:@"Disable YouTube Liquid Glass"
                    subtitle:@"Restore classic solid bottom tab bar and clean channel headers (beats YouPro's glass override)."
                    category:@"Feed & Layout"
                         key:kYMDisableLiquidGlass
             requiresRestart:YES],
        [self switchRowTitle:@"Hide Playables (Games) in Feed"
                    subtitle:@"Remove YouTube Playables instant-game shelves from the Home feed."
                    category:@"Feed & Layout"
                         key:kYMHidePlayables
             requiresRestart:YES],
        [self switchRowTitle:@"Fix Channel Tab / Playlist Touches"
                    subtitle:@"Ensure taps on channel tabs (Playlists, Videos, etc.) hit the button instead of the video underneath."
                    category:@"Feed & Layout"
                         key:kYMFixChannelTabTouches
             requiresRestart:NO],
        [self switchRowTitle:@"Hide Create (+) Tab"
                    subtitle:@"Remove the center upload button from the bottom bar."
                    category:@"Feed & Layout"
                         key:kYMHideCreateTab
             requiresRestart:YES],
        [self switchRowTitle:@"Hide Cast Button"
                    subtitle:@"Hide the TV Cast icon and stop cast device prompts."
                    category:@"Feed & Layout"
                         key:kYMHideCastButton
             requiresRestart:YES],
        [self switchRowTitle:@"Hide Notifications Bell"
                    subtitle:@"Remove the bell icon from the top navigation bar."
                    category:@"Feed & Layout"
                         key:kYMHideNotificationsButton
             requiresRestart:NO],
        [self switchRowTitle:@"Hide Search Button"
                    subtitle:@"Remove the magnifying glass icon from the top bar."
                    category:@"Feed & Layout"
                         key:kYMHideSearchButton
             requiresRestart:NO],
        [self switchRowTitle:@"Hide Voice Search Button"
                    subtitle:@"Remove the microphone button inside Search."
                    category:@"Feed & Layout"
                         key:kYMHideVoiceSearchButton
             requiresRestart:YES],
        [self switchRowTitle:@"Hide Popup Banner Messages"
                    subtitle:@"Suppress small bottom toast popups inside the app."
                    category:@"Feed & Layout"
                         key:kYMHideHUDMessages
             requiresRestart:NO],
    ];

    // 5. A/B Experiments (Clean Replacement for raw YTABConfig)
    YMSection *ab = [[YMSection alloc] init];
    ab.title = @"A/B Experiments";
    ab.footer = @"YouPro normally includes raw YTABConfig with thousands of cryptic flags. Our build strips it automatically and hides it if present, replacing it with plain-English curated controls.";

    YMRow *curatedRow = [[YMRow alloc] init];
    curatedRow.kind = YMRowKindAction;
    curatedRow.title = @"Curated A/B Features";
    curatedRow.subtitle = @"Human-readable experiment toggles and custom flag overrides.";
    curatedRow.categoryTitle = @"A/B Experiments";
    curatedRow.detailBlock = ^NSString *{
        NSUInteger activeCount = prefs.allActiveFlagOverrides.count;
        return activeCount > 0 ? [NSString stringWithFormat:@"%lu active", (unsigned long)activeCount] : @"Default";
    };
    curatedRow.actionBlock = ^(UITableViewCell *cell, NSIndexPath *indexPath) {
        YMCuratedFlagsViewController *vc = [[YMCuratedFlagsViewController alloc] init];
        [weakSelf.navigationController pushViewController:vc animated:YES];
    };

    ab.rows = @[
        [self switchRowTitle:@"Hide Raw \"A/B\" Menu"
                    subtitle:@"Hide YTABConfig's raw A/B section if that tweak is bundled in this IPA."
                    category:@"A/B Experiments"
                         key:kYMHideRawABSection
             requiresRestart:YES],
        curatedRow,
    ];

    // 6. Miscellaneous (Morphe-style Backup / Restore / Diagnostics)
    YMSection *misc = [[YMSection alloc] init];
    misc.title = @"Miscellaneous";
    misc.footer = [NSString stringWithFormat:@"YouMorphe v%s — layered safely on top of upstream YouPro updates.", YOUMORPHE_VERSION];

    YMRow *exportRow = [[YMRow alloc] init];
    exportRow.kind = YMRowKindAction;
    exportRow.title = @"Export Settings (Copy JSON)";
    exportRow.subtitle = @"Copy your YouMorphe settings and A/B overrides to the clipboard.";
    exportRow.categoryTitle = @"Miscellaneous";
    exportRow.actionBlock = ^(UITableViewCell *cell, NSIndexPath *indexPath) {
        NSString *json = [prefs exportSettingsJSON];
        [UIPasteboard generalPasteboard].string = json;
        [weakSelf showMessageTitle:@"Settings Copied"
                           message:@"Your YouMorphe JSON backup is now on the clipboard. Save it anywhere or share it between devices."];
    };

    YMRow *importRow = [[YMRow alloc] init];
    importRow.kind = YMRowKindAction;
    importRow.title = @"Import Settings (From Clipboard)";
    importRow.subtitle = @"Restore a JSON backup copied from Export Settings.";
    importRow.categoryTitle = @"Miscellaneous";
    importRow.actionBlock = ^(UITableViewCell *cell, NSIndexPath *indexPath) {
        [weakSelf confirmImportFromClipboard];
    };

    YMRow *diagRow = [[YMRow alloc] init];
    diagRow.kind = YMRowKindAction;
    diagRow.title = @"Diagnostics & Fullscreen Log";
    diagRow.subtitle = @"See bundled tweaks, YouTube version, flag compatibility, and fullscreen calls.";
    diagRow.categoryTitle = @"Miscellaneous";
    diagRow.actionBlock = ^(UITableViewCell *cell, NSIndexPath *indexPath) {
        YMDiagnosticsViewController *vc = [[YMDiagnosticsViewController alloc] init];
        [weakSelf.navigationController pushViewController:vc animated:YES];
    };

    YMRow *resetRow = [[YMRow alloc] init];
    resetRow.kind = YMRowKindAction;
    resetRow.title = @"Reset All YouMorphe Settings";
    resetRow.subtitle = @"Restore every toggle and A/B override to defaults (does not touch YouPro).";
    resetRow.categoryTitle = @"Miscellaneous";
    resetRow.destructive = YES;
    resetRow.actionBlock = ^(UITableViewCell *cell, NSIndexPath *indexPath) {
        [weakSelf confirmReset];
    };

    misc.rows = @[
        exportRow,
        importRow,
        [self switchRowTitle:@"Log Fullscreen & Touch Calls"
                    subtitle:@"Record fullscreen transitions and top-bar channel tab hits (turn on only when debugging)."
                    category:@"Miscellaneous"
                         key:kYMLogFullscreenCalls
             requiresRestart:NO],
        diagRow,
        resetRow,
    ];

    self.allSections = @[player, video, sb, shorts, layout, ab, misc];
}

#pragma mark - Search

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [self applySearchFilter];
}

- (void)applySearchFilter {
    NSString *query = [self.searchController.searchBar.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;
    if (query.length == 0) {
        self.displayedSections = self.allSections;
    } else {
        NSMutableArray<YMSection *> *filtered = [NSMutableArray array];
        for (YMSection *sec in self.allSections) {
            NSMutableArray<YMRow *> *matches = [NSMutableArray array];
            for (YMRow *row in sec.rows) {
                NSString *hay = [NSString stringWithFormat:@"%@ %@ %@",
                                 row.title ?: @"",
                                 row.subtitle ?: @"",
                                 row.categoryTitle ?: @""].lowercaseString;
                if ([hay containsString:query]) {
                    [matches addObject:row];
                }
            }
            if (matches.count > 0) {
                YMSection *copy = [[YMSection alloc] init];
                copy.title = sec.title;
                copy.rows = matches;
                [filtered addObject:copy];
            }
        }
        self.displayedSections = filtered;
    }
    [self.tableView reloadData];
}

#pragma mark - Helpers

- (void)showDoublePickerTitle:(NSString *)title
                      message:(NSString *)message
                      options:(NSArray<NSNumber *> *)options
                    formatter:(NSString * (^)(NSNumber *))formatter
                          key:(NSString *)key
                   sourceCell:(UITableViewCell *)sourceCell {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    double current = [[YouMorphePrefs shared] doubleForKey:key];
    for (NSNumber *opt in options) {
        NSString *label = formatter(opt);
        if (fabs(current - opt.doubleValue) < 0.001) {
            label = [NSString stringWithFormat:@"%@  ✓", label];
        }
        [sheet addAction:[UIAlertAction actionWithTitle:label style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [[YouMorphePrefs shared] setDouble:opt.doubleValue forKey:key];
            [weakSelf.tableView reloadData];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = sourceCell ?: self.view;
    sheet.popoverPresentationController.sourceRect = sourceCell ? sourceCell.bounds : CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)showCurrentVideoQualityPickerFromCell:(UITableViewCell *)sourceCell {
    YouMorphePrefs *prefs = [YouMorphePrefs shared];
    NSArray<NSString *> *labels = [prefs currentVideoQualityLabels];
    if (labels.count == 0) {
        [self showMessageTitle:@"No Active Video"
                       message:@"Start playing a video first, then open Current Video Quality to choose an exact resolution for it."];
        return;
    }

    NSString *current = [prefs currentVideoSelectedQualityLabel];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Current Video Quality"
                                                                   message:@"Applies strictly to the video playing right now."
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;

    NSString *autoTitle = current.length == 0 ? @"Auto (App Default)  ✓" : @"Auto (App Default)";
    [sheet addAction:[UIAlertAction actionWithTitle:autoTitle style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [prefs selectCurrentVideoQualityLabel:nil];
        [weakSelf.tableView reloadData];
    }]];

    for (NSString *label in labels) {
        NSString *title = [label isEqualToString:current] ? [NSString stringWithFormat:@"%@  ✓", label] : label;
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            BOOL ok = [prefs selectCurrentVideoQualityLabel:label];
            if (!ok) {
                [weakSelf showMessageTitle:@"Quality Change Failed"
                                   message:@"YouTube did not expose a quality constraint handler for this video."];
            }
            [weakSelf.tableView reloadData];
        }]];
    }

    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = sourceCell ?: self.view;
    sheet.popoverPresentationController.sourceRect = sourceCell ? sourceCell.bounds : CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)confirmImportFromClipboard {
    NSString *clip = [UIPasteboard generalPasteboard].string ?: @"";
    if (clip.length == 0) {
        [self showMessageTitle:@"Clipboard Empty" message:@"Copy a YouMorphe JSON backup first, then tap Import Settings."];
        return;
    }
    UIAlertController *confirm = [UIAlertController alertControllerWithTitle:@"Import Settings?"
                                                                     message:@"Apply settings from the JSON currently on your clipboard?"
                                                              preferredStyle:UIAlertControllerStyleAlert];
    [confirm addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [confirm addAction:[UIAlertAction actionWithTitle:@"Import" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSUInteger count = 0;
        NSString *errMsg = nil;
        BOOL ok = [[YouMorphePrefs shared] importSettingsJSON:clip appliedCount:&count errorMessage:&errMsg];
        if (!ok) {
            [weakSelf showMessageTitle:@"Import Failed" message:errMsg ?: @"Could not parse JSON backup."];
            return;
        }
        [weakSelf.tableView reloadData];
        UIAlertController *done = [UIAlertController alertControllerWithTitle:@"Imported"
                                                                      message:[NSString stringWithFormat:@"Applied %lu settings. Restart YouTube for layout/A/B changes to take effect.", (unsigned long)count]
                                                               preferredStyle:UIAlertControllerStyleAlert];
        [done addAction:[UIAlertAction actionWithTitle:@"Later" style:UIAlertActionStyleCancel handler:nil]];
        [done addAction:[UIAlertAction actionWithTitle:@"Restart Now" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *act) {
            exit(0);
        }]];
        [weakSelf presentViewController:done animated:YES completion:nil];
    }]];
    [self presentViewController:confirm animated:YES completion:nil];
}

- (void)confirmReset {
    UIAlertController *confirm = [UIAlertController alertControllerWithTitle:@"Reset All Settings?"
                                                                     message:@"Every YouMorphe toggle and A/B override will return to its default value."
                                                              preferredStyle:UIAlertControllerStyleAlert];
    [confirm addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [confirm addAction:[UIAlertAction actionWithTitle:@"Reset" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        [[YouMorphePrefs shared] resetAllSettings];
        [weakSelf.tableView reloadData];
        [weakSelf showRestartPromptWithMessage:@"Settings reset to defaults. Restart YouTube to apply changes."];
    }]];
    [self presentViewController:confirm animated:YES completion:nil];
}

- (void)showRestartPromptWithMessage:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Restart YouTube?"
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Later" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Restart Now" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        exit(0);
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showMessageTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)switchChanged:(UISwitch *)sender {
    NSInteger section = sender.tag / 1000;
    NSInteger rowIdx = sender.tag % 1000;
    if (section < 0 || section >= (NSInteger)self.displayedSections.count) return;
    YMSection *sec = self.displayedSections[section];
    if (rowIdx < 0 || rowIdx >= (NSInteger)sec.rows.count) return;
    YMRow *row = sec.rows[rowIdx];
    if (!row.prefKey) return;

    [[YouMorphePrefs shared] setBool:sender.isOn forKey:row.prefKey];
    if (row.requiresRestart) {
        [self showRestartPromptWithMessage:[NSString stringWithFormat:@"\"%@\" takes full effect after restarting YouTube.", row.title]];
    }
}

#pragma mark - UITableViewDataSource & Delegate

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.displayedSections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.displayedSections[section].rows.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.displayedSections[section].title;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return self.displayedSections[section].footer;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellId = @"YMSwitchActionCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellId];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellId];
        cell.textLabel.numberOfLines = 0;
        cell.detailTextLabel.numberOfLines = 0;
    }

    YMRow *row = self.displayedSections[indexPath.section].rows[indexPath.row];
    cell.textLabel.text = row.title;
    cell.textLabel.textColor = row.destructive ? [UIColor systemRedColor] : [UIColor labelColor];

    NSString *sub = row.subtitle ?: @"";
    if (row.requiresRestart) {
        sub = sub.length > 0 ? [sub stringByAppendingString:@" (Restart to apply)"] : @"Restart to apply";
    }
    cell.detailTextLabel.text = sub;
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;

    if (row.kind == YMRowKindSwitch && row.prefKey) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *sw = [[UISwitch alloc] init];
        sw.onTintColor = [UIColor systemRedColor];
        sw.on = [[YouMorphePrefs shared] boolForKey:row.prefKey];
        sw.tag = indexPath.section * 1000 + indexPath.row;
        [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
    } else if (row.kind == YMRowKindPicker || row.kind == YMRowKindAction) {
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        if (row.detailBlock) {
            UIStackView *stack = [[UIStackView alloc] init];
            stack.axis = UILayoutConstraintAxisHorizontal;
            stack.spacing = 6;
            stack.alignment = UIStackViewAlignmentCenter;

            UILabel *detail = [[UILabel alloc] init];
            detail.text = row.detailBlock();
            detail.textColor = [UIColor secondaryLabelColor];
            detail.font = [UIFont systemFontOfSize:15];
            [detail sizeToFit];
            [stack addArrangedSubview:detail];

            UIImageView *chev = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
            chev.tintColor = [UIColor tertiaryLabelColor];
            chev.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIFontWeightSemibold];
            [stack addArrangedSubview:chev];

            CGSize fit = [stack systemLayoutSizeFittingSize:UILayoutFittingCompressedSize];
            stack.frame = CGRectMake(0, 0, fit.width, fit.height);
            cell.accessoryView = stack;
        } else if (!row.destructive) {
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
    } else {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }

    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    YMRow *row = self.displayedSections[indexPath.section].rows[indexPath.row];
    if (row.actionBlock) {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        row.actionBlock(cell, indexPath);
    }
}

@end
