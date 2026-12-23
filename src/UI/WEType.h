// Interface text that follows the iPad's text size setting (PLAN.md task 6.5). The document's own
// text keeps the sizes the document gives it.
#import <UIKit/UIKit.h>

/// For list rows: as large as the setting asks; rows grow to fit.
UIFont *WEListFont(void);
UIFont *WEListDetailFont(void);

/// For the bars, whose rows stay 44 points high: the same, but no larger than fits.
UIFont *WEBarFont(void);
UIFont *WEBarSmallFont(void);
