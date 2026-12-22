#import "WESampleText.h"

@implementation WESampleText
@synthesize string = _string;
@synthesize runCount = _runCount;
- (instancetype)initWithParagraphCount:(NSUInteger)count {
    return [super init];
}
- (NSRange)rangeOfRun:(NSUInteger)run {
    return NSMakeRange(0, 0);
}
- (WESampleLook)lookOfRun:(NSUInteger)run {
    return WESampleLookPlain;
}
@end
