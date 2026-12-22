#import "RDTest.h"
#import "WEBodyWriter.h"

#include <stdlib.h>
#include <string.h>

#define WNS "\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\""
#define HEAD "<w:document xmlns:w=" WNS "><w:body>\n"
#define A "<w:p><w:r><w:t>a</w:t></w:r></w:p>"
#define B "<w:p><w:r><w:t>b</w:t></w:r></w:p>"
#define SECT "<w:sectPr/>"
#define TAIL "</w:body></w:document>"

static const char *Original = HEAD A "<!-- 1 -->" B "<!-- 2 -->" SECT "\n" TAIL;
static const char *New = "<w:p><w:r><w:t>new</w:t></w:r></w:p>";

/// Writes `pieces` into Original and returns the status; the result, if any, goes into `out`.
static WEBodyWriteStatus Write(const WEBodyPiece *pieces, size_t count, char out[1024]) {
    WEBlockIndex index;
    WEBlockIndexBuild(&index, (const uint8_t *)Original, strlen(Original));
    uint8_t *bytes = NULL;
    size_t length = 0;
    WEBodyWriteStatus status = WEBodyWrite((const uint8_t *)Original, strlen(Original), &index,
                                           pieces, count, &bytes, &length);
    out[0] = 0;
    if (status == WEBodyWriteOK && length < 1024) {
        memcpy(out, bytes, length);
        out[length] = 0;
    }
    free(bytes);
    WEBlockIndexFree(&index);
    return status;
}

static WEBodyPiece Keep(long source) {
    WEBodyPiece piece = {source, NULL, 0};
    return piece;
}

static WEBodyPiece Put(long source, const char *text) {
    WEBodyPiece piece = {source, (const uint8_t *)text, strlen(text)};
    return piece;
}

static int Gives(const WEBodyPiece *pieces, size_t count, const char *expected) {
    char out[1024];
    return Write(pieces, count, out) == WEBodyWriteOK && strcmp(out, expected) == 0;
}

static WEBodyWriteStatus StatusOfPieces(const WEBodyPiece *pieces, size_t count) {
    char out[1024];
    return Write(pieces, count, out);
}

RDTest(bodyWriterGivesTheOriginalBytesWhenNothingChanged) {
    WEBodyPiece pieces[] = {Keep(0), Keep(1), Keep(2)};
    RDAssertTrue(Gives(pieces, 3, Original));
}

RDTest(bodyWriterChangesOnlyTheReplacedBlock) {
    WEBodyPiece pieces[] = {Keep(0), Put(1, New), Keep(2)};
    RDAssertTrue(Gives(pieces, 3,
                       HEAD A "<!-- 1 --><w:p><w:r><w:t>new</w:t></w:r></w:p><!-- 2 -->" SECT
                              "\n" TAIL));
}

RDTest(bodyWriterAddsABlockWhereItIsAsked) {
    WEBodyPiece pieces[] = {Put(WEBodyNew, "<w:p/>"), Keep(0), Put(WEBodyNew, "<w:p/>"), Keep(1),
                            Keep(2)};
    RDAssertTrue(
        Gives(pieces, 5, HEAD "<w:p/>" A "<w:p/><!-- 1 -->" B "<!-- 2 -->" SECT "\n" TAIL));
}

RDTest(bodyWriterKeepsTheGapsAroundARemovedBlock) {
    WEBodyPiece noFirst[] = {Keep(1), Keep(2)};
    RDAssertTrue(Gives(noFirst, 2, HEAD "<!-- 1 -->" B "<!-- 2 -->" SECT "\n" TAIL));
    WEBodyPiece noSecond[] = {Keep(0), Keep(2)};
    RDAssertTrue(Gives(noSecond, 2, HEAD A "<!-- 1 --><!-- 2 -->" SECT "\n" TAIL));
}

RDTest(bodyWriterRefusesPiecesOutOfOrderOrOutOfRange) {
    WEBodyPiece backwards[] = {Keep(1), Keep(0), Keep(2)};
    RDAssertEqualInt(WEBodyWriteBadPieces, StatusOfPieces(backwards, 3));
    WEBodyPiece twice[] = {Keep(0), Keep(0), Keep(2)};
    RDAssertEqualInt(WEBodyWriteBadPieces, StatusOfPieces(twice, 3));
    WEBodyPiece beyond[] = {Keep(2), Keep(3)};
    RDAssertEqualInt(WEBodyWriteBadPieces, StatusOfPieces(beyond, 2));
    WEBodyPiece negative[] = {Keep(-2), Keep(2)};
    RDAssertEqualInt(WEBodyWriteBadPieces, StatusOfPieces(negative, 2));
    WEBodyPiece empty[] = {Keep(WEBodyNew), Keep(2)};
    RDAssertEqualInt(WEBodyWriteBadPieces, StatusOfPieces(empty, 2));
}

RDTest(bodyWriterNeverLosesTheSectionSettings) {
    WEBodyPiece dropped[] = {Keep(0), Keep(1)};
    RDAssertEqualInt(WEBodyWriteSectionLost, StatusOfPieces(dropped, 2));
    WEBodyPiece after[] = {Keep(2), Put(WEBodyNew, New)};
    RDAssertEqualInt(WEBodyWriteSectionLost, StatusOfPieces(after, 2));
}

RDTest(bodyWriterRefusesAPieceThatIsNotOneBlock) {
    const char *bad[] = {"<w:p>", "<w:p/><w:p/>", "text", "<w:p/> ", "</w:body><w:body>", ""};
    for (size_t i = 0; i < sizeof bad / sizeof bad[0]; i++) {
        WEBodyPiece pieces[] = {Keep(0), Put(1, bad[i]), Keep(2)};
        RDAssertEqualInt(WEBodyWriteNotOneBlock, StatusOfPieces(pieces, 3));
    }
}

RDTest(bodyWriterNeverLosesASectionBreakInsideAParagraph) {
    const char *original = HEAD "<w:p><w:pPr><w:sectPr/></w:pPr></w:p>" SECT TAIL;
    WEBlockIndex index;
    WEBlockIndexBuild(&index, (const uint8_t *)original, strlen(original));
    uint8_t *bytes = NULL;
    size_t length = 0;
    WEBodyPiece removed[] = {Keep(1)};
    RDAssertEqualInt(WEBodyWriteSectionLost,
                     WEBodyWrite((const uint8_t *)original, strlen(original), &index, removed, 1,
                                 &bytes, &length));
    WEBodyPiece emptied[] = {Put(0, "<w:p/>"), Keep(1)};
    RDAssertEqualInt(WEBodyWriteSectionLost,
                     WEBodyWrite((const uint8_t *)original, strlen(original), &index, emptied, 2,
                                 &bytes, &length));
    WEBlockIndexFree(&index);
}
