#import "RDTest.h"
#import "WEXMLScanner.h"

#include <stdlib.h>
#include <string.h>

// Plain C on purpose, like the scanner: no Foundation needed to read these.

static const uint8_t *Bytes(const char *xml) {
    return (const uint8_t *)xml;
}

static void Start(WEXMLScanner *scanner, const char *xml) {
    WEXMLScannerInit(scanner, Bytes(xml), strlen(xml));
}

/// Scans to the end and returns the error, WEXMLErrorNone for a well-formed document.
static WEXMLError ErrorOf(const char *xml, size_t *offset) {
    WEXMLScanner s;
    WEXMLToken t;
    Start(&s, xml);
    WEXMLTokenKind kind;
    do
        kind = WEXMLScannerNext(&s, &t);
    while (kind != WEXMLTokenEnd && kind != WEXMLTokenError);
    if (offset)
        *offset = s.errorOffset;
    return s.error;
}

static int Is(const char *xml, size_t start, size_t length, const char *text) {
    return WEXMLBytesEqual(Bytes(xml), start, length, text);
}

static const char *Word = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\r\n"
                          "<w:document xmlns:w=\"urn:w\"><w:body>"
                          "<w:p><w:r><w:t xml:space=\"preserve\"> Hi &amp; bye </w:t></w:r></w:p>"
                          "<!-- note --><w:p/><w:sectPr><w:pgSz w:w=\"11906\"/></w:sectPr>"
                          "</w:body></w:document>";

RDTest(xmlScannerPiecesCoverEveryByteInOrder) {
    WEXMLScanner s;
    WEXMLToken t;
    Start(&s, Word);
    size_t expected = 0;
    int count = 0;
    while (WEXMLScannerNext(&s, &t) != WEXMLTokenEnd) {
        RDAssertTrue(t.kind != WEXMLTokenError);
        if (t.kind == WEXMLTokenError)
            return;
        RDAssertEqualInt(expected, t.start);
        RDAssertTrue(t.end > t.start);
        expected = t.end;
        count++;
    }
    RDAssertEqualInt(strlen(Word), expected);
    RDAssertEqualInt(strlen(Word), t.start);
    RDAssertEqualInt(18, count);
}

RDTest(xmlScannerReportsNamesDepthsAndSelfClosing) {
    WEXMLScanner s;
    WEXMLToken t;
    Start(&s, Word);
    RDAssertEqualInt(WEXMLTokenInstruction, WEXMLScannerNext(&s, &t));
    RDAssertTrue(Is(Word, t.contentStart, 3, "xml"));
    RDAssertEqualInt(WEXMLTokenText, WEXMLScannerNext(&s, &t)); // the line break
    RDAssertEqualInt(WEXMLTokenStartTag, WEXMLScannerNext(&s, &t));
    RDAssertTrue(Is(Word, t.nameStart, t.nameLength, "w:document"));
    RDAssertEqualInt(0, t.depth);
    RDAssertEqualInt(WEXMLTokenStartTag, WEXMLScannerNext(&s, &t));
    RDAssertTrue(Is(Word, t.nameStart, t.nameLength, "w:body"));
    RDAssertEqualInt(1, t.depth);
    RDAssertEqualInt(WEXMLTokenStartTag, WEXMLScannerNext(&s, &t));
    RDAssertTrue(Is(Word, t.nameStart, t.nameLength, "w:p"));
    RDAssertEqualInt(2, t.depth);
    RDAssertTrue(!t.selfClosing);
    RDAssertTrue(Is(Word, t.start, t.end - t.start, "<w:p>"));
}

RDTest(xmlScannerGivesEndTagsTheDepthOfTheirStartTag) {
    WEXMLScanner s;
    WEXMLToken t;
    const char *xml = "<a><b><c/></b></a>";
    Start(&s, xml);
    WEXMLScannerNext(&s, &t); // <a>
    WEXMLScannerNext(&s, &t); // <b>
    RDAssertEqualInt(WEXMLTokenStartTag, WEXMLScannerNext(&s, &t));
    RDAssertTrue(t.selfClosing);
    RDAssertEqualInt(2, t.depth);
    RDAssertEqualInt(WEXMLTokenEndTag, WEXMLScannerNext(&s, &t));
    RDAssertTrue(Is(xml, t.nameStart, t.nameLength, "b"));
    RDAssertEqualInt(1, t.depth);
    RDAssertEqualInt(WEXMLTokenEndTag, WEXMLScannerNext(&s, &t));
    RDAssertEqualInt(0, t.depth);
    RDAssertEqualInt(WEXMLTokenEnd, WEXMLScannerNext(&s, &t));
}

RDTest(xmlScannerReadsAttributesWithEitherQuote) {
    WEXMLScanner s;
    WEXMLToken t;
    WEXMLAttribute a;
    const char *xml = "<w:t xml:space=\"preserve\" b = 'x > y' c=\"\"/>";
    Start(&s, xml);
    RDAssertEqualInt(WEXMLTokenStartTag, WEXMLScannerNext(&s, &t));
    RDAssertTrue(t.selfClosing);
    size_t cursor = 0;
    RDAssertTrue(WEXMLNextAttribute(Bytes(xml), &t, &cursor, &a));
    RDAssertTrue(Is(xml, a.nameStart, a.nameLength, "xml:space"));
    RDAssertTrue(Is(xml, a.valueStart, a.valueLength, "preserve"));
    RDAssertTrue(WEXMLNextAttribute(Bytes(xml), &t, &cursor, &a));
    RDAssertTrue(Is(xml, a.nameStart, a.nameLength, "b"));
    RDAssertTrue(Is(xml, a.valueStart, a.valueLength, "x > y"));
    RDAssertTrue(WEXMLNextAttribute(Bytes(xml), &t, &cursor, &a));
    RDAssertTrue(Is(xml, a.nameStart, a.nameLength, "c"));
    RDAssertEqualInt(0, a.valueLength);
    RDAssertTrue(!WEXMLNextAttribute(Bytes(xml), &t, &cursor, &a));
}

RDTest(xmlScannerGivesTheInsideOfCommentsCDATAAndInstructions) {
    WEXMLScanner s;
    WEXMLToken t;
    const char *xml = "<!--c--><a><![CDATA[<b>&x]]><?pi d?></a>";
    Start(&s, xml);
    RDAssertEqualInt(WEXMLTokenComment, WEXMLScannerNext(&s, &t));
    RDAssertTrue(Is(xml, t.contentStart, t.contentLength, "c"));
    WEXMLScannerNext(&s, &t);
    RDAssertEqualInt(WEXMLTokenCDATA, WEXMLScannerNext(&s, &t));
    RDAssertTrue(Is(xml, t.contentStart, t.contentLength, "<b>&x"));
    RDAssertEqualInt(WEXMLTokenInstruction, WEXMLScannerNext(&s, &t));
    RDAssertTrue(Is(xml, t.contentStart, t.contentLength, "pi d"));
    RDAssertEqualInt(WEXMLTokenEndTag, WEXMLScannerNext(&s, &t));
    RDAssertEqualInt(WEXMLTokenEnd, WEXMLScannerNext(&s, &t));
}

RDTest(xmlScannerCountsPositionsInBytes) {
    WEXMLScanner s;
    WEXMLToken t;
    const char *xml = "<a>\xC3\xA9\xE4\xB8\xAD</a>"; // e-acute and a Chinese character
    Start(&s, xml);
    WEXMLScannerNext(&s, &t);
    RDAssertEqualInt(WEXMLTokenText, WEXMLScannerNext(&s, &t));
    RDAssertEqualInt(3, t.start);
    RDAssertEqualInt(8, t.end);
    RDAssertEqualInt(WEXMLTokenEndTag, WEXMLScannerNext(&s, &t));
    RDAssertEqualInt(8, t.start);
}

RDTest(xmlDecodeHandlesEntitiesReferencesAndLineEnds) {
    const char *raw = "&lt;&gt;&amp;&quot;&apos; &#65;&#x42;&#xe9;&#x1F600; a\r\nb\rc";
    uint8_t out[64];
    size_t length = 0;
    RDAssertTrue(WEXMLDecode(Bytes(raw), 0, strlen(raw), out, &length));
    const char *expected = "<>&\"' AB\xC3\xA9\xF0\x9F\x98\x80 a\nb\nc";
    RDAssertEqualInt(strlen(expected), length);
    RDAssertTrue(memcmp(out, expected, length) == 0);
}

RDTest(xmlDecodeRefusesUnknownEntitiesAndForbiddenCharacters) {
    uint8_t out[16];
    size_t length = 0;
    const char *bad[] = {"&nbsp;", "&#0;", "&#xD800;", "&#x110000;", "&#;",
                         "&#x;",   "&amp", "&",        "&#12a;",     "&#99999999999;"};
    for (int i = 0; i < 10; i++)
        RDAssertTrue(!WEXMLDecode(Bytes(bad[i]), 0, strlen(bad[i]), out, &length));
}

RDTest(xmlScannerRefusesBadEntitiesInTextAndAttributes) {
    size_t offset = 0;
    RDAssertEqualInt(WEXMLErrorBadEntity, ErrorOf("<a>x &nbsp;</a>", &offset));
    RDAssertEqualInt(5, offset);
    RDAssertEqualInt(WEXMLErrorBadEntity, ErrorOf("<a b=\"&c\"/>", &offset));
    RDAssertEqualInt(6, offset);
    RDAssertEqualInt(WEXMLErrorNone, ErrorOf("<a b=\"&amp;&#10;\">&lt;</a>", NULL));
}

RDTest(xmlScannerRefusesADocumentTypeDeclaration) {
    size_t offset = 0;
    RDAssertEqualInt(
        WEXMLErrorDoctype,
        ErrorOf("<?xml version=\"1.0\"?><!DOCTYPE a [<!ENTITY x \"y\">]><a/>", &offset));
    RDAssertEqualInt(21, offset);
    RDAssertEqualInt(WEXMLErrorBadTag, ErrorOf("<a><!ELEMENT b></a>", NULL));
}

/// A document of `depth` nested <a> elements.
static char *Nested(int depth) {
    char *xml = malloc((size_t)depth * 7 + 1);
    char *p = xml;
    for (int i = 0; i < depth; i++) {
        memcpy(p, "<a>", 3);
        p += 3;
    }
    for (int i = 0; i < depth; i++) {
        memcpy(p, "</a>", 4);
        p += 4;
    }
    *p = 0;
    return xml;
}

RDTest(xmlScannerRefusesExtremeNesting) {
    char *deepest = Nested(WEXMLMaxDepth);
    char *tooDeep = Nested(WEXMLMaxDepth + 1);
    size_t offset = 0;
    RDAssertEqualInt(WEXMLErrorNone, ErrorOf(deepest, NULL));
    RDAssertEqualInt(WEXMLErrorTooDeep, ErrorOf(tooDeep, &offset));
    RDAssertEqualInt(WEXMLMaxDepth * 3, offset);
    free(deepest);
    free(tooDeep);
}

RDTest(xmlScannerRefusesBrokenNesting) {
    size_t offset = 0;
    RDAssertEqualInt(WEXMLErrorMismatchedEndTag, ErrorOf("<a><b></a></b>", &offset));
    RDAssertEqualInt(6, offset);
    RDAssertEqualInt(WEXMLErrorMismatchedEndTag, ErrorOf("<a><ab></a>", NULL));
    RDAssertEqualInt(WEXMLErrorUnclosed, ErrorOf("<a><b></b>", NULL));
    RDAssertEqualInt(WEXMLErrorNoRoot, ErrorOf("", NULL));
    RDAssertEqualInt(WEXMLErrorNoRoot, ErrorOf("<?xml version=\"1.0\"?> <!-- c -->", NULL));
}

RDTest(xmlScannerAllowsOnlySpaceCommentsAndInstructionsOutsideTheRoot) {
    RDAssertEqualInt(WEXMLErrorNone, ErrorOf("\xEF\xBB\xBF<?x?>\n <!--c--> <a/> \n<!--d-->", NULL));
    RDAssertEqualInt(WEXMLErrorOutsideRoot, ErrorOf("x<a/>", NULL));
    RDAssertEqualInt(WEXMLErrorOutsideRoot, ErrorOf("<a/>x", NULL));
    RDAssertEqualInt(WEXMLErrorOutsideRoot, ErrorOf("<a/><b/>", NULL));
    RDAssertEqualInt(WEXMLErrorOutsideRoot, ErrorOf("<a></a></a>", NULL));
    RDAssertEqualInt(WEXMLErrorOutsideRoot, ErrorOf("<![CDATA[x]]><a/>", NULL));
}

RDTest(xmlScannerRefusesWhatNeverEnds) {
    const char *cut[] = {"<a",        "<a b=\"1",        "<a b=", "<a/",
                         "<a><!-- x", "<a><![CDATA[x]]", "<?xml", "<a></a"};
    for (int i = 0; i < 8; i++)
        RDAssertEqualInt(WEXMLErrorUnterminated, ErrorOf(cut[i], NULL));
}

RDTest(xmlScannerRefusesMalformedTags) {
    const char *bad[] = {"<>",    "< a/>",        "<a b/>",  "<a b=1/>", "<a b=\"1\"c=\"2\"/>",
                         "<a/ >", "<a b=\"<\"/>", "<a></ >", "<a></a x>"};
    for (int i = 0; i < 9; i++)
        RDAssertEqualInt(WEXMLErrorBadTag, ErrorOf(bad[i], NULL));
}

RDTest(xmlScannerRefusesBytesThatAreNotXMLCharacters) {
    const char *bad[] = {"<a>\xC3</a>", // a cut UTF-8 sequence
                         "<a>\xC0\x80</a>",
                         "<a>\xE0\x81\x81</a>", // overlong forms
                         "<a>\xED\xA0\x80</a>", // a surrogate
                         "<a>\xF5\x80\x80\x80</a>",
                         "<a>\xEF\xBF\xBE</a>", // beyond U+10FFFF, U+FFFE
                         "<a>\x01</a>",
                         "<a b=\"\x0B\"/>",
                         "<a>\xFF</a>",
                         "<a\xC3/>"};
    for (int i = 0; i < 10; i++)
        RDAssertEqualInt(WEXMLErrorBadCharacter, ErrorOf(bad[i], NULL));
    size_t offset = 0;
    RDAssertEqualInt(WEXMLErrorBadCharacter, ErrorOf("<a>ok\xC3(</a>", &offset));
    RDAssertEqualInt(5, offset);
    RDAssertEqualInt(WEXMLErrorNone,
                     ErrorOf("<a b=\"\t\">\xF0\x9F\x98\x80\xEF\xBF\xBD\r\n</a>", NULL));
}

RDTest(xmlScannerRefusesDoubleHyphensInComments) {
    RDAssertEqualInt(WEXMLErrorBadTag, ErrorOf("<a><!-- a -- b --></a>", NULL));
    RDAssertEqualInt(WEXMLErrorBadTag, ErrorOf("<a><!-- a ---></a>", NULL));
    RDAssertEqualInt(WEXMLErrorNone, ErrorOf("<a><!----><!-- a - b --></a>", NULL));
}

RDTest(xmlScannerRefusesTheEndOfCDATAInText) {
    size_t offset = 0;
    RDAssertEqualInt(WEXMLErrorBadTag, ErrorOf("<a>x]]>y</a>", &offset));
    RDAssertEqualInt(4, offset);
    RDAssertEqualInt(WEXMLErrorNone, ErrorOf("<a>]] ]>]]</a>", NULL));
}

RDTest(xmlScannerKeepsReportingItsError) {
    WEXMLScanner s;
    WEXMLToken t;
    Start(&s, "<a><b></a>");
    WEXMLScannerNext(&s, &t);
    WEXMLScannerNext(&s, &t);
    RDAssertEqualInt(WEXMLTokenError, WEXMLScannerNext(&s, &t));
    RDAssertEqualInt(WEXMLTokenError, WEXMLScannerNext(&s, &t));
    RDAssertEqualInt(WEXMLErrorMismatchedEndTag, s.error);
    RDAssertEqualInt(6, t.start);
}

RDTest(xmlScannerSurvivesRandomBytes) {
    static const char alphabet[] = "<>/=\"'&;!?-[]ab: \n#x1C";
    char xml[48];
    unsigned seed = 11;
    for (int round = 0; round < 3000; round++) {
        seed = seed * 1103515245u + 12345u;
        int length = (int)((seed >> 8) % 40);
        for (int i = 0; i < length; i++) {
            seed = seed * 1103515245u + 12345u;
            xml[i] = alphabet[(seed >> 8) % (sizeof alphabet - 1)];
        }
        xml[length] = 0;
        WEXMLScanner s;
        WEXMLToken t;
        Start(&s, xml);
        size_t expected = 0;
        int steps = 0;
        WEXMLTokenKind kind;
        while ((kind = WEXMLScannerNext(&s, &t)) != WEXMLTokenEnd && kind != WEXMLTokenError) {
            RDAssertEqualInt(expected, t.start);
            RDAssertTrue(t.end > t.start && t.end <= (size_t)length);
            expected = t.end;
            if (++steps > 100) {
                RDAssertTrue(0); // no progress
                break;
            }
        }
        if (kind == WEXMLTokenEnd)
            RDAssertEqualInt(length, expected);
    }
}
