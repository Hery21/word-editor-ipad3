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

/// One stretch of the document as text.
@interface WEBuiltText : NSObject
@property (nonatomic, strong) NSAttributedString *text;
/// Where each block built here starts, counted from the start of the document.
@property (nonatomic, copy) NSArray<NSNumber *> *blockStarts;
@property (nonatomic, copy) NSArray<WEHeading *> *headings;
@end

/// Builds the text in stretches, so the first screens show while the rest is still being made.
/// Use from one thread at a time.
@interface WETextBuilder : NSObject
/// `width` is the width text has to fit in, in points.
- (instancetype)initWithDocument:(WEDocument *)document width:(CGFloat)width;
/// The next `count` blocks, or all that are left if there are fewer.
- (WEBuiltText *)buildNext:(NSUInteger)count;
@end

NS_ASSUME_NONNULL_END
