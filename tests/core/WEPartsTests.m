#import "RDTest.h"
#import "WEDocument.h"
#import "WEFormat.h"
#import "WEPackageZip.h"
#import "WEParts.h"
#import "WERecovery.h"
#import "WESaver.h"

#include <string.h>
#include <unistd.h>

static NSString *TempPath(NSString *name) {
    return [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"we-%d-%@", getpid(), name]];
}

static NSString *Text(NSData *data) {
    return [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
}

RDTest(blankDocumentOpensForEditingWithItsStyles) {
    NSString *why = nil;
    WEDocument *d = [WEDocument documentWithData:WEBlankDocument() message:&why];
    RDAssertTrue(d != nil && why == nil && d.readOnlyMessage == nil);
    RDAssertEqualInt(2, d.paragraphs.count); // one empty paragraph and the page settings
    RDAssertTrue([[d.styles paragraphStyleIds] containsObject:@"Heading1"]);
    RDAssertEqualInt(22, [d.styles lookForRun:nil paragraph:nil].halfPoints);
    RDAssertEqualObjects(@"heading 1", [d.styles nameOfStyle:@"Heading1"]);
}

/// A blank document with words, a link, a picture, a bulleted and a numbered item, saved.
static NSData *Showcase(NSString *path, WEDocument **opened, NSArray **paragraphs, WEParts **made) {
    NSData *blank = WEBlankDocument();
    WEDocument *document = [WEDocument documentWithData:blank message:NULL];
    WEParts *parts = [WEParts partsOfDocument:blank];
    WEEditor *e = [[[WEEditor alloc] initWithParagraphs:document.paragraphs] autorelease];
    [e replaceFrom:WEAt(0, 0) to:WEAt(0, 0) with:@"see the site\nbullet\nfirst\n" typing:NO];
    [e setLink:[parts linkTo:@"http://example.com/?a=1&b=2"] from:WEAt(0, 4) to:WEAt(0, 12)];
    const uint8_t png[] = {0x89, 'P', 'N', 'G', 13, 10, 26, 10, 1, 2, 3};
    [e insertAtom:[parts pictureWith:[NSData dataWithBytes:png length:sizeof png]
                           extension:@"png"
                               width:72
                              height:36]
               at:WEAt(3, 0)];
    [e setList:[parts listWithBullets:YES restart:NO] level:0 from:WEAt(1, 0) to:WEAt(1, 0)];
    [e setList:[parts listWithBullets:NO restart:NO] level:0 from:WEAt(2, 0) to:WEAt(2, 0)];
    NSError *error = nil;
    if (!WESaveParagraphsAndParts(blank, e.paragraphs, parts.changed, path, nil, [NSDate date],
                                  &error))
        NSLog(@"%@", error.localizedDescription);
    if (opened)
        *opened = document;
    if (paragraphs)
        *paragraphs = e.paragraphs;
    if (made)
        *made = parts;
    return [NSData dataWithContentsOfFile:path];
}

RDTest(linksPicturesAndListsAreSavedWithEverythingTheyNeed) {
    NSString *path = TempPath(@"showcase.docx");
    NSData *file = Showcase(path, NULL, NULL, NULL);
    NSString *why = nil;
    WEDocument *d = [WEDocument documentWithData:file message:&why];
    RDAssertTrue(d != nil && why == nil && d.readOnlyMessage == nil);
    if (!d)
        return;
    WEParagraph *first = [d.paragraphs objectAtIndex:0];
    RDAssertEqualObjects(@"see the site", first.text);
    NSData *link = [[first.runs lastObject] link];
    RDAssertEqualObjects(@"http://example.com/?a=1&b=2", [d addressOfLink:link]);
    WEParagraph *last = [d.paragraphs objectAtIndex:3];
    RDAssertEqualInt(1, last.atoms.count);
    WEAtom *picture = [WEAtom atomWithData:[[last.atoms lastObject] bytes]];
    RDAssertEqualInt(WEAtomImage, picture.kind);
    RDAssertEqualInt(72 * 12700, picture.width);
    RDAssertEqualInt(11, [[d dataForRelationship:picture.relationship] length]);
    WEParagraph *bullet = [d.paragraphs objectAtIndex:1];
    WEParagraphLook *look = [d.styles layoutForParagraph:bullet.properties listLevel:nil];
    RDAssertTrue([d.numbering nextLabelForList:look.numberingId level:0].length > 0);
    look = [d.styles layoutForParagraph:[[d.paragraphs objectAtIndex:2] properties] listLevel:nil];
    RDAssertEqualObjects(@"1.", [d.numbering nextLabelForList:look.numberingId level:0]);
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
}

RDTest(listsAreReusedUnlessTheyRestart) {
    WEParts *parts = [WEParts partsOfDocument:WEBlankDocument()];
    int bullets = [parts listWithBullets:YES restart:NO];
    int numbers = [parts listWithBullets:NO restart:NO];
    RDAssertTrue(bullets > 0 && numbers > 0 && bullets != numbers);
    RDAssertEqualInt(bullets, [parts listWithBullets:YES restart:NO]);
    RDAssertEqualInt(numbers, [parts listWithBullets:NO restart:NO]);
    int again = [parts listWithBullets:NO restart:YES];
    RDAssertTrue(again != numbers);
    NSString *xml = Text([parts.changed objectForKey:@"word/numbering.xml"]);
    RDAssertTrue([xml rangeOfString:@"<w:startOverride w:val=\"1\"/>"].location != NSNotFound);
    // Every abstract list comes before the first list that uses one, as the schema wants.
    RDAssertTrue([xml rangeOfString:@"<w:abstractNum " options:NSBackwardsSearch].location <
                 [xml rangeOfString:@"<w:num "].location);
}

RDTest(drawingsAreResizedAndKeepTheirShape) {
    WEParts *parts = [WEParts partsOfDocument:WEBlankDocument()];
    NSData *drawing = [parts pictureWith:[NSData dataWithBytes:"x" length:1]
                               extension:@"jpeg"
                                   width:100
                                  height:50];
    WEAtom *half = [WEAtom atomWithData:WEResizedDrawing(drawing, 0.5)];
    RDAssertEqualInt(50 * 12700, half.width);
    RDAssertEqualInt(25 * 12700, half.height);
    RDAssertTrue(
        [Text(WEResizedDrawing(drawing, 0.5)) rangeOfString:@"<a:ext cx=\"635000\""].location !=
        NSNotFound);
}

RDTest(recoveryBringsBackNewPartsToo) {
    NSString *path = TempPath(@"parts.docx"), *journal = TempPath(@"parts.plist");
    NSData *blank = WEBlankDocument();
    [blank writeToFile:path atomically:NO];
    WEDocument *d = [WEDocument documentWithData:blank message:NULL];
    WEParts *parts = [WEParts partsOfDocument:blank];
    WEEditor *e = [[[WEEditor alloc] initWithParagraphs:d.paragraphs] autorelease];
    [e replaceFrom:WEAt(0, 0) to:WEAt(0, 0) with:@"item" typing:NO];
    [e setList:[parts listWithBullets:YES restart:NO] level:0 from:WEAt(0, 0) to:WEAt(0, 0)];
    [WERecoveryData(WEFileStamp(blank), d.paragraphs, e.paragraphs, parts.changed)
        writeToFile:journal
         atomically:YES];
    RDAssertTrue(WERecover(path, journal, nil));
    RDZipArchive *saved = [RDZipArchive archiveAtPath:path error:NULL];
    RDAssertTrue([saved hasEntry:@"word/numbering.xml"]);
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
}
