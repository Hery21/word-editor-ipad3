// Plain C in a .m file, so both Makefiles pick it up. See WEBlockIndex.h.
#include "WEBlockIndex.h"

#include <stdlib.h>
#include <string.h>

static const char *const TransitionalNamespace =
    "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
static const char *const StrictNamespace = "http://purl.oclc.org/ooxml/wordprocessingml/main";

static int NameIs(const uint8_t *b, const WEXMLToken *t, const char *name) {
    return WEXMLBytesEqual(b, t->nameStart, t->nameLength, name);
}

/// True for "document" with any prefix, or none.
static int IsSomeDocument(const uint8_t *b, const WEXMLToken *t) {
    static const char local[] = "document";
    size_t n = sizeof local - 1;
    if (t->nameLength < n || memcmp(b + t->nameStart + t->nameLength - n, local, n) != 0)
        return 0;
    return t->nameLength == n || b[t->nameStart + t->nameLength - n - 1] == ':';
}

/// True when an <?xml ...?> declaration names an encoding that is not UTF-8.
static int DeclaresOtherEncoding(const uint8_t *b, const WEXMLToken *t) {
    static const char key[] = "encoding", utf8[] = "utf-8";
    size_t p = t->contentStart, end = p + t->contentLength;
    if (t->contentLength < 4 || memcmp(b + p, "xml", 3) != 0 || b[p + 3] > ' ')
        return 0;
    while (p + sizeof key - 1 <= end && memcmp(b + p, key, sizeof key - 1) != 0)
        p++;
    if (p + sizeof key - 1 > end)
        return 0;
    while (p < end && b[p] != '"' && b[p] != '\'')
        p++;
    if (end - p < sizeof utf8 + 1) // quote, five letters, quote
        return 1;
    uint8_t quote = b[p++];
    for (size_t i = 0; i < sizeof utf8 - 1; i++, p++)
        if ((b[p] >= 'A' && b[p] <= 'Z' ? b[p] + 32 : b[p]) != utf8[i])
            return 1;
    return b[p] != quote;
}

static WEBlockKind KindOf(const uint8_t *b, const WEXMLToken *t) {
    static const char *const markers[] = {
        "w:bookmarkStart",    "w:bookmarkEnd",      "w:commentRangeStart", "w:commentRangeEnd",
        "w:permStart",        "w:permEnd",          "w:proofErr",          "w:moveFromRangeStart",
        "w:moveFromRangeEnd", "w:moveToRangeStart", "w:moveToRangeEnd"};
    if (NameIs(b, t, "w:p"))
        return WEBlockParagraph;
    if (NameIs(b, t, "w:tbl"))
        return WEBlockTable;
    if (NameIs(b, t, "w:sectPr"))
        return WEBlockSection;
    for (size_t i = 0; i < sizeof markers / sizeof markers[0]; i++)
        if (NameIs(b, t, markers[i]))
            return WEBlockMarker;
    return WEBlockOther;
}

/// How the root binds the w prefix.
static WEBlockIndexStatus NamespaceStatus(const uint8_t *b, const WEXMLToken *root) {
    size_t cursor = 0;
    WEXMLAttribute a;
    while (WEXMLNextAttribute(b, root, &cursor, &a)) {
        if (!WEXMLBytesEqual(b, a.nameStart, a.nameLength, "xmlns:w"))
            continue;
        if (WEXMLBytesEqual(b, a.valueStart, a.valueLength, TransitionalNamespace))
            return WEBlockIndexOK;
        if (WEXMLBytesEqual(b, a.valueStart, a.valueLength, StrictNamespace))
            return WEBlockIndexStrict;
        return WEBlockIndexUnusualPrefix;
    }
    return WEBlockIndexUnusualPrefix;
}

static int Append(WEBlockIndex *index, WEBlockKind kind, size_t start) {
    if (index->count == index->capacity) {
        size_t capacity = index->capacity ? index->capacity * 2 : 64;
        WEBlock *more = realloc(index->blocks, capacity * sizeof(WEBlock));
        if (!more)
            return 0;
        index->blocks = more;
        index->capacity = capacity;
    }
    WEBlock *block = index->blocks + index->count;
    block->kind = kind;
    block->start = start;
    block->end = start;
    index->count++;
    return 1;
}

static WEBlockIndexStatus Done(WEBlockIndex *index, WEBlockIndexStatus status) {
    if (status != WEBlockIndexOK) {
        free(index->blocks);
        index->blocks = NULL;
        index->count = 0;
        index->capacity = 0;
    }
    index->status = status;
    return status;
}

WEBlockIndexStatus WEBlockIndexBuild(WEBlockIndex *index, const uint8_t *bytes, size_t length) {
    memset(index, 0, sizeof *index);
    WEXMLScanner *scanner = malloc(sizeof *scanner); // a few KB: keep it off the stack
    if (!scanner)
        return Done(index, WEBlockIndexOutOfMemory);
    WEXMLScannerInit(scanner, bytes, length);
    // The first problem found decides the status, but the scan always goes on to the end: a part
    // that is not well formed is reported as such, whatever else is wrong with it.
    WEBlockIndexStatus status = WEBlockIndexOK;
    int bodySeen = 0;
    int inBody = 0;
    WEXMLToken t;
    WEXMLTokenKind kind;
    while ((kind = WEXMLScannerNext(scanner, &t)) != WEXMLTokenEnd) {
        if (kind == WEXMLTokenError) {
            index->xmlError = scanner->error;
            index->errorOffset = scanner->errorOffset;
            free(scanner);
            return Done(index, WEBlockIndexNotWellFormed);
        }
        if (status != WEBlockIndexOK)
            continue;
        if (kind == WEXMLTokenInstruction && DeclaresOtherEncoding(bytes, &t)) {
            status = WEBlockIndexOtherEncoding;
            continue;
        }
        if (kind == WEXMLTokenStartTag && t.depth == 0) {
            if (!NameIs(bytes, &t, "w:document"))
                status = IsSomeDocument(bytes, &t) ? WEBlockIndexUnusualPrefix
                                                   : WEBlockIndexNotADocument;
            else
                status = NamespaceStatus(bytes, &t);
        } else if (kind == WEXMLTokenStartTag && t.depth == 1 && !bodySeen &&
                   NameIs(bytes, &t, "w:body")) {
            bodySeen = 1;
            if (t.selfClosing)
                status = WEBlockIndexNotADocument; // nothing to edit, and nowhere to splice
            inBody = !t.selfClosing;
            index->bodyContentStart = t.end;
        } else if (inBody && kind == WEXMLTokenStartTag && t.depth == 2) {
            if (!Append(index, KindOf(bytes, &t), t.start)) {
                status = WEBlockIndexOutOfMemory;
                break;
            }
            if (t.selfClosing)
                index->blocks[index->count - 1].end = t.end;
        } else if (inBody && kind == WEXMLTokenEndTag && t.depth == 2) {
            index->blocks[index->count - 1].end = t.end;
        } else if (inBody && kind == WEXMLTokenEndTag && t.depth == 1) {
            index->bodyContentEnd = t.start;
            inBody = 0;
        }
    }
    free(scanner);
    if (status == WEBlockIndexOK && !bodySeen)
        status = WEBlockIndexNotADocument;
    return Done(index, status);
}

void WEBlockIndexFree(WEBlockIndex *index) {
    free(index->blocks);
    memset(index, 0, sizeof *index);
}
