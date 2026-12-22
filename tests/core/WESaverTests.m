#import "RDTest.h"
#import "RDZipBuilder.h"
#import "WEPackageZip.h"
#import "WESaver.h"

#include <string.h>
#include <unistd.h>

#define PKG "http://schemas.openxmlformats.org/package/2006/"
#define HEAD                                                                                       \
    "<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">"        \
    "<w:body>"
#define TAIL "<w:sectPr/></w:body></w:document>"

static const char *Types =
    "<Types xmlns=\"" PKG "content-types\"><Override PartName=\"/word/document.xml\" "
    "ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"
    "\"/></Types>";
static const char *Rels =
    "<Relationships xmlns=\"" PKG "relationships\"><Relationship Id=\"rId1\" Type=\"http://"
    "schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" "
    "Target=\"word/document.xml\"/></Relationships>";

static NSData *Bytes(const char *text) {
    return [NSData dataWithBytes:text length:strlen(text)];
}

static NSDictionary *Entry(NSString *name, const char *content) {
    return @{@"name" : name, @"data" : Bytes(content), @"deflate" : [NSNumber numberWithBool:YES]};
}

/// A .docx whose one paragraph is <w:p/>, its main part stored as `name`.
static NSData *Docx(NSString *name) {
    return [RDZipBuilder zipWithEntries:@[
        Entry(@"[Content_Types].xml", Types), Entry(@"_rels/.rels", Rels),
        Entry(name, HEAD "<w:p/>" TAIL)
    ]
                                comment:nil];
}

/// A new, empty folder for one test.
static NSString *Folder(void) {
    static int counter = 0;
    NSString *path = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString
                                           stringWithFormat:@"we-save-%d-%d", getpid(), counter++]];
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    [[NSFileManager defaultManager] createDirectoryAtPath:path
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    return path;
}

static NSString *MainText(NSString *path, NSString *name) {
    RDZipArchive *archive = [RDZipArchive archiveAtPath:path error:NULL];
    return [[[NSString alloc] initWithData:[archive dataForEntry:name error:NULL]
                                  encoding:NSUTF8StringEncoding] autorelease];
}

static BOOL Save(NSData *original, const char *paragraph, NSString *path, NSString *versions,
                 NSTimeInterval when, NSError **error) {
    WEBodyPiece pieces[] = {{0, (const uint8_t *)paragraph, paragraph ? strlen(paragraph) : 0},
                            {1, NULL, 0}};
    return WESaveDocument(original, pieces, 2, path, versions,
                          [NSDate dateWithTimeIntervalSince1970:when], error);
}

static NSUInteger CountIn(NSString *folder) {
    return [[[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder error:NULL] count];
}

RDTest(saverWritesTheChangedParagraphAndNothingElseIntoTheFolder) {
    NSString *folder = Folder();
    NSString *path = [folder stringByAppendingPathComponent:@"current.docx"];
    NSError *error = nil;
    RDAssertTrue(Save(Docx(@"word/document.xml"), "<w:p><w:r><w:t>new</w:t></w:r></w:p>", path, nil,
                      1798000000, &error));
    RDAssertTrue(error == nil);
    RDAssertEqualObjects(@HEAD "<w:p><w:r><w:t>new</w:t></w:r></w:p>" TAIL,
                         MainText(path, @"word/document.xml"));
    RDAssertEqualInt(1, CountIn(folder)); // no temporary file left
}

RDTest(saverCopiesEveryEntryUntouchedWhenNothingChanged) {
    NSData *original = Docx(@"word/document.xml");
    NSString *path = [Folder() stringByAppendingPathComponent:@"current.docx"];
    RDAssertTrue(Save(original, NULL, path, nil, 1798000000, NULL));
    RDZipArchive *before = [RDZipArchive archiveWithData:original error:NULL];
    RDZipArchive *after = [RDZipArchive archiveAtPath:path error:NULL];
    for (NSString *name in before.entryNames) {
        RDZipEntryInfo a, b;
        RDAssertEqualObjects([before rawDataForEntry:name info:&a error:NULL],
                             [after rawDataForEntry:name info:&b error:NULL]);
        RDAssertEqualInt(a.modDate, b.modDate);
    }
}

RDTest(saverFindsAMainPartWhoseEntryDiffersInCase) {
    NSString *path = [Folder() stringByAppendingPathComponent:@"current.docx"];
    RDAssertTrue(
        Save(Docx(@"Word/Document.xml"), "<w:p><w:pPr/></w:p>", path, nil, 1798000000, NULL));
    RDAssertEqualObjects(@HEAD "<w:p><w:pPr/></w:p>" TAIL, MainText(path, @"Word/Document.xml"));
}

RDTest(saverKeepsTheFiveNewestVersions) {
    NSData *original = Docx(@"word/document.xml");
    NSString *folder = Folder();
    NSString *path = [folder stringByAppendingPathComponent:@"current.docx"];
    NSString *versions = [folder stringByAppendingPathComponent:@"versions"];
    RDAssertTrue(Save(original, NULL, path, versions, 1798000000, NULL));
    RDAssertEqualInt(0, CountIn(versions)); // nothing was there to keep
    NSData *first = [NSData dataWithContentsOfFile:path];
    RDAssertTrue(Save(original, "<w:p><w:pPr/></w:p>", path, versions, 1798000001, NULL));
    NSArray *names = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:versions error:NULL];
    RDAssertEqualInt(1, names.count);
    RDAssertEqualObjects(
        first,
        [NSData
            dataWithContentsOfFile:[versions stringByAppendingPathComponent:[names lastObject]]]);
    RDAssertTrue([@"keep me" writeToFile:[versions stringByAppendingPathComponent:@"notes.txt"]
                              atomically:NO
                                encoding:NSUTF8StringEncoding
                                   error:NULL]);
    for (int i = 2; i < 10; i++)
        RDAssertTrue(Save(original, NULL, path, versions, 1798000000 + i, NULL));
    RDAssertEqualInt(WEVersionsKept + 1, CountIn(versions)); // other files are not ours to remove
    names = [[[NSFileManager defaultManager] contentsOfDirectoryAtPath:versions error:NULL]
        sortedArrayUsingSelector:@selector(compare:)];
    RDAssertEqualObjects(@"1798000005000.docx", [names objectAtIndex:0]);
}

RDTest(saverLeavesTheOldFileWhenItCannotSave) {
    NSString *folder = Folder();
    NSString *path = [folder stringByAppendingPathComponent:@"current.docx"];
    NSData *original = Docx(@"word/document.xml");
    RDAssertTrue(Save(original, NULL, path, nil, 1798000000, NULL));
    NSData *before = [NSData dataWithContentsOfFile:path];

    NSError *error = nil;
    RDAssertTrue(!Save(original, "<w:p>", path, nil, 1798000001, &error));
    RDAssertEqualInt(WESaveErrorBadPieces, error.code);
    error = nil;
    RDAssertTrue(!Save(Bytes("not a zip"), NULL, path, nil, 1798000001, &error));
    RDAssertEqualInt(WESaveErrorRefused, error.code);
    // The versions folder cannot be made: its place is taken by a file.
    error = nil;
    RDAssertTrue(!Save(original, "<w:p><w:pPr/></w:p>", path, path, 1798000001, &error));
    RDAssertEqualInt(WESaveErrorIO, error.code);

    RDAssertEqualObjects(before, [NSData dataWithContentsOfFile:path]);
    RDAssertEqualInt(1, CountIn(folder));
}

RDTest(saverRefusesToWriteAReadOnlyDocument) {
    NSData *strict = [RDZipBuilder zipWithEntries:@[
        Entry(@"[Content_Types].xml", Types), Entry(@"_rels/.rels", Rels),
        Entry(@"word/document.xml",
              "<?xml version=\"1.0\" encoding=\"ISO-8859-1\"?>" HEAD "<w:p/>" TAIL)
    ]
                                          comment:nil];
    NSString *path = [Folder() stringByAppendingPathComponent:@"current.docx"];
    NSError *error = nil;
    RDAssertTrue(!Save(strict, NULL, path, nil, 1798000000, &error));
    RDAssertEqualInt(WESaveErrorReadOnly, error.code);
    RDAssertTrue(![[NSFileManager defaultManager] fileExistsAtPath:path]);
}
