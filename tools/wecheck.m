// wecheck [-o folder] file.docx...   (PLAN.md task 1.7, PC only)
// wecheck -l file.docx              prints each list item: label, tab, text
// wecheck -f out.docx picture.png   writes a new document using every kind of formatting
// Opens each file, saves it unchanged and with one edit, and reports what differs. Never writes to
// the input. Exit status 1 when a save breaks a promise: unchanged parts and blocks stay as they
// were.
#import <Foundation/Foundation.h>

#import "WEDocument.h"
#import "WEFormat.h"
#import "WENumbering.h"
#import "WEPackageZip.h"
#import "WEParagraphEdit.h"
#import "WEParts.h"
#import "WESaver.h"
#import "WEStyles.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static const char *const Refusals[] = {"none",
                                       "old .doc or password protected",
                                       "not a zip file",
                                       "damaged",
                                       "no main document",
                                       "several main documents",
                                       "not a Word document",
                                       "out of memory"};

static const char *const Reasons[] = {"signed",
                                      "macros",
                                      "template",
                                      "protected",
                                      "password to modify",
                                      "Strict format",
                                      "unusual namespace prefix",
                                      "other encoding"};

/// Number of entries whose content differs, or -1 when the entry lists differ.
static long DifferingEntries(RDZipArchive *a, RDZipArchive *b, NSString *mainName,
                             BOOL *mainDiffers) {
    if (![a.entryNames isEqualToArray:b.entryNames])
        return -1;
    long others = 0;
    *mainDiffers = NO;
    for (NSString *name in a.entryNames) {
        NSData *x = [a dataForEntry:name error:NULL];
        NSData *y = [b dataForEntry:name error:NULL];
        if (x && [x isEqualToData:y])
            continue;
        if ([name isEqualToString:mainName])
            *mainDiffers = YES;
        else
            others++;
    }
    return others;
}

/// A copy of the paragraph `bytes` with a marked run added at its end, or nil if it has no end tag.
static NSData *Marked(const uint8_t *bytes, size_t length) {
    static const char end[] = "</w:p>", run[] = "<w:r><w:t>[wecheck]</w:t></w:r>";
    size_t n = sizeof end - 1;
    if (length < n || memcmp(bytes + length - n, end, n) != 0)
        return nil;
    NSMutableData *out = [NSMutableData dataWithBytes:bytes length:length - n];
    [out appendBytes:run length:sizeof run - 1];
    [out appendBytes:end length:n];
    return out;
}

/// Builds every editable paragraph again from what we understood of it, saves, and checks that each
/// reads back the same. The result goes to a LibreOffice comparison.
static BOOL Rewrite(NSData *original, NSData *document, const WEBlockIndex *blocks, NSString *out) {
    static const char *const Locks[] = {"",      "not a paragraph", "tracked changes",
                                        "field", "unknown wrapper", "damaged"};
    NSArray *body = WEParagraphsOfBody(document);
    if (body.count != blocks->count)
        return NO;
    WEBodyPiece *pieces = calloc(body.count ? body.count : 1, sizeof *pieces);
    NSMutableArray *kept = [NSMutableArray array]; // the new bytes must outlive the save
    size_t locked[WELockDamaged + 1] = {0};
    size_t wrong = 0, atoms = 0;
    for (NSUInteger i = 0; i < body.count; i++) {
        WEParagraph *p = [body objectAtIndex:i];
        pieces[i].source = (long)i;
        locked[p.lock]++;
        if (p.lock)
            continue;
        atoms += p.atoms.count;
        NSData *xml = [p XMLData];
        if (![p isEqualToParagraph:[WEParagraph paragraphWithData:xml
                                                  preservingSpace:p.preservesSpace]])
            wrong++;
        [kept addObject:xml];
        pieces[i].bytes = (const uint8_t *)xml.bytes;
        pieces[i].length = xml.length;
    }
    printf("rewrite: %zu paragraphs rebuilt, %zu atoms, %zu read back differently", kept.count,
           atoms, wrong);
    for (int i = 1; i <= WELockDamaged; i++)
        if (locked[i])
            printf(", %zu kept as they are (%s)", locked[i], Locks[i]);
    NSError *error = nil;
    BOOL saved = WESaveDocument(original, pieces, body.count, out, nil, [NSDate date], &error);
    printf(saved ? "\n" : ", SAVE FAILED\n");
    free(pieces);
    return saved && !wrong;
}

/// Prints the label and text of every paragraph in a list, to compare with another program.
static BOOL PrintLists(NSString *path) {
    WEPackageResult result;
    RDZipArchive *archive = WEPackageCheckData([NSData dataWithContentsOfFile:path], &result);
    if (!archive)
        return NO;
    NSData *document = [archive dataForEntry:[NSString stringWithUTF8String:result.mainPart]
                                       error:NULL];
    WEPackageResultFree(&result);
    // shortcut: the usual part names; follow the relationships when the app needs these parts
    WEStyles *styles = [WEStyles stylesWithData:[archive dataForEntry:@"word/styles.xml" error:NULL]
                                          theme:[archive dataForEntry:@"word/theme/theme1.xml"
                                                                error:NULL]];
    WENumbering *numbering =
        [WENumbering numberingWithData:[archive dataForEntry:@"word/numbering.xml" error:NULL]];
    for (WEParagraph *p in WEParagraphsOfBody(document)) {
        if (p.lock == WELockNotParagraph)
            continue;
        WEParagraphLook *look = [styles layoutForParagraph:p.properties listLevel:nil];
        if (!look.numberingId)
            continue;
        NSString *label = [numbering nextLabelForList:look.numberingId level:look.numberingLevel];
        printf("%s\t%s\n", [label UTF8String], [p.text UTF8String]);
    }
    return YES;
}

/// Edits the document as typing would, with every operation, saves it and opens the result again:
/// the owner opens this one in real Word.
static BOOL Operate(NSData *original, NSData *document, NSString *out) {
    NSMutableArray *body = [NSMutableArray arrayWithArray:WEParagraphsOfBody(document)];
    NSUInteger i = body.count / 2;
    for (; i < body.count; i++) {
        WEParagraph *p = [body objectAtIndex:i];
        if (!p.lock && p.text.length > 30 && !p.atoms.count && ![p endsSection])
            break;
    }
    if (i == body.count) {
        printf("operations: no plain paragraph to work on, skipped\n");
        return YES;
    }
    WEParagraph *p = [body objectAtIndex:i];
    [p insertText:@"[bold] " atIndex:0];
    [p setRunProperty:@"w:b" element:@"<w:b/>" range:NSMakeRange(0, 6)];
    WEParagraph *rest = [p splitAtIndex:p.text.length / 2];
    [rest insertText:@"[new paragraph, centred] " atIndex:0];
    [rest setProperty:@"w:jc" element:@"<w:jc w:val=\"center\"/>"];
    [body insertObject:rest atIndex:i + 1];
    NSError *error = nil;
    BOOL saved = WESaveParagraphs(original, body, out, nil, [NSDate date], &error);
    RDZipArchive *archive = [RDZipArchive archiveAtPath:out error:NULL];
    NSUInteger reopened =
        WEParagraphsOfBody([archive dataForEntry:@"word/document.xml" error:NULL]).count;
    BOOL ok = saved && reopened == body.count;
    printf("operations: %s, %lu blocks\n", ok ? "OK" : "WRONG", (unsigned long)reopened);
    return ok;
}

/// A document made the way the app makes one, with everything Phase 5 can add: for the owner to
/// open in real Word.
static BOOL Features(NSString *out, NSData *picture) {
    NSData *blank = WEBlankDocument();
    WEDocument *document = [WEDocument documentWithData:blank message:NULL];
    WEParts *parts = [WEParts partsOfDocument:blank];
    WEEditor *e = [[WEEditor alloc] initWithParagraphs:document.paragraphs];
    NSArray *lines = [NSArray
        arrayWithObjects:@"Formatting check", @"A heading", @"bold italic underline struck x2 H2O",
                         @"Big red Georgia highlighted", @"A link to a web page.", @"First bullet",
                         @"Second bullet", @"Inner bullet", @"Step one", @"Step two", @"Again one",
                         @"This paragraph is centred, with double line spacing.",
                         @"A picture follows.", @"", @"After a page break.", nil];
    [e replaceFrom:WEAt(0, 0) to:WEAt(0, 0) with:[lines componentsJoinedByString:@"\n"] typing:NO];
    [e setStyle:@"Title" from:WEAt(0, 0) to:WEAt(0, 0)];
    [e setStyle:@"Heading1" from:WEAt(1, 0) to:WEAt(1, 0)];
    WEStyles *styles = document.styles;
    const struct {
        WEToggle toggle;
        NSUInteger from, to;
    } marks[] = {{WEToggleBold, 0, 4},          {WEToggleItalic, 5, 11},
                 {WEToggleUnderline, 12, 21},   {WEToggleStrike, 22, 28},
                 {WEToggleSuperscript, 30, 31}, {WEToggleSubscript, 33, 34}};
    for (int i = 0; i < 6; i++)
        [e toggle:marks[i].toggle
              from:WEAt(2, marks[i].from)
                to:WEAt(2, marks[i].to)
            styles:styles];
    [e setRunProperties:@{@"w:sz" : @"<w:sz w:val=\"40\"/>"}
                   from:WEAt(3, 0)
                     to:WEAt(3, 3)
                joining:NO];
    [e setRunProperties:@{@"w:color" : @"<w:color w:val=\"C00000\"/>"}
                   from:WEAt(3, 4)
                     to:WEAt(3, 7)
                joining:NO];
    [e setRunProperties:@{
        @"w:rFonts" : @"<w:rFonts w:ascii=\"Georgia\" w:hAnsi=\"Georgia\" w:cs=\"Georgia\"/>"
    }
                   from:WEAt(3, 8)
                     to:WEAt(3, 15)
                joining:NO];
    [e setRunProperties:@{@"w:highlight" : @"<w:highlight w:val=\"yellow\"/>"}
                   from:WEAt(3, 16)
                     to:WEAt(3, 27)
                joining:NO];
    [e setLink:[parts linkTo:@"https://example.com/"] from:WEAt(4, 2) to:WEAt(4, 6)];
    int bullets = [parts listWithBullets:YES restart:NO];
    [e setList:bullets level:0 from:WEAt(5, 0) to:WEAt(6, 0)];
    [e setList:bullets level:1 from:WEAt(7, 0) to:WEAt(7, 0)];
    [e setList:[parts listWithBullets:NO restart:NO] level:0 from:WEAt(8, 0) to:WEAt(9, 0)];
    [e setList:[parts listWithBullets:NO restart:YES] level:0 from:WEAt(10, 0) to:WEAt(10, 0)];
    [e setAlignment:@"center" from:WEAt(11, 0) to:WEAt(11, 0)];
    [e setLineSpacing:480 from:WEAt(11, 0) to:WEAt(11, 0)];
    [e insertAtom:[parts pictureWith:picture extension:@"png" width:120 height:120] at:WEAt(13, 0)];
    [e insertAtom:[@"<w:br w:type=\"page\"/>" dataUsingEncoding:NSUTF8StringEncoding]
               at:WEAt(14, 0)];
    NSError *error = nil;
    BOOL saved = WESaveParagraphsAndParts(blank, e.paragraphs, parts.changed, out, nil,
                                          [NSDate date], &error);
    printf("%s\n", saved ? "written" : [[error localizedDescription] UTF8String]);
    return saved;
}

static BOOL CheckFile(NSString *path, NSString *folder) {
    printf("== %s\n", [[path lastPathComponent] UTF8String]);
    NSData *original = [NSData dataWithContentsOfFile:path];
    if (!original) {
        printf("cannot read the file\n");
        return NO;
    }
    WEPackageResult result;
    RDZipArchive *archive = WEPackageCheckData(original, &result);
    if (!archive) {
        printf("refused: %s %s\n", Refusals[result.refusal], result.damagedPart);
        WEPackageResultFree(&result);
        return YES; // a refusal writes nothing
    }
    NSString *mainName =
        WEPackageEntryName(archive, [NSString stringWithUTF8String:result.mainPart]);
    NSData *document = [archive dataForEntry:mainName error:NULL];
    size_t kinds[WEBlockOther + 1] = {0};
    for (size_t i = 0; i < result.blocks.count; i++)
        kinds[result.blocks.blocks[i].kind]++;
    printf("main part %s, %lu bytes, %lu entries\n", [mainName UTF8String],
           (unsigned long)document.length, (unsigned long)archive.entryNames.count);
    printf("blocks: %zu paragraphs, %zu tables, %zu section, %zu markers, %zu other\n",
           kinds[WEBlockParagraph], kinds[WEBlockTable], kinds[WEBlockSection],
           kinds[WEBlockMarker], kinds[WEBlockOther]);
    if (result.readOnlyReasons) {
        for (int i = 0; i < 8; i++)
            if (result.readOnlyReasons & (1u << i))
                printf("read only: %s\n", Reasons[i]);
        WEPackageResultFree(&result);
        return YES;
    }

    size_t count = result.blocks.count;
    WEBodyPiece *pieces = calloc(count ? count : 1, sizeof *pieces);
    for (size_t i = 0; i < count; i++)
        pieces[i].source = (long)i;
    NSString *stem = [[path lastPathComponent] stringByDeletingPathExtension];
    BOOL good = YES;
    size_t edited = count; // the paragraph the second save changes: the first one, from the middle
    NSData *changed = nil;
    for (size_t k = 0; k < count && !changed; k++) {
        size_t i = (count / 2 + k) % count;
        const WEBlock *block = result.blocks.blocks + i;
        if (block->kind != WEBlockParagraph)
            continue;
        changed = Marked((const uint8_t *)document.bytes + block->start, block->end - block->start);
        if (changed)
            edited = i;
    }
    for (int pass = 0; pass < 2; pass++) {
        if (pass == 1) {
            if (!changed) {
                printf("edit: no paragraph to edit, skipped\n");
                break;
            }
            pieces[edited].bytes = (const uint8_t *)changed.bytes;
            pieces[edited].length = changed.length;
        }
        NSString *out = [folder
            stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.%@.docx", stem,
                                                                      pass ? @"edited" : @"same"]];
        NSError *error = nil;
        if (!WESaveDocument(original, pieces, count, out, nil, [NSDate date], &error)) {
            printf("SAVE FAILED: %s\n", [[error localizedDescription] UTF8String]);
            good = NO;
            continue;
        }
        RDZipArchive *saved = [RDZipArchive archiveAtPath:out error:NULL];
        BOOL mainDiffers = NO;
        long others = DifferingEntries(archive, saved, mainName, &mainDiffers);
        NSData *after = [saved dataForEntry:mainName error:NULL];
        WEBlockIndex index;
        WEBlockIndexStatus status =
            WEBlockIndexBuild(&index, (const uint8_t *)after.bytes, after.length);
        size_t differing = 0;
        for (size_t i = 0; status == WEBlockIndexOK && i < count && index.count == count; i++) {
            const WEBlock *x = result.blocks.blocks + i, *y = index.blocks + i;
            if (x->end - x->start != y->end - y->start ||
                memcmp((const uint8_t *)document.bytes + x->start,
                       (const uint8_t *)after.bytes + y->start, x->end - x->start) != 0)
                differing++;
        }
        BOOL ok = others == 0 && status == WEBlockIndexOK && index.count == count &&
                  differing == (size_t)pass && mainDiffers == (pass == 1);
        printf("%s: %s (%ld other parts differ, main part %s, %zu blocks differ)\n",
               pass ? "one edit" : "no edit", ok ? "OK" : "WRONG", others,
               mainDiffers ? "differs" : "identical", differing);
        good = good && ok;
        WEBlockIndexFree(&index);
    }
    free(pieces);
    good =
        Rewrite(
            original, document, &result.blocks,
            [folder
                stringByAppendingPathComponent:[stem
                                                   stringByAppendingString:@".rewritten.docx"]]) &&
        good;
    good =
        Operate(
            original, document,
            [folder
                stringByAppendingPathComponent:[stem
                                                   stringByAppendingString:@".operations.docx"]]) &&
        good;
    WEPackageResultFree(&result);
    return good;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        NSString *folder = nil;
        int first = 1;
        if (argc == 4 && strcmp(argv[1], "-f") == 0)
            return Features([NSString stringWithUTF8String:argv[2]],
                            [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[3]]])
                       ? 0
                       : 1;
        if (argc == 3 && strcmp(argv[1], "-l") == 0)
            return PrintLists([NSString stringWithUTF8String:argv[2]]) ? 0 : 1;
        if (argc > 2 && strcmp(argv[1], "-o") == 0) {
            folder = [NSString stringWithUTF8String:argv[2]];
            first = 3;
        }
        if (first >= argc) {
            fprintf(stderr, "usage: wecheck [-o folder] file.docx...\n");
            return 2;
        }
        if (!folder) {
            char pattern[] = "/tmp/wecheck-XXXXXX";
            if (!mkdtemp(pattern))
                return 2;
            folder = [NSString stringWithUTF8String:pattern];
        }
        [[NSFileManager defaultManager] createDirectoryAtPath:folder
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:NULL];
        BOOL good = YES;
        for (int i = first; i < argc; i++)
            good = CheckFile([NSString stringWithUTF8String:argv[i]], folder) && good;
        printf("saved copies are in %s\n", [folder UTF8String]);
        return good ? 0 : 1;
    }
}
