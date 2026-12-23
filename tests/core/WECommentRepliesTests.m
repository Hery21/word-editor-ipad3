#import "RDTest.h"
#import "WEComments.h"
#import "WEEditor+Comments.h"

#include <string.h>

// The XML fixtures read better laid out by hand.
// clang-format off

static NSData *Bytes(const char *text) {
    return [NSData dataWithBytes:text length:strlen(text)];
}

static WEParagraph *P(const char *xml) {
    return [WEParagraph paragraphWithData:Bytes(xml)];
}

static const char *Comments =
    "<w:comments xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">"
    "<w:comment w:id=\"0\" w:author=\"Ana\"><w:p><w:r><w:t>One</w:t></w:r></w:p></w:comment>\n"
    "<w:comment w:id=\"1\" w:author=\"Ben\"><w:p><w:r><w:t>Two</w:t></w:r></w:p></w:comment>\n"
    "<w:comment w:id=\"2\" w:author=\"Ana\"><w:p><w:r><w:t>Three</w:t></w:r></w:p></w:comment>"
    "</w:comments>";

// clang-format on

static NSString *XML(WEParagraph *p) {
    return [[[NSString alloc] initWithData:[p XMLData] encoding:NSUTF8StringEncoding] autorelease];
}

RDTest(commentsReplyMarksTheSameText) {
    NSArray *body = @[
        P("<w:p><w:r><w:t>Hello world</w:t></w:r></w:p>"),
        P("<w:p><w:r><w:t>Second</w:t></w:r></w:p>"),
    ];
    WEEditor *e = [[[WEEditor alloc] initWithParagraphs:body] autorelease];
    WEPosition from = WEAt(9, 9), to = WEAt(9, 9);
    RDAssertTrue(![e placeOfComment:@"5" from:&from to:&to]);
    RDAssertTrue([e markComment:@"5" from:WEAt(0, 6) to:WEAt(1, 3)] != nil);
    RDAssertTrue([e placeOfComment:@"5" from:&from to:&to]);
    RDAssertEqualInt(0, from.block);
    RDAssertEqualInt(6, from.offset);
    RDAssertEqualInt(1, to.block);
    RDAssertEqualInt(3, to.offset);
    // The reply goes on the same text: its start comes first where both start.
    RDAssertTrue([e markComment:@"6" from:from to:to] != nil);
    RDAssertTrue([XML([e.paragraphs objectAtIndex:0])
                     rangeOfString:@"<w:commentRangeStart w:id=\"6\"/><w:commentRangeStart "
                                   @"w:id=\"5\"/>"].location != NSNotFound);
    NSSet *marked = WECommentIdsIn(e.paragraphs);
    RDAssertTrue([marked containsObject:@"5"] && [marked containsObject:@"6"]);
    RDAssertEqualInt(2, marked.count);
    RDAssertTrue([e unmarkComment:@"6" caret:WEAt(0, 0)] != nil);
    RDAssertTrue(![WECommentIdsIn(e.paragraphs) containsObject:@"6"]);
    RDAssertTrue([e placeOfComment:@"5" from:&from to:&to]); // the first is untouched
}

RDTest(commentsNoLongerMarkedAreLeftOut) {
    WEComments *comments = [WEComments commentsWithData:Bytes(Comments)];
    NSData *out = [comments dataWithoutComments:[NSSet setWithObjects:@"0", @"2", nil]];
    WEComments *left = [WEComments commentsWithData:out];
    RDAssertEqualInt(1, left.comments.count);
    RDAssertEqualObjects(@"Two", [[left commentWithIdentifier:@"1"] text]);
    RDAssertEqualObjects(comments.data, [comments dataWithoutComments:[NSSet set]]);
    RDAssertTrue(WECommentIdOf(Bytes("<w:bookmarkStart w:id=\"0\" w:name=\"x\"/>")) == nil);
}
