// What an imported .rtf or .odt holds, on its way to a new .docx (PLAN.md D28, D30, task 9.6):
// paragraphs of runs, tables, notes, pictures, and a header and footer. The readers fill it in and
// WEDocxWriter writes it out; neither knows about the other. WEImportReport collects what was
// dropped or simplified, for the warning shown after the import (D31).
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef enum {
    WEImportText = 0,
    WEImportTab,
    WEImportLineBreak,
    WEImportPageBreak,
    WEImportPicture, ///< `picture` holds PNG or JPEG bytes
    WEImportNote,    ///< `note` holds the footnote's or endnote's paragraphs
    WEImportCommentStart, ///< `comment` is the comment's index in the document
    WEImportCommentEnd,
} WEImportRunKind;

typedef enum {
    WEImportLeft = 0,
    WEImportCentre,
    WEImportRight,
    WEImportJustified,
} WEImportAlignment;

@interface WEImportRun : NSObject {
  @private
    WEImportRunKind _kind;
    NSString *_text, *_font, *_color, *_highlight, *_link, *_pictureType;
    BOOL _bold, _italic, _underline, _strike, _endnote;
    int _halfPoints, _vertAlign;
    NSData *_picture;
    double _width, _height;
    NSArray *_note;
    int _comment;
}
+ (instancetype)runOfKind:(WEImportRunKind)kind;
@property (nonatomic, assign) WEImportRunKind kind;
@property (nonatomic, copy, nullable) NSString *text;
@property (nonatomic, assign) BOOL bold, italic, underline, strike;
@property (nonatomic, assign) int halfPoints; ///< 0 for the document's size
@property (nonatomic, assign) int vertAlign;  ///< 0 normal, 1 superscript, 2 subscript
@property (nonatomic, copy, nullable) NSString *font;
@property (nonatomic, copy, nullable) NSString *color;     ///< RRGGBB
@property (nonatomic, copy, nullable) NSString *highlight; ///< RRGGBB, matched to Word's set
@property (nonatomic, copy, nullable) NSString *link;      ///< a web address
@property (nonatomic, retain, nullable) NSData *picture;
@property (nonatomic, copy, nullable) NSString *pictureType; ///< "png" or "jpeg"
@property (nonatomic, assign) double width, height;          ///< points; 0 when not known
@property (nonatomic, assign) BOOL endnote;
@property (nonatomic, retain, nullable) NSArray *note; ///< of WEImportParagraph
@property (nonatomic, assign) int comment; ///< for the comment runs
/// Same look and link, so two text runs can be joined.
- (BOOL)looksLike:(WEImportRun *)other;
@end

@interface WEImportParagraph : NSObject {
  @private
    NSMutableArray *_runs;
    int _heading, _list, _listLevel, _leftIndent, _firstIndent;
    WEImportAlignment _alignment;
    BOOL _listRestart, _pageBreakBefore;
}
@property (nonatomic, retain) NSMutableArray *runs; ///< of WEImportRun
@property (nonatomic, assign) int heading;          ///< 0, or 1 to 6
@property (nonatomic, assign) WEImportAlignment alignment;
@property (nonatomic, assign) int list;             ///< 0 none, 1 bullets, 2 numbers
@property (nonatomic, assign) int listLevel;        ///< 0 to 8
@property (nonatomic, assign) BOOL listRestart;     ///< a numbered list that starts again at 1
@property (nonatomic, assign) int leftIndent;       ///< twips
@property (nonatomic, assign) int firstIndent;      ///< twips; negative for a hanging indent
@property (nonatomic, assign) BOOL pageBreakBefore;
/// The text of its text runs, for the tests.
- (NSString *)text;
@end

@interface WEImportTable : NSObject {
  @private
    NSMutableArray *_rows, *_widths;
    BOOL _merged;
}
/// Rows of cells; each cell an array of WEImportParagraph.
@property (nonatomic, retain) NSMutableArray *rows;
/// The columns' widths in twips, when the file gives them; may be empty.
@property (nonatomic, retain) NSMutableArray *widths;
@property (nonatomic, assign) BOOL merged; ///< merged cells were split apart
@end

/// A comment: who wrote it, when, and what it says.
@interface WEImportComment : NSObject {
  @private
    NSString *_author, *_initials, *_date;
    NSArray *_paragraphs;
}
@property (nonatomic, copy, nullable) NSString *author;
@property (nonatomic, copy, nullable) NSString *initials;
@property (nonatomic, copy, nullable) NSString *date; ///< as Word writes it: 2026-12-20T09:30:00Z
@property (nonatomic, retain, nullable) NSArray *paragraphs; ///< of WEImportParagraph
@end

/// What was left out or simplified, counted by kind, in the order first met.
@interface WEImportReport : NSObject {
  @private
    NSMutableArray *_lostOrder, *_simplifiedOrder;
    NSMutableDictionary *_lost, *_simplified, *_plurals;
}
/// Something not brought over: `one` and `many` name it, such as @"chart" and @"charts".
- (void)lost:(NSString *)one many:(NSString *)many;
/// Something brought over in a simpler form.
- (void)simplified:(NSString *)one many:(NSString *)many;
- (NSUInteger)countLost:(NSString *)one;
- (NSUInteger)countSimplified:(NSString *)one;
- (BOOL)isEmpty;
/// Such as "Not brought over: 2 text boxes, 1 chart. Simplified: 1 table with merged cells."
/// Empty when nothing was lost.
- (NSString *)message;
@end

@interface WEImportDocument : NSObject {
  @private
    NSMutableArray *_blocks, *_header, *_footer, *_comments;
    WEImportReport *_report;
}
/// WEImportParagraph and WEImportTable, in order.
@property (nonatomic, retain) NSMutableArray *blocks;
@property (nonatomic, retain) NSMutableArray *header; ///< of WEImportParagraph; empty for none
@property (nonatomic, retain) NSMutableArray *footer;
/// Of WEImportComment; a comment's runs give its index here.
@property (nonatomic, retain) NSMutableArray *comments;
@property (nonatomic, retain) WEImportReport *report;
+ (instancetype)document;
@end

NS_ASSUME_NONNULL_END
