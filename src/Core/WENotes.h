// Footnotes and endnotes (PLAN.md D24, task 9.2): the notes of a footnotes.xml or endnotes.xml part,
// each as paragraphs, and the part again with one note changed. As with the body (D2), only the
// changed note's bytes are new; every other byte of the part stays as it was.
#import <Foundation/Foundation.h>

#import "WEParagraph.h"

NS_ASSUME_NONNULL_BEGIN

typedef enum {
    WENoteFootnote = 0,
    WENoteEndnote,
} WENoteKind;

@interface WENote : NSObject {
  @private
    NSString *_identifier, *_type;
    NSArray *_paragraphs, *_blockRanges;
    NSRange _range, _content;
}
@property (nonatomic, copy) NSString *identifier; ///< w:id as written, such as "1" or "-1"
/// nil or "normal" for a note; "separator" and the like for the lines Word draws above the notes.
@property (nonatomic, copy, nullable) NSString *type;
/// One for every block inside: tables and other blocks come locked.
@property (nonatomic, retain) NSArray<WEParagraph *> *paragraphs;
@property (nonatomic, retain) NSArray<NSValue *> *blockRanges; ///< each block's bytes in the part
@property (nonatomic, assign) NSRange range;   ///< the whole <w:footnote>, in bytes
@property (nonatomic, assign) NSRange content; ///< first block to the end of the last
/// A note the reader wrote, not a separator.
- (BOOL)isNormal;
/// The paragraphs' text, joined by "\n". The number Word shows is an atom (U+FFFC) at the start.
- (NSString *)text;
@end

@interface WENotes : NSObject {
  @private
    NSData *_data;
    WENoteKind _kind;
    NSArray *_notes;
    NSRange _root;
}
/// nil when the bytes are not a footnotes (or endnotes) part.
+ (nullable instancetype)notesWithData:(nullable NSData *)data kind:(WENoteKind)kind;
@property (nonatomic, readonly) NSData *data;
@property (nonatomic, readonly) WENoteKind kind;
@property (nonatomic, readonly) NSArray<WENote *> *notes; ///< all, separators too, in file order
- (nullable WENote *)noteWithIdentifier:(NSString *)identifier;
/// The part with one note's paragraphs replaced. With as many paragraphs as before, each block is
/// replaced where it stands and what lies between them is kept. Returns the same bytes when nothing
/// changed, and nil for a separator, a note that is not there, or no paragraphs at all.
- (nullable NSData *)dataWithNote:(NSString *)identifier
                       paragraphs:(NSArray<WEParagraph *> *)paragraphs;
/// The part with a new, empty note at the end, numbered one past the highest; nil if it cannot be.
- (nullable NSData *)dataWithNewNote:(NSString *_Nullable *_Nullable)identifier;
@end

/// The relationship type and file name of the part: "footnotes" or "endnotes".
NSString *WENotesPartType(WENoteKind kind);
/// Whether an atom's bytes hold a footnote or endnote reference, and to which note.
BOOL WENoteReference(NSData *atom, WENoteKind *_Nullable kind,
                     NSString *_Nullable *_Nullable identifier);
/// The bytes of a reference to a note, to go inside a run as an atom.
NSData *WENoteReferenceAtom(WENoteKind kind, NSString *identifier);

/// For WENotes and WEHeaderFooter: where the end tag of the element at `range` starts, or
/// NSNotFound when it is written <x/>.
NSUInteger WEEndTagStart(NSData *data, NSRange range);
/// `data` with new paragraphs for the blocks at `blockRanges`, which together span `content`.
/// With as many paragraphs as blocks, each block is replaced where it stands, so what lies between
/// them stays, and the same bytes come back when nothing changed; otherwise `content` is replaced.
NSData *WEBlocksReplaced(NSData *data, NSArray<NSValue *> *blockRanges, NSRange content,
                         NSArray<WEParagraph *> *paragraphs);

NS_ASSUME_NONNULL_END
