#import "RDTest.h"
#import "RDZipArchive.h"
#import "RDZipBuilder.h"
#import <unistd.h>

static NSData *Bytes(NSString *string) {
    return [string dataUsingEncoding:NSUTF8StringEncoding];
}

static NSDictionary *Entry(NSString *name, NSString *content) {
    return @{@"name" : name, @"data" : Bytes(content)};
}

RDTest(zipListsEntryNamesInOrder) {
    NSData *zip = [RDZipBuilder zipWithEntries:@[
        Entry(@"mimetype", @"application/epub+zip"), Entry(@"META-INF/container.xml", @"<c/>")
    ]
                                       comment:nil];
    NSError *error = nil;
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:&error];
    RDAssertTrue(archive != nil);
    NSArray *expected = @[ @"mimetype", @"META-INF/container.xml" ];
    RDAssertEqualObjects(expected, archive.entryNames);
    RDAssertTrue([archive hasEntry:@"mimetype"]);
    RDAssertTrue(![archive hasEntry:@"nope"]);
}

RDTest(zipReadsAStoredEntry) {
    NSData *zip = [RDZipBuilder zipWithEntries:@[ Entry(@"a.txt", @"hello") ] comment:nil];
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:NULL];
    NSError *error = nil;
    RDAssertEqualObjects(Bytes(@"hello"), [archive dataForEntry:@"a.txt" error:&error]);
    RDAssertTrue(error == nil);
}

RDTest(zipReadsAnEmptyEntry) {
    NSData *zip = [RDZipBuilder zipWithEntries:@[ Entry(@"empty", @"") ] comment:nil];
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:NULL];
    NSData *data = [archive dataForEntry:@"empty" error:NULL];
    RDAssertTrue(data != nil);
    RDAssertEqualInt(0, data.length);
}

RDTest(zipReportsAMissingEntry) {
    RDZipArchive *archive = [RDZipArchive
        archiveWithData:[RDZipBuilder zipWithEntries:@[ Entry(@"a", @"x") ] comment:nil]
                  error:NULL];
    NSError *error = nil;
    RDAssertTrue([archive dataForEntry:@"b" error:&error] == nil);
    RDAssertEqualInt(RDZipErrorEntryNotFound, error.code);
}

RDTest(zipRejectsDataThatIsNotAnArchive) {
    NSError *error = nil;
    RDAssertTrue([RDZipArchive archiveWithData:Bytes(@"this is definitely not a zip file")
                                         error:&error] == nil);
    RDAssertEqualInt(RDZipErrorNotAnArchive, error.code);
    error = nil;
    RDAssertTrue([RDZipArchive archiveWithData:[NSData data] error:&error] == nil);
    RDAssertEqualInt(RDZipErrorNotAnArchive, error.code);
}

RDTest(zipFindsTheEndRecordBehindALongComment) {
    NSMutableString *comment = [NSMutableString string];
    for (int i = 0; i < 3000; i++)
        [comment appendString:@"c"];
    NSData *zip = [RDZipBuilder zipWithEntries:@[ Entry(@"a", @"x") ] comment:comment];
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:NULL];
    RDAssertEqualObjects(Bytes(@"x"), [archive dataForEntry:@"a" error:NULL]);
}

static NSString *RepeatedText(void) {
    NSMutableString *text = [NSMutableString string];
    for (int i = 0; i < 2000; i++)
        [text appendFormat:@"Line %d of a chapter that compresses well. ", i];
    return text;
}

RDTest(zipReadsADeflatedEntry) {
    NSString *text = RepeatedText();
    NSDictionary *entry = @{
        @"name" : @"ch1.xhtml",
        @"data" : Bytes(text),
        @"deflate" : [NSNumber numberWithBool:YES]
    };
    NSData *zip = [RDZipBuilder zipWithEntries:@[ entry ] comment:nil];
    RDAssertTrue(zip.length < Bytes(text).length / 4); // it really is compressed
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:NULL];
    NSError *error = nil;
    RDAssertEqualObjects(Bytes(text), [archive dataForEntry:@"ch1.xhtml" error:&error]);
    RDAssertTrue(error == nil);
}

RDTest(zipReadsStoredAndDeflatedEntriesTogether) {
    NSDictionary *deflated = @{
        @"name" : @"b",
        @"data" : Bytes(RepeatedText()),
        @"deflate" : [NSNumber numberWithBool:YES]
    };
    NSData *zip =
        [RDZipBuilder zipWithEntries:@[ Entry(@"a", @"first"), deflated, Entry(@"c", @"last") ]
                             comment:nil];
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:NULL];
    RDAssertEqualObjects(Bytes(@"last"), [archive dataForEntry:@"c" error:NULL]);
    RDAssertEqualObjects(Bytes(RepeatedText()), [archive dataForEntry:@"b" error:NULL]);
    RDAssertEqualObjects(Bytes(@"first"), [archive dataForEntry:@"a" error:NULL]);
}

RDTest(zipDetectsAChangedStoredByte) {
    NSMutableData *zip = [[RDZipBuilder zipWithEntries:@[ Entry(@"a", @"hello") ]
                                               comment:nil] mutableCopy];
    // The stored bytes follow the 30-byte local header and the 1-byte name.
    ((uint8_t *)zip.mutableBytes)[31] ^= 0xFF;
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:NULL];
    NSError *error = nil;
    RDAssertTrue([archive dataForEntry:@"a" error:&error] == nil);
    RDAssertEqualInt(RDZipErrorCorruptEntry, error.code);
}

RDTest(zipDetectsACorruptDeflateStream) {
    NSDictionary *entry = @{
        @"name" : @"a",
        @"data" : Bytes(RepeatedText()),
        @"deflate" : [NSNumber numberWithBool:YES]
    };
    NSMutableData *zip = [[RDZipBuilder zipWithEntries:@[ entry ] comment:nil] mutableCopy];
    for (int i = 40; i < 80; i++)
        ((uint8_t *)zip.mutableBytes)[i] ^= 0x5A;
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:NULL];
    NSError *error = nil;
    RDAssertTrue([archive dataForEntry:@"a" error:&error] == nil);
    RDAssertEqualInt(RDZipErrorCorruptEntry, error.code);
}

RDTest(zipRejectsATruncatedArchive) {
    NSData *zip = [RDZipBuilder zipWithEntries:@[ Entry(@"a", @"hello"), Entry(@"b", @"world") ]
                                       comment:nil];
    for (NSUInteger cut = 1; cut < zip.length;
         cut += 7) { // every prefix must fail cleanly, never crash
        NSError *error = nil;
        RDZipArchive *archive =
            [RDZipArchive archiveWithData:[zip subdataWithRange:NSMakeRange(0, zip.length - cut)]
                                    error:&error];
        RDAssertTrue(archive == nil);
        RDAssertTrue(error != nil);
    }
}

RDTest(zipRejectsAnEntryWhoseDataRunsPastTheEnd) {
    NSMutableData *zip = [[RDZipBuilder zipWithEntries:@[ Entry(@"a", @"hello") ]
                                               comment:nil] mutableCopy];
    // Local header offset field in the central directory points far beyond the file.
    NSUInteger central = zip.length - 22 - (46 + 1);
    ((uint8_t *)zip.mutableBytes)[central + 45] = 0x7F; // high byte of the local header offset
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:NULL];
    NSError *error = nil;
    RDAssertTrue([archive dataForEntry:@"a" error:&error] == nil);
    RDAssertTrue(error != nil);
}

RDTest(zipRefusesEncryptedEntries) {
    NSDictionary *entry =
        @{@"name" : @"a", @"data" : Bytes(@"x"), @"flags" : [NSNumber numberWithInt:1]};
    RDZipArchive *archive = [RDZipArchive archiveWithData:[RDZipBuilder zipWithEntries:@[ entry ]
                                                                               comment:nil]
                                                    error:NULL];
    NSError *error = nil;
    RDAssertTrue([archive dataForEntry:@"a" error:&error] == nil);
    RDAssertEqualInt(RDZipErrorUnsupported, error.code);
}

RDTest(zipRefusesAnUnknownCompressionMethod) {
    NSDictionary *entry =
        @{@"name" : @"a", @"data" : Bytes(@"x"), @"method" : [NSNumber numberWithInt:12]};
    RDZipArchive *archive = [RDZipArchive archiveWithData:[RDZipBuilder zipWithEntries:@[ entry ]
                                                                               comment:nil]
                                                    error:NULL];
    NSError *error = nil;
    RDAssertTrue([archive dataForEntry:@"a" error:&error] == nil);
    RDAssertEqualInt(RDZipErrorUnsupported, error.code);
}

RDTest(zipRefusesAnEntryThatClaimsAHugeSize) {
    NSMutableData *zip = [[RDZipBuilder zipWithEntries:@[ Entry(@"a", @"hello") ]
                                               comment:nil] mutableCopy];
    NSUInteger central = zip.length - 22 - (46 + 1);
    ((uint8_t *)zip.mutableBytes)[central + 27] = 0xFF; // high byte of the uncompressed size
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:NULL];
    NSError *error = nil;
    RDAssertTrue([archive dataForEntry:@"a" error:&error] == nil);
    RDAssertEqualInt(RDZipErrorUnsupported, error.code);
}

RDTest(zipReadsAnArchiveFromAFile) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"rd-zip-test.zip"];
    NSData *zip = [RDZipBuilder zipWithEntries:@[ Entry(@"a", @"from disk") ] comment:nil];
    RDAssertTrue([zip writeToFile:path atomically:YES]);
    RDZipArchive *archive = [RDZipArchive archiveAtPath:path error:NULL];
    RDAssertEqualObjects(Bytes(@"from disk"), [archive dataForEntry:@"a" error:NULL]);
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    NSError *error = nil;
    RDAssertTrue([RDZipArchive archiveAtPath:@"/nonexistent/rd-no.zip" error:&error] == nil);
    RDAssertEqualInt(RDZipErrorIO, error.code);
}

RDTest(zipRejectsAnEntryWhoseCompressedSizeRunsPastTheEnd) {
    NSMutableData *zip = [[RDZipBuilder zipWithEntries:@[ Entry(@"a", @"hello") ]
                                               comment:nil] mutableCopy];
    NSUInteger central = zip.length - 22 - (46 + 1);
    ((uint8_t *)zip.mutableBytes)[central + 22] =
        0x01; // compressed size becomes 65541, far more than the file holds
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:NULL];
    NSError *error = nil;
    RDAssertTrue([archive dataForEntry:@"a" error:&error] == nil);
    RDAssertEqualInt(RDZipErrorTruncated, error.code);
}

static NSString *FreshDirectory(void) {
    static int counter = 0;
    NSString *path = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"rd-extract-%d-%d", getpid(),
                                                                  counter++]];
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    return path;
}

RDTest(zipExtractsFilesAndNestedFolders) {
    NSData *zip = [RDZipBuilder zipWithEntries:@[
        Entry(@"mimetype", @"application/epub+zip"),
        Entry(@"META-INF/", @""),
        Entry(@"OEBPS/text/ch1.xhtml", @"<p>one</p>"),
    ]
                                       comment:nil];
    NSString *dir = FreshDirectory();
    NSError *error = nil;
    RDAssertTrue([[RDZipArchive archiveWithData:zip error:NULL] extractToDirectory:dir
                                                                             error:&error]);
    RDAssertTrue(error == nil);
    RDAssertEqualObjects(
        Bytes(@"application/epub+zip"),
        [NSData dataWithContentsOfFile:[dir stringByAppendingPathComponent:@"mimetype"]]);
    RDAssertEqualObjects(
        Bytes(@"<p>one</p>"),
        [NSData
            dataWithContentsOfFile:[dir stringByAppendingPathComponent:@"OEBPS/text/ch1.xhtml"]]);
    BOOL isDirectory = NO;
    RDAssertTrue([[NSFileManager defaultManager]
                     fileExistsAtPath:[dir stringByAppendingPathComponent:@"META-INF"]
                          isDirectory:&isDirectory] &&
                 isDirectory);
    [[NSFileManager defaultManager] removeItemAtPath:dir error:NULL];
}

RDTest(zipRefusesNamesThatEscapeTheDirectoryAndWritesNothing) {
    NSArray *bad =
        @[ @"../evil.txt", @"/etc/evil.txt", @"a/../../evil.txt", @"a/b/../../../evil.txt", @"" ];
    for (NSString *name in bad) {
        NSData *zip =
            [RDZipBuilder zipWithEntries:@[ Entry(@"fine.txt", @"ok"), Entry(name, @"bad") ]
                                 comment:nil];
        NSString *dir = FreshDirectory();
        NSError *error = nil;
        RDAssertTrue(![[RDZipArchive archiveWithData:zip error:NULL] extractToDirectory:dir
                                                                                  error:&error]);
        RDAssertEqualInt(RDZipErrorUnsafePath, error.code);
        // Nothing is extracted at all, not even the harmless entry listed first.
        RDAssertTrue(![[NSFileManager defaultManager]
            fileExistsAtPath:[dir stringByAppendingPathComponent:@"fine.txt"]]);
        RDAssertTrue(![[NSFileManager defaultManager]
            fileExistsAtPath:[[dir stringByDeletingLastPathComponent]
                                 stringByAppendingPathComponent:@"evil.txt"]]);
    }
}

RDTest(zipExtractionStopsOnACorruptEntry) {
    NSMutableData *zip = [[RDZipBuilder zipWithEntries:@[ Entry(@"a", @"hello") ]
                                               comment:nil] mutableCopy];
    ((uint8_t *)zip.mutableBytes)[31] ^= 0xFF;
    NSString *dir = FreshDirectory();
    NSError *error = nil;
    RDAssertTrue(![[RDZipArchive archiveWithData:zip error:NULL] extractToDirectory:dir
                                                                              error:&error]);
    RDAssertEqualInt(RDZipErrorCorruptEntry, error.code);
    [[NSFileManager defaultManager] removeItemAtPath:dir error:NULL];
}

RDTest(zipRefusesNamesWithControlCharacters) {
    // A NUL would cut the path short in C file APIs; other control characters are never legitimate.
    NSArray *bad = @[
        [NSString stringWithFormat:@"safe%C.txt", (unichar)0],
        [NSString stringWithFormat:@"a%Cb", (unichar)10],
        [NSString stringWithFormat:@"tab%C", (unichar)9]
    ];
    for (NSString *name in bad) {
        NSString *dir = FreshDirectory();
        NSError *error = nil;
        RDAssertTrue(![[RDZipArchive
            archiveWithData:[RDZipBuilder zipWithEntries:@[ Entry(name, @"x") ] comment:nil]
                      error:NULL] extractToDirectory:dir error:&error]);
        RDAssertEqualInt(RDZipErrorUnsafePath, error.code);
    }
}
