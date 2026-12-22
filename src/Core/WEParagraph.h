// One paragraph, read from its bytes and written back (PLAN.md 6.3, tasks 2.1, 2.4 and 2.7).
//
// The text is what a text view shows: a tab is '\t', a line break U+2028, the special hyphens
// U+2011 and U+00AD. Anything we show but cannot edit is an atom: one U+FFFC whose original bytes
// are kept. Markers (bookmarks, comment ranges) have no width and sit at a text position. A
// paragraph we cannot rebuild faithfully is locked: visible, and saved as it is.
//
// Positions are UTF-16 units, as in NSString. The bytes in the file are UTF-8.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef enum {
    WELockNone = 0,
    WELockNotParagraph,   ///< a table, section settings, or another block
    WELockTrackedChanges, ///< insertions, deletions or formatting changes waiting for review
    WELockField,          ///< part of a field that spans paragraphs, such as a table of contents
    WELockUnknown,        ///< a wrapper around text that we do not know, such as a smart tag
    WELockDamaged,        ///< not a paragraph we can read
} WELock;

/// A stretch of text with one look.
@interface WERun : NSObject <NSCopying> {
  @private
    NSUInteger _length;
    NSData *_properties;
    NSData *_link;
}
@property (nonatomic, assign) NSUInteger length;
/// The <w:rPr> element as written, or nil.
@property (nonatomic, retain, nullable) NSData *properties;
/// The <w:hyperlink> start tag around it, or nil.
@property (nonatomic, retain, nullable) NSData *link;
@end

/// An atom or a marker.
@interface WEObject : NSObject <NSCopying> {
  @private
    NSUInteger _index;
    NSData *_bytes;
    BOOL _inRun;
}
@property (nonatomic, assign) NSUInteger index;
@property (nonatomic, retain) NSData *bytes;
/// An atom that must be written inside a <w:r>, such as a drawing.
@property (nonatomic, assign) BOOL inRun;
@end

@interface WEParagraph : NSObject <NSCopying> {
  @private
    WELock _lock;
    BOOL _preservesSpace;
    long _block;
    BOOL _pristine;
    NSData *_original;
    NSData *_attributes;
    NSData *_properties;
    NSMutableString *_text;
    NSMutableArray *_runs;
    NSMutableArray *_atoms;
    NSMutableArray *_markers;
}

/// `bytes` is one block, from its < to the > of its end tag. Never nil: see `lock`.
+ (instancetype)paragraphWithData:(NSData *)bytes;
/// The same, for a paragraph whose surroundings declare xml:space="preserve".
+ (instancetype)paragraphWithData:(NSData *)bytes preservingSpace:(BOOL)preserve;
/// A new, empty paragraph with the given <w:pPr>.
+ (instancetype)paragraphWithProperties:(nullable NSData *)properties;

@property (nonatomic, assign) WELock lock;
/// Whether a <w:t> with no xml:space of its own keeps its outer spaces.
@property (nonatomic, assign) BOOL preservesSpace;
/// Read from a body and not touched since: a save writes its original bytes without comparing.
/// Every operation that changes the paragraph clears it, and a copy starts without it.
@property (nonatomic, assign) BOOL pristine;
/// Which block of the body it was read from, or WEBodyNew.
@property (nonatomic, assign) long block;
/// The bytes it was read from; nil for a new paragraph.
@property (nonatomic, retain, nullable) NSData *original;
/// The attributes of <w:p>, with their leading space; nil if none.
@property (nonatomic, retain, nullable) NSData *attributes;
/// The <w:pPr> element, or nil.
@property (nonatomic, retain, nullable) NSData *properties;
/// For a locked paragraph, the text to show; it is never written.
@property (nonatomic, retain) NSMutableString *text;
/// Cover the text exactly, in order. No two neighbours look the same.
@property (nonatomic, retain) NSMutableArray<WERun *> *runs;
@property (nonatomic, retain) NSMutableArray<WEObject *> *atoms;   ///< by index
@property (nonatomic, retain) NSMutableArray<WEObject *> *markers; ///< by index

/// The paragraph as XML, built from its parts.
- (NSData *)XMLData;
/// What to write when saving: nil when it says the same as `original`, so those bytes are kept.
- (nullable NSData *)changedData;
/// The same text, looks, atoms, markers and properties.
- (BOOL)isEqualToParagraph:(WEParagraph *)other;
/// Joins neighbouring runs that look the same and drops empty ones.
- (void)coalesceRuns;

@end

/// Every block of the body as a paragraph, in order. Blocks that are not paragraphs are locked, and
/// so is every paragraph inside a field that began in an earlier block.
NSArray<WEParagraph *> *WEParagraphsOfBody(NSData *document);

NS_ASSUME_NONNULL_END
