#import "RDTest.h"
#import "RDZipBuilder.h"
#import "WEPackageZip.h"
#import "WEZipRewrite.h"

#include <string.h>
#include <time.h>

// The writer used on a real archive, read back with RDZipArchive. The byte layout itself is tested
// in WEZipWriterTests.m.

static NSData *Bytes(const char *text) {
    return [NSData dataWithBytes:text length:strlen(text)];
}

static NSDictionary *Entry(NSString *name, const char *content, BOOL deflate, int flags) {
    return @{
        @"name" : name,
        @"data" : Bytes(content),
        @"deflate" : [NSNumber numberWithBool:deflate],
        @"flags" : [NSNumber numberWithInt:flags]
    };
}

#define PKG "http://schemas.openxmlformats.org/package/2006/"
static const char *Types =
    "<Types xmlns=\"" PKG "content-types\"><Override PartName=\"/word/document.xml\" "
    "ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"
    "\"/></Types>";
static const char *Rels =
    "<Relationships xmlns=\"" PKG "relationships\"><Relationship Id=\"rId1\" Type=\"http://"
    "schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" "
    "Target=\"word/document.xml\"/></Relationships>";
static const char *Document =
    "<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">"
    "<w:body><w:p/><w:sectPr/></w:body></w:document>";
static const char *Edited =
    "<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">"
    "<w:body><w:p><w:r><w:t>new</w:t></w:r></w:p><w:p/><w:sectPr/></w:body></w:document>";

static RDZipArchive *Original(void) {
    NSData *zip = [RDZipBuilder zipWithEntries:@[
        Entry(@"[Content_Types].xml", Types, YES, 0), Entry(@"_rels/.rels", Rels, NO, 0),
        Entry(@"word/document.xml", Document, YES, 0),
        Entry(@"word/media/image1.png", "not really a png", NO, 8) // bit 3: sizes after the data
    ]
                                       comment:nil];
    return [RDZipArchive archiveWithData:zip error:NULL];
}

RDTest(zipRewriteCopiesEveryEntryInOrderStillCompressed) {
    RDZipArchive *original = Original();
    NSError *error = nil;
    NSData *zip = WEZipRewrite(original, nil, nil, [NSDate date], &error);
    RDAssertTrue(zip != nil);
    RDAssertTrue(error == nil);
    RDZipArchive *copy = [RDZipArchive archiveWithData:zip error:NULL];
    RDAssertEqualObjects(original.entryNames, copy.entryNames);
    for (NSString *name in original.entryNames) {
        RDZipEntryInfo before, after;
        RDAssertEqualObjects([original rawDataForEntry:name info:&before error:NULL],
                             [copy rawDataForEntry:name info:&after error:NULL]);
        RDAssertEqualInt(before.method, after.method);
        RDAssertEqualInt(before.crc, after.crc);
        RDAssertEqualInt(before.modTime, after.modTime);
        RDAssertEqualInt(before.modDate, after.modDate);
        RDAssertEqualInt(before.flags & ~8, after.flags);
        RDAssertEqualObjects([original dataForEntry:name error:NULL], [copy dataForEntry:name
                                                                                   error:NULL]);
    }
}

RDTest(zipRewriteReplacesOnePartAndDatesIt) {
    RDZipArchive *original = Original();
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:1798000000]; // Dec 2026
    NSData *zip = WEZipRewrite(original, @"word/document.xml", Bytes(Edited), date, NULL);
    RDZipArchive *copy = [RDZipArchive archiveWithData:zip error:NULL];
    RDAssertEqualObjects(original.entryNames, copy.entryNames);
    RDAssertEqualObjects(Bytes(Edited), [copy dataForEntry:@"word/document.xml" error:NULL]);
    RDZipEntryInfo info;
    [copy rawDataForEntry:@"word/document.xml" info:&info error:NULL];
    RDAssertEqualInt(8, info.method);
    time_t seconds = 1798000000;
    struct tm local;
    localtime_r(&seconds, &local);
    uint16_t modTime, modDate;
    WEZipDOSDateTime(local.tm_year + 1900, local.tm_mon + 1, local.tm_mday, local.tm_hour,
                     local.tm_min, local.tm_sec, &modTime, &modDate);
    RDAssertEqualInt(modTime, info.modTime);
    RDAssertEqualInt(modDate, info.modDate);
    for (NSString *name in original.entryNames) {
        if ([name isEqualToString:@"word/document.xml"])
            continue;
        RDAssertEqualObjects([original rawDataForEntry:name info:NULL error:NULL],
                             [copy rawDataForEntry:name info:NULL error:NULL]);
    }
}

RDTest(zipRewriteGivesAFileThePackageCheckAccepts) {
    NSData *zip =
        WEZipRewrite(Original(), @"word/document.xml", Bytes(Edited), [NSDate date], NULL);
    WEPackageResult result;
    RDAssertTrue(WEPackageCheckData(zip, &result) != nil);
    RDAssertEqualInt(WEPackageRefusalNone, result.refusal);
    RDAssertEqualInt(3, result.blocks.count);
    WEPackageResultFree(&result);
}

RDTest(zipRewriteRefusesAPartThatIsNotThere) {
    NSError *error = nil;
    RDAssertTrue(WEZipRewrite(Original(), @"word/nope.xml", Bytes("x"), [NSDate date], &error) ==
                 nil);
    RDAssertEqualObjects(RDZipErrorDomain, error.domain);
    RDAssertEqualInt(RDZipErrorEntryNotFound, error.code);
}

RDTest(zipRewriteRefusesAnEntryItCannotCopy) {
    NSData *zip = [RDZipBuilder zipWithEntries:@[
        Entry(@"a", "fine", NO, 0), Entry(@"b", "secret", NO, 1) // encrypted
    ]
                                       comment:nil];
    NSError *error = nil;
    RDAssertTrue(WEZipRewrite([RDZipArchive archiveWithData:zip error:NULL], nil, nil,
                              [NSDate date], &error) == nil);
    RDAssertEqualObjects(RDZipErrorDomain, error.domain);
    RDAssertEqualInt(RDZipErrorUnsupported, error.code);
}

RDTest(zipRewriteRefusesTwoEntriesWithOneName) {
    NSData *zip =
        [RDZipBuilder zipWithEntries:@[ Entry(@"a", "one", NO, 0), Entry(@"a", "two", NO, 0) ]
                             comment:nil];
    NSError *error = nil;
    RDAssertTrue(WEZipRewrite([RDZipArchive archiveWithData:zip error:NULL], nil, nil,
                              [NSDate date], &error) == nil);
    RDAssertEqualObjects(WEZipWriteErrorDomain, error.domain);
    RDAssertEqualInt(WEZipWriteBadName, error.code);
}

RDTest(zipGivesTheCentralRecordOfAnEntry) {
    RDZipArchive *archive = Original();
    NSData *record = [archive centralRecordForEntry:@"_rels/.rels" error:NULL];
    const uint8_t *b = record.bytes;
    RDAssertEqualInt(46 + 11, record.length);
    RDAssertTrue(b[0] == 'P' && b[1] == 'K' && b[2] == 1 && b[3] == 2);
    RDAssertTrue(memcmp(b + 46, "_rels/.rels", 11) == 0);
    NSError *error = nil;
    RDAssertTrue([archive centralRecordForEntry:@"nope" error:&error] == nil);
    RDAssertEqualInt(RDZipErrorEntryNotFound, error.code);
}
