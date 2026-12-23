#import "RDTest.h"
#import "WEHeaderFooter.h"
#import "WEParagraphEdit.h"

#include <string.h>

// The XML fixtures read better laid out by hand.
// clang-format off

static NSData *Bytes(const char *text) {
    return [NSData dataWithBytes:text length:strlen(text)];
}

static WEParagraph *P(const char *xml) {
    return [WEParagraph paragraphWithData:Bytes(xml)];
}

#define W_NS "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
#define R_NS "http://schemas.openxmlformats.org/officeDocument/2006/relationships"

static const char *Footer =
    "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
    "<w:ftr xmlns:w=\"" W_NS "\" xmlns:r=\"" R_NS "\">"
    "<w:p><w:r><w:t xml:space=\"preserve\">Page </w:t></w:r>"
    "<w:fldSimple w:instr=\" PAGE \"><w:r><w:t>1</w:t></w:r></w:fldSimple></w:p>\n"
    "<w:p><w:r><w:t>Company</w:t></w:r></w:p></w:ftr>";

// clang-format on

RDTest(headerFooterReferencesComeFromEverySection) {
    NSArray *body = @[
        P("<w:p><w:r><w:t>One</w:t></w:r></w:p>"),
        P("<w:p xmlns:r=\"" R_NS "\"><w:pPr><w:sectPr><w:headerReference w:type=\"default\" "
          "r:id=\"rId7\"/><w:headerReference w:type=\"first\" r:id=\"rId8\"/>"
          "</w:sectPr></w:pPr><w:r><w:t>End of one</w:t></w:r></w:p>"),
        P("<w:p><w:r><w:t>Two</w:t></w:r></w:p>"),
        P("<w:sectPr xmlns:r=\"" R_NS "\"><w:headerReference w:type=\"default\" r:id=\"rId7\"/>"
          "<w:footerReference r:id=\"rId9\"/><w:pgSz w:w=\"11906\" w:h=\"16838\"/></w:sectPr>"),
    ];
    NSArray *references = WEHeaderFooterReferences(body);
    RDAssertEqualInt(3, references.count); // rId7 again in section 2 is listed once
    WEHeaderFooterReference *first = [references objectAtIndex:0];
    RDAssertEqualInt(1, first.section);
    RDAssertEqualObjects(@"default", first.type);
    RDAssertTrue(!first.footer);
    RDAssertEqualObjects(@"rId7", first.relationship);
    RDAssertEqualObjects(@"first", [[references objectAtIndex:1] type]);
    WEHeaderFooterReference *footer = [references objectAtIndex:2];
    RDAssertEqualInt(2, footer.section);
    RDAssertTrue(footer.footer);
    RDAssertEqualObjects(@"default", footer.type); // no w:type means the default one
    RDAssertEqualInt(0, WEHeaderFooterReferences(@[ P("<w:p/>") ]).count);
}

RDTest(headerFooterReadsItsParagraphsAndKeepsFields) {
    WEHeaderFooter *part = [WEHeaderFooter headerFooterWithData:Bytes(Footer)];
    RDAssertTrue(part != nil && part.footer);
    RDAssertEqualInt(2, part.paragraphs.count);
    RDAssertEqualObjects(@"Page \uFFFC\nCompany", [part text]); // the page number is an atom
    RDAssertEqualObjects(part.data, [part dataWithParagraphs:part.paragraphs]);
    RDAssertTrue([WEHeaderFooter headerFooterWithData:Bytes("<w:hdr xmlns:w=\"" W_NS "\"/>")]
                     .paragraphs.count == 0);
    RDAssertTrue([WEHeaderFooter headerFooterWithData:Bytes("<w:footnotes/>")] == nil);
}

RDTest(headerFooterEditedChangesOnlyItsBlock) {
    WEHeaderFooter *part = [WEHeaderFooter headerFooterWithData:Bytes(Footer)];
    WEParagraph *company = [[[part.paragraphs objectAtIndex:1] copy] autorelease];
    [company insertText:@"The " atIndex:0];
    NSData *out = [part dataWithParagraphs:@[ [part.paragraphs objectAtIndex:0], company ]];
    WEHeaderFooter *again = [WEHeaderFooter headerFooterWithData:out];
    RDAssertEqualObjects(@"Page \uFFFC\nThe Company", [again text]);
    // The first paragraph, with its field, and the line break after it are the same bytes.
    NSString *xml = [[[NSString alloc] initWithData:out encoding:NSUTF8StringEncoding] autorelease];
    RDAssertTrue([xml rangeOfString:@"<w:fldSimple w:instr=\" PAGE \"><w:r><w:t>1</w:t></w:r>"
                                    @"</w:fldSimple></w:p>\n<w:p>"]
                     .location != NSNotFound);
    NSData *one = [part dataWithParagraphs:@[ company ]];
    RDAssertEqualObjects(@"The Company", [[WEHeaderFooter headerFooterWithData:one] text]);
    RDAssertTrue([part dataWithParagraphs:@[]] == nil);
}
