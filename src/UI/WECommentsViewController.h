// The comments of the open document (PLAN.md D26, task 9.4), in a pop-up list. Reading: tap one to
// go to its text. Editing: + comments the selected text; tap one to reply, or to change or delete
// your own. Replies are separate comments on the same text (D29). Your name is asked once.
#import <UIKit/UIKit.h>

#import "WEEditSession.h"

NS_ASSUME_NONNULL_BEGIN

@interface WECommentsViewController : UITableViewController

/// In a navigation controller, as a pop-up from `source` (a bar button item or a view). `jump` is
/// called with the block where a tapped comment starts, after the pop-up has gone.
+ (UIViewController *)popUpWithSession:(WEEditSession *)session
                              editable:(BOOL)editable
                                  from:(id)source
                                  jump:(nullable void (^)(NSUInteger block))jump;

@end

NS_ASSUME_NONNULL_END
