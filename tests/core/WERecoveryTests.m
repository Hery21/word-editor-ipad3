#import "RDTest.h"
#import "RDZipBuilder.h"
#import "WEEditor.h"
#import "WEPackageZip.h"
#import "WERecovery.h"

#include <string.h>
#include <unistd.h>

// The XML fixtures read better laid out by hand.
// clang-format off

#define PKG "http://schemas.openxmlformats.org/package/2006/"
#define WORD(t) "<w:p><w:r><w:t xml:space=\"preserve\">" t "</w:t></w:r></w:p>"

static NSData *Docx(void) {
    static const char *types =
        "<Types xmlns=\"" PKG "content-types\"><Override PartName=\"/word/document.xml\" "
        "ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml."
        "document.main+xml\"/></Types>";
    static const char *rels =
        "<Relationships xmlns=\"" PKG "relationships\"><Relationship Id=\"rId1\" Type=\"http://"
        "schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" "
        "Target=\"word/document.xml\"/></Relationships>";
    static const char *body =
        "<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">"
        "<w:body>" WORD("one") WORD("two") "<w:tbl/>" WORD("three")
        "<w:p><w:pPr><w:sectPr/></w:pPr></w:p>" WORD("four") "<w:sectPr/></w:body></w:document>";
    const char *names[] = {"[Content_Types].xml", "_rels/.rels", "word/document.xml"};
    const char *contents[] = {types, rels, body};
    NSMutableArray *entries = [NSMutableArray array];
    for (int i = 0; i < 3; i++)
        [entries addObject:@{
            @"name" : [NSString stringWithUTF8String:names[i]],
            @"data" : [NSData dataWithBytes:contents[i] length:strlen(contents[i])]
        }];
    return [RDZipBuilder zipWithEntries:entries comment:nil];
}

static NSArray *Body(NSData *file) {
    RDZipArchive *archive = [RDZipArchive archiveWithData:file error:NULL];
    return WEParagraphsOfBody([archive dataForEntry:@"word/document.xml" error:NULL]);
}

static NSString *Texts(NSArray *body) {
    NSMutableArray *all = [NSMutableArray array];
    for (WEParagraph *p in body)
        [all addObject:p.text];
    return [all componentsJoinedByString:@"|"];
}

RDTest(recoveryBringsBackWhatWasNotSaved) {
    NSString *base = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"we-recover-%d", getpid()]];
    NSString *path = [base stringByAppendingString:@".docx"];
    NSString *journal = [base stringByAppendingString:@".plist"];
    NSData *file = Docx();
    [file writeToFile:path atomically:NO];
    NSArray *saved = Body(file);
    WEEditor *editor = [[[WEEditor alloc] initWithParagraphs:saved] autorelease];
    RDAssertTrue(WERecoveryData(WEFileStamp(file), saved, editor.paragraphs, nil) == nil);

    // Edits far apart, with blocks between them that cannot be rebuilt.
    [editor replaceFrom:WEAt(0, 3) to:WEAt(0, 3) with:@" more\nand a line" typing:NO];
    [editor replaceFrom:WEAt(6, 4) to:WEAt(6, 4) with:@" five" typing:NO];
    NSString *wanted = Texts(editor.paragraphs);
    RDAssertEqualObjects(@"one more|and a line|two||three||four five|", wanted);
    NSData *recovery = WERecoveryData(WEFileStamp(file), saved, editor.paragraphs, nil);
    RDAssertTrue(recovery != nil);
    [recovery writeToFile:journal atomically:YES];

    RDAssertTrue(WERecover(path, journal, nil));
    NSArray *again = Body([NSData dataWithContentsOfFile:path]);
    RDAssertEqualObjects(wanted, Texts(again));
    RDAssertEqualInt(WELockNotParagraph, [(WEParagraph *)[again objectAtIndex:3] lock]);
    RDAssertTrue(![[NSFileManager defaultManager] fileExistsAtPath:journal]);
    RDAssertTrue(!WERecover(path, journal, nil)); // nothing left to do

    // A recovery for another state of the file is never applied.
    [recovery writeToFile:journal atomically:YES];
    NSData *now = [NSData dataWithContentsOfFile:path];
    RDAssertTrue(!WERecover(path, journal, nil));
    RDAssertEqualObjects(now, [NSData dataWithContentsOfFile:path]);
    RDAssertTrue(![[NSFileManager defaultManager] fileExistsAtPath:journal]);
    [[@"junk" dataUsingEncoding:NSUTF8StringEncoding] writeToFile:journal atomically:NO];
    RDAssertTrue(!WERecover(path, journal, nil));
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
}

RDTest(recoveryOfUndoneEditsIsNothing) {
    NSData *file = Docx();
    NSArray *saved = Body(file);
    WEEditor *editor = [[[WEEditor alloc] initWithParagraphs:saved] autorelease];
    [editor replaceFrom:WEAt(1, 0) to:WEAt(1, 1) with:@"" typing:NO];
    RDAssertTrue(WERecoveryData(WEFileStamp(file), saved, editor.paragraphs, nil) != nil);
    [editor undo];
    RDAssertTrue(WERecoveryData(WEFileStamp(file), saved, editor.paragraphs, nil) == nil);
}
