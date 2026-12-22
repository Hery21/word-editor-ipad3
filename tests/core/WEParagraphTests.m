#import "RDTest.h"
#import "WEParagraph.h"

#include <string.h>

// The XML fixtures read better laid out by hand.
// clang-format off

static NSData *Bytes(const char *text) {
    return [NSData dataWithBytes:text length:strlen(text)];
}

static WEParagraph *Read(const char *xml) {
    return [WEParagraph paragraphWithData:Bytes(xml)];
}

static NSString *Written(WEParagraph *p) {
    return [[[NSString alloc] initWithData:[p XMLData] encoding:NSUTF8StringEncoding] autorelease];
}

static NSString *Str(const char *utf8) {
    return [NSString stringWithUTF8String:utf8];
}

/// Writing and reading again gives the same paragraph.
static BOOL RoundTrips(const char *xml) {
    WEParagraph *a = Read(xml);
    WEParagraph *b = [WEParagraph paragraphWithData:[a XMLData]];
    return a.lock == WELockNone && b.lock == WELockNone && [a isEqualToParagraph:b];
}

#define BOLD "<w:rPr><w:b/></w:rPr>"
#define RUN(p, t) "<w:r>" p "<w:t xml:space=\"preserve\">" t "</w:t></w:r>"
#define WORD(p, t) "<w:r>" p "<w:t>" t "</w:t></w:r>" // no outer spaces, as we write it

RDTest(paragraphReadsTextAndRuns) {
    WEParagraph *p = Read("<w:p w:rsidR=\"1\"><w:pPr><w:jc w:val=\"center\"/></w:pPr>" RUN(
        "", "Hello ") RUN(BOLD, "bold") RUN(BOLD, " words") "</w:p>");
    RDAssertEqualInt(WELockNone, p.lock);
    RDAssertEqualObjects(@"Hello bold words", p.text);
    RDAssertEqualInt(2, p.runs.count); // the two bold runs are one look
    RDAssertEqualInt(6, [[p.runs objectAtIndex:0] length]);
    RDAssertEqualObjects(Bytes(BOLD), [[p.runs objectAtIndex:1] properties]);
    RDAssertEqualObjects(Bytes("<w:pPr><w:jc w:val=\"center\"/></w:pPr>"), p.properties);
    RDAssertEqualObjects(Bytes(" w:rsidR=\"1\""), p.attributes);
}

RDTest(paragraphReadsEmptyParagraphs) {
    RDAssertEqualObjects(@"", Read("<w:p/>").text);
    RDAssertEqualObjects(@"<w:p/>", Written(Read("<w:p/>")));
    RDAssertEqualObjects(@"<w:p w:a=\"1\"/>", Written(Read("<w:p w:a=\"1\" />")));
    RDAssertEqualInt(0, Read("<w:p><w:r><w:rPr><w:b/></w:rPr></w:r></w:p>").runs.count);
}

RDTest(paragraphDecodesTextAsXMLReadersDo) {
    RDAssertEqualObjects(@"a<b&\"c\"",
                         Read("<w:p><w:r><w:t>a&lt;b&amp;&#34;c&quot;</w:t></w:r></w:p>").text);
    RDAssertEqualObjects(@"x<y", Read("<w:p><w:r><w:t><![CDATA[x<y]]></w:t></w:r></w:p>").text);
    // Outer spaces count only with xml:space="preserve"; a line end inside text is a space.
    RDAssertEqualObjects(@"a", Read("<w:p><w:r><w:t>  a  </w:t></w:r></w:p>").text);
    RDAssertEqualObjects(@" a b ", Read("<w:p>" RUN("", " a\nb ") "</w:p>").text);
    RDAssertEqualObjects(
        Str("caf\xC3\xA9 \xF0\x9F\x98\x80"),
        Read("<w:p><w:r><w:t>caf\xC3\xA9 \xF0\x9F\x98\x80</w:t></w:r></w:p>").text);
}

RDTest(paragraphMapsTabsBreaksAndHyphensToCharacters) {
    const char *xml = "<w:p><w:r><w:t>a</w:t><w:tab/><w:br/><w:noBreakHyphen/><w:softHyphen/>"
                      "<w:lastRenderedPageBreak/><w:t>b</w:t></w:r></w:p>";
    RDAssertEqualObjects(Str("a\t\xE2\x80\xA8\xE2\x80\x91\xC2\xAD"
                             "b"),
                         Read(xml).text);
    RDAssertEqualObjects(@"<w:p><w:r><w:t>a</w:t><w:tab/><w:br/><w:noBreakHyphen/><w:softHyphen/>"
                          "<w:t>b</w:t></w:r></w:p>",
                         Written(Read(xml)));
}

RDTest(paragraphKeepsWhatItCannotEditAsAtoms) {
    const char *drawing = "<w:drawing><wp:inline><w:t>not text</w:t></wp:inline></w:drawing>";
    char xml[600];
    snprintf(xml, sizeof xml,
             "<w:p><w:r>" BOLD "<w:t>a</w:t>%s<w:br w:type=\"page\"/></w:r>"
             "<w:fldSimple w:instr=\"PAGE\">" RUN("", "3") "</w:fldSimple></w:p>",
             drawing);
    WEParagraph *p = Read(xml);
    RDAssertEqualInt(WELockNone, p.lock);
    RDAssertEqualObjects(Str("a\xEF\xBF\xBC\xEF\xBF\xBC\xEF\xBF\xBC"), p.text);
    RDAssertEqualInt(3, p.atoms.count);
    RDAssertEqualObjects(Bytes(drawing), [[p.atoms objectAtIndex:0] bytes]);
    RDAssertTrue([[p.atoms objectAtIndex:0] inRun]);
    RDAssertTrue(![[p.atoms objectAtIndex:2] inRun]);
    RDAssertTrue([Written(p) rangeOfString:Str(drawing)].location != NSNotFound);
    RDAssertTrue(RoundTrips(xml));
}

RDTest(paragraphKeepsLinksAndMarkersInPlace) {
    const char *xml = "<w:p><w:bookmarkStart w:id=\"0\" w:name=\"a\"/>" RUN("", "see ")
        "<w:hyperlink r:id=\"rId4\">" WORD(BOLD, "this") "<w:proofErr w:type=\"x\"/>"
        RUN("", " page") "</w:hyperlink><w:bookmarkEnd w:id=\"0\"/></w:p>";
    WEParagraph *p = Read(xml);
    RDAssertEqualObjects(@"see this page", p.text);
    RDAssertEqualObjects(Bytes("<w:hyperlink r:id=\"rId4\">"), [[p.runs objectAtIndex:1] link]);
    RDAssertTrue([[p.runs objectAtIndex:0] link] == nil);
    RDAssertEqualInt(3, p.markers.count);
    RDAssertEqualInt(8, [[p.markers objectAtIndex:1] index]);
    RDAssertEqualObjects(Str(xml), Written(p));
}

RDTest(paragraphKeepsAFieldInsideItAsOneAtom) {
    const char *xml = "<w:p>" RUN("", "p. ") "<w:r><w:fldChar w:fldCharType=\"begin\"/></w:r>"
        "<w:r><w:instrText> PAGE </w:instrText></w:r>"
        "<w:r><w:fldChar w:fldCharType=\"separate\"/></w:r>" WORD("", "7")
        "<w:r><w:fldChar w:fldCharType=\"end\"/></w:r>" WORD("", ".") "</w:p>";
    WEParagraph *p = Read(xml);
    RDAssertEqualInt(WELockNone, p.lock);
    RDAssertEqualObjects(Str("p. \xEF\xBF\xBC."), p.text);
    RDAssertEqualInt(1, p.atoms.count);
    RDAssertEqualObjects(Str(xml), Written(p));
}

RDTest(paragraphLocksWhatItCannotRebuild) {
    RDAssertEqualInt(WELockTrackedChanges,
                     Read("<w:p><w:ins w:id=\"1\">" RUN("", "new") "</w:ins></w:p>").lock);
    RDAssertEqualInt(
        WELockTrackedChanges,
        Read("<w:p><w:r><w:rPr><w:rPrChange w:id=\"1\"/></w:rPr><w:t>a</w:t></w:r></w:p>").lock);
    RDAssertEqualInt(WELockUnknown,
                     Read("<w:p><w:smartTag>" RUN("", "Jakarta") "</w:smartTag></w:p>").lock);
    RDAssertEqualObjects(@"Jakarta",
                         Read("<w:p><w:smartTag>" RUN("", "Jakarta") "</w:smartTag></w:p>").text);
    RDAssertEqualInt(WELockField,
                     Read("<w:p><w:r><w:fldChar w:fldCharType=\"begin\"/></w:r></w:p>").lock);
    RDAssertEqualInt(WELockNotParagraph, Read("<w:tbl/>").lock);
    RDAssertEqualInt(WELockDamaged, Read("<w:p><w:r></w:p>").lock);
    const char *tracked = "<w:p><w:ins w:id=\"1\">" RUN("", "new") "</w:ins></w:p>";
    RDAssertTrue([Read(tracked) changedData] == nil); // a locked paragraph is never rewritten
}

RDTest(paragraphWritesEscapedTextAndDropsWhatXMLForbids) {
    WEParagraph *p = [WEParagraph paragraphWithProperties:nil];
    // Half of a surrogate pair is what a careless deletion leaves behind.
    unichar odd[] = {'a', '<', '&', '>', 1, 0xD83D, 0xDE00, 'b', ' '};
    [p.text setString:[[[NSString alloc] initWithCharacters:odd length:9] autorelease]];
    [p.text deleteCharactersInRange:NSMakeRange(6, 1)];
    RDAssertEqualInt(8, p.text.length);
    WERun *run = [[[WERun alloc] init] autorelease];
    run.length = 8;
    [p.runs addObject:run];
    RDAssertEqualObjects(
        @"<w:p><w:r><w:t xml:space=\"preserve\">a&lt;&amp;&gt;b </w:t></w:r></w:p>", Written(p));
}

RDTest(paragraphChangedDataIsNilUntilSomethingChanges) {
    WEParagraph *p = Read("<w:p w:x=\"1\"><w:r w:rsidR=\"9\"><w:t>ab</w:t></w:r></w:p>");
    RDAssertTrue([p changedData] == nil);
    [p.text replaceCharactersInRange:NSMakeRange(0, 1) withString:@"z"];
    RDAssertEqualObjects(@"<w:p w:x=\"1\"><w:r><w:t>zb</w:t></w:r></w:p>",
                         [[[NSString alloc] initWithData:[p changedData]
                                                encoding:NSUTF8StringEncoding] autorelease]);
    [p.text replaceCharactersInRange:NSMakeRange(0, 1) withString:@"a"];
    RDAssertTrue([p changedData] == nil); // undoing by hand brings the original back
}

RDTest(bodyParagraphsInsideALongFieldAreLocked) {
    const char *document =
        "<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">"
        "<w:body>" RUN(
            "", "") "<w:p><w:r><w:fldChar w:fldCharType=\"begin\"/></w:r></w:p>"
                    "<w:p>" RUN(
                        "", "entry") "</w:p>"
                                     "<w:p><w:r><w:fldChar w:fldCharType=\"end\"/></w:r></w:p>"
                                     "<w:p>" RUN(
                                         "",
                                         "after") "</w:p><w:tbl/><w:sectPr/></w:body></w:document>";
    NSArray *body = WEParagraphsOfBody(Bytes(document));
    const WELock expected[] = {WELockNotParagraph, WELockField, WELockField,
                               WELockField,        WELockNone,  WELockNotParagraph,
                               WELockNotParagraph};
    RDAssertEqualInt(7, body.count);
    for (NSUInteger i = 0; i < body.count && i < 7; i++)
        RDAssertEqualInt(expected[i], [(WEParagraph *)[body objectAtIndex:i] lock]);
    RDAssertEqualObjects(@"entry", [[body objectAtIndex:2] text]);
}

RDTest(bodyParagraphsInheritXMLSpaceFromTheDocument) {
    // Some writers declare it once on the root, and then a run holding one space says nothing.
    const char *document =
        "<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\" "
        "xml:space=\"preserve\"><w:body><w:p>" WORD("", "a") WORD(BOLD, " ") WORD("", "b")
        "</w:p></w:body></w:document>";
    WEParagraph *p = [WEParagraphsOfBody(Bytes(document)) objectAtIndex:0];
    RDAssertEqualObjects(@"a b", p.text);
    RDAssertTrue([p changedData] == nil);
    RDAssertTrue([Written(p) rangeOfString:@"<w:t xml:space=\"preserve\"> </w:t>"].location !=
                 NSNotFound);
    // An element can turn it off again, and without it the space is only layout.
    const char *off =
        "<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\" "
        "xml:space=\"preserve\"><w:body xml:space=\"default\"><w:p>" WORD("", " a ")
        "</w:p></w:body></w:document>";
    RDAssertEqualObjects(@"a",
                         [(WEParagraph *)[WEParagraphsOfBody(Bytes(off)) objectAtIndex:0] text]);
}
