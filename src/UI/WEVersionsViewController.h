#import <UIKit/UIKit.h>

#import "WEDocumentStore.h"

/// The older states of one document (PLAN.md task 4.7); choosing one brings it back.
@interface WEVersionsViewController : UITableViewController
- (instancetype)initWithStore:(WEDocumentStore *)store document:(NSString *)identifier;
@end
