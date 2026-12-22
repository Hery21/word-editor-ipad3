// Where each block of the document sits in the text on screen, so a place there can be turned into
// a place in the model and back (PLAN.md task 4.1). A block on screen is a decoration (a list
// label), then one character for each character of its paragraph, then a newline. Blocks that show
// nothing have no length at all.
#import <Foundation/Foundation.h>

#import "WEEditor.h"

NS_ASSUME_NONNULL_BEGIN

@interface WETextMap : NSObject {
  @private
    NSMutableData *_blocks;
}
@property (nonatomic, readonly) NSUInteger count;
@property (nonatomic, readonly) NSUInteger length; ///< of the whole text

/// Puts blocks of these lengths where the blocks in `range` were.
- (void)replaceBlocks:(NSRange)range
              lengths:(nullable const NSUInteger *)lengths
          decorations:(nullable const NSUInteger *)decorations
                count:(NSUInteger)count;

/// The text a block covers, newline included.
- (NSRange)rangeOfBlock:(NSUInteger)block;
/// The nearest place in a paragraph to a place on screen.
- (WEPosition)positionAt:(NSUInteger)index;
- (NSUInteger)indexAt:(WEPosition)position;
/// True when the range lies wholly inside one block's decoration.
- (BOOL)rangeIsDecoration:(NSRange)range;

@end

NS_ASSUME_NONNULL_END
