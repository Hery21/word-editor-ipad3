#import "RDTest.h"
#import "RDZipBuilder.h"
#import "WEDocument.h"
#import "WEDocumentStore.h"

#include <string.h>
#include <unistd.h>

// The XML fixtures read better laid out by hand.
// clang-format off

#define PKG "http://schemas.openxmlformats.org/package/2006/"
#define OFFICE "http://schemas.openxmlformats.org/officeDocument/2006/relationships/"
#define REL(id, type, target) "<Relationship Id=\"" id "\" Type=\"" OFFICE type "\" Target=\"" target "\"/>"

static NSData *Bytes(const char *text) {
    return [NSData dataWithBytes:text length:strlen(text)];
}

static NSData *Docx(void) {
    static const char *types =
        "<Types xmlns=\"" PKG "content-types\"><Override PartName=\"/word/document.xml\" "
        "ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml."
        "document.main+xml\"/></Types>";
    static const char *rels =
        "<Relationships xmlns=\"" PKG "relationships\">" REL("rId1", "officeDocument", "word/document.xml")
        "</Relationships>";
    static const char *document =
        "<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">"
        "<w:body><w:p><w:r><w:t>hi</w:t></w:r></w:p><w:sectPr/></w:body></w:document>";
    static const char *links =
        "<Relationships xmlns=\"" PKG "relationships\">" REL("rId2", "styles", "look.xml")
        REL("rId3", "image", "media/a%20b.png")
        "<Relationship Id=\"rId4\" Type=\"" OFFICE "hyperlink\" Target=\"http://example.com/?a=1&amp;b=2\" "
        "TargetMode=\"External\"/></Relationships>";
    static const char *styles =
        "<w:styles xmlns:w=\"urn:w\"><w:docDefaults><w:rPrDefault><w:rPr><w:sz w:val=\"30\"/></w:rPr>"
        "</w:rPrDefault></w:docDefaults></w:styles>";
    const char *names[] = {"[Content_Types].xml", "_rels/.rels", "word/document.xml",
                           "word/_rels/document.xml.rels", "word/look.xml", "word/media/a b.png"};
    const char *contents[] = {types, rels, document, links, styles, "PNG"};
    NSMutableArray *entries = [NSMutableArray array];
    for (int i = 0; i < 6; i++)
        [entries addObject:@{@"name" : [NSString stringWithUTF8String:names[i]],
                             @"data" : Bytes(contents[i])}];
    return [RDZipBuilder zipWithEntries:entries comment:nil];
}

RDTest(documentOpensWithItsPartsFoundThroughRelationships) {
    NSString *why = nil;
    WEDocument *d = [WEDocument documentWithData:Docx() message:&why];
    RDAssertTrue(d != nil && why == nil);
    RDAssertEqualInt(2, d.paragraphs.count);
    RDAssertTrue(d.readOnlyMessage == nil);
    RDAssertEqualInt(30, [d.styles lookForRun:nil paragraph:nil].halfPoints);
    RDAssertEqualObjects(Bytes("PNG"), [d dataForRelationship:@"rId3"]);
    RDAssertTrue([d dataForRelationship:@"rId9"] == nil);
    RDAssertEqualObjects(@"http://example.com/?a=1&b=2",
                         [d addressOfLink:Bytes("<w:hyperlink r:id=\"rId4\">")]);
    RDAssertTrue([d addressOfLink:Bytes("<w:hyperlink w:anchor=\"x\">")] == nil);
}

RDTest(documentSaysWhyAFileIsRefused) {
    NSString *why = nil;
    RDAssertTrue([WEDocument documentWithData:Bytes("not a zip") message:&why] == nil);
    RDAssertTrue(why.length > 0);
}

static WEAtom *Atom(const char *xml) {
    return [WEAtom atomWithData:Bytes(xml)];
}

RDTest(atomsSayWhatTheyAre) {
    WEAtom *image = Atom("<w:drawing><wp:inline><wp:extent cx=\"127000\" cy=\"254000\"/>"
                         "<a:graphic><pic:blipFill><a:blip r:embed=\"rId7\"/></pic:blipFill>"
                         "</a:graphic></wp:inline></w:drawing>");
    RDAssertEqualInt(WEAtomImage, image.kind);
    RDAssertEqualObjects(@"rId7", image.relationship);
    RDAssertEqualInt(127000, image.width);
    RDAssertEqualInt(254000, image.height);
    WEAtom *old = Atom("<w:pict><v:shape><v:imagedata r:id=\"rId8\"/></v:shape></w:pict>");
    RDAssertEqualObjects(@"rId8", old.relationship);
    // A text box says the same thing twice, for new and old readers: once is enough.
    WEAtom *box = Atom("<mc:AlternateContent><mc:Choice><w:drawing><wps:txbx><w:txbxContent><w:p>"
                       "<w:r><w:t xml:space=\"preserve\">in a </w:t></w:r><w:r><w:t>box</w:t></w:r>"
                       "</w:p><w:p><w:r><w:t>two</w:t></w:r></w:p></w:txbxContent></wps:txbx>"
                       "</w:drawing></mc:Choice><mc:Fallback><w:pict><w:t>in a box</w:t></w:pict>"
                       "</mc:Fallback></mc:AlternateContent>");
    RDAssertEqualInt(WEAtomText, box.kind);
    RDAssertEqualObjects(@"in a box\ntwo", box.text);
    WEAtom *field = Atom("<w:fldSimple w:instr=\"PAGE\"><w:r><w:t>3</w:t></w:r></w:fldSimple>");
    RDAssertEqualInt(WEAtomText, field.kind);
    RDAssertEqualObjects(@"3", field.text);
    RDAssertEqualInt(WEAtomPageBreak, Atom("<w:br w:type=\"page\"/>").kind);
    RDAssertEqualInt(WEAtomNote, Atom("<w:footnoteReference w:id=\"1\"/>").kind);
    RDAssertEqualInt(WEAtomOther, Atom("<w:drawing><wps:wsp/></w:drawing>").kind);
    RDAssertEqualInt(WEAtomOther, Atom("<broken").kind);
}

RDTest(tableRowsGiveTheTextOfEachCell) {
    NSArray *rows = WETableRows(Bytes(
        "<w:tbl><w:tblPr/><w:tr><w:tc><w:p><w:r><w:t>a</w:t></w:r></w:p><w:p><w:r><w:t>b</w:t>"
        "</w:r></w:p></w:tc><w:tc><w:p/></w:tc></w:tr><w:tr><w:tc><w:p><w:r><w:t>c</w:t><w:tab/>"
        "<w:t>d</w:t></w:r></w:p></w:tc></w:tr></w:tbl>"));
    NSArray *expected = @[ @[ @"a\nb", @"" ], @[ @"c\td" ] ];
    RDAssertEqualObjects(expected, rows);
}

static NSString *Folder(void) {
    static int counter = 0;
    NSString *path = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"we-store-%d-%d", getpid(),
                                                                  counter++]];
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    [[NSFileManager defaultManager] createDirectoryAtPath:path withIntermediateDirectories:YES
                                               attributes:nil error:NULL];
    return path;
}

RDTest(storeImportsListsRenamesAndRemoves) {
    NSString *inbox = Folder(), *root = Folder();
    [Docx() writeToFile:[inbox stringByAppendingPathComponent:@"My story.docx"] atomically:NO];
    [Bytes("junk") writeToFile:[inbox stringByAppendingPathComponent:@"bad.docx"] atomically:NO];
    [Bytes("note") writeToFile:[inbox stringByAppendingPathComponent:@"notes.txt"] atomically:NO];
    WEDocumentStore *store = [WEDocumentStore storeAtPath:root];
    RDAssertEqualInt(0, [store documents].count);
    NSArray *refused = [store importFolder:inbox];
    RDAssertEqualInt(1, refused.count);
    RDAssertTrue([[refused lastObject] hasPrefix:@"bad.docx: "]);
    NSArray *left = [[[NSFileManager defaultManager] contentsOfDirectoryAtPath:inbox error:NULL]
        sortedArrayUsingSelector:@selector(compare:)];
    NSArray *expected = @[ @"bad.docx.refused", @"notes.txt" ];
    RDAssertEqualObjects(expected, left);

    RDAssertEqualInt(1, [store documents].count);
    WEStoredDocument *d = [[store documents] lastObject];
    RDAssertEqualObjects(@"My story", d.title);
    RDAssertEqualInt(0, d.position);
    NSString *path = [store pathOfDocument:d.identifier];
    RDAssertEqualObjects(Docx(), [NSData dataWithContentsOfFile:path]);
    RDAssertEqualObjects(Docx(), [NSData dataWithContentsOfFile:[[path
        stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"original.docx"]]);

    [store renameDocument:d.identifier to:@"Draft"];
    [store setPosition:42 ofDocument:d.identifier];
    d = [[[WEDocumentStore storeAtPath:root] documents] lastObject]; // read back from disk
    RDAssertEqualObjects(@"Draft", d.title);
    RDAssertEqualInt(42, d.position);
    [store removeDocument:d.identifier];
    RDAssertEqualInt(0, [store documents].count);
    RDAssertTrue(![[NSFileManager defaultManager] fileExistsAtPath:path]);
}
