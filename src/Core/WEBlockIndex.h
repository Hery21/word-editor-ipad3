// The blocks of a main document part (word/document.xml): every direct child of <w:body>, with
// its exact byte range (PLAN.md 6.2, task 1.4). Saving copies the bytes before the first block,
// between blocks and after the last one unchanged, and writes each block either as its original
// bytes or regenerated (D2). Plain C, like WEXMLScanner.
//
// The whole part is checked with WEXMLScanner, so a damaged part is refused, not half-indexed.
// Only the usual form is accepted for editing: root <w:document> with the w prefix bound to the
// Transitional namespace. Anything else gets a status that makes the file read-only (PLAN.md 6.5).
#ifndef WEBlockIndex_h
#define WEBlockIndex_h

#include "WEXMLScanner.h"

typedef enum {
    WEBlockParagraph = 1, ///< w:p
    WEBlockTable,         ///< w:tbl
    WEBlockSection,       ///< w:sectPr, the last section's page settings
    WEBlockMarker,        ///< w:bookmarkStart and similar: no content, kept as they are
    WEBlockOther,         ///< anything else, such as w:sdt or mc:AlternateContent: locked
} WEBlockKind;

typedef struct {
    WEBlockKind kind;
    size_t start; ///< the < of its start tag
    size_t end;   ///< one past the > of its end tag (or of its start tag, if it is <x/>)
} WEBlock;

typedef enum {
    WEBlockIndexOK = 0,
    WEBlockIndexNotWellFormed, ///< see xmlError and errorOffset
    WEBlockIndexNotADocument,  ///< the root is not a document, or it has no <w:body> with content
    WEBlockIndexUnusualPrefix, ///< a document, but not written as w: bound to Transitional
    WEBlockIndexStrict,        ///< the Strict form of the format
    WEBlockIndexOutOfMemory,
    WEBlockIndexOtherEncoding, ///< declares an encoding other than UTF-8
} WEBlockIndexStatus;

typedef struct {
    WEBlockIndexStatus status;
    WEXMLError xmlError;
    size_t errorOffset;
    size_t bodyContentStart; ///< just after <w:body ...>
    size_t bodyContentEnd;   ///< the < of </w:body>
    WEBlock *blocks;         ///< in document order; NULL unless status is OK
    size_t count;
    size_t capacity;
} WEBlockIndex;

/// Indexes the bytes, which are not copied. Always call WEBlockIndexFree afterwards.
WEBlockIndexStatus WEBlockIndexBuild(WEBlockIndex *index, const uint8_t *bytes, size_t length);

void WEBlockIndexFree(WEBlockIndex *index);

#endif
