// The list label of every paragraph (PLAN.md task 6.4). Counting labels needs every paragraph in
// order, but working out whether a paragraph is in a list (its style chain, its own numbering) is
// the slow part, and its answer never changes: a paragraph object is never changed once it is in a
// document or an editor (WEEditor.h). So the answer is kept for each paragraph object, and only new
// paragraphs are worked out. Everything is forgotten when the styles or the lists are read again.
#import <Foundation/Foundation.h>

#import "WEDocument.h"

NS_ASSUME_NONNULL_BEGIN

@interface WEListLabels : NSObject {
  @private
    WEDocument *_document;
    WEStyles *_styles;
    WENumbering *_numbering;
    NSMapTable *_lists;
    NSUInteger _worked;
}

- (instancetype)initWithDocument:(WEDocument *)document;

/// The label of every paragraph ("" for those not in a list), counted from the top.
- (NSArray<NSString *> *)labelsFor:(NSArray<WEParagraph *> *)paragraphs;

/// Whether a paragraph has a list label.
- (BOOL)isListParagraph:(WEParagraph *)paragraph;

/// How many paragraphs have been worked out so far, for the tests.
@property (nonatomic, readonly) NSUInteger layoutsWorkedOut;

@end

NS_ASSUME_NONNULL_END
