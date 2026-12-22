#import "RDTest.h"
#import "WEDocumentStore.h"
#import "WETextMap.h"

#include <unistd.h>

/// "• ab\n" "" "cd\n" "\n": a list item, a block that shows nothing, a paragraph, an empty one.
static WETextMap *Map(void) {
    WETextMap *map = [[[WETextMap alloc] init] autorelease];
    const NSUInteger lengths[] = {5, 0, 3, 1}, decorations[] = {2, 0, 0, 0};
    [map replaceBlocks:NSMakeRange(0, 0) lengths:lengths decorations:decorations count:4];
    return map;
}

static BOOL At(WETextMap *map, NSUInteger index, NSUInteger block, NSUInteger offset) {
    WEPosition p = [map positionAt:index];
    return p.block == block && p.offset == offset;
}

RDTest(textMapTurnsScreenPlacesIntoParagraphPlaces) {
    WETextMap *map = Map();
    RDAssertEqualInt(4, map.count);
    RDAssertEqualInt(9, map.length);
    RDAssertTrue(At(map, 0, 0, 0) && At(map, 2, 0, 0) && At(map, 3, 0, 1) && At(map, 4, 0, 2));
    RDAssertTrue(At(map, 5, 2, 0) && At(map, 7, 2, 2) && At(map, 8, 3, 0));
    RDAssertTrue(At(map, 9, 3, 0) && At(map, 99, 3, 0)); // past the end
    RDAssertEqualInt(3, [map indexAt:WEAt(0, 1)]);
    RDAssertEqualInt(6, [map indexAt:WEAt(2, 1)]);
    RDAssertEqualInt(7, [map indexAt:WEAt(2, 99)]);
    RDAssertEqualInt(5, [map rangeOfBlock:2].location);
    RDAssertEqualInt(3, [map rangeOfBlock:2].length);
    RDAssertTrue([map rangeIsDecoration:NSMakeRange(1, 1)]);
    RDAssertTrue(![map rangeIsDecoration:NSMakeRange(1, 2)]);
    RDAssertTrue(![map rangeIsDecoration:NSMakeRange(5, 1)]);
}

RDTest(textMapReplacesBlocks) {
    WETextMap *map = Map();
    const NSUInteger lengths[] = {2, 4}, decorations[] = {0, 0};
    [map replaceBlocks:NSMakeRange(0, 2) lengths:lengths decorations:decorations count:2];
    RDAssertEqualInt(4, map.count);
    RDAssertEqualInt(10, map.length);
    RDAssertTrue(At(map, 2, 1, 0));
    [map replaceBlocks:NSMakeRange(0, 4) lengths:NULL decorations:NULL count:0];
    RDAssertEqualInt(0, map.length);
    RDAssertTrue(At(map, 3, 0, 0));
}

RDTest(storeListsAndRestoresVersions) {
    NSString *root = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"we-versions-%d", getpid()]];
    [[NSFileManager defaultManager] removeItemAtPath:root error:NULL];
    WEDocumentStore *store = [WEDocumentStore storeAtPath:root];
    NSString *folder = [root stringByAppendingPathComponent:@"Docs/x/versions"];
    [[NSFileManager defaultManager] createDirectoryAtPath:folder
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    NSString *current = [store pathOfDocument:@"x"];
    NSString *original = [[current stringByDeletingLastPathComponent]
        stringByAppendingPathComponent:@"original.docx"];
    [@"first" writeToFile:original atomically:NO encoding:NSUTF8StringEncoding error:NULL];
    [@"now" writeToFile:current atomically:NO encoding:NSUTF8StringEncoding error:NULL];
    for (NSString *name in @[ @"1000000000000.docx", @"1500000000000.docx", @"notes.txt" ])
        [name writeToFile:[folder stringByAppendingPathComponent:name]
               atomically:NO
                 encoding:NSUTF8StringEncoding
                    error:NULL];
    NSArray *versions = [store versionsOfDocument:@"x"];
    RDAssertEqualInt(3, versions.count);
    RDAssertEqualObjects(@"1500000000000.docx", [[versions objectAtIndex:0] lastPathComponent]);
    RDAssertEqualObjects(original, [versions lastObject]);
    RDAssertTrue([store restoreVersion:[versions lastObject] ofDocument:@"x"]);
    RDAssertEqualObjects(@"first", [NSString stringWithContentsOfFile:current
                                                             encoding:NSUTF8StringEncoding
                                                                error:NULL]);
    // What was there before the restore is itself a version now.
    NSString *newest = [[store versionsOfDocument:@"x"] objectAtIndex:0];
    RDAssertEqualObjects(@"now", [NSString stringWithContentsOfFile:newest
                                                           encoding:NSUTF8StringEncoding
                                                              error:NULL]);
    RDAssertTrue(![store restoreVersion:@"/nonexistent" ofDocument:@"x"]);
    [[NSFileManager defaultManager] removeItemAtPath:root error:NULL];
}
