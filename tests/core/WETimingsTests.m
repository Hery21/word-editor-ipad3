#import "RDTest.h"
#import "WETimings.h"

static WETimings *TimingsOf(NSString *milliseconds) {
    WETimings *timings = [[WETimings alloc] init];
    for (NSString *value in [milliseconds componentsSeparatedByString:@" "])
        [timings add:value.doubleValue / 1000];
    return timings;
}

RDTest(timingsWithNoSamplesAreZero) {
    WETimings *timings = [[WETimings alloc] init];
    RDAssertEqualInt(0, timings.count);
    RDAssertTrue([timings percentile:95] == 0);
}

RDTest(timingsPercentileUsesNearestRankWhateverTheOrder) {
    WETimings *timings = TimingsOf(@"50 10 40 20 30");
    RDAssertTrue([timings percentile:0] == 0.010);
    RDAssertTrue([timings percentile:50] == 0.030);
    RDAssertTrue([timings percentile:61] == 0.040);
    RDAssertTrue([timings percentile:100] == 0.050);
}

RDTest(timingsSummaryIsInMilliseconds) {
    RDAssertEqualObjects(@"n=5 median=30 p95=50 max=50 ms", [TimingsOf(@"50 10 40 20 30") summary]);
}
