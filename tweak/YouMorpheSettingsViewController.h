#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface YouMorpheSettingsViewController : UITableViewController

/// If YES, shows a "Done" dismiss button in the navigation bar (used for modal presentation).
@property (nonatomic, assign) BOOL presentedModally;

@end

NS_ASSUME_NONNULL_END
