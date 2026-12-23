#import "RDTest.h"
#import "WEConvert.h"
#import "WEDocument.h"
#import "WEDocumentStore.h"

#include <string.h>
#include <unistd.h>

static NSData *Bytes(const char *text) {
    return [NSData dataWithBytes:text length:strlen(text)];
}

static NSString *TempPath(NSString *name) {
    return [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"we-%d-%@", getpid(), name]];
}

RDTest(convertRTFGivesADocxThatOpensForEditing) {
    NSString *report = nil, *why = nil;
    NSData *docx = WEConvertToDocx(Bytes("{\\rtf1 Hello\\par}"), @"Note.rtf", &report, &why);
    RDAssertTrue(docx != nil && why == nil);
    RDAssertEqualObjects(@"", report);
    WEDocument *d = [WEDocument documentWithData:docx message:NULL];
    RDAssertTrue(d != nil && d.readOnlyMessage == nil);
    RDAssertEqualObjects(@"Hello", [[d.paragraphs objectAtIndex:0] text]);
}

RDTest(convertSaysWhatWasLeftOut) {
    NSString *report = nil;
    NSData *docx = WEConvertToDocx(Bytes("{\\rtf1 A{\\object x}\\par}"), @"a.RTF", &report, NULL);
    RDAssertTrue(docx != nil);
    RDAssertEqualObjects(@"Not brought over: 1 embedded object.", report);
}

RDTest(convertRefusesWhatItCannotRead) {
    NSString *why = nil;
    RDAssertTrue(WEConvertToDocx(Bytes("plain text"), @"x.rtf", NULL, &why) == nil);
    RDAssertEqualObjects(@"This is not an RTF file.", why);
    RDAssertTrue(WEConvertToDocx(Bytes("plain text"), @"x.odt", NULL, &why) == nil);
    RDAssertEqualObjects(@"This is not an .odt document, or it is damaged.", why);
    RDAssertTrue(WEIsConvertible(@"Report.ODT") && WEIsConvertible(@"a.rtf"));
    RDAssertTrue(!WEIsConvertible(@"a.docx") && !WEIsConvertible(@"a.rtf.refused"));
}

RDTest(convertedDocumentKeepsItsOriginal) {
    NSString *root = TempPath(@"store");
    [[NSFileManager defaultManager] removeItemAtPath:root error:NULL];
    [[NSFileManager defaultManager] createDirectoryAtPath:root
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    WEDocumentStore *store = [WEDocumentStore storeAtPath:root];
    NSData *rtf = Bytes("{\\rtf1 Hello\\par}");
    NSData *docx = WEConvertToDocx(rtf, @"Note.rtf", NULL, NULL);
    NSString *identifier = [store addConverted:docx title:@"Note" source:rtf extension:@"RTF"];
    RDAssertTrue(identifier != nil);
    if (!identifier)
        return;
    RDAssertEqualObjects(docx, [NSData dataWithContentsOfFile:[store pathOfDocument:identifier]]);
    NSString *source = [store sourceOfDocument:identifier];
    RDAssertTrue([source hasSuffix:@"/source.rtf"]);
    RDAssertEqualObjects(rtf, [NSData dataWithContentsOfFile:source]);
    // Versions still ends with the .docx as it was made, not the .rtf.
    RDAssertTrue([[[store versionsOfDocument:identifier] lastObject] hasSuffix:@"original.docx"]);
    RDAssertEqualObjects(@"Note", [[[store documents] objectAtIndex:0] title]);
    [store removeDocument:identifier];
    RDAssertTrue(![[NSFileManager defaultManager] fileExistsAtPath:source]);
    [[NSFileManager defaultManager] removeItemAtPath:root error:NULL];
}

RDTest(convertiblesInAFolderAreFoundByName) {
    NSString *folder = TempPath(@"inbox");
    NSFileManager *files = [NSFileManager defaultManager];
    [files removeItemAtPath:folder error:NULL];
    [files createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    NSArray *names = [NSArray arrayWithObjects:@"b.RTF", @"a.odt", @"c.docx", @"d.rtf.refused", nil];
    for (NSString *name in names)
        [Bytes("x") writeToFile:[folder stringByAppendingPathComponent:name] atomically:NO];
    WEDocumentStore *store = [WEDocumentStore storeAtPath:TempPath(@"unused")];
    NSArray *found = [store convertiblesInFolder:folder];
    RDAssertEqualInt(2, found.count);
    RDAssertEqualObjects(@"a.odt", [[found objectAtIndex:0] lastPathComponent]);
    RDAssertEqualObjects(@"b.RTF", [[found lastObject] lastPathComponent]);
    [files removeItemAtPath:folder error:NULL];
}
