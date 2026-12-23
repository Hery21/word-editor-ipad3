#import "RDTest.h"
#import "WEComments.h"
#import "WEDocument.h"
#import "WEEditor+Comments.h"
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

static WEParagraph *P(const char *xml) {
    return [WEParagraph paragraphWithData:Bytes(xml)];
}

#define W_NS "http://schemas.openxmlformats.org/wordprocessingml/2006/main"

static const char *Comments =
    "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
    "<w:comments xmlns:w=\"" W_NS "\">"
    "<w:comment w:id=\"0\" w:author=\"Ana\" w:date=\"2026-12-20T09:30:00Z\" w:initials=\"A\">"
    "<w:p><w:r><w:annotationRef/></w:r><w:r><w:t>Too long?</w:t></w:r></w:p></w:comment>\n"
    "<w:comment w:id=\"2\" w:author=\"Ben &amp; Co\"><w:p><w:r><w:t>First</w:t></w:r></w:p>\n"
    "<w:p><w:r><w:t>second</w:t></w:r></w:p></w:comment>"
    "</w:comments>";

// clang-format on

static WEComments *Sample(void) {
    return [WEComments commentsWithData:Bytes(Comments)];
}

static NSString *XML(WEParagraph *p) {
    return [[[NSString alloc] initWithData:[p XMLData] encoding:NSUTF8StringEncoding] autorelease];
}

static NSString *TempPath(NSString *name) {
    return [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"we-%d-%@", getpid(), name]];
}

RDTest(commentsAreReadWithAuthorDateAndText) {
    WEComments *comments = Sample();
    RDAssertTrue(comments != nil);
    RDAssertEqualInt(2, comments.comments.count);
    WEComment *first = [comments commentWithIdentifier:@"0"];
    RDAssertEqualObjects(@"Ana", first.author);
    RDAssertEqualObjects(@"A", first.initials);
    RDAssertEqualObjects(@"2026-12-20T09:30:00Z", first.date);
    RDAssertEqualInt(0xFFFC, [first.text characterAtIndex:0]); // Word's mark
    RDAssertTrue([first.text hasSuffix:@"Too long?"]);
    WEComment *second = [comments commentWithIdentifier:@"2"];
    RDAssertEqualObjects(@"Ben & Co", second.author);
    RDAssertTrue(second.date == nil && second.initials == nil);
    RDAssertEqualObjects(@"First\nsecond", second.text);
    RDAssertTrue([WEComments commentsWithData:Bytes("<w:footnotes/>")] == nil);
}

RDTest(commentsEditedChangeOnlyTheirOwnBytes) {
    WEComments *comments = Sample();
    WEComment *second = [comments commentWithIdentifier:@"2"];
    RDAssertEqualObjects(comments.data, [comments dataWithComment:@"2" paragraphs:second.paragraphs]);
    WEParagraph *changed = [[[second.paragraphs objectAtIndex:1] copy] autorelease];
    [changed insertText:@"a " atIndex:0];
    NSData *out = [comments dataWithComment:@"2"
                                 paragraphs:@[ [second.paragraphs objectAtIndex:0], changed ]];
    WEComments *again = [WEComments commentsWithData:out];
    RDAssertEqualObjects(@"First\na second", [[again commentWithIdentifier:@"2"] text]);
    WEComment *first = [comments commentWithIdentifier:@"0"];
    RDAssertEqualObjects([comments.data subdataWithRange:first.range],
                         [out subdataWithRange:first.range]);
}

RDTest(commentsNewOneHasItsAuthorDateAndLines) {
    NSString *identifier = nil;
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:1797998400]; // 2026-12-23 04:00 UTC
    NSData *out = [Sample() dataWithNewComment:@"Check <this> & that\nsecond line"
                                        author:@"Hery"
                                      initials:@"H"
                                          date:date
                                    identifier:&identifier];
    RDAssertEqualObjects(@"3", identifier); // one past the highest, 2
    WEComment *made = [[WEComments commentsWithData:out] commentWithIdentifier:@"3"];
    RDAssertTrue(made != nil);
    RDAssertEqualObjects(@"Hery", made.author);
    RDAssertEqualObjects(@"H", made.initials);
    RDAssertEqualObjects(@"2026-12-23T04:00:00Z", made.date);
    RDAssertEqualInt(2, made.paragraphs.count);
    RDAssertEqualInt(0xFFFC, [made.text characterAtIndex:0]);
    RDAssertTrue([made.text hasSuffix:@"Check <this> & that\nsecond line"]);
    RDAssertEqualInt(WELockNone, [[made.paragraphs objectAtIndex:0] lock]);
}

RDTest(commentsRemovedLeaveTheOthers) {
    WEComments *comments = Sample();
    NSData *out = [comments dataWithoutComment:@"0"];
    WEComments *left = [WEComments commentsWithData:out];
    RDAssertEqualInt(1, left.comments.count);
    RDAssertEqualObjects(@"First\nsecond", [[left commentWithIdentifier:@"2"] text]);
    RDAssertTrue([comments dataWithoutComment:@"7"] == nil);
}

RDTest(commentsAreMarkedAndUnmarkedInTheBody) {
    NSArray *body = @[
        P("<w:p><w:r><w:t>Hello world</w:t></w:r></w:p>"),
        P("<w:p><w:r><w:t>Second</w:t></w:r></w:p>"),
        P("<w:tbl/>"),
    ];
    NSString *before0 = XML([body objectAtIndex:0]), *before1 = XML([body objectAtIndex:1]);
    WEEditor *e = [[[WEEditor alloc] initWithParagraphs:body] autorelease];
    RDAssertTrue([e markComment:@"5" from:WEAt(0, 6) to:WEAt(1, 3)] != nil);
    RDAssertTrue([XML([e.paragraphs objectAtIndex:0])
                     rangeOfString:@"<w:commentRangeStart w:id=\"5\"/>"].location != NSNotFound);
    RDAssertTrue([XML([e.paragraphs objectAtIndex:1])
                     rangeOfString:@"<w:commentRangeEnd w:id=\"5\"/><w:r><w:commentReference "
                                   @"w:id=\"5\"/></w:r>"].location != NSNotFound);
    RDAssertEqualObjects([NSNumber numberWithUnsignedInteger:0],
                         [WECommentStarts(e.paragraphs) objectForKey:@"5"]);
    [e undo];
    RDAssertEqualObjects(before0, XML([e.paragraphs objectAtIndex:0]));
    RDAssertEqualObjects(before1, XML([e.paragraphs objectAtIndex:1]));
    [e redo];
    RDAssertTrue([e unmarkComment:@"5" caret:WEAt(0, 0)] != nil);
    RDAssertEqualObjects(@"Hello world", [[e.paragraphs objectAtIndex:0] text]);
    RDAssertEqualObjects(@"Second", [[e.paragraphs objectAtIndex:1] text]);
    RDAssertTrue([XML([e.paragraphs objectAtIndex:0]) rangeOfString:@"comment"].location == NSNotFound);
    RDAssertTrue([XML([e.paragraphs objectAtIndex:1]) rangeOfString:@"comment"].location == NSNotFound);
    RDAssertTrue([e unmarkComment:@"5" caret:WEAt(0, 0)] == nil); // nothing left
    // At one place: the start comes before the end.
    RDAssertTrue([e markComment:@"6" from:WEAt(0, 0) to:WEAt(0, 0)] != nil);
    RDAssertTrue([XML([e.paragraphs objectAtIndex:0])
                     rangeOfString:@"<w:commentRangeStart w:id=\"6\"/><w:commentRangeEnd "
                                   @"w:id=\"6\"/>"].location != NSNotFound);
    RDAssertTrue([e markComment:@"7" from:WEAt(2, 0) to:WEAt(2, 0)] == nil); // the table
}

RDTest(commentsPartIsAddedSavedAndFoundAgain) {
    NSData *blank = WEBlankDocument();
    WEParts *parts = [WEParts partsOfDocument:blank];
    NSString *name = [parts addCommentsPart];
    RDAssertTrue([name hasSuffix:@"comments.xml"]);
    RDAssertTrue([parts addCommentsPart] == nil);
    WEDocument *document = [WEDocument documentWithData:blank message:NULL];
    NSString *path = TempPath(@"comments.docx");
    NSError *error = nil;
    RDAssertTrue(WESaveParagraphsAndParts(blank, document.paragraphs, parts.changed, path, nil,
                                          [NSDate date], &error));
    WEDocument *saved = [WEDocument documentWithData:[NSData dataWithContentsOfFile:path]
                                             message:NULL];
    NSString *found = [saved partOfType:@"comments"];
    RDAssertTrue([found hasSuffix:@"comments.xml"]);
    WEComments *comments = [WEComments commentsWithData:[saved dataOfPart:found]];
    RDAssertTrue(comments != nil);
    RDAssertEqualInt(0, comments.comments.count);
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
}
