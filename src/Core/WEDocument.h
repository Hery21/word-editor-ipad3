// A .docx opened for showing (PLAN.md Phase 3): its paragraphs, styles and lists, and what each
// thing we cannot edit looks like. No UIKit, so the PC tests cover it.
#import <Foundation/Foundation.h>

#import "RDZipArchive.h"
#import "WENumbering.h"
#import "WEParagraph.h"
#import "WEStyles.h"

NS_ASSUME_NONNULL_BEGIN

typedef enum {
    WEAtomOther = 0,
    WEAtomImage,     ///< `relationship` names the picture
    WEAtomText,      ///< a field's result or a text box: `text` is what it says
    WEAtomPageBreak, ///< a page or column break
    WEAtomNote,      ///< a footnote, endnote or comment mark
} WEAtomKind;

@interface WEAtom : NSObject {
  @private
    WEAtomKind _kind;
    NSString *_relationship, *_text;
    long _width, _height;
}
@property (nonatomic, assign) WEAtomKind kind;
@property (nonatomic, retain, nullable) NSString *relationship;
@property (nonatomic, retain) NSString *text;
@property (nonatomic, assign) long width, height; ///< EMU, 12700 to the point; 0 when not said
+ (instancetype)atomWithData:(NSData *)bytes;
@end

/// The cells' text of a table block, row by row.
NSArray<NSArray<NSString *> *> *WETableRows(NSData *table);

@interface WEDocument : NSObject {
  @private
    RDZipArchive *_archive;
    NSArray *_paragraphs;
    WEStyles *_styles;
    WENumbering *_numbering;
    NSDictionary *_targets, *_externals;
    NSString *_readOnlyMessage;
    NSDictionary *_overlay;
NSString *_mainPart;
NSDictionary *_byType;
}
/// Nil with a message a person can read when the file is refused.
+ (nullable instancetype)documentWithData:(NSData *)data
                                  message:(NSString *_Nullable *_Nullable)why;

@property (nonatomic, retain) NSArray<WEParagraph *> *paragraphs; ///< one for every block
@property (nonatomic, retain) WEStyles *styles;
@property (nonatomic, retain) WENumbering *numbering;
@property (nonatomic, retain, nullable) NSString *readOnlyMessage; ///< nil when editable

/// Reads relationships, styles and lists again, with these parts in place of the file's.
- (void)useParts:(NSDictionary<NSString *, NSData *> *)parts;
/// The part a relationship points to, such as a picture.
- (nullable NSData *)dataForRelationship:(NSString *)relationshipId;
/// The web address of a <w:hyperlink> start tag, or nil (a jump inside the document, say).
- (nullable NSString *)addressOfLink:(NSData *)link;
/// The part a relationship of this type points to, such as "footnotes"; nil when there is none.
- (nullable NSString *)partOfType:(NSString *)type;
/// The part a relationship of the main part points to, such as a header's; nil when none.
- (nullable NSString *)partOfRelationship:(NSString *)relationshipId;
/// A part's bytes, with any changes given to useParts: in place.
- (nullable NSData *)dataOfPart:(NSString *)name;

@end

NS_ASSUME_NONNULL_END
