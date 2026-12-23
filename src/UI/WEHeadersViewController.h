// The headers and footers of the open document (PLAN.md D25, task 9.3): a list, and each one in the
// same pop-up as a footnote. Shown from the share button (reading) or the formatting bar (editing).
#import <UIKit/UIKit.h>

#import "WEEditSession.h"

NS_ASSUME_NONNULL_BEGIN

@interface WEHeadersViewController : UITableViewController

- (instancetype)initWithSession:(WEEditSession *)session editable:(BOOL)editable;

/// In a navigation controller, as a pop-up from `source` (a bar button item or a view).
+ (UIViewController *)popUpWithSession:(WEEditSession *)session
                              editable:(BOOL)editable
                                  from:(id)source;

@end

NS_ASSUME_NONNULL_END
