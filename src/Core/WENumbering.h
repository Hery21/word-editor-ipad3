// Bullets and numbers (PLAN.md task 2.3): the nine levels of each list, restarts and the common
// number formats. A label counts every item before it, so ask in document order.
#import <Foundation/Foundation.h>

#import "WEElement.h"

NS_ASSUME_NONNULL_BEGIN

enum { WEListLevels = 9 };

@interface WENumbering : NSObject {
  @private
    NSMutableDictionary *_abstracts, *_nums, *_counts, *_started;
}
+ (instancetype)numberingWithData:(nullable NSData *)numbering;

/// The <w:pPr> of a level, for its indents; nil if the list or level is unknown.
- (nullable WEElement *)paragraphPropertiesOfList:(int)numberingId level:(int)level;
/// The <w:rPr> of a level's label, such as a bullet's font.
- (nullable WEElement *)runPropertiesOfList:(int)numberingId level:(int)level;

/// The label of the next item of this list: "3.", "b)", a bullet, or "" when there is none.
- (NSString *)nextLabelForList:(int)numberingId level:(int)level;
/// Starts counting again from the top of the document.
- (void)restart;

@end

NS_ASSUME_NONNULL_END
