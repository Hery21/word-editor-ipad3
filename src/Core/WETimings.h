#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Collects durations, in seconds, and summarises them.
@interface WETimings : NSObject {
  @private
    NSMutableArray *_samples;
}
- (void)add:(double)seconds;
@property (nonatomic, readonly) NSUInteger count;
/// The nearest-rank percentile, 0...100: the smallest sample that at least `percent` % of the
/// samples do not exceed. 0 when there are no samples.
- (double)percentile:(double)percent;
/// "n=40 median=12 p95=30 max=41 ms"
- (NSString *)summary;
@end

NS_ASSUME_NONNULL_END
