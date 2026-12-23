// Reads an .rtf file for the import (PLAN.md D28, D30, task 9.6): plain C, like WEXMLScanner, so the
// hard part (groups, destinations, code pages, \u and its fallback, pictures, tables, notes) is
// tested without Foundation. It reports what it reads to a handler; WERTFReader builds the
// document from that. Nothing is kept between calls: every pointer handed to the handler is only
// good during that call.
#ifndef WERTFScan_h
#define WERTFScan_h

#include <stddef.h>
#include <stdint.h>

/// The look of a stretch of text.
typedef struct {
    unsigned bold : 1, italic : 1, underline : 1, strike : 1;
    int vertAlign;       ///< 0 normal, 1 superscript, 2 subscript
    int halfPoints;      ///< \fs: RTF's default is 24 (12 points)
    long color;          ///< 0xRRGGBB, or -1 for automatic
    long highlight;      ///< 0xRRGGBB, or -1 for none
    const char *font;    ///< the font's name (ASCII only), or NULL
} WERTFLook;

/// The settings of a paragraph, given when it ends.
typedef struct {
    int alignment;   ///< 0 left, 1 centre, 2 right, 3 justified
    int heading;     ///< 0, or 1 to 9 from \outlinelevel or a "heading N" style
    int leftIndent;  ///< twips
    int firstIndent; ///< twips; negative for a hanging indent
    unsigned inTable : 1, pageBreakBefore : 1;
    unsigned listText : 1; ///< the paragraph had a \listtext or \pntext label, now plain text
} WERTFParagraph;

typedef enum {
    WERTFTab = 0,
    WERTFLineBreak,
    WERTFPageBreak,
} WERTFMark;

typedef enum {
    WERTFPicturePNG = 1,
    WERTFPictureJPEG,
} WERTFPictureFormat;

/// What could not be brought over, or was simplified, each time it is met.
typedef enum {
    WERTFLostShape = 0,      ///< a shape, text box or floating picture
    WERTFLostObject,         ///< an embedded object, such as a chart
    WERTFLostPictureFormat,  ///< a picture in a format other than PNG or JPEG
    WERTFLostComment,
    WERTFLostTrackedChange,  ///< simplified: the change is shown as accepted
    WERTFLostNestedTable,    ///< simplified: its cells become text
    WERTFLostField,          ///< simplified: kept as the text it showed
    WERTFLostListItem,       ///< simplified: the bullet or number is plain text
    WERTFLostHeaderVariant,  ///< a first-page, left or right header or footer
    WERTFLostColumns,        ///< text in columns
    WERTFLostCharacters,     ///< bytes of a code page we cannot read
    WERTFLostHiddenText,
    WERTFLostKinds
} WERTFLoss;

typedef enum {
    WERTFHeader = 0,
    WERTFFooter,
} WERTFPart;

/// Every function may be NULL. `context` is passed back to each.
typedef struct {
    void *context;
    /// Text with one look; UTF-16, with no control characters and no unpaired surrogates.
    void (*text)(void *context, const uint16_t *units, size_t count, const WERTFLook *look);
    void (*mark)(void *context, WERTFMark mark, const WERTFLook *look);
    /// The end of a paragraph.
    void (*paragraph)(void *context, const WERTFParagraph *paragraph);
    /// The end of a table cell, which also ends the paragraph in it.
    void (*cell)(void *context, const WERTFParagraph *paragraph);
    /// The end of a table row: the cells' right edges in twips (\cellx) and whether any is merged.
    void (*row)(void *context, const int *rightEdges, int count, int merged);
    void (*noteStart)(void *context, int endnote, const WERTFLook *look);
    void (*noteEnd)(void *context);
    void (*partStart)(void *context, WERTFPart part);
    void (*partEnd)(void *context);
    /// A link's address, as written in the HYPERLINK field.
    void (*linkStart)(void *context, const char *address, size_t length);
    void (*linkEnd)(void *context);
    /// A picture's bytes and its size on the page in twips (0 when the file does not say).
    void (*picture)(void *context, WERTFPictureFormat format, const uint8_t *bytes, size_t length,
                    int width, int height);
    void (*lost)(void *context, WERTFLoss loss);
} WERTFHandler;

typedef enum {
    WERTFOK = 0,
    WERTFNotRTF,       ///< does not start with {\rtf
    WERTFOutOfMemory,
} WERTFStatus;

/// Reads the whole file and reports it to `handler`. Damage after the start, such as a missing
/// closing brace, is read as far as it goes.
WERTFStatus WERTFScan(const uint8_t *bytes, size_t length, const WERTFHandler *handler);

/// The character a byte means in a Windows code page (874, 1250 to 1258), or U+FFFD; 0 for
/// another code page. Exposed for the tests.
uint16_t WERTFCodePageCharacter(int codePage, uint8_t byte);

#endif
