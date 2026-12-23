#import "RDTest.h"
#import "RDZipArchive.h"
#import "WEDocument.h"
#import "WEDocxWriter.h"
#import "WEElement.h"
#import "WEImport.h"
#import "WENotes.h"
#import "WERTFReader.h"
#import "WERTFScan.h"

#include <string.h>

// The RTF fixtures read better laid out by hand.
// clang-format off

#define RTF_LOOKS \
    "{\\rtf1\\ansi\\deff0{\\fonttbl{\\f0\\fswiss Arial;}}" \
    "{\\colortbl;\\red255\\green0\\blue0;\\red255\\green255\\blue0;}" \
    "\\pard\\qc{\\b Bold} \\cf1 red\\par" \
    "\\pard\\qj{\\i\\highlight2 marked} & <kept>\\par}"

#define RTF_HEADINGS \
    "{\\rtf1{\\stylesheet{\\s0 Normal;}{\\s1\\b heading 1;}}" \
    "\\pard\\s1 Title\\par\\pard\\outlinelevel4 Deep\\par\\pard Plain\\par}"

#define RTF_NOTES \
    "{\\rtf1 Text{\\super\\chftn}{\\footnote\\pard\\plain{\\super\\chftn} Foot note\\par}" \
    " more{\\footnote\\ftnalt\\pard End note}\\par}"

#define RTF_TABLE \
    "{\\rtf1\\trowd\\cellx2000\\cellx4000\\pard\\intbl A\\cell B\\cell\\row" \
    "\\trowd\\clmgf\\cellx2000\\clmrg\\cellx4000\\pard\\intbl C\\cell\\cell\\row" \
    "\\pard After\\par}"

#define RTF_PICTURE_LINK_LIST \
    "{\\rtf1{\\fonttbl{\\f1\\fcharset2 Symbol;}}" \
    "See {\\field{\\*\\fldinst{HYPERLINK \"http://example.com/?a=1&b=2\"}}{\\fldrslt the site}}\\par" \
    "{\\*\\shppict{\\pict\\pngblip\\picwgoal1440\\pichgoal720 " \
    "89504E470D0A1A0A0000000D4948445200000004000000020806000000}}" \
    "{\\nonshppict{\\pict\\wmetafile8 0102}}\\par" \
    "\\pard\\li720\\fi-360{\\listtext\\f1 \\'b7\\tab}Item\\par}"

#define RTF_HEADER_FOOTER \
    "{\\rtf1{\\header\\pard Top\\par}{\\footer\\pard Bottom{\\pict\\pngblip 89504E47}\\par}Body\\par}"

#define RTF_LOSSES \
    "{\\rtf1 Kept{\\shp{\\*\\shpinst x}}{\\object y}{\\*\\annotation z}{\\shp{\\*\\shpinst w}}\\par}"

#define RTF_ENCODINGS \
    "{\\rtf1\\ansi\\ansicpg1251{\\fonttbl{\\f0\\fcharset204 Arial;}}\\f0 \\'c0\\'e1 " \
    "\\uc1\\u8364?\\'e9\\par}"

// clang-format on

static NSData *Bytes(const char *text) {
    return [NSData dataWithBytes:text length:strlen(text)];
}

/// The .docx made from `rtf`, and what was read.
static NSData *Docx(const char *rtf, WEImportDocument **imported) {
    WEImportDocument *document = WEImportRTF(Bytes(rtf), NULL);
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

RDTest(importRTFTextAndLooksOpenForEditing) {
    NSData *docx = Docx(RTF_LOOKS, NULL);
    WEDocument *d = Opened(docx);
    RDAssertTrue(d != nil && d.readOnlyMessage == nil);
    if (!d)
        return;
    RDAssertEqualObjects(@"Bold red", [[d.paragraphs objectAtIndex:0] text]);
    RDAssertEqualObjects(@"marked & <kept>", [[d.paragraphs objectAtIndex:1] text]);
    NSString *xml = Part(docx, @"word/document.xml");
    RDAssertTrue(Has(xml, @"<w:jc w:val=\"center\"/>"));
    RDAssertTrue(Has(xml, @"<w:jc w:val=\"both\"/>"));
    RDAssertTrue(Has(xml, @"<w:b/>"));
    RDAssertTrue(Has(xml, @"<w:color w:val=\"FF0000\"/>"));
    RDAssertTrue(Has(xml, @"<w:highlight w:val=\"yellow\"/>"));
    RDAssertTrue(Has(xml, @"<w:rFonts w:ascii=\"Arial\""));
    RDAssertTrue(Has(xml, @"<w:sz w:val=\"24\"/>"));
}

RDTest(importRTFHeadingsUseHeadingStyles) {
    NSData *docx = Docx(RTF_HEADINGS, NULL);
    NSString *xml = Part(docx, @"word/document.xml");
    RDAssertTrue(Has(xml, @"<w:pStyle w:val=\"Heading1\"/>"));
    RDAssertTrue(Has(xml, @"<w:pStyle w:val=\"Heading5\"/>"));
    RDAssertTrue(Has(Part(docx, @"word/styles.xml"), @"w:styleId=\"Heading5\""));
    WEDocument *d = Opened(docx);
    RDAssertTrue(d != nil);
    RDAssertEqualObjects(@"heading 5", [d.styles nameOfStyle:@"Heading5"]);
}

RDTest(importRTFNotesBecomeFootnotesAndEndnotes) {
    NSData *docx = Docx(RTF_NOTES, NULL);
    WEDocument *d = Opened(docx);
    RDAssertTrue(d != nil && d.readOnlyMessage == nil);
    WENotes *foot = [WENotes notesWithData:[Part(docx, @"word/footnotes.xml")
                                               dataUsingEncoding:NSUTF8StringEncoding]
                                      kind:WENoteFootnote];
    WENotes *end = [WENotes notesWithData:[Part(docx, @"word/endnotes.xml")
                                              dataUsingEncoding:NSUTF8StringEncoding]
                                     kind:WENoteEndnote];
    RDAssertTrue(foot != nil && end != nil);
    RDAssertTrue([[[foot noteWithIdentifier:@"1"] text] hasSuffix:@"Foot note"]);
    RDAssertTrue([[[end noteWithIdentifier:@"1"] text] hasSuffix:@"End note"]);
    NSString *xml = Part(docx, @"word/document.xml");
    RDAssertTrue(Has(xml, @"footnoteReference"));
    RDAssertTrue(Has(xml, @"endnoteReference"));
}

RDTest(importRTFTablesKeepTheirCells) {
    WEImportDocument *imported = nil;
    NSData *docx = Docx(RTF_TABLE, &imported);
    RDAssertTrue(Opened(docx) != nil);
    NSData *main = [Part(docx, @"word/document.xml") dataUsingEncoding:NSUTF8StringEncoding];
    WEElement *body = [[WEElement rootOfData:main] child:@"w:body"];
    WEElement *table = [body child:@"w:tbl"];
    RDAssertTrue(table != nil);
    if (!table)
        return;
    NSArray *rows = WETableRows([main subdataWithRange:table.range]);
    RDAssertEqualInt(2, rows.count);
    RDAssertEqualObjects(@"A", [[rows objectAtIndex:0] objectAtIndex:0]);
    RDAssertEqualObjects(@"B", [[rows objectAtIndex:0] objectAtIndex:1]);
    RDAssertEqualObjects(@"C", [[rows objectAtIndex:1] objectAtIndex:0]);
    RDAssertTrue(Has(Part(docx, @"word/document.xml"), @"<w:gridCol w:w=\"2000\"/>"));
    RDAssertEqualInt(1, [imported.report countSimplified:@"table with merged cells"]);
    RDAssertTrue(Has(Part(docx, @"word/document.xml"), @"After"));
}

RDTest(importRTFPicturesLinksAndListsComeAcross) {
    WEImportDocument *imported = nil;
    NSData *docx = Docx(RTF_PICTURE_LINK_LIST, &imported);
    WEDocument *d = Opened(docx);
    RDAssertTrue(d != nil && d.readOnlyMessage == nil);
    if (!d)
        return;
    WEParagraph *first = [d.paragraphs objectAtIndex:0];
    RDAssertEqualObjects(@"See the site", first.text);
    // Through KVC: `link` is also a WEImportRun property, of another type.
    NSData *link = [[first.runs lastObject] valueForKey:@"link"];
    RDAssertEqualObjects(@"http://example.com/?a=1&b=2", [d addressOfLink:link]);
    WEParagraph *second = [d.paragraphs objectAtIndex:1];
    RDAssertEqualInt(1, second.atoms.count);
    WEAtom *picture = [WEAtom atomWithData:[[second.atoms lastObject] bytes]];
    RDAssertEqualInt(WEAtomImage, picture.kind);
    RDAssertEqualInt(72 * 12700, picture.width); // \picwgoal1440 is an inch
    RDAssertEqualInt(29, [[d dataForRelationship:picture.relationship] length]);
    RDAssertTrue([[[d.paragraphs objectAtIndex:2] text] hasSuffix:@"Item"]);
    RDAssertEqualInt(0x2022, [[[d.paragraphs objectAtIndex:2] text] characterAtIndex:0]);
    RDAssertEqualInt(1, [imported.report countSimplified:@"list item, numbered as text"]);
    RDAssertEqualInt(0, [imported.report countLost:@"picture in another format"]);
    RDAssertTrue(Has(Part(docx, @"word/document.xml"), @"<w:ind w:left=\"720\" w:hanging=\"360\"/>"));
}

RDTest(importRTFHeaderAndFooterAreWritten) {
    WEImportDocument *imported = nil;
    NSData *docx = Docx(RTF_HEADER_FOOTER, &imported);
    RDAssertTrue(Opened(docx) != nil);
    RDAssertTrue(Has(Part(docx, @"word/header1.xml"), @"Top"));
    RDAssertTrue(Has(Part(docx, @"word/footer1.xml"), @"Bottom"));
    NSString *xml = Part(docx, @"word/document.xml");
    RDAssertTrue(Has(xml, @"<w:sectPr><w:headerReference w:type=\"default\" r:id=\"rIdWEHeader1\"/>"));
    RDAssertTrue(Has(xml, @"<w:footerReference w:type=\"default\" r:id=\"rIdWEFooter1\"/>"));
    RDAssertTrue(Has(Part(docx, @"word/_rels/document.xml.rels"), @"Target=\"header1.xml\""));
    RDAssertTrue(Has(Part(docx, @"[Content_Types].xml"), @"/word/footer1.xml"));
    RDAssertTrue(!Has(xml, @"Top"));
    RDAssertEqualInt(1, [imported.report countLost:@"picture in a header or footer"]);
}

RDTest(importRTFCountsWhatIsLeftOutForTheWarning) {
    WEImportDocument *imported = nil;
    NSData *docx = Docx(RTF_LOSSES, &imported);
    RDAssertTrue(Opened(docx) != nil);
    RDAssertEqualObjects(@"Not brought over: 2 shapes or text boxes, 1 embedded object, 1 comment.",
                         [imported.report message]);
}

RDTest(importRTFReadsCodePagesAndUnicode) {
    WEDocument *d = Opened(Docx(RTF_ENCODINGS, NULL));
    RDAssertTrue(d != nil);
    if (!d)
        return;
    NSString *wanted = [NSString stringWithFormat:@"%C%C %C%C", (unichar)0x0410, (unichar)0x0431,
                                                  (unichar)0x20AC, (unichar)0x0439];
    RDAssertEqualObjects(wanted, [[d.paragraphs objectAtIndex:0] text]);
    RDAssertEqualInt(0x20AC, WERTFCodePageCharacter(1252, 0x80));
    RDAssertEqualInt(0x0410, WERTFCodePageCharacter(1251, 0xC0));
    RDAssertEqualInt(0, WERTFCodePageCharacter(932, 0x82));
}

RDTest(importRTFRefusesWhatIsNotRTF) {
    NSString *why = nil;
    RDAssertTrue(WEImportRTF(Bytes("PK\3\4 not rtf"), &why) == nil);
    RDAssertEqualObjects(@"This is not an RTF file.", why);
    RDAssertTrue(WELooksLikeRTF(Bytes("\r\n {\\rtf1 x}")));
    WEDocument *empty = Opened(Docx("{\\rtf1}", NULL));
    RDAssertTrue(empty != nil && empty.readOnlyMessage == nil);
}

RDTest(importReportSaysWhatWasLostAndSimplified) {
    WEImportReport *report = [[[WEImportReport alloc] init] autorelease];
    RDAssertTrue([report isEmpty]);
    RDAssertEqualObjects(@"", [report message]);
    [report lost:@"chart" many:@"charts"];
    [report simplified:@"table with merged cells" many:@"tables with merged cells"];
    [report lost:@"text box" many:@"text boxes"];
    [report lost:@"text box" many:@"text boxes"];
    RDAssertEqualObjects(@"Not brought over: 1 chart, 2 text boxes. Simplified: 1 table with "
                         @"merged cells.",
                         [report message]);
    RDAssertEqualObjects(@"yellow", WEDocxHighlightName(@"FFFF00"));
    RDAssertEqualObjects(@"red", WEDocxHighlightName(@"F00505"));
}
