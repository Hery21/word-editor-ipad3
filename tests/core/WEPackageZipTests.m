#import "RDTest.h"
#import "RDZipBuilder.h"
#import "WEPackageZip.h"

#include <string.h>

// The zip side of the package check. The check itself is tested in WEPackageCheckTests.m.

static NSData *Bytes(const char *text) {
    return [NSData dataWithBytes:text length:strlen(text)];
}

static NSDictionary *Entry(NSString *name, const char *content) {
    return @{@"name" : name, @"data" : Bytes(content)};
}

#define WNS "\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\""
#define PKG "http://schemas.openxmlformats.org/package/2006/"
#define RELS "http://schemas.openxmlformats.org/officeDocument/2006/relationships/"

static const char *Types =
    "<Types xmlns=\"" PKG "content-types\"><Override PartName=\"/word/document.xml\" "
    "ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"
    "\"/></Types>";
static const char *Rels = "<Relationships xmlns=\"" PKG "relationships\"><Relationship Id=\"rId1\" "
                          "Type=\"" RELS "officeDocument\" Target=\"word/document.xml\"/>"
                          "</Relationships>";
static const char *Document = "<w:document xmlns:w=" WNS "><w:body><w:p/><w:p/><w:sectPr/></w:body>"
                              "</w:document>";

static NSData *Docx(NSString *documentName, BOOL deflate) {
    NSMutableDictionary *document =
        [NSMutableDictionary dictionaryWithDictionary:Entry(documentName, Document)];
    [document setObject:[NSNumber numberWithBool:deflate] forKey:@"deflate"];
    return [RDZipBuilder zipWithEntries:@[
        Entry(@"[Content_Types].xml", Types), Entry(@"_rels/.rels", Rels), document
    ]
                                comment:nil];
}

RDTest(packageZipAcceptsADocxAndGivesBackTheArchive) {
    WEPackageResult result;
    RDZipArchive *archive = WEPackageCheckData(Docx(@"word/document.xml", YES), &result);
    RDAssertEqualInt(WEPackageRefusalNone, result.refusal);
    RDAssertTrue(archive != nil);
    RDAssertTrue(strcmp(result.mainPart, "word/document.xml") == 0);
    RDAssertEqualInt(3, result.blocks.count);
    NSData *main = [archive dataForEntry:@"word/document.xml" error:NULL];
    RDAssertEqualInt(strlen(Document), main.length);
    WEPackageResultFree(&result);
}

RDTest(packageZipFindsPartsWhoseNamesDifferInCase) {
    WEPackageResult result;
    RDAssertTrue(WEPackageCheckData(Docx(@"Word/Document.XML", NO), &result) != nil);
    RDAssertEqualInt(WEPackageRefusalNone, result.refusal);
    WEPackageResultFree(&result);
}

RDTest(packageZipTellsOldWordFromSomethingElse) {
    const uint8_t ole[] = {0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1, 0, 0, 0, 0};
    WEPackageResult result;
    RDAssertTrue(WEPackageCheckData([NSData dataWithBytes:ole length:sizeof ole], &result) == nil);
    RDAssertEqualInt(WEPackageRefusalOldOrEncrypted, result.refusal);
    WEPackageResultFree(&result);
    RDAssertTrue(WEPackageCheckData(Bytes("plain text, not a document"), &result) == nil);
    RDAssertEqualInt(WEPackageRefusalNotAZip, result.refusal);
    WEPackageResultFree(&result);
    RDAssertTrue(WEPackageCheckData([NSData data], &result) == nil);
    RDAssertEqualInt(WEPackageRefusalNotAZip, result.refusal);
    WEPackageResultFree(&result);
}

RDTest(packageZipRefusesAPartThatFailsItsChecksum) {
    NSMutableData *zip = [NSMutableData dataWithData:Docx(@"word/document.xml", NO)];
    // Stored, so the document's bytes are in the zip as they are: change one inside them.
    uint8_t *bytes = zip.mutableBytes;
    NSUInteger at = 0;
    while (at + 11 <= zip.length && memcmp(bytes + at, "<w:sectPr/>", 11) != 0)
        at++;
    RDAssertTrue(at + 11 <= zip.length);
    bytes[at + 1] = 'x';
    WEPackageResult result;
    RDAssertTrue(WEPackageCheckData(zip, &result) == nil);
    RDAssertEqualInt(WEPackageRefusalDamaged, result.refusal);
    RDAssertTrue(strcmp(result.damagedPart, "word/document.xml") == 0);
    RDAssertTrue(result.blocks.blocks == NULL);
    WEPackageResultFree(&result);
}

RDTest(packageZipCallsAZipItCannotOpenDamagedNotForeign) {
    NSMutableData *cut = [NSMutableData dataWithData:Docx(@"word/document.xml", YES)];
    // The end record (the last 22 bytes, no comment) now says the central directory starts far past
    // the end of the file: the zip reader reports it truncated.
    ((uint8_t *)cut.mutableBytes)[cut.length - 22 + 19] = 0x7F;
    WEPackageResult result;
    RDAssertTrue(WEPackageCheckData(cut, &result) == nil);
    RDAssertEqualInt(WEPackageRefusalDamaged, result.refusal);
    WEPackageResultFree(&result);
}

RDTest(packageZipRefusesAPartItCannotRead) {
    NSMutableDictionary *document =
        [NSMutableDictionary dictionaryWithDictionary:Entry(@"word/document.xml", Document)];
    [document setObject:[NSNumber numberWithInt:1] forKey:@"flags"]; // encrypted entry
    NSData *zip = [RDZipBuilder zipWithEntries:@[
        Entry(@"[Content_Types].xml", Types), Entry(@"_rels/.rels", Rels), document
    ]
                                       comment:nil];
    WEPackageResult result;
    RDAssertTrue(WEPackageCheckData(zip, &result) == nil);
    RDAssertEqualInt(WEPackageRefusalDamaged, result.refusal);
    RDAssertTrue(strcmp(result.damagedPart, "word/document.xml") == 0);
    WEPackageResultFree(&result);
}
