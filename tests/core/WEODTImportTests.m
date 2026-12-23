#import "RDTest.h"
#import "RDZipArchive.h"
#import "RDZipBuilder.h"
#import "WEComments.h"
#import "WEDocument.h"
#import "WEDocxWriter.h"
#import "WEElement.h"
#import "WEImport.h"
#import "WENotes.h"
#import "WEODTReader.h"
#import "WEODTScan.h"

#include <string.h>

// The ODT fixtures read better laid out by hand. They were also run through WEODTScan as plain C.
// clang-format off

#define ODT_NS \
    " xmlns:office=\"urn:oasis:names:tc:opendocument:xmlns:office:1.0\"" \
    " xmlns:style=\"urn:oasis:names:tc:opendocument:xmlns:style:1.0\"" \
    " xmlns:text=\"urn:oasis:names:tc:opendocument:xmlns:text:1.0\"" \
    " xmlns:table=\"urn:oasis:names:tc:opendocument:xmlns:table:1.0\"" \
    " xmlns:draw=\"urn:oasis:names:tc:opendocument:xmlns:drawing:1.0\"" \
    " xmlns:fo=\"urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0\"" \
    " xmlns:xlink=\"http://www.w3.org/1999/xlink\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\"" \
    " xmlns:svg=\"urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0\"" \
    " office:version=\"1.2\""

#define ODT_STYLES \
    "<?xml version=\"1.0\" encoding=\"UTF-8\"?><office:document-styles" ODT_NS ">" \
    "<office:font-face-decls><style:font-face style:name=\"Liberation Serif\"" \
    " svg:font-family=\"&apos;Liberation Serif&apos;\"/></office:font-face-decls>" \
    "<office:styles><style:default-style style:family=\"paragraph\"><style:text-properties" \
    " style:font-name=\"Liberation Serif\" fo:font-size=\"12pt\"/></style:default-style>" \
    "<style:style style:name=\"Heading\" style:family=\"paragraph\"><style:text-properties" \
    " fo:font-size=\"14pt\"/></style:style>" \
    "<style:style style:name=\"Strong\" style:family=\"text\"><style:text-properties" \
    " fo:font-weight=\"bold\"/></style:style>" \
    "<text:list-style style:name=\"Numbering_20_123\"><text:list-level-style-number" \
    " text:level=\"1\"/><text:list-level-style-bullet text:level=\"2\"/></text:list-style>" \
    "</office:styles><office:automatic-styles><style:style style:name=\"MP1\"" \
    " style:family=\"paragraph\"><style:paragraph-properties fo:text-align=\"center\"/>" \
    "</style:style></office:automatic-styles><office:master-styles>" \
    "<style:master-page style:name=\"Standard\"><style:header><text:p text:style-name=\"MP1\">" \
    "Top <text:page-number>1</text:page-number></text:p></style:header>" \
    "<style:header-first><text:p>First</text:p></style:header-first>" \
    "<style:footer><text:p>Bottom</text:p></style:footer></style:master-page>" \
    "</office:master-styles></office:document-styles>"

#define ODT_CONTENT_HEAD \
    "<?xml version=\"1.0\" encoding=\"UTF-8\"?><office:document-content" ODT_NS ">" \
    "<office:automatic-styles>" \
    "<style:style style:name=\"P1\" style:family=\"paragraph\" style:parent-style-name=\"Standard\">" \
    "<style:paragraph-properties fo:text-align=\"justify\" fo:margin-left=\"1in\"" \
    " fo:text-indent=\"-0.25in\" fo:break-before=\"page\"/></style:style>" \
    "<style:style style:name=\"T1\" style:family=\"text\"><style:text-properties" \
    " fo:font-style=\"italic\" style:text-underline-style=\"solid\" fo:color=\"#ff0000\"" \
    " fo:background-color=\"#ffff00\" style:text-position=\"super 58%\"/></style:style>" \
    "<style:style style:name=\"T2\" style:family=\"text\" style:parent-style-name=\"Strong\">" \
    "<style:text-properties style:text-line-through-style=\"solid\"/></style:style>" \
    "<style:style style:name=\"co1\" style:family=\"table-column\">" \
    "<style:table-column-properties style:column-width=\"1in\"/></style:style>" \
    "<text:list-style style:name=\"L1\"><text:list-level-style-bullet text:level=\"1\"/>" \
    "</text:list-style></office:automatic-styles><office:body><office:text>" \
    "<text:sequence-decls><text:sequence-decl text:name=\"Figure\"/></text:sequence-decls>"

#define ODT_CONTENT_TAIL "</office:text></office:body></office:document-content>"

#define ODT_LOOKS ODT_CONTENT_HEAD \
    "<text:h text:style-name=\"Heading\" text:outline-level=\"2\">Title</text:h>" \
    "<text:p text:style-name=\"P1\">  Plain   <text:span text:style-name=\"T1\">red</text:span>" \
    "<text:s text:c=\"2\"/><text:span text:style-name=\"T2\">bold</text:span><text:tab/>&amp;" \
    "<text:line-break/>x</text:p>" ODT_CONTENT_TAIL

#define ODT_LISTS ODT_CONTENT_HEAD \
    "<text:list text:style-name=\"Numbering_20_123\"><text:list-item><text:p>One</text:p>" \
    "<text:list><text:list-item><text:p>Sub</text:p></text:list-item></text:list>" \
    "</text:list-item><text:list-item><text:p>Two</text:p><text:p>More</text:p></text:list-item>" \
    "</text:list><text:p>Between</text:p>" \
    "<text:list text:style-name=\"Numbering_20_123\"><text:list-item><text:p>Again</text:p>" \
    "</text:list-item></text:list>" \
    "<text:list text:style-name=\"Numbering_20_123\" text:continue-numbering=\"true\">" \
    "<text:list-item><text:p>Next</text:p></text:list-item></text:list>" \
    "<text:list text:style-name=\"L1\"><text:list-item><text:p>Dot</text:p></text:list-item>" \
    "</text:list>" ODT_CONTENT_TAIL

#define ODT_TABLE ODT_CONTENT_HEAD \
    "<table:table table:name=\"T\"><table:table-column table:style-name=\"co1\"" \
    " table:number-columns-repeated=\"2\"/><table:table-header-rows><table:table-row>" \
    "<table:table-cell><text:p>A</text:p></table:table-cell><table:table-cell><text:p>B</text:p>" \
    "</table:table-cell></table:table-row></table:table-header-rows><table:table-row>" \
    "<table:table-cell table:number-columns-spanned=\"2\"><text:p>C</text:p>" \
    "<table:table><table:table-row><table:table-cell><text:p>In</text:p></table:table-cell>" \
    "</table:table-row></table:table></table:table-cell><table:covered-table-cell/>" \
    "</table:table-row></table:table><text:p>After</text:p>" ODT_CONTENT_TAIL

#define ODT_NOTES_COMMENTS ODT_CONTENT_HEAD \
    "<text:p>See<text:note text:id=\"n1\" text:note-class=\"footnote\"><text:note-citation>1" \
    "</text:note-citation><text:note-body><text:p>Foot note</text:p></text:note-body></text:note>" \
    " <office:annotation office:name=\"c1\"><dc:creator>Ana B</dc:creator>" \
    "<dc:date>2026-12-20T09:30:00.123</dc:date><text:p>Check this</text:p></office:annotation>" \
    "marked<office:annotation-end office:name=\"c1\"/> and <office:annotation><dc:creator>Ben" \
    "</dc:creator><text:p>Point</text:p></office:annotation>end<text:note" \
    " text:note-class=\"endnote\"><text:note-body><text:p>End note</text:p></text:note-body>" \
    "</text:note> <text:a xlink:href=\"http://example.com/?a=1&amp;b=2\">link</text:a></text:p>" \
    ODT_CONTENT_TAIL

#define ODT_DRAWINGS ODT_CONTENT_HEAD \
    "<text:p>Pic<draw:frame svg:width=\"2in\" svg:height=\"1in\"><draw:image" \
    " xlink:href=\"Pictures/a.png\"/></draw:frame></text:p>" \
    "<draw:frame svg:width=\"1cm\" svg:height=\"1cm\"><draw:object xlink:href=\"./Object 1\"/>" \
    "<draw:image xlink:href=\"./ObjectReplacements/Object 1\"/></draw:frame>" \
    "<text:p><draw:frame><draw:text-box><text:p>boxed</text:p></draw:text-box></draw:frame>" \
    "<draw:custom-shape/>Kept<text:hidden-text text:string-value=\"h\"/></text:p>" \
    "<text:table-of-content><text:table-of-content-source/><text:index-body>" \
    "<text:p>Contents 1</text:p></text:index-body></text:table-of-content>" \
    "<text:tracked-changes><text:changed-region/></text:tracked-changes>" ODT_CONTENT_TAIL

// clang-format on

static NSData *Bytes(const char *text) {
    return [NSData dataWithBytes:text length:strlen(text)];
}

static NSDictionary *Entry(NSString *name, NSData *data) {
    return [NSDictionary dictionaryWithObjectsAndKeys:name, @"name", data, @"data", nil];
}

static const uint8_t kPNG[] = {0x89, 'P', 'N', 'G', 13, 10, 26, 10, 0, 0, 0, 13, 'I', 'H',
                               'D',  'R', 0,   0,   0,  4,  0,  0, 0, 2, 8,  6,  0,   0, 0};

/// An .odt with this content.xml, and styles.xml when given.
static NSData *ODT(const char *content, const char *styles, NSString *manifest) {
    NSMutableArray *entries = [NSMutableArray array];
    [entries addObject:Entry(@"mimetype", Bytes("application/vnd.oasis.opendocument.text"))];
    [entries addObject:Entry(@"content.xml", Bytes(content))];
    if (styles)
        [entries addObject:Entry(@"styles.xml", Bytes(styles))];
    [entries addObject:Entry(@"Pictures/a.png", [NSData dataWithBytes:kPNG length:sizeof kPNG])];
    if (manifest)
        [entries addObject:Entry(@"META-INF/manifest.xml",
                                 [manifest dataUsingEncoding:NSUTF8StringEncoding])];
    return [RDZipBuilder zipWithEntries:entries comment:@""];
}

static NSData *Docx(const char *content, const char *styles, WEImportDocument **imported) {
    WEImportDocument *document = WEImportODT(ODT(content, styles, nil), NULL);
    if (imported)
        *imported = document;
    return document ? WEDocxFromImport(document) : nil;
}

static NSString *Part(NSData *docx, NSString *name) {
    RDZipArchive *archive = docx ? [RDZipArchive archiveWithData:docx error:NULL] : nil;
    NSData *data = [archive dataForEntry:name error:NULL];
    return data ? [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease]
                : nil;
}

static BOOL Has(NSString *xml, NSString *wanted) {
    return xml && [xml rangeOfString:wanted].location != NSNotFound;
}

static WEDocument *Opened(NSData *docx) {
    NSString *why = nil;
    WEDocument *d = docx ? [WEDocument documentWithData:docx message:&why] : nil;
    if (why)
        NSLog(@"%@", why);
    return d;
}

/// The body's paragraphs of a document.xml.
static NSArray *BodyParagraphs(NSString *xml) {
    NSMutableArray *found = [NSMutableArray array];
    WEElement *body = [[WEElement rootOfData:[xml dataUsingEncoding:NSUTF8StringEncoding]]
        child:@"w:body"];
    for (WEElement *child in body.children)
        if ([child.name isEqualToString:@"w:p"])
            [found addObject:child];
    return found;
}

static NSString *ListOf(WEElement *p) {
    return [[[p child:@"w:pPr"] child:@"w:numPr"] valueOf:@"w:numId"];
}

RDTest(odtTextLooksHeadingsHeaderAndFooterComeAcross) {
    WEImportDocument *imported = nil;
    NSData *docx = Docx(ODT_LOOKS, ODT_STYLES, &imported);
    WEDocument *d = Opened(docx);
    RDAssertTrue(d != nil && d.readOnlyMessage == nil);
    if (!d)
        return;
    RDAssertEqualObjects(@"Title", [[d.paragraphs objectAtIndex:0] text]);
    RDAssertTrue([[[d.paragraphs objectAtIndex:1] text] hasPrefix:@"Plain red  bold"]);
    NSString *xml = Part(docx, @"word/document.xml");
    RDAssertTrue(Has(xml, @"<w:pStyle w:val=\"Heading2\"/>"));
    RDAssertTrue(Has(xml, @"<w:pageBreakBefore/>"));
    RDAssertTrue(Has(xml, @"<w:ind w:left=\"1440\" w:hanging=\"360\"/>"));
    RDAssertTrue(Has(xml, @"<w:jc w:val=\"both\"/>"));
    RDAssertTrue(Has(xml, @"<w:rFonts w:ascii=\"Liberation Serif\""));
    RDAssertTrue(Has(xml, @"<w:i/><w:color w:val=\"FF0000\"/><w:sz w:val=\"24\"/><w:szCs "
                          @"w:val=\"24\"/><w:highlight w:val=\"yellow\"/><w:u w:val=\"single\"/>"
                          @"<w:vertAlign w:val=\"superscript\"/>"));
    RDAssertTrue(Has(xml, @"<w:b/><w:strike/>"));
    RDAssertTrue(Has(xml, @"<w:sz w:val=\"28\"/>"));
    RDAssertTrue(Has(Part(docx, @"word/header1.xml"), @"Top 1"));
    RDAssertTrue(Has(Part(docx, @"word/header1.xml"), @"<w:jc w:val=\"center\"/>"));
    RDAssertTrue(Has(Part(docx, @"word/footer1.xml"), @"Bottom"));
    RDAssertEqualInt(1, [imported.report countSimplified:@"field, as its text"]);
    RDAssertEqualInt(1, [imported.report countLost:@"first-page or left/right header or footer"]);
}

RDTest(odtListsBecomeListsThatRestartAndContinue) {
    NSData *docx = Docx(ODT_LISTS, ODT_STYLES, NULL);
    RDAssertTrue(Opened(docx) != nil);
    NSArray *p = BodyParagraphs(Part(docx, @"word/document.xml"));
    RDAssertEqualInt(8, p.count); // One Sub Two More Between Again Next Dot
    if (p.count < 8)
        return;
    NSString *one = ListOf([p objectAtIndex:0]);
    RDAssertTrue(one != nil);
    RDAssertEqualObjects(@"1", [[[[p objectAtIndex:1] child:@"w:pPr"] child:@"w:numPr"]
                                   valueOf:@"w:ilvl"]);
    RDAssertEqualObjects(one, ListOf([p objectAtIndex:2]));     // Two: the same list
    RDAssertTrue(ListOf([p objectAtIndex:3]) == nil);            // More: no number
    RDAssertTrue(ListOf([p objectAtIndex:4]) == nil);            // Between
    NSString *again = ListOf([p objectAtIndex:5]);
    RDAssertTrue(again != nil && ![again isEqualToString:one]);  // counts from 1 again
    RDAssertEqualObjects(again, ListOf([p objectAtIndex:6]));   // Next continues it
    NSString *dot = ListOf([p objectAtIndex:7]);
    RDAssertTrue(dot != nil && ![dot isEqualToString:one] && ![dot isEqualToString:again]);
    RDAssertTrue(Has(Part(docx, @"word/numbering.xml"), @"<w:startOverride w:val=\"1\"/>"));
}

RDTest(odtTablesKeepCellsWidthsAndSayWhatWasMerged) {
    WEImportDocument *imported = nil;
    NSData *docx = Docx(ODT_TABLE, ODT_STYLES, &imported);
    RDAssertTrue(Opened(docx) != nil);
    NSString *xml = Part(docx, @"word/document.xml");
    NSData *main = [xml dataUsingEncoding:NSUTF8StringEncoding];
    WEElement *table = [[[WEElement rootOfData:main] child:@"w:body"] child:@"w:tbl"];
    RDAssertTrue(table != nil);
    if (!table)
        return;
    NSArray *rows = WETableRows([main subdataWithRange:table.range]);
    RDAssertEqualInt(2, rows.count);
    RDAssertEqualObjects(@"A", [[rows objectAtIndex:0] objectAtIndex:0]);
    RDAssertEqualObjects(@"B", [[rows objectAtIndex:0] objectAtIndex:1]);
    RDAssertTrue([[[rows objectAtIndex:1] objectAtIndex:0] hasPrefix:@"C"]);
    RDAssertEqualObjects(@"", [[rows objectAtIndex:1] objectAtIndex:1]);
    RDAssertTrue(Has(xml, @"<w:gridCol w:w=\"1440\"/><w:gridCol w:w=\"1440\"/>"));
    RDAssertTrue(Has(xml, @"In"));
    RDAssertEqualInt(1, [imported.report countSimplified:@"table with merged cells"]);
    RDAssertEqualInt(1, [imported.report countSimplified:@"table inside a table, as text"]);
}

RDTest(odtNotesCommentsAndLinksComeAcross) {
    NSData *docx = Docx(ODT_NOTES_COMMENTS, ODT_STYLES, NULL);
    WEDocument *d = Opened(docx);
    RDAssertTrue(d != nil && d.readOnlyMessage == nil);
    if (!d)
        return;
    WENotes *foot = [WENotes notesWithData:[Part(docx, @"word/footnotes.xml")
                                               dataUsingEncoding:NSUTF8StringEncoding]
                                      kind:WENoteFootnote];
    WENotes *end = [WENotes notesWithData:[Part(docx, @"word/endnotes.xml")
                                              dataUsingEncoding:NSUTF8StringEncoding]
                                     kind:WENoteEndnote];
    RDAssertTrue([[[foot noteWithIdentifier:@"1"] text] hasSuffix:@"Foot note"]);
    RDAssertTrue([[[end noteWithIdentifier:@"1"] text] hasSuffix:@"End note"]);
    WEComments *comments = [WEComments commentsWithData:[Part(docx, @"word/comments.xml")
                                                            dataUsingEncoding:NSUTF8StringEncoding]];
    RDAssertEqualInt(2, comments.comments.count);
    WEComment *first = [comments commentWithIdentifier:@"0"];
    RDAssertEqualObjects(@"Ana B", first.author);
    RDAssertEqualObjects(@"AB", first.initials);
    RDAssertEqualObjects(@"2026-12-20T09:30:00Z", first.date);
    RDAssertTrue([first.text hasSuffix:@"Check this"]);
    RDAssertEqualObjects(@"Ben", [comments commentWithIdentifier:@"1"].author);
    NSString *xml = Part(docx, @"word/document.xml");
    NSUInteger marked = [xml rangeOfString:@">marked<"].location;
    RDAssertTrue([xml rangeOfString:@"<w:commentRangeStart w:id=\"0\"/>"].location < marked);
    RDAssertTrue([xml rangeOfString:@"<w:commentRangeEnd w:id=\"0\"/>"].location > marked);
    RDAssertTrue(Has(xml, @"<w:commentRangeStart w:id=\"1\"/><w:commentRangeEnd w:id=\"1\"/>"));
    RDAssertTrue(Has(xml, @"<w:commentReference w:id=\"0\"/>"));
    WEParagraph *p = [d.paragraphs objectAtIndex:0];
    // Through KVC: `link` is also a WEImportRun property, of another type.
    NSData *link = [[p.runs lastObject] valueForKey:@"link"];
    RDAssertEqualObjects(@"http://example.com/?a=1&b=2", [d addressOfLink:link]);
}

RDTest(odtPicturesComeAcrossAndTheRestIsCounted) {
    WEImportDocument *imported = nil;
    NSData *docx = Docx(ODT_DRAWINGS, NULL, &imported);
    WEDocument *d = Opened(docx);
    RDAssertTrue(d != nil && d.readOnlyMessage == nil);
    if (!d)
        return;
    WEParagraph *first = [d.paragraphs objectAtIndex:0];
    RDAssertEqualInt(1, first.atoms.count);
    WEAtom *picture = [WEAtom atomWithData:[[first.atoms lastObject] bytes]];
    RDAssertEqualInt(WEAtomImage, picture.kind);
    RDAssertEqualInt(144 * 12700, picture.width); // 2in
    RDAssertEqualInt(sizeof kPNG, [[d dataForRelationship:picture.relationship] length]);
    RDAssertTrue(Has(Part(docx, @"word/document.xml"), @"Kept"));
    RDAssertTrue(Has(Part(docx, @"word/document.xml"), @"Contents 1"));
    RDAssertEqualObjects(@"Not brought over: 1 embedded object, 1 text box, 1 shape, 1 paragraph "
                         @"with hidden text. Simplified: 1 table of contents or index, as text, 1 "
                         @"paragraph with tracked changes, now accepted.",
                         [imported.report message]);
}

RDTest(odtThatCannotBeConvertedIsRefusedWithAReason) {
    NSString *why = nil;
    RDAssertTrue(WEImportODT(Bytes("{\\rtf1 not a zip}"), &why) == nil);
    RDAssertEqualObjects(@"This is not an .odt document, or it is damaged.", why);
    NSString *locked = @"<manifest:manifest><manifest:file-entry><manifest:encryption-data/>"
                       @"</manifest:file-entry></manifest:manifest>";
    RDAssertTrue(WEImportODT(ODT(ODT_LOOKS, NULL, locked), &why) == nil);
    RDAssertTrue([why hasPrefix:@"This document has a password."]);
    RDAssertTrue(WEImportODT(ODT("<a>", NULL, nil), &why) == nil);
    RDAssertEqualObjects(@"This document is damaged: its text cannot be read.", why);
    RDAssertTrue(WEImportODT(ODT("<office:document-content/>", NULL, nil), &why) == nil);
    RDAssertEqualObjects(@"This is not a text document.", why);
    RDAssertEqualObjects(@"2026-12-20T09:30:00Z", WEODTCommentDate(@"2026-12-20T09:30:00.5"));
    RDAssertTrue(WEODTCommentDate(@"yesterday") == nil);
    RDAssertEqualObjects(@"AMB", WEODTInitials(@"Ana Maria Bell Cole"));
    RDAssertEqualInt(1440, WEODTTwips("2.54cm"));
}
