#import "RDTest.h"
#import "WEDocument.h"
#import "WENotes.h"
#import "WEParagraphEdit.h"
#import "WEParts.h"
#import "WESaver.h"

#include <string.h>
#include <unistd.h>

// The XML fixtures read better laid out by hand.
// clang-format off

static NSData *Bytes(const char *text) {
    return [NSData dataWithBytes:text length:strlen(text)];
}

#define W_NS "http://schemas.openxmlformats.org/wordprocessingml/2006/main"

static const char *Footnotes =
    "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
    "<w:footnotes xmlns:w=\"" W_NS "\">"
    "<w:footnote w:type=\"separator\" w:id=\"-1\"><w:p><w:r><w:separator/></w:r></w:p></w:footnote>"
    "<w:footnote w:type=\"continuationSeparator\" w:id=\"0\"><w:p><w:r><w:continuationSeparator/>"
    "</w:r></w:p></w:footnote>"
    "<w:footnote w:id=\"1\"><w:p><w:pPr><w:pStyle w:val=\"FootnoteText\"/></w:pPr><w:r><w:rPr>"
    "<w:rStyle w:val=\"FootnoteReference\"/></w:rPr><w:footnoteRef/></w:r><w:r>"
    "<w:t xml:space=\"preserve\"> First note.</w:t></w:r></w:p></w:footnote>\n"
    "<w:footnote w:id=\"2\"><w:p><w:r><w:t>Second</w:t></w:r></w:p>\n"
    "<w:p><w:r><w:t>two paragraphs</w:t></w:r></w:p></w:footnote>"
    "</w:footnotes>";

// clang-format on

static WENotes *Sample(void) {
    return [WENotes notesWithData:Bytes(Footnotes) kind:WENoteFootnote];
}

static NSString *TempPath(NSString *name) {
    return [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"we-%d-%@", getpid(), name]];
}

RDTest(notesAreReadWithTheirParagraphs) {
    WENotes *notes = Sample();
    RDAssertTrue(notes != nil);
    RDAssertEqualInt(4, notes.notes.count);
    WENote *separator = [notes noteWithIdentifier:@"-1"];
    RDAssertEqualObjects(@"separator", separator.type);
    RDAssertTrue(![separator isNormal]);
    WENote *first = [notes noteWithIdentifier:@"1"];
    RDAssertTrue([first isNormal]);
    RDAssertTrue([first.text hasSuffix:@" First note."]);
    RDAssertEqualInt(0xFFFC, [first.text characterAtIndex:0]); // the number Word shows
    WENote *second = [notes noteWithIdentifier:@"2"];
    RDAssertEqualInt(2, second.paragraphs.count);
    RDAssertEqualObjects(@"Second\ntwo paragraphs", second.text);
    RDAssertTrue([notes noteWithIdentifier:@"9"] == nil);
    // Footnotes are not endnotes, and other XML is no notes part.
    RDAssertTrue([WENotes notesWithData:Bytes(Footnotes) kind:WENoteEndnote] == nil);
    RDAssertTrue([WENotes notesWithData:Bytes("<w:document/>") kind:WENoteFootnote] == nil);
    RDAssertTrue([WENotes notesWithData:nil kind:WENoteFootnote] == nil);
}

RDTest(notesUnchangedGiveTheSameBytes) {
    WENotes *notes = Sample();
    WENote *second = [notes noteWithIdentifier:@"2"];
    RDAssertEqualObjects(notes.data, [notes dataWithNote:@"2" paragraphs:second.paragraphs]);
}

RDTest(notesEditedChangeOnlyTheirOwnBytes) {
    WENotes *notes = Sample();
    WENote *first = [notes noteWithIdentifier:@"1"];
    WENote *second = [notes noteWithIdentifier:@"2"];
    WEParagraph *changed = [[[second.paragraphs objectAtIndex:0] copy] autorelease];
    [changed insertText:@"The " atIndex:0];
    NSData *out = [notes dataWithNote:@"2"
                           paragraphs:@[ changed, [second.paragraphs objectAtIndex:1] ]];
    RDAssertTrue(out != nil);
    // Everything before the changed paragraph is as it was, the first note included.
    NSRange before = NSMakeRange(0, [[second.blockRanges objectAtIndex:0] rangeValue].location);
    RDAssertEqualObjects([notes.data subdataWithRange:before], [out subdataWithRange:before]);
    RDAssertEqualObjects([notes.data subdataWithRange:first.range], [out subdataWithRange:first.range]);
    NSString *xml = [[[NSString alloc] initWithData:out encoding:NSUTF8StringEncoding] autorelease];
    RDAssertTrue([xml rangeOfString:@"</w:p>\n<w:p>"].location != NSNotFound); // the gap kept
    WENotes *again = [WENotes notesWithData:out kind:WENoteFootnote];
    RDAssertEqualObjects(@"The Second\ntwo paragraphs", [[again noteWithIdentifier:@"2"] text]);
    RDAssertEqualObjects(first.text, [[again noteWithIdentifier:@"1"] text]);
}

RDTest(notesCanGetMoreOrFewerParagraphs) {
    WENotes *notes = Sample();
    WENote *second = [notes noteWithIdentifier:@"2"];
    NSData *one = [notes dataWithNote:@"2" paragraphs:@[ [second.paragraphs objectAtIndex:1] ]];
    WENotes *shorter = [WENotes notesWithData:one kind:WENoteFootnote];
    RDAssertEqualObjects(@"two paragraphs", [[shorter noteWithIdentifier:@"2"] text]);
    RDAssertEqualInt(4, shorter.notes.count);
    WEParagraph *split = [[[second.paragraphs objectAtIndex:0] copy] autorelease];
    WEParagraph *tail = [split splitAtIndex:3];
    NSData *three = [notes dataWithNote:@"2"
                             paragraphs:@[ split, tail, [second.paragraphs objectAtIndex:1] ]];
    WENotes *longer = [WENotes notesWithData:three kind:WENoteFootnote];
    RDAssertEqualObjects(@"Sec\nond\ntwo paragraphs", [[longer noteWithIdentifier:@"2"] text]);
}

RDTest(notesRefuseSeparatorsMissingNotesAndNothing) {
    WENotes *notes = Sample();
    WENote *separator = [notes noteWithIdentifier:@"-1"];
    RDAssertTrue([notes dataWithNote:@"-1" paragraphs:separator.paragraphs] == nil);
    RDAssertTrue([notes dataWithNote:@"7" paragraphs:separator.paragraphs] == nil);
    RDAssertTrue([notes dataWithNote:@"1" paragraphs:@[]] == nil);
}

RDTest(notesNewOneGetsTheNextNumber) {
    NSString *identifier = nil;
    NSData *out = [Sample() dataWithNewNote:&identifier];
    RDAssertEqualObjects(@"3", identifier);
    WENotes *again = [WENotes notesWithData:out kind:WENoteFootnote];
    RDAssertEqualInt(5, again.notes.count);
    WENote *made = [again noteWithIdentifier:@"3"];
    RDAssertTrue([made isNormal]);
    RDAssertEqualInt(1, made.paragraphs.count);
    RDAssertEqualInt(0xFFFC, [made.text characterAtIndex:0]);
    RDAssertEqualInt(WELockNone, [[made.paragraphs objectAtIndex:0] lock]);
}

RDTest(notesReferencesAreFoundInAtoms) {
    WENoteKind kind = WENoteEndnote;
    NSString *identifier = nil;
    RDAssertTrue(WENoteReference(Bytes("<w:footnoteReference w:id=\"2\"/>"), &kind, &identifier));
    RDAssertEqualInt(WENoteFootnote, kind);
    RDAssertEqualObjects(@"2", identifier);
    RDAssertTrue(WENoteReference(WENoteReferenceAtom(WENoteEndnote, @"5"), &kind, &identifier));
    RDAssertEqualInt(WENoteEndnote, kind);
    RDAssertEqualObjects(@"5", identifier);
    RDAssertTrue(!WENoteReference(Bytes("<w:commentReference w:id=\"0\"/>"), NULL, NULL));
    RDAssertTrue(!WENoteReference(Bytes("<w:br w:type=\"page\"/>"), NULL, NULL));
}

RDTest(notesPartIsAddedSavedAndFoundAgain) {
    NSData *blank = WEBlankDocument();
    WEParts *parts = [WEParts partsOfDocument:blank];
    NSString *name = [parts addNotesPart:WENoteFootnote];
    RDAssertTrue([name hasSuffix:@"footnotes.xml"]);
    RDAssertTrue([parts addNotesPart:WENoteFootnote] == nil); // one is enough
    WEDocument *document = [WEDocument documentWithData:blank message:NULL];
    NSString *path = TempPath(@"notes.docx");
    NSError *error = nil;
    RDAssertTrue(WESaveParagraphsAndParts(blank, document.paragraphs, parts.changed, path, nil,
                                          [NSDate date], &error));
    NSString *why = nil;
    WEDocument *saved = [WEDocument documentWithData:[NSData dataWithContentsOfFile:path]
                                             message:&why];
    RDAssertTrue(saved != nil && why == nil && saved.readOnlyMessage == nil);
    NSString *found = [saved partOfType:@"footnotes"];
    RDAssertTrue([found hasSuffix:@"footnotes.xml"]);
    WENotes *notes = [WENotes notesWithData:[saved dataOfPart:found] kind:WENoteFootnote];
    RDAssertEqualInt(2, notes.notes.count);
    RDAssertTrue(![[notes.notes objectAtIndex:0] isNormal]);
    RDAssertTrue([saved partOfType:@"endnotes"] == nil);
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
}
