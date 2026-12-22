#import <UIKit/UIKit.h>

#import "WEDocumentStore.h"

/// One document, for reading (PLAN.md Phase 3): headings, find, and the place you were.
@interface WEReaderViewController : UIViewController
- (instancetype)initWithStore:(WEDocumentStore *)store document:(WEStoredDocument *)document;
@end
