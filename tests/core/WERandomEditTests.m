// Thousands of random edits (PLAN.md task 2.8). After every one the paragraphs must still be sound,
// and after a save and reopening they must say the same.
#import "RDTest.h"
#import "RDZipBuilder.h"
#import "WEPackageZip.h"
#import "WEParagraphEdit.h"
#import "WESaver.h"

#include <string.h>
#include <unistd.h>

// The XML fixtures read better laid out by hand.
// clang-format off

#define PKG "http://schemas.openxmlformats.org/package/2006/"
#define WORD(p, t) "<w:r>" p "<w:t xml:space=\"preserve\">" t "</w:t></w:r>"

static const char *Body =
    "<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\" "
    "xmlns:r=\"urn:r\"><w:body>"
    "<w:p w:rsidR=\"1\"><w:pPr><w:pStyle w:val=\"Title\"/></w:pPr>" WORD("", "A title") "</w:p>\n"
    "<w:p>" WORD("", "Some ") WORD("<w:rPr><w:i/></w:rPr>", "italic") WORD("", " and ")
    "<w:hyperlink r:id=\"rId9\">" WORD("", "a link") "</w:hyperlink>"
    "<w:bookmarkStart w:id=\"0\" w:name=\"m\"/><w:r><w:drawing><x/></w:drawing></w:r>"
    "<w:bookmarkEnd w:id=\"0\"/></w:p>"
    "<w:tbl><w:tr><w:tc><w:p/></w:tc></w:tr></w:tbl>"
    "<w:p><w:pPr><w:sectPr><w:cols/></w:sectPr></w:pPr>" WORD("", "end of section") "</w:p>"
    "<w:p><w:ins w:id=\"1\">" WORD("", "tracked") "</w:ins></w:p>"
    "<w:p/><w:p>" WORD("", "a tab") "<w:r><w:tab/><w:br/></w:r>" WORD("", "  spaced  ") "</w:p>"
    "<w:sectPr/></w:body></w:document>";

static NSData *Docx(void) {
    static const char *types =
        "<Types xmlns=\"" PKG "content-types\"><Override PartName=\"/word/document.xml\" "
        "ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml."
        "document.main+xml\"/></Types>";
    static const char *rels =
        "<Relationships xmlns=\"" PKG "relationships\"><Relationship Id=\"rId1\" Type=\"http://"
        "schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" "
        "Target=\"word/document.xml\"/></Relationships>";
    static const char *links =
        "<Relationships xmlns=\"" PKG "relationships\"><Relationship Id=\"rId9\" Type=\"x\" "
        "Target=\"y\" TargetMode=\"External\"/></Relationships>";
    const char *names[] = {"[Content_Types].xml", "_rels/.rels", "word/document.xml",
                           "word/_rels/document.xml.rels"};
    const char *contents[] = {types, rels, Body, links};
    NSMutableArray *entries = [NSMutableArray array];
    for (int i = 0; i < 4; i++)
        [entries addObject:@{
            @"name" : [NSString stringWithUTF8String:names[i]],
            @"data" : [NSData dataWithBytes:contents[i] length:strlen(contents[i])]
        }];
    return [RDZipBuilder zipWithEntries:entries comment:nil];
}

static uint32_t seed;

static NSUInteger Random(NSUInteger limit) {
    seed = seed * 1103515245 + 12345; // the same edits on every run
    return limit ? (seed >> 16) % limit : 0;
}

static void Edit(NSMutableArray *body) {
    static const char *const words[] = {"a", " ", "  two ", "<&>", "\t", "\n", "\xC3\xA9",
                                        "\xF0\x9F\x98\x80", "\xE2\x80\x91"};
    static const char *const runs[][2] = {{"w:b", "<w:b/>"}, {"w:i", "<w:i/>"},
                                          {"w:sz", "<w:sz w:val=\"28\"/>"}};
    NSUInteger i = Random(body.count);
    WEParagraph *p = [body objectAtIndex:i];
    NSUInteger length = p.text.length;
    NSUInteger at = Random(length + 1);
    switch (Random(9)) {
    case 0:
    case 1:
        [p insertText:[NSString stringWithUTF8String:words[Random(9)]] atIndex:at];
        break;
    case 2:
        [p deleteRange:NSMakeRange(at, Random(6))];
        break;
    case 3: {
        WEParagraph *rest = [p splitAtIndex:at];
        if (rest)
            [body insertObject:rest atIndex:i + 1];
        break;
    }
    case 4:
        if (i + 1 < body.count && [p appendParagraph:[body objectAtIndex:i + 1]])
            [body removeObjectAtIndex:i + 1];
        break;
    case 5: {
        NSUInteger which = Random(3);
        NSString *element = Random(3) ? [NSString stringWithUTF8String:runs[which][1]] : nil;
        [p setRunProperty:[NSString stringWithUTF8String:runs[which][0]]
                  element:element
                    range:NSMakeRange(at, Random(8))];
        break;
    }
    case 6:
        [p setStyle:Random(2) ? @"Heading1" : nil];
        break;
    case 7:
        [p setList:(int)Random(3) level:(int)Random(3)];
        break;
    default:
        [p setProperty:@"w:jc" element:Random(2) ? @"<w:jc w:val=\"center\"/>" : nil];
    }
}

/// What is wrong with a paragraph, or nil.
static NSString *Problem(WEParagraph *p) {
    if (p.lock)
        return nil;
    NSUInteger covered = 0, objects = 0;
    for (WERun *run in p.runs) {
        if (!run.length)
            return @"an empty run";
        covered += run.length;
    }
    if (covered != p.text.length)
        return @"runs do not cover the text";
    NSUInteger last = 0;
    for (WEObject *atom in p.atoms) {
        if (atom.index < last || atom.index >= p.text.length ||
            [p.text characterAtIndex:atom.index] != 0xFFFC)
            return @"an atom out of place";
        last = atom.index + 1;
        objects++;
    }
    for (NSUInteger i = 0; i < p.text.length; i++)
        if ([p.text characterAtIndex:i] == 0xFFFC)
            objects--;
    if (objects)
        return @"an atom character without an atom";
    last = 0;
    for (WEObject *marker in p.markers) {
        if (marker.index < last || marker.index > p.text.length)
            return @"a marker out of place";
        last = marker.index;
    }
    if (![p isEqualToParagraph:[WEParagraph paragraphWithData:[p XMLData]
                                              preservingSpace:p.preservesSpace]])
        return @"it does not read back the same";
    return nil;
}

static NSData *MainPart(NSData *docx) {
    return [[RDZipArchive archiveWithData:docx error:NULL] dataForEntry:@"word/document.xml"
                                                                 error:NULL];
}

RDTest(randomEditsStaySoundAndSurviveSaving) {
    NSData *original = Docx();
    NSString *path = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"we-random-%d.docx", getpid()]];
    int bad = 0, saves = 0;
    for (uint32_t round = 1; round <= 60 && !bad; round++) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        seed = round;
        NSMutableArray *body = [NSMutableArray arrayWithArray:WEParagraphsOfBody(MainPart(original))];
        [body removeLastObject]; // the section settings are not a paragraph one edits
        WEParagraph *settings = [WEParagraphsOfBody(MainPart(original)) lastObject];
        for (int step = 1; step <= 120 && !bad; step++) {
            Edit(body);
            for (WEParagraph *p in body) {
                NSString *problem = Problem(p);
                if (problem) {
                    NSLog(@"round %u step %d: %@", round, step, problem);
                    bad = 1;
                    break;
                }
            }
            if (step % 40 || bad)
                continue;
            NSMutableArray *all = [NSMutableArray arrayWithArray:body];
            [all addObject:settings];
            NSError *error = nil;
            if (!WESaveParagraphs(original, all, path, nil, [NSDate date], &error)) {
                NSLog(@"round %u step %d: %@", round, step, error.localizedDescription);
                bad = 1;
                break;
            }
            saves++;
            NSArray *again = WEParagraphsOfBody(MainPart([NSData dataWithContentsOfFile:path]));
            bad = again.count != all.count;
            for (NSUInteger i = 0; !bad && i < all.count; i++) {
                WEParagraph *a = [all objectAtIndex:i], *b = [again objectAtIndex:i];
                bad = a.lock != b.lock || (!a.lock && ![a isEqualToParagraph:b]);
                if (bad)
                    NSLog(@"round %u step %d: paragraph %d reopens differently: %@ / %@", round,
                          step, (int)i,
                          [[[NSString alloc] initWithData:[a XMLData] encoding:4] autorelease],
                          [[[NSString alloc] initWithData:[b XMLData] encoding:4] autorelease]);
            }
        }
        [pool drain];
    }
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    RDAssertEqualInt(0, bad);
    RDAssertEqualInt(180, saves);
}
