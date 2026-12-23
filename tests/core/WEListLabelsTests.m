#import "RDTest.h"
#import "WEListLabels.h"
#import "WEParagraphEdit.h"

#include <string.h>

// The XML fixtures read better laid out by hand.
// clang-format off

static NSData *Bytes(const char *text) {
    return [NSData dataWithBytes:text length:strlen(text)];
}

#define W "xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\""
#define NUM(id, lvl) "<w:pPr><w:numPr><w:ilvl w:val=\"" lvl "\"/><w:numId w:val=\"" id "\"/></w:numPr></w:pPr>"
#define TEXT(t) "<w:r><w:t>" t "</w:t></w:r>"

static WEParagraph *P(const char *xml) {
    return [WEParagraph paragraphWithData:Bytes(xml)];
}

/// A document with plain paragraphs, two lists, a list that comes from a style, and a table. Put
/// together from its parts, as only the paragraphs, styles and lists matter here.
static WEDocument *Sample(void) {
    WEDocument *document = [[[WEDocument alloc] init] autorelease];
    document.styles = [WEStyles stylesWithData:Bytes(
        "<w:styles " W "><w:style w:type=\"paragraph\" w:default=\"1\" w:styleId=\"Normal\">"
        "<w:name w:val=\"Normal\"/></w:style><w:style w:type=\"paragraph\" w:styleId=\"Steps\">"
        "<w:name w:val=\"Steps\"/>" NUM("2", "0") "</w:style></w:styles>") theme:nil];
    document.numbering = [WENumbering numberingWithData:Bytes(
        "<w:numbering " W "><w:abstractNum w:abstractNumId=\"0\">"
        "<w:lvl w:ilvl=\"0\"><w:start w:val=\"1\"/><w:numFmt w:val=\"decimal\"/><w:lvlText w:val=\"%1.\"/></w:lvl>"
        "<w:lvl w:ilvl=\"1\"><w:start w:val=\"1\"/><w:numFmt w:val=\"lowerLetter\"/><w:lvlText w:val=\"%2)\"/></w:lvl>"
        "</w:abstractNum><w:abstractNum w:abstractNumId=\"1\">"
        "<w:lvl w:ilvl=\"0\"><w:start w:val=\"1\"/><w:numFmt w:val=\"upperRoman\"/><w:lvlText w:val=\"%1\"/></w:lvl>"
        "</w:abstractNum><w:num w:numId=\"1\"><w:abstractNumId w:val=\"0\"/></w:num>"
        "<w:num w:numId=\"2\"><w:abstractNumId w:val=\"1\"/></w:num></w:numbering>")];
    document.paragraphs = @[
        P("<w:p>" TEXT("Plain") "</w:p>"),
        P("<w:p>" NUM("1", "0") TEXT("One") "</w:p>"),
        P("<w:p>" NUM("1", "1") TEXT("One a") "</w:p>"),
        P("<w:p>" NUM("1", "1") TEXT("One b") "</w:p>"),
        P("<w:p>" NUM("1", "0") TEXT("Two") "</w:p>"),
        P("<w:tbl><w:tr><w:tc><w:p>" TEXT("cell") "</w:p></w:tc></w:tr></w:tbl>"),
        P("<w:p><w:pPr><w:pStyle w:val=\"Steps\"/></w:pPr>" TEXT("Step I") "</w:p>"),
        P("<w:p><w:pPr><w:pStyle w:val=\"Steps\"/></w:pPr>" TEXT("Step II") "</w:p>"),
        P("<w:p>" NUM("1", "0") TEXT("Three") "</w:p>"),
        P("<w:p>" TEXT("End") "</w:p>"),
    ];
    return document;
}

// clang-format on

/// Every label worked out afresh, as WETextBuilder did before (the reference).
static NSArray *Afresh(WEDocument *document, NSArray *paragraphs) {
    NSMutableArray *labels = [NSMutableArray array];
    [document.numbering restart];
    for (WEParagraph *p in paragraphs) {
        NSString *label = @"";
        if (p.lock != WELockNotParagraph) {
            WEParagraphLook *layout = [document.styles layoutForParagraph:p.properties listLevel:nil];
            if (layout.numberingId > 0)
                layout = [document.styles
                    layoutForParagraph:p.properties
                             listLevel:[document.numbering
                                           paragraphPropertiesOfList:layout.numberingId
                                                               level:layout.numberingLevel]];
            if (layout.numberingId > 0)
                label = [document.numbering nextLabelForList:layout.numberingId
                                                       level:layout.numberingLevel];
        }
        [labels addObject:label];
    }
    return labels;
}

RDTest(listLabelsAreTheLabelsCountedAfresh) {
    WEDocument *document = Sample();
    WEListLabels *lists = [[[WEListLabels alloc] initWithDocument:document] autorelease];
    NSArray *labels = [lists labelsFor:document.paragraphs];
    // What a reader of the sample expects; the reference must agree too.
    NSDictionary *expected = @{
        @"Plain" : @"", @"One" : @"1.", @"One a" : @"a)", @"One b" : @"b)", @"Two" : @"2.",
        @"Step I" : @"I", @"Step II" : @"II", @"Three" : @"3.", @"End" : @""
    };
    NSUInteger checked = 0;
    for (NSUInteger i = 0; i < labels.count; i++) {
        NSString *want = [expected objectForKey:[[document.paragraphs objectAtIndex:i] text]];
        if (!want)
            continue;
        RDAssertEqualObjects(want, [labels objectAtIndex:i]);
        checked++;
    }
    RDAssertEqualInt(expected.count, checked);
    RDAssertEqualObjects(Afresh(document, document.paragraphs), labels);
    RDAssertTrue([lists isListParagraph:[document.paragraphs objectAtIndex:1]]);
    RDAssertTrue([lists isListParagraph:[document.paragraphs objectAtIndex:6]]);
    RDAssertTrue(![lists isListParagraph:[document.paragraphs objectAtIndex:0]]);
    RDAssertTrue(![lists isListParagraph:[document.paragraphs objectAtIndex:5]]); // the table
}

RDTest(listLabelsFollowEditsLikeCountingAfresh) {
    WEDocument *document = Sample();
    WEListLabels *lists = [[[WEListLabels alloc] initWithDocument:document] autorelease];
    NSMutableArray *paragraphs = [NSMutableArray arrayWithArray:document.paragraphs];
    [lists labelsFor:paragraphs];
    // As the editor does: a changed copy takes the old one's place, new paragraphs come in.
    WEParagraph *left = [[[paragraphs objectAtIndex:2] copy] autorelease];
    [left setList:-1 level:0]; // "One a" leaves its list
    [paragraphs replaceObjectAtIndex:2 withObject:left];
    WEParagraph *joined = [[[paragraphs objectAtIndex:0] copy] autorelease];
    [joined setList:1 level:0]; // "Plain" joins one
    [paragraphs replaceObjectAtIndex:0 withObject:joined];
    WEParagraph *two = [[[paragraphs objectAtIndex:4] copy] autorelease]; // Return inside "Two"
    WEParagraph *split = [two splitAtIndex:1];
    [paragraphs replaceObjectAtIndex:4 withObject:two];
    [paragraphs insertObject:split atIndex:5];
    [paragraphs removeObjectAtIndex:7]; // "Step I" deleted
    NSArray *labels = [lists labelsFor:paragraphs];
    RDAssertEqualObjects(Afresh(document, paragraphs), labels);
    RDAssertEqualObjects(@"1.", [labels objectAtIndex:0]);
    RDAssertEqualObjects(@"", [labels objectAtIndex:2]);
}

RDTest(listLabelsWorkOutOnlyNewParagraphs) {
    WEDocument *document = Sample();
    NSUInteger count = document.paragraphs.count;
    WEListLabels *lists = [[[WEListLabels alloc] initWithDocument:document] autorelease];
    [lists labelsFor:document.paragraphs];
    RDAssertEqualInt(count, lists.layoutsWorkedOut);
    [lists labelsFor:document.paragraphs];
    [lists isListParagraph:[document.paragraphs objectAtIndex:3]];
    RDAssertEqualInt(count, lists.layoutsWorkedOut);
    NSMutableArray *paragraphs = [NSMutableArray arrayWithArray:document.paragraphs];
    WEParagraph *typed = [[[paragraphs objectAtIndex:3] copy] autorelease];
    [typed insertText:@"x" atIndex:0];
    [paragraphs replaceObjectAtIndex:3 withObject:typed];
    [lists labelsFor:paragraphs];
    RDAssertEqualInt(count + 1, lists.layoutsWorkedOut);
    // A paragraph no longer in use is forgotten: seeing it again means working it out again.
    [lists labelsFor:document.paragraphs];
    RDAssertEqualInt(count + 2, lists.layoutsWorkedOut);
}

RDTest(listLabelsStartAgainWhenTheStylesOrListsAreReadAgain) {
    WEDocument *document = Sample();
    NSUInteger count = document.paragraphs.count;
    WEListLabels *lists = [[[WEListLabels alloc] initWithDocument:document] autorelease];
    [lists labelsFor:document.paragraphs];
    // Styles without the "Steps" list: those two paragraphs are no longer list items.
    document.styles = [WEStyles stylesWithData:Bytes("<w:styles " W "/>") theme:nil];
    NSArray *labels = [lists labelsFor:document.paragraphs];
    RDAssertEqualInt(2 * count, lists.layoutsWorkedOut);
    RDAssertEqualObjects(Afresh(document, document.paragraphs), labels);
    RDAssertEqualObjects(@"", [labels objectAtIndex:6]);
    document.numbering = [WENumbering numberingWithData:nil];
    labels = [lists labelsFor:document.paragraphs];
    RDAssertEqualInt(3 * count, lists.layoutsWorkedOut);
    RDAssertEqualObjects(@"", [labels objectAtIndex:1]);
}
