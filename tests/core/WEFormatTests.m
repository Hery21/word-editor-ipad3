#import "RDTest.h"
#import "WEFormat.h"

#include <string.h>

// The XML fixtures read better laid out by hand.
// clang-format off

static NSData *Bytes(const char *text) {
    return [NSData dataWithBytes:text length:strlen(text)];
}

#define WORD(p, t) "<w:r>" p "<w:t xml:space=\"preserve\">" t "</w:t></w:r>"

static WEStyles *Styles(void) {
    return [WEStyles stylesWithData:Bytes(
        "<w:styles xmlns:w=\"urn:w\"><w:style w:type=\"paragraph\" w:styleId=\"H\"><w:rPr><w:b/>"
        "</w:rPr><w:pPr><w:ind w:left=\"100\"/></w:pPr></w:style></w:styles>") theme:nil];
}

static WEEditor *Editor(void) {
    return [[[WEEditor alloc] initWithParagraphs:@[
        [WEParagraph paragraphWithData:Bytes("<w:p>" WORD("", "abcdef") "</w:p>")],
        [WEParagraph paragraphWithData:Bytes("<w:p><w:pPr><w:pStyle w:val=\"H\"/></w:pPr>" WORD("", "ghij") "</w:p>")],
    ]] autorelease];
}

static NSString *Xml(WEEditor *e, NSUInteger i) {
    return [[[NSString alloc] initWithData:[[e.paragraphs objectAtIndex:i] XMLData]
                                  encoding:NSUTF8StringEncoding] autorelease];
}

static BOOL Is(WEEditor *e, NSUInteger i, const char *xml) {
    if ([Xml(e, i) isEqualToString:[NSString stringWithUTF8String:xml]])
        return YES;
    NSLog(@"got %@", Xml(e, i));
    return NO;
}

RDTest(formatSwitchesBoldOnAndOffAcrossParagraphs) {
    WEEditor *e = Editor();
    WEStyles *s = Styles();
    RDAssertTrue(![e isOn:WEToggleBold from:WEAt(0, 2) to:WEAt(1, 2) styles:s]);
    WEChange *c = [e toggle:WEToggleBold from:WEAt(0, 2) to:WEAt(1, 2) styles:s];
    RDAssertEqualInt(2, c.removed);
    RDAssertEqualInt(2, c.inserted);
    RDAssertTrue([e isOn:WEToggleBold from:WEAt(0, 2) to:WEAt(1, 2) styles:s]);
    RDAssertTrue(Is(e, 0, "<w:p><w:r><w:t>ab</w:t></w:r><w:r><w:rPr><w:b/></w:rPr><w:t>cdef</w:t></w:r></w:p>"));
    // The heading is bold by its style: switching off has to say so.
    [e toggle:WEToggleBold from:WEAt(0, 2) to:WEAt(1, 2) styles:s];
    RDAssertTrue(Is(e, 0, "<w:p><w:r><w:t>abcdef</w:t></w:r></w:p>"));
    RDAssertTrue([Xml(e, 1) rangeOfString:@"<w:b w:val=\"0\"/>"].location != NSNotFound);
    [e undo];
    [e undo];
    RDAssertTrue(Is(e, 0, "<w:p><w:r><w:t>abcdef</w:t></w:r></w:p>"));
    RDAssertTrue(!e.canUndo);
}

RDTest(formatTogglesTheOtherKinds) {
    WEEditor *e = Editor();
    WEStyles *s = Styles();
    const WEToggle kinds[] = {WEToggleItalic, WEToggleUnderline, WEToggleStrike, WEToggleSuperscript,
                              WEToggleSubscript};
    for (int i = 0; i < 5; i++) {
        [e toggle:kinds[i] from:WEAt(0, 0) to:WEAt(0, 6) styles:s];
        RDAssertTrue([e isOn:kinds[i] from:WEAt(0, 0) to:WEAt(0, 6) styles:s]);
        [e toggle:kinds[i] from:WEAt(0, 0) to:WEAt(0, 6) styles:s];
        RDAssertTrue(![e isOn:kinds[i] from:WEAt(0, 0) to:WEAt(0, 6) styles:s]);
    }
    RDAssertTrue(Is(e, 0, "<w:p><w:r><w:t>abcdef</w:t></w:r></w:p>"));
    RDAssertTrue([e toggle:WEToggleBold from:WEAt(0, 2) to:WEAt(0, 2) styles:s] == nil);
}

RDTest(formatSetsAndClearsRunProperties) {
    WEEditor *e = Editor();
    [e setRunProperties:@{@"w:sz" : @"<w:sz w:val=\"28\"/>", @"w:color" : @"<w:color w:val=\"FF0000\"/>"}
                   from:WEAt(0, 0) to:WEAt(0, 3) joining:NO];
    RDAssertTrue([Xml(e, 0) rangeOfString:@"<w:rPr><w:color w:val=\"FF0000\"/><w:sz w:val=\"28\"/></w:rPr><w:t>abc"].location != NSNotFound);
    [e setRunProperties:@{@"w:sz" : @""} from:WEAt(0, 0) to:WEAt(0, 3) joining:NO];
    RDAssertTrue([Xml(e, 0) rangeOfString:@"w:sz"].location == NSNotFound);
    [e clearFormattingFrom:WEAt(0, 0) to:WEAt(0, 6)];
    RDAssertTrue(Is(e, 0, "<w:p><w:r><w:t>abcdef</w:t></w:r></w:p>"));
}

RDTest(formatJoinsTheStepOfTheTextJustTyped) {
    WEEditor *e = Editor();
    [e replaceFrom:WEAt(0, 0) to:WEAt(0, 0) with:@"x" typing:YES];
    [e setRunProperties:@{@"w:i" : @"<w:i/>"} from:WEAt(0, 0) to:WEAt(0, 1) joining:YES];
    [e undo];
    RDAssertTrue(Is(e, 0, "<w:p><w:r><w:t>abcdef</w:t></w:r></w:p>"));
    RDAssertTrue(!e.canUndo);
}

RDTest(formatChangesParagraphs) {
    WEEditor *e = Editor();
    [e setAlignment:@"center" from:WEAt(0, 1) to:WEAt(1, 1)];
    [e setStyle:@"H" from:WEAt(0, 0) to:WEAt(0, 0)];
    RDAssertTrue(Is(e, 0, "<w:p><w:pPr><w:pStyle w:val=\"H\"/><w:jc w:val=\"center\"/></w:pPr><w:r><w:t>abcdef</w:t></w:r></w:p>"));
    [e setStyle:nil from:WEAt(0, 0) to:WEAt(0, 0)];
    [e indentBy:720 from:WEAt(1, 0) to:WEAt(1, 0) styles:Styles()];
    RDAssertTrue([Xml(e, 1) rangeOfString:@"<w:ind w:left=\"820\"/>"].location != NSNotFound);
    [e indentBy:-2000 from:WEAt(1, 0) to:WEAt(1, 0) styles:Styles()];
    RDAssertTrue([Xml(e, 1) rangeOfString:@"<w:ind w:left=\"0\"/>"].location != NSNotFound);
    [e setSpaceAfter:120 from:WEAt(0, 0) to:WEAt(0, 0)];
    [e setLineSpacing:360 from:WEAt(0, 0) to:WEAt(0, 0)];
    RDAssertTrue([Xml(e, 0) rangeOfString:@"<w:spacing w:after=\"120\" w:line=\"360\" w:lineRule=\"auto\"/>"].location != NSNotFound);
}

RDTest(formatInsertsAnAtomAsOneUndoStep) {
    WEEditor *e = Editor();
    WEChange *c = [e insertAtom:Bytes("<w:br w:type=\"page\"/>") at:WEAt(0, 3)];
    RDAssertEqualInt(4, c.caret.offset);
    WEParagraph *p = [e.paragraphs objectAtIndex:0];
    RDAssertEqualInt(7, p.text.length);
    RDAssertEqualInt(1, p.atoms.count);
    RDAssertTrue([Xml(e, 0) rangeOfString:@"<w:br w:type=\"page\"/></w:r>"].location != NSNotFound);
    RDAssertTrue([[WEParagraph paragraphWithData:[p XMLData]] isEqualToParagraph:p]);
    [e undo];
    RDAssertEqualInt(0, [[[e.paragraphs objectAtIndex:0] atoms] count]);
}
