#import "RDTest.h"
#import "WEEditor.h"

#include <string.h>

// The XML fixtures read better laid out by hand.
// clang-format off

static WEParagraph *P(const char *xml) {
    return [WEParagraph paragraphWithData:[NSData dataWithBytes:xml length:strlen(xml)]];
}

#define WORD(p, t) "<w:r>" p "<w:t xml:space=\"preserve\">" t "</w:t></w:r>"
#define B "<w:rPr><w:b/></w:rPr>"

static WEEditor *Editor(void) {
    return [[[WEEditor alloc] initWithParagraphs:@[
        P("<w:p>" WORD("", "Hello ") WORD(B, "world") "</w:p>"),
        P("<w:p>" WORD("", "Second") "<w:bookmarkStart w:id=\"1\" w:name=\"x\"/></w:p>"),
        P("<w:p>" WORD("", "Third") "</w:p>"),
        P("<w:tbl/>"),
        P("<w:p><w:pPr><w:sectPr/></w:pPr>" WORD("", "Ends a section") "</w:p>"),
        P("<w:p>" WORD("", "Last") "</w:p>"),
    ]] autorelease];
}

static NSString *Texts(WEEditor *e) {
    NSMutableArray *all = [NSMutableArray array];
    for (WEParagraph *p in e.paragraphs)
        [all addObject:p.text];
    return [all componentsJoinedByString:@"|"];
}

#define START @"Hello world|Second|Third||Ends a section|Last"

RDTest(editorTypesAndKeepsTheOldParagraphUntouched) {
    WEEditor *e = Editor();
    WEParagraph *before = [e.paragraphs objectAtIndex:0];
    WEChange *c = [e replaceFrom:WEAt(0, 5) to:WEAt(0, 5) with:@"," typing:YES];
    RDAssertEqualObjects(@"Hello, world|Second|Third||Ends a section|Last", Texts(e));
    RDAssertEqualInt(0, c.first);
    RDAssertEqualInt(1, c.removed);
    RDAssertEqualInt(1, c.inserted);
    RDAssertEqualInt(6, c.caret.offset);
    RDAssertEqualInt(1, e.changes);
    RDAssertEqualObjects(@"Hello world", before.text); // never changed in place
}

RDTest(editorStartsAndJoinsParagraphs) {
    WEEditor *e = Editor();
    WEChange *c = [e replaceFrom:WEAt(0, 5) to:WEAt(0, 5) with:@"\n" typing:YES];
    RDAssertEqualObjects(@"Hello| world|Second|Third||Ends a section|Last", Texts(e));
    RDAssertEqualInt(2, c.inserted);
    RDAssertEqualInt(1, c.caret.block);
    RDAssertEqualInt(0, c.caret.offset);
    c = [e replaceFrom:WEAt(0, 5) to:WEAt(1, 0) with:@"" typing:YES]; // backspace at the start
    RDAssertEqualObjects(START, Texts(e));
    RDAssertEqualInt(2, c.removed);
    RDAssertEqualInt(1, c.inserted);
    RDAssertEqualInt(5, c.caret.offset);
    c = [e replaceFrom:WEAt(0, 0) to:WEAt(0, 0) with:@"a\nb\nc" typing:NO];
    RDAssertEqualObjects(@"a|b|cHello world|Second|Third||Ends a section|Last", Texts(e));
    RDAssertEqualInt(3, c.inserted);
    RDAssertEqualInt(1, c.caret.offset);
}

RDTest(editorDeletesAcrossParagraphsKeepingMarkers) {
    WEEditor *e = Editor();
    [e replaceFrom:WEAt(0, 5) to:WEAt(2, 2) with:@"" typing:NO];
    RDAssertEqualObjects(@"Helloird||Ends a section|Last", Texts(e));
    WEParagraph *joined = [e.paragraphs objectAtIndex:0];
    RDAssertEqualInt(1, joined.markers.count);
    RDAssertEqualInt(5, [[joined.markers lastObject] index]);
}

RDTest(editorRefusesLockedBlocksAndSectionBreaks) {
    WEEditor *e = Editor();
    RDAssertTrue([e refusalFrom:WEAt(3, 0) to:WEAt(3, 0)] != nil);
    RDAssertTrue([e refusalFrom:WEAt(2, 0) to:WEAt(4, 0)] != nil);
    RDAssertTrue([e refusalFrom:WEAt(4, 14) to:WEAt(5, 0)] != nil); // would lose the break
    RDAssertTrue([e refusalFrom:WEAt(4, 0) to:WEAt(4, 4)] == nil);
    RDAssertTrue([e replaceFrom:WEAt(2, 1) to:WEAt(3, 0) with:@"x" typing:NO] == nil);
    RDAssertEqualObjects(START, Texts(e));
    RDAssertEqualInt(0, e.changes);
    RDAssertTrue(!e.canUndo);
}

RDTest(editorUndoesWordByWordAndRedoes) {
    WEEditor *e = Editor();
    NSArray *typed = @[ @"a", @"b", @" ", @"c", @"d" ];
    for (NSUInteger i = 0; i < typed.count; i++)
        [e replaceFrom:WEAt(2, 5 + i) to:WEAt(2, 5 + i) with:[typed objectAtIndex:i] typing:YES];
    RDAssertEqualObjects(@"Thirdab cd", [[e.paragraphs objectAtIndex:2] text]);
    WEChange *c = [e undo];
    RDAssertEqualObjects(@"Thirdab ", [[e.paragraphs objectAtIndex:2] text]);
    RDAssertEqualInt(8, c.caret.offset);
    [e undo];
    RDAssertEqualObjects(START, Texts(e));
    RDAssertTrue(!e.canUndo);
    [e redo];
    c = [e redo];
    RDAssertEqualObjects(@"Thirdab cd", [[e.paragraphs objectAtIndex:2] text]);
    RDAssertEqualInt(10, c.caret.offset);
    RDAssertTrue([e redo] == nil);
    [e undo];
    [e replaceFrom:WEAt(2, 0) to:WEAt(2, 0) with:@"z" typing:YES];
    RDAssertTrue(!e.canRedo);
}

RDTest(editorGroupsBackspacesButNotEditsElsewhere) {
    WEEditor *e = Editor();
    [e replaceFrom:WEAt(2, 4) to:WEAt(2, 5) with:@"" typing:YES];
    [e replaceFrom:WEAt(2, 3) to:WEAt(2, 4) with:@"" typing:YES];
    [e replaceFrom:WEAt(0, 0) to:WEAt(0, 0) with:@"q" typing:YES];
    [e undo];
    RDAssertEqualObjects(@"Hello world|Thi", ([NSString stringWithFormat:@"%@|%@",
        [[e.paragraphs objectAtIndex:0] text], [[e.paragraphs objectAtIndex:2] text]]));
    [e undo];
    RDAssertEqualObjects(START, Texts(e));
}

RDTest(editorUndoBringsBackSplitAndJoinedParagraphs) {
    WEEditor *e = Editor();
    WEParagraph *first = [e.paragraphs objectAtIndex:0];
    [e replaceFrom:WEAt(0, 5) to:WEAt(2, 2) with:@"x\ny" typing:NO];
    WEChange *c = [e undo];
    RDAssertEqualObjects(START, Texts(e));
    RDAssertTrue([e.paragraphs objectAtIndex:0] == first); // the very object, so its bytes too
    RDAssertEqualInt(2, c.removed);
    RDAssertEqualInt(3, c.inserted);
}

RDTest(editorCopiesAndPastesWithItsLooks) {
    WEEditor *e = Editor();
    NSArray *fragment = [e fragmentFrom:WEAt(0, 6) to:WEAt(1, 3)];
    RDAssertEqualObjects(@"world\nSec", [e textFrom:WEAt(0, 6) to:WEAt(1, 3)]);
    RDAssertEqualInt(2, fragment.count);
    WEChange *c = [e replaceFrom:WEAt(5, 4) to:WEAt(5, 4) withFragment:fragment];
    RDAssertEqualObjects(@"Hello world|Second|Third||Ends a section|Lastworld|Sec", Texts(e));
    WEParagraph *last = [e.paragraphs objectAtIndex:5];
    RDAssertTrue([[last.runs lastObject] properties] != nil); // bold came along
    RDAssertEqualInt(6, c.caret.block);
    RDAssertEqualInt(3, c.caret.offset);
    [e undo];
    RDAssertEqualObjects(START, Texts(e));
    [e replaceFrom:WEAt(2, 0) to:WEAt(2, 5) withFragment:[e fragmentFrom:WEAt(0, 0) to:WEAt(0, 5)]];
    RDAssertEqualObjects(@"Hello", [[e.paragraphs objectAtIndex:2] text]);
}

RDTest(editorTakesAParagraphOutOfItsList) {
    WEEditor *e = [[[WEEditor alloc] initWithParagraphs:@[
        P("<w:p><w:pPr><w:numPr><w:numId w:val=\"1\"/></w:numPr></w:pPr></w:p>")
    ]] autorelease];
    RDAssertTrue([e removeListFrom:0] != nil);
    RDAssertTrue([[e.paragraphs objectAtIndex:0] properties] == nil);
    [e undo];
    RDAssertTrue([[e.paragraphs objectAtIndex:0] properties] != nil);
}

RDTest(paragraphsReadFromABodyArePristineUntilTouched) {
    // A save skips what nobody touched, so every way of touching must be noticed.
    const char *document =
        "<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">"
        "<w:body><w:p>" WORD("", "abcd") "</w:p><w:p>" WORD("", "ef") "</w:p><w:sectPr/></w:body>"
        "</w:document>";
    NSData *bytes = [NSData dataWithBytes:document length:strlen(document)];
    for (int op = 0; op < 6; op++) {
        NSArray *body = WEParagraphsOfBody(bytes);
        WEParagraph *p = [body objectAtIndex:0];
        RDAssertTrue(p.pristine && [[body objectAtIndex:1] pristine]);
        RDAssertTrue(![[[p copy] autorelease] pristine]);
        switch (op) {
        case 0: [p insertText:@"x" atIndex:1]; break;
        case 1: [p deleteRange:NSMakeRange(0, 1)]; break;
        case 2: [p splitAtIndex:2]; break;
        case 3: [p appendParagraph:[body objectAtIndex:1]]; break;
        case 4: [p setRunProperty:@"w:b" element:@"<w:b/>" range:NSMakeRange(0, 2)]; break;
        case 5: [p setStyle:@"x"]; break;
        }
        RDAssertTrue(!p.pristine);
    }
}
