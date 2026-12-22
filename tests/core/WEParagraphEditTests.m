#import "RDTest.h"
#import "WEParagraphEdit.h"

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

#define B "<w:rPr><w:b/></w:rPr>"
#define WORD(p, t) "<w:r>" p "<w:t>" t "</w:t></w:r>"
#define MARK "<w:bookmarkStart w:id=\"0\" w:name=\"m\"/>"
#define ATOM "<w:r><w:drawing/></w:r>"

static BOOL Is(WEParagraph *p, const char *xml) {
    if ([Written(p) isEqualToString:[NSString stringWithUTF8String:xml]])
        return YES;
    NSLog(@"got %@", Written(p));
    return NO;
}

RDTest(editInsertTakesTheLookBeforeIt) {
    WEParagraph *p = Read("<w:p>" WORD("", "ab") WORD(B, "cd") "</w:p>");
    [p insertText:@"X" atIndex:2];
    RDAssertTrue(Is(p, "<w:p>" WORD("", "abX") WORD(B, "cd") "</w:p>"));
    [p insertText:@"Y" atIndex:5];
    [p insertText:@"Z" atIndex:0];
    RDAssertTrue(Is(p, "<w:p>" WORD("", "ZabX") WORD(B, "cdY") "</w:p>"));
    WEParagraph *empty = [WEParagraph paragraphWithProperties:nil];
    [empty insertText:@"a\nb" atIndex:99]; // past the end: at the end
    RDAssertTrue(Is(empty, "<w:p><w:r><w:t>a</w:t><w:br/><w:t>b</w:t></w:r></w:p>"));
}

RDTest(editInsertExtendsALinkOnlyFromInside) {
    const char *xml = "<w:p><w:hyperlink r:id=\"r\">" WORD("", "ab") "</w:hyperlink></w:p>";
    WEParagraph *p = Read(xml);
    [p insertText:@"X" atIndex:1];
    [p insertText:@"E" atIndex:3];
    [p insertText:@"S" atIndex:0];
    RDAssertTrue(Is(p, "<w:p>" WORD("", "S") "<w:hyperlink r:id=\"r\">" WORD("", "aXb")
                    "</w:hyperlink>" WORD("", "E") "</w:p>"));
}

RDTest(editDeleteRemovesAtomsAndKeepsMarkers) {
    WEParagraph *p = Read("<w:p>" WORD("", "ab") MARK ATOM WORD(B, "cd") "</w:p>");
    [p deleteRange:NSMakeRange(1, 3)];
    RDAssertTrue(Is(p, "<w:p>" WORD("", "a") MARK WORD(B, "d") "</w:p>"));
    RDAssertEqualInt(0, p.atoms.count);
    [p deleteRange:NSMakeRange(0, 99)];
    RDAssertTrue(Is(p, "<w:p>" MARK "</w:p>"));
}

RDTest(editSplitDividesEverythingAtThePoint) {
    WEParagraph *p = Read("<w:p w14:paraId=\"1\"><w:pPr><w:jc w:val=\"center\"/><w:sectPr/></w:pPr>"
                          WORD("", "ab") MARK WORD(B, "cd") ATOM "</w:p>");
    p.block = 7;
    WEParagraph *q = [p splitAtIndex:3];
    RDAssertTrue(Is(p, "<w:p w14:paraId=\"1\"><w:pPr><w:jc w:val=\"center\"/></w:pPr>" WORD("", "ab")
                    MARK WORD(B, "c") "</w:p>"));
    RDAssertTrue(Is(q, "<w:p><w:pPr><w:jc w:val=\"center\"/><w:sectPr/></w:pPr>" WORD(B, "d") ATOM
                    "</w:p>"));
    RDAssertEqualInt(7, p.block);
    RDAssertEqualInt(-1, q.block);
    RDAssertTrue(q.original == nil);
    RDAssertTrue(![p endsSection] && [q endsSection]);
}

RDTest(editAppendJoinsButNeverAcrossASectionBreak) {
    WEParagraph *p = Read("<w:p>" WORD("", "ab") "</w:p>");
    RDAssertTrue([p appendParagraph:Read("<w:p>" MARK WORD("", "cd") ATOM "</w:p>")]);
    RDAssertTrue(Is(p, "<w:p>" WORD("", "ab") MARK WORD("", "cd") ATOM "</w:p>"));
    WEParagraph *section = Read("<w:p><w:pPr><w:sectPr/></w:pPr></w:p>");
    RDAssertTrue(![p appendParagraph:section]);
    RDAssertTrue(![section appendParagraph:p]);
    RDAssertTrue(![p appendParagraph:Read("<w:tbl/>")]);
    // An empty paragraph takes the layout of what joins it.
    WEParagraph *empty = [WEParagraph paragraphWithProperties:nil];
    [empty appendParagraph:Read("<w:p><w:pPr><w:jc w:val=\"right\"/></w:pPr>" WORD("", "x") "</w:p>")];
    RDAssertTrue(Is(empty, "<w:p><w:pPr><w:jc w:val=\"right\"/></w:pPr>" WORD("", "x") "</w:p>"));
}

RDTest(editFormattingSplitsRunsAndJoinsThemAgain) {
    WEParagraph *p = Read("<w:p>" WORD("", "abcd") "</w:p>");
    [p setRunProperty:@"w:b" element:@"<w:b/>" range:NSMakeRange(1, 2)];
    RDAssertTrue(Is(p, "<w:p>" WORD("", "a") WORD(B, "bc") WORD("", "d") "</w:p>"));
    [p setRunProperty:@"w:b" element:nil range:NSMakeRange(0, 99)];
    RDAssertTrue(Is(p, "<w:p>" WORD("", "abcd") "</w:p>"));
    RDAssertEqualInt(1, p.runs.count);
}

RDTest(editParagraphPropertiesStylesAndLists) {
    WEParagraph *p = [WEParagraph paragraphWithProperties:nil];
    [p setList:3 level:1];
    [p setStyle:@"A & \"B\""];
    RDAssertTrue(Is(p, "<w:p><w:pPr><w:pStyle w:val=\"A &amp; &quot;B&quot;\"/><w:numPr><w:ilvl "
                    "w:val=\"1\"/><w:numId w:val=\"3\"/></w:numPr></w:pPr></w:p>"));
    [p setStyle:nil];
    [p setList:-1 level:0];
    RDAssertTrue(Is(p, "<w:p><w:pPr><w:numPr><w:ilvl w:val=\"0\"/><w:numId w:val=\"0\"/></w:numPr>"
                    "</w:pPr></w:p>"));
    [p setList:0 level:0];
    RDAssertTrue(Is(p, "<w:p/>"));
}

RDTest(editLeavesLockedParagraphsAlone) {
    WEParagraph *p = Read("<w:p><w:ins>" WORD("", "new") "</w:ins></w:p>");
    [p insertText:@"x" atIndex:0];
    [p deleteRange:NSMakeRange(0, 1)];
    [p setRunProperty:@"w:b" element:@"<w:b/>" range:NSMakeRange(0, 1)];
    [p setStyle:@"x"];
    RDAssertTrue([p splitAtIndex:1] == nil);
    RDAssertEqualObjects(@"new", p.text);
    RDAssertTrue(p.properties == nil);
}

RDTest(editNeverCutsASurrogatePair) {
    WEParagraph *p = [WEParagraph paragraphWithProperties:nil];
    [p insertText:[NSString stringWithUTF8String:"a\xF0\x9F\x98\x80"] atIndex:0];
    [p insertText:@"x" atIndex:2];
    RDAssertEqualObjects([NSString stringWithUTF8String:"ax\xF0\x9F\x98\x80"], p.text);
    [p deleteRange:NSMakeRange(3, 1)]; // half of it: the whole character goes
    RDAssertEqualObjects(@"ax", p.text);
}
