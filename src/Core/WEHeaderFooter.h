// Headers and footers (PLAN.md D25, task 9.3): which ones the sections use, and the text of one
// header or footer part, written back with only the changed blocks new (D2), as WENotes does.
// Only the ones already in the document; adding one is for later.
#import <Foundation/Foundation.h>

#import "WENotes.h"

NS_ASSUME_NONNULL_BEGIN

/// A <w:headerReference> or <w:footerReference> in a section's settings.
@interface WEHeaderFooterReference : NSObject {
  @private
    NSUInteger _section;
    NSString *_type, *_relationship;
    BOOL _footer;
}
@property (nonatomic, assign) NSUInteger section;           ///< 1 for the first section
@property (nonatomic, copy) NSString *type;                 ///< "default", "first" or "even"
@property (nonatomic, assign) BOOL footer;                  ///< NO for a header
@property (nonatomic, copy) NSString *relationship;         ///< r:id, such as "rId8"
@end

/// Every header and footer that a section of the body names, in order; one used by several
/// sections is listed once, at the first.
NSArray<WEHeaderFooterReference *> *WEHeaderFooterReferences(NSArray<WEParagraph *> *paragraphs);

@interface WEHeaderFooter : NSObject {
  @private
    NSData *_data;
    BOOL _footer;
    NSArray *_paragraphs, *_blockRanges;
    NSRange _content;
}
/// nil when the bytes are not a <w:hdr> or <w:ftr> part.
+ (nullable instancetype)headerFooterWithData:(nullable NSData *)data;
@property (nonatomic, readonly) NSData *data;
@property (nonatomic, readonly) BOOL footer;
@property (nonatomic, readonly) NSArray<WEParagraph *> *paragraphs; ///< one per block, tables locked
/// The paragraphs' text, joined by "\n".
- (NSString *)text;
/// The part with these paragraphs in place of its blocks; the same bytes when nothing changed;
/// nil for no paragraphs, or a part written <w:hdr/>.
- (nullable NSData *)dataWithParagraphs:(NSArray<WEParagraph *> *)paragraphs;
@end

NS_ASSUME_NONNULL_END
