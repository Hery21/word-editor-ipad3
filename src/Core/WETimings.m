#import "WETimings.h"

@implementation WETimings

- (instancetype)init {
    self = [super init];
    if (self)
        _samples = [[NSMutableArray alloc] init];
    return self;
}

- (void)add:(double)seconds {
    [_samples addObject:[NSNumber numberWithDouble:seconds]];
}

- (NSUInteger)count {
    return _samples.count;
}

- (double)percentile:(double)percent {
    if (_samples.count == 0)
        return 0;
    NSArray *sorted = [_samples sortedArrayUsingSelector:@selector(compare:)];
    NSUInteger rank = (NSUInteger)ceil(percent / 100 * sorted.count);
    return [[sorted objectAtIndex:MAX(rank, 1) - 1] doubleValue];
}

- (NSString *)summary {
    return [NSString stringWithFormat:@"n=%lu median=%.0f p95=%.0f max=%.0f ms",
                                      (unsigned long)self.count, [self percentile:50] * 1000,
                                      [self percentile:95] * 1000, [self percentile:100] * 1000];
}

@end
