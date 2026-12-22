#import "WESampleText.h"

static const NSUInteger kRunsPerParagraph = 19;
static const NSUInteger kLongRuns = 15; // 15 runs of 26 characters, then 4 of 25: 490 in all
static const NSUInteger kShortRunLength = 25;
static const NSUInteger kParagraphLength = 490;
static const NSUInteger kPairLength = kParagraphLength + 2; // with its "\n" and the empty paragraph

@implementation WESampleText

@synthesize string = _string;
@synthesize runCount = _runCount;

- (instancetype)initWithParagraphCount:(NSUInteger)count {
    self = [super init];
    if (self) {
        NSString *words = @"It was a quiet morning, and the river moved slowly past the old "
                          @"stone houses while people walked to the market. ";
        NSString *paragraph = [@"" stringByPaddingToLength:kParagraphLength
                                                withString:words
                                           startingAtIndex:0];
        NSMutableString *string = [NSMutableString string];
        for (NSUInteger i = 0; i < count; i++)
            [string appendFormat:@"%@\n", i % 2 ? @"" : paragraph];
        _string = [string copy];
        _runCount = (count + 1) / 2 * kRunsPerParagraph;
    }
    return self;
}

- (NSRange)rangeOfRun:(NSUInteger)run {
    NSUInteger index = run % kRunsPerParagraph;
    NSUInteger start = run / kRunsPerParagraph * kPairLength;
    return NSMakeRange(start + index * kShortRunLength + MIN(index, kLongRuns),
                       kShortRunLength + (index < kLongRuns ? 1 : 0));
}

- (WESampleLook)lookOfRun:(NSUInteger)run {
    return run % kRunsPerParagraph % 4;
}

@end
