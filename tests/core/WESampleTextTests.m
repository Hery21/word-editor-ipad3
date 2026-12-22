#import "RDTest.h"
#import "WESampleText.h"

RDTest(sampleTextHasTheShapeOfTheLongDocument) {
    WESampleText *sample = [[WESampleText alloc] initWithParagraphCount:1484];
    NSArray *paragraphs = [sample.string componentsSeparatedByString:@"\n"];
    RDAssertEqualInt(1485, paragraphs.count); // the last piece, after the final "\n", is empty
    RDAssertEqualInt(490, [[paragraphs objectAtIndex:0] length]);
    RDAssertEqualInt(0, [[paragraphs objectAtIndex:1] length]);
    RDAssertEqualInt(742 * 19, sample.runCount);
}

RDTest(sampleTextRunsCoverTheTextAndNeighboursDiffer) {
    WESampleText *sample = [[WESampleText alloc] initWithParagraphCount:3];
    NSUInteger covered = 0, end = 0;
    for (NSUInteger run = 0; run < sample.runCount; run++) {
        NSRange range = [sample rangeOfRun:run];
        RDAssertTrue(range.location >= end);
        if (run % 19)
            RDAssertTrue([sample lookOfRun:run] != [sample lookOfRun:run - 1]);
        covered += range.length;
        end = NSMaxRange(range);
    }
    RDAssertEqualInt(2 * 490, covered);
    RDAssertEqualInt(sample.string.length - 1, end);
}
