// What must survive when saving goes wrong (PLAN.md task 1.8): the old file, byte for byte.
#import "RDTest.h"
#import "RDZipBuilder.h"
#import "WESaver.h"

#include <signal.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <unistd.h>

#define PKG "http://schemas.openxmlformats.org/package/2006/"
#define HEAD                                                                                       \
    "<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">"        \
    "<w:body>"
#define TAIL "<w:sectPr/></w:body></w:document>"

static NSData *Docx(void) {
    static const char *types =
        "<Types xmlns=\"" PKG "content-types\"><Override PartName=\"/word/document.xml\" "
        "ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml."
        "document.main+xml\"/></Types>";
    static const char *rels =
        "<Relationships xmlns=\"" PKG "relationships\"><Relationship Id=\"rId1\" Type=\"http://"
        "schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" "
        "Target=\"word/document.xml\"/></Relationships>";
    NSMutableArray *entries = [NSMutableArray array];
    const char *names[] = {"[Content_Types].xml", "_rels/.rels", "word/document.xml"};
    const char *contents[] = {types, rels, HEAD "<w:p/>" TAIL};
    for (int i = 0; i < 3; i++)
        [entries addObject:@{
            @"name" : [NSString stringWithUTF8String:names[i]],
            @"data" : [NSData dataWithBytes:contents[i] length:strlen(contents[i])]
        }];
    return [RDZipBuilder zipWithEntries:entries comment:nil];
}

static NSString *Folder(void) {
    static int counter = 0;
    NSString *path = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString
                                           stringWithFormat:@"we-fail-%d-%d", getpid(), counter++]];
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    [[NSFileManager defaultManager] createDirectoryAtPath:path
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    return path;
}

static BOOL Save(NSData *original, NSString *path, NSString *versions, NSError **error) {
    static const char paragraph[] = "<w:p><w:pPr/></w:p>";
    WEBodyPiece pieces[] = {{0, (const uint8_t *)paragraph, sizeof paragraph - 1}, {1, NULL, 0}};
    return WESaveDocument(original, pieces, 2, path, versions,
                          [NSDate dateWithTimeIntervalSince1970:1798000000], error);
}

static NSUInteger CountIn(NSString *folder) {
    return [[[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder error:NULL] count];
}

/// A folder holding "current.docx" with known content.
static NSString *WithOldFile(NSString **folder) {
    *folder = Folder();
    NSString *path = [*folder stringByAppendingPathComponent:@"current.docx"];
    [[@"the old file" dataUsingEncoding:NSUTF8StringEncoding] writeToFile:path atomically:NO];
    return path;
}

static BOOL IsOld(NSString *path) {
    return [[NSData dataWithContentsOfFile:path]
        isEqualToData:[@"the old file" dataUsingEncoding:NSUTF8StringEncoding]];
}

/// Files may not grow past `bytes`, which is how a full disk looks to the program.
static struct rlimit LimitFiles(rlim_t bytes) {
    struct rlimit old, limit;
    getrlimit(RLIMIT_FSIZE, &old);
    limit = old;
    limit.rlim_cur = bytes;
    setrlimit(RLIMIT_FSIZE, &limit);
    return old;
}

RDTest(savingOnAFullDiskKeepsTheOldFile) {
    NSString *folder, *path = WithOldFile(&folder);
    NSData *original = Docx();
    void (*before)(int) = signal(SIGXFSZ, SIG_IGN); // make write() fail instead of killing us
    struct rlimit old = LimitFiles(100);
    NSError *error = nil;
    BOOL saved = Save(original, path, nil, &error);
    setrlimit(RLIMIT_FSIZE, &old);
    signal(SIGXFSZ, before);
    RDAssertTrue(!saved);
    RDAssertEqualInt(WESaveErrorIO, error.code);
    RDAssertTrue(IsOld(path));
    RDAssertEqualInt(1, CountIn(folder));
}

// An app on the iPad may not fork, so this one runs on the PC only.
#ifdef GNUSTEP
RDTest(beingKilledWhileWritingKeepsTheOldFile) {
    NSString *folder, *path = WithOldFile(&folder);
    NSData *original = Docx();
    pid_t child = fork();
    if (child == 0) {
        signal(SIGXFSZ, SIG_DFL);
        LimitFiles(100); // the kernel kills the process in the middle of the write
        Save(original, path, nil, NULL);
        _exit(0);
    }
    int status = 0;
    waitpid(child, &status, 0);
    RDAssertTrue(WIFSIGNALED(status));
    RDAssertTrue(IsOld(path));
    RDAssertEqualInt(2, CountIn(folder)); // the half-written file is left behind...
    RDAssertTrue(Save(original, path, nil, NULL));
    RDAssertEqualInt(1, CountIn(folder)); // ...and the next save takes its place
}

#endif

static void SpoilOneByte(NSString *temporary) {
    NSMutableData *data = [NSMutableData dataWithContentsOfFile:temporary];
    ((uint8_t *)data.mutableBytes)[60] ^=
        0xFF; // inside the first entry's content, past its 49-byte header
    [data writeToFile:temporary atomically:NO];
}

RDTest(aFileThatDoesNotReadBackIsNeverSwappedIn) {
    NSString *folder, *path = WithOldFile(&folder);
    WESaveTestAfterWrite = SpoilOneByte;
    NSError *error = nil;
    BOOL saved = Save(Docx(), path, nil, &error);
    WESaveTestAfterWrite = NULL;
    RDAssertTrue(!saved);
    RDAssertEqualInt(WESaveErrorVerify, error.code);
    RDAssertTrue(IsOld(path));
    RDAssertEqualInt(1, CountIn(folder));
}

RDTest(damagedInputIsRefusedOrSavedWholeAndNeverCrashes) {
    NSData *original = Docx();
    NSString *folder, *path = WithOldFile(&folder);
    NSData *old = [NSData dataWithContentsOfFile:path];
    int wrong = 0;
    for (NSUInteger i = 0; i < original.length * 2; i++) {
        NSMutableData *damaged = [[original mutableCopy] autorelease];
        if (i < original.length)
            damaged.length = i; // cut short
        else
            ((uint8_t *)damaged.mutableBytes)[i - original.length] ^= 0x55; // one byte changed
        [old writeToFile:path atomically:NO];
        if (Save(damaged, path, nil, NULL))
            wrong += i < original.length || CountIn(folder) != 1; // a cut file must never save
        else
            wrong += !IsOld(path) || CountIn(folder) != 1;
    }
    RDAssertEqualInt(0, wrong);
}
