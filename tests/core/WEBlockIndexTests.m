#import "RDTest.h"
#import "WEBlockIndex.h"

#include <stdlib.h>
#include <string.h>

// Plain C, like the index itself.

#define WNS "\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\""

static const char *Document =
    "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\r\n"
    "<w:document xmlns:w=" WNS " xmlns:r=\"urn:r\"><w:body>"
    "<w:p><w:r><w:t>One</w:t></w:r></w:p>\n"
    "<!-- between -->"
    "<w:tbl><w:tr><w:tc><w:p><w:r><w:t>Cell</w:t></w:r></w:p></w:tc></w:tr></w:tbl>"
    "<w:bookmarkStart w:id=\"0\" w:name=\"b\"/>"
    "<w:p/>"
    "<w:sdt><w:sdtContent><w:p/></w:sdtContent></w:sdt>"
    "<w:sectPr><w:pgSz w:w=\"11906\" w:h=\"16838\"/></w:sectPr>"
    "</w:body></w:document>";

static WEBlockIndexStatus StatusOf(const char *xml) {
    WEBlockIndex index;
    WEBlockIndexStatus status = WEBlockIndexBuild(&index, (const uint8_t *)xml, strlen(xml));
    WEBlockIndexFree(&index);
    return status;
}

/// True when block `i` of `index` covers exactly `text`.
static int BlockIs(const char *xml, const WEBlockIndex *index, size_t i, const char *text) {
    const WEBlock *b = index->blocks + i;
    return strlen(text) == b->end - b->start &&
           memcmp(xml + b->start, text, b->end - b->start) == 0;
}

RDTest(blockIndexFindsEveryChildOfTheBodyWithItsBytes) {
    WEBlockIndex index;
    RDAssertEqualInt(WEBlockIndexOK,
                     WEBlockIndexBuild(&index, (const uint8_t *)Document, strlen(Document)));
    RDAssertEqualInt(6, index.count);
    if (index.count != 6) {
        WEBlockIndexFree(&index);
        return;
    }
    RDAssertEqualInt(WEBlockParagraph, index.blocks[0].kind);
    RDAssertTrue(BlockIs(Document, &index, 0, "<w:p><w:r><w:t>One</w:t></w:r></w:p>"));
    RDAssertEqualInt(WEBlockTable, index.blocks[1].kind);
    RDAssertTrue(BlockIs(Document, &index, 1,
                         "<w:tbl><w:tr><w:tc><w:p><w:r><w:t>Cell</w:t></w:r></w:p></w:tc></w:tr>"
                         "</w:tbl>"));
    RDAssertEqualInt(WEBlockMarker, index.blocks[2].kind);
    RDAssertTrue(BlockIs(Document, &index, 2, "<w:bookmarkStart w:id=\"0\" w:name=\"b\"/>"));
    RDAssertEqualInt(WEBlockParagraph, index.blocks[3].kind);
    RDAssertTrue(BlockIs(Document, &index, 3, "<w:p/>"));
    RDAssertEqualInt(WEBlockOther, index.blocks[4].kind);
    RDAssertEqualInt(WEBlockSection, index.blocks[5].kind);
    RDAssertTrue(
        BlockIs(Document, &index, 5, "<w:sectPr><w:pgSz w:w=\"11906\" w:h=\"16838\"/></w:sectPr>"));
    WEBlockIndexFree(&index);
}

RDTest(blockIndexMarksTheBodyContent) {
    WEBlockIndex index;
    WEBlockIndexBuild(&index, (const uint8_t *)Document, strlen(Document));
    const char *body = strstr(Document, "<w:body>") + strlen("<w:body>");
    RDAssertEqualInt(body - Document, index.bodyContentStart);
    RDAssertEqualInt(strstr(Document, "</w:body>") - Document, index.bodyContentEnd);
    RDAssertEqualInt(index.bodyContentStart, index.blocks[0].start);
    RDAssertEqualInt(index.bodyContentEnd, index.blocks[index.count - 1].end);
    WEBlockIndexFree(&index);
}

RDTest(blockIndexLeavesOnlySpaceAndCommentsBetweenBlocks) {
    WEBlockIndex index;
    WEBlockIndexBuild(&index, (const uint8_t *)Document, strlen(Document));
    size_t from = index.bodyContentStart;
    for (size_t i = 0; i <= index.count; i++) {
        size_t to = i < index.count ? index.blocks[i].start : index.bodyContentEnd;
        RDAssertTrue(to >= from);
        size_t gap = to - from;
        RDAssertTrue(gap == 0 ||
                     (gap == 17 && memcmp(Document + from, "\n<!-- between -->", 17) == 0));
        if (i < index.count)
            from = index.blocks[i].end;
    }
    WEBlockIndexFree(&index);
}

RDTest(blockIndexLetsOneBlockBeReplacedWithoutTouchingTheRest) {
    WEBlockIndex index;
    WEBlockIndexBuild(&index, (const uint8_t *)Document, strlen(Document));
    const WEBlock *b = index.blocks + 3;
    const char *replacement = "<w:p><w:r><w:t>New</w:t></w:r></w:p>";
    size_t length = strlen(Document) - (b->end - b->start) + strlen(replacement);
    char *spliced = malloc(length + 1);
    memcpy(spliced, Document, b->start);
    memcpy(spliced + b->start, replacement, strlen(replacement));
    strcpy(spliced + b->start + strlen(replacement), Document + b->end);
    WEBlockIndex again;
    RDAssertEqualInt(WEBlockIndexOK, WEBlockIndexBuild(&again, (const uint8_t *)spliced, length));
    RDAssertEqualInt(index.count, again.count);
    RDAssertTrue(BlockIs(spliced, &again, 3, replacement));
    for (size_t i = 0; i < 3; i++)
        RDAssertEqualInt(index.blocks[i].end, again.blocks[i].end);
    WEBlockIndexFree(&again);
    free(spliced);
    WEBlockIndexFree(&index);
}

RDTest(blockIndexRefusesADamagedPartAndSaysWhere) {
    const char *xml = "<w:document xmlns:w=" WNS "><w:body><w:p></w:body></w:document>";
    WEBlockIndex index;
    RDAssertEqualInt(WEBlockIndexNotWellFormed,
                     WEBlockIndexBuild(&index, (const uint8_t *)xml, strlen(xml)));
    RDAssertEqualInt(WEXMLErrorMismatchedEndTag, index.xmlError);
    RDAssertEqualInt(strstr(xml, "</w:body>") - xml, index.errorOffset);
    RDAssertTrue(index.blocks == NULL && index.count == 0);
    WEBlockIndexFree(&index);
    // Damage after the body is found too.
    RDAssertEqualInt(WEBlockIndexNotWellFormed,
                     StatusOf("<w:document xmlns:w=" WNS "><w:body/></w:document><x/>"));
    RDAssertEqualInt(WEBlockIndexNotWellFormed,
                     StatusOf("<w:document xmlns:w=\"urn:other\"><w:body></w:document>"));
}

RDTest(blockIndexAcceptsOnlyTheUsualFormForEditing) {
    RDAssertEqualInt(WEBlockIndexStrict,
                     StatusOf("<w:document xmlns:w=\"http://purl.oclc.org/ooxml/wordprocessingml/"
                              "main\"><w:body><w:p/></w:body></w:document>"));
    RDAssertEqualInt(WEBlockIndexUnusualPrefix,
                     StatusOf("<x:document xmlns:x=" WNS "><x:body><x:p/></x:body></x:document>"));
    RDAssertEqualInt(WEBlockIndexUnusualPrefix, StatusOf("<document><body><p/></body></document>"));
    RDAssertEqualInt(WEBlockIndexUnusualPrefix,
                     StatusOf("<w:document><w:body><w:p/></w:body></w:document>"));
    RDAssertEqualInt(WEBlockIndexUnusualPrefix,
                     StatusOf("<w:document xmlns:w=\"urn:other\"><w:body/></w:document>"));
    RDAssertEqualInt(WEBlockIndexNotADocument, StatusOf("<w:styles xmlns:w=" WNS "/>"));
    RDAssertEqualInt(WEBlockIndexNotADocument,
                     StatusOf("<w:styles xmlns:w=" WNS "><w:body><w:p/></w:body></w:styles>"));
    RDAssertEqualInt(WEBlockIndexUnusualPrefix, StatusOf("<x:document xmlns:x=" WNS " xmlns:w=" WNS
                                                         "><w:body><w:p/></w:body></x:document>"));
    RDAssertEqualInt(WEBlockIndexNotADocument,
                     StatusOf("<w:document xmlns:w=" WNS "><w:background/></w:document>"));
    RDAssertEqualInt(WEBlockIndexNotADocument,
                     StatusOf("<w:document xmlns:w=" WNS "><w:body/></w:document>"));
    RDAssertEqualInt(WEBlockIndexOK,
                     StatusOf("<w:document xmlns:w=" WNS "><w:body></w:body></w:document>"));
}

/// A body of `paragraphs` paragraphs, each with a few runs, like the long sample document.
static char *LongDocument(int paragraphs, size_t *length) {
    const char *head = "<w:document xmlns:w=" WNS "><w:body>";
    const char *paragraph = "<w:p><w:pPr><w:pStyle w:val=\"Normal\"/></w:pPr>"
                            "<w:r><w:t xml:space=\"preserve\">Some </w:t></w:r>"
                            "<w:r><w:rPr><w:b/></w:rPr><w:t>words</w:t></w:r></w:p>";
    const char *tail = "<w:sectPr/></w:body></w:document>";
    size_t size = strlen(head) + (size_t)paragraphs * strlen(paragraph) + strlen(tail);
    char *xml = malloc(size + 1);
    char *p = xml;
    strcpy(p, head);
    p += strlen(head);
    for (int i = 0; i < paragraphs; i++) {
        strcpy(p, paragraph);
        p += strlen(paragraph);
    }
    strcpy(p, tail);
    *length = size;
    return xml;
}

RDTest(blockIndexHandlesALongDocument) {
    size_t length = 0;
    char *xml = LongDocument(1500, &length);
    WEBlockIndex index;
    RDAssertEqualInt(WEBlockIndexOK, WEBlockIndexBuild(&index, (const uint8_t *)xml, length));
    RDAssertEqualInt(1501, index.count);
    size_t previousEnd = index.bodyContentStart;
    int paragraphs = 0;
    for (size_t i = 0; i < index.count; i++) {
        RDAssertEqualInt(previousEnd, index.blocks[i].start);
        RDAssertTrue(index.blocks[i].end > index.blocks[i].start);
        previousEnd = index.blocks[i].end;
        paragraphs += index.blocks[i].kind == WEBlockParagraph;
    }
    RDAssertEqualInt(1500, paragraphs);
    RDAssertEqualInt(WEBlockSection, index.blocks[1500].kind);
    WEBlockIndexFree(&index);
    free(xml);
}

RDTest(blockIndexFreeCanBeCalledTwice) {
    WEBlockIndex index;
    WEBlockIndexBuild(&index, (const uint8_t *)Document, strlen(Document));
    WEBlockIndexFree(&index);
    WEBlockIndexFree(&index);
    RDAssertTrue(index.blocks == NULL && index.count == 0);
}

#define DECLARED(e)                                                                                \
    "<?xml version=\"1.0\" encoding=" e "?><w:document xmlns:w=" WNS "><w:body><w:p/>"             \
    "</w:body></w:document>"

RDTest(blockIndexAcceptsOnlyUTF8ForEditing) {
    // We write UTF-8, so a part that declares anything else must not be spliced into.
    RDAssertEqualInt(WEBlockIndexOK, StatusOf(DECLARED("\"UTF-8\"")));
    RDAssertEqualInt(WEBlockIndexOK, StatusOf(DECLARED("'utf-8'")));
    RDAssertEqualInt(WEBlockIndexOtherEncoding, StatusOf(DECLARED("\"ISO-8859-1\"")));
    RDAssertEqualInt(WEBlockIndexOtherEncoding, StatusOf(DECLARED("\"US-ASCII\"")));
    RDAssertEqualInt(WEBlockIndexOtherEncoding, StatusOf(DECLARED("\"UTF-8x\"")));
}
