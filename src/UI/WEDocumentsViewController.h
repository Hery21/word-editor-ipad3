#import <UIKit/UIKit.h>

#import "WEDocumentStore.h"

/// The list of documents (PLAN.md task 3.1): open, rename, delete, and take in what arrived.
@interface WEDocumentsViewController : UITableViewController
- (instancetype)initWithStore:(WEDocumentStore *)store;
/// Takes a .docx another app handed over, and says why if it cannot.
- (void)importFile:(NSString *)path;
@end
