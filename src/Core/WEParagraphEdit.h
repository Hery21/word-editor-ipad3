// What typing and formatting do to a paragraph (PLAN.md task 2.6). A locked paragraph ignores all
// of them. Positions are UTF-16 units; one inside a surrogate pair is moved before it.
#import "WEParagraph.h"

NS_ASSUME_NONNULL_BEGIN

@interface WEParagraph (Editing)

/// Inserts in the look of the character before (after, at the start). A newline becomes a line
/// break: to start a new paragraph, split.
- (void)insertText:(NSString *)text atIndex:(NSUInteger)index;
/// Atoms in the range go with it; markers move to where it was, so pairs stay complete.
- (void)deleteRange:(NSRange)range;
/// Cuts the paragraph in two and returns the new second part, or nil when locked. A section break
/// stays at the end, with the second part.
- (nullable WEParagraph *)splitAtIndex:(NSUInteger)index;
/// Joins `next` onto the end. NO, and nothing changes, when either is locked or ends a section.
- (BOOL)appendParagraph:(WEParagraph *)next;
/// Sets or removes the link around the text in the range.
- (void)setLink:(nullable NSData *)link range:(NSRange)range;
/// New bytes for the atom at `index`.
- (BOOL)replaceAtomAtIndex:(NSUInteger)index with:(NSData *)bytes;
/// Puts one atom, such as a page break or a picture, at `index`.
- (void)insertAtom:(NSData *)bytes atIndex:(NSUInteger)index;
/// True when the paragraph ends a section: it must not be removed or joined (PLAN.md 6.3).
- (BOOL)endsSection;

/// Sets or, with a nil element, removes one run property such as "w:b" in the range.
- (void)setRunProperty:(NSString *)name element:(nullable NSString *)element range:(NSRange)range;
/// The same for a paragraph property such as "w:jc".
- (void)setProperty:(NSString *)name element:(nullable NSString *)element;
- (void)setStyle:(nullable NSString *)styleId;
/// Joins list `numberingId` at `level`. 0 removes the paragraph's own list setting; a negative id
/// says "no list", which is what leaves a list that comes from the style.
- (void)setList:(int)numberingId level:(int)level;

@end

NS_ASSUME_NONNULL_END
