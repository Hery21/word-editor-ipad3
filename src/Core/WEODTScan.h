// Reads the text of an .odt for the import (PLAN.md D28, D30, task 9.6): content.xml and
// styles.xml, through WEXMLScanner. Plain C like WERTFScan, and it reports to a handler in the same
// way, with the same look of text (WERTFLook). Styles are worked out here, so the handler gets
// plain bold, size and so on. WEODTReader opens the zip, fetches the pictures and builds the
// document. Every pointer handed to the handler is only good during that call.
#ifndef WEODTScan_h
#define WEODTScan_h

#include <stddef.h>
#include <stdint.h>

#include "WERTFScan.h"

/// The settings of a paragraph, given when it ends.
typedef struct {
    int alignment;   ///< 0 left, 1 centre, 2 right, 3 justified
    int heading;     ///< 0, or 1 to 10 from text:h
    int leftIndent;  ///< twips
    int firstIndent; ///< twips; negative for a hanging indent
    int list;        ///< 0 none, 1 bullets, 2 numbers
    int listLevel;   ///< 0 to 8
    unsigned inTable : 1, pageBreakBefore : 1;
    unsigned listRestart : 1; ///< the first item of a numbered list that counts from 1 again
} WEODTParagraph;

/// What could not be brought over, or was simplified, each time it is met.
typedef enum {
    WEODTLostShape = 0,     ///< a drawing shape
    WEODTLostTextBox,
    WEODTLostObject,        ///< a chart, formula or other embedded object
    WEODTLostTrackedChange, ///< simplified: shown as accepted
    WEODTLostNestedTable,   ///< simplified: its cells' paragraphs are kept
    WEODTLostField,         ///< simplified: kept as the text it showed
    WEODTLostIndex,         ///< simplified: a table of contents or index, as text
    WEODTLostHeaderVariant, ///< a first-page or left-page header or footer
    WEODTLostHiddenText,
    WEODTLostComment,       ///< a comment inside a note, header or comment
    WEODTLostKinds
} WEODTLoss;

/// Every function may be NULL. `context` is passed back to each.
typedef struct {
    void *context;
    /// Text with one look; UTF-16, with no control characters and no unpaired surrogates.
    void (*text)(void *context, const uint16_t *units, size_t count, const WERTFLook *look);
    void (*mark)(void *context, WERTFMark mark, const WERTFLook *look);
    void (*paragraph)(void *context, const WEODTParagraph *paragraph);
    /// A table in the body. Its paragraphs come with inTable set; cells and rows end as they go.
    void (*tableStart)(void *context);
    void (*cellEnd)(void *context);
    void (*rowEnd)(void *context);
    /// The columns' widths in twips (0 when not given), and whether cells were merged.
    void (*tableEnd)(void *context, const int *widths, int count, int merged);
    void (*noteStart)(void *context, int endnote);
    void (*noteEnd)(void *context);
    void (*partStart)(void *context, WERTFPart part);
    void (*partEnd)(void *context);
    void (*linkStart)(void *context, const char *address, size_t length);
    void (*linkEnd)(void *context);
    /// A picture: its name in the zip as written (such as "Pictures/1.png"), and its size in twips.
    void (*picture)(void *context, const char *name, size_t length, int width, int height);
    /// A comment starts here. `name` is empty when it marks no range. Its paragraphs follow, then
    /// commentEnd. UTF-8, NUL-terminated.
    void (*commentStart)(void *context, const char *name, const char *author, const char *date);
    void (*commentEnd)(void *context);
    /// The end of the text a named comment marks.
    void (*commentRangeEnd)(void *context, const char *name);
    void (*lost)(void *context, WEODTLoss loss);
} WEODTHandler;

typedef enum {
    WEODTOK = 0,
    WEODTBadXML,    ///< content.xml or styles.xml is not well formed
    WEODTNotText,   ///< no office:text: not a text document
    WEODTOutOfMemory,
} WEODTStatus;

/// Reads `content` (content.xml) with the styles in `styles` (styles.xml, may be NULL), and reports
/// the header and footer first, then the body.
WEODTStatus WEODTScan(const uint8_t *content, size_t contentLength, const uint8_t *styles,
                      size_t stylesLength, const WEODTHandler *handler);

/// A length such as "2.5cm", "1in" or "12pt" in twips; 0 when it cannot be read.
int WEODTTwips(const char *length);

#endif
