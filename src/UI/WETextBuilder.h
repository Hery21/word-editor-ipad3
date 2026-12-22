// Turns a WEDocument into the attributed text the reader shows (PLAN.md task 3.3 to 3.6). Safe to
// call off the main thread.
#import <UIKit/UIKit.h>

#import "WEDocument.h"

NS_ASSUME_NONNULL_BEGIN

@interface WEHeading : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic) NSInteger level;
@property (nonatomic) NSUInteger location;
@end

@interface WEBuiltText : NSObject
@property (nonatomic, strong) NSAttributedString *text;
/// Where each block of the document starts in the text.
@property (nonatomic, copy) NSArray<NSNumber *> *blockStarts;
@property (nonatomic, copy) NSArray<WEHeading *> *headings;
@end

/// `width` is the width text has to fit in, in points.
WEBuiltText *WEBuildText(WEDocument *document, CGFloat width);

NS_ASSUME_NONNULL_END
