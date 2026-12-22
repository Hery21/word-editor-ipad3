// Turns a WEDocument into the attributed text the reader shows (PLAN.md task 3.3 to 3.6). Safe to
// call off the main thread.
#import <UIKit/UIKit.h>

#import "WEDocument.h"

NS_ASSUME_NONNULL_BEGIN

@interface WEHeading : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic) NSInteger level;
@property (nonatomic) NSUInteger block;
@end

/// One stretch of the document as text.
@interface WEBuiltText : NSObject
@property (nonatomic, strong) NSAttributedString *text;
/// For each block built here: how much of the text it covers, and how much of that is decoration.
@property (nonatomic, copy) NSArray<NSNumber *> *lengths;
@property (nonatomic, copy) NSArray<NSNumber *> *decorations;
@end

/// Turns paragraphs into text in which every character of a paragraph is exactly one character, so
/// that what is typed can be mirrored into the model (see WETextMap). Use from one thread at a
/// time.
@interface WETextBuilder : NSObject
/// `width` is the width text has to fit in, in points.
- (instancetype)initWithDocument:(WEDocument *)document width:(CGFloat)width;
/// The next `count` blocks of the document, or all that are left if there are fewer.
- (WEBuiltText *)buildNext:(NSUInteger)count;
/// The list label of every paragraph ("" for those not in a list), counted from the top.
- (NSArray<NSString *> *)labelsFor:(NSArray<WEParagraph *> *)paragraphs;
/// Whether a paragraph has a list label.
- (BOOL)isListParagraph:(WEParagraph *)paragraph;
/// One block. `*decoration` gets the number of characters before the paragraph's own.
- (NSAttributedString *)textFor:(WEParagraph *)paragraph
                          label:(NSString *)label
                     decoration:(NSUInteger *)decoration;
@end

NS_ASSUME_NONNULL_END
