#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, WESampleLook) {
    WESampleLookPlain,
    WESampleLookItalic,
    WESampleLookBold,
    WESampleLookSuperscript,
};

/// Generated text for speed tests, shaped like the long sample document (PLAN.md appendix B): every
/// second paragraph is empty, the others hold 490 characters in 19 runs. Always the same text for
/// the same size.
@interface WESampleText : NSObject {
  @private
    NSString *_string;
    NSUInteger _runCount;
}
- (instancetype)initWithParagraphCount:(NSUInteger)count;
/// Paragraphs, each ending in "\n".
@property (nonatomic, readonly) NSString *string;
@property (nonatomic, readonly) NSUInteger runCount;
/// Runs are in order and do not cover the paragraph ends.
- (NSRange)rangeOfRun:(NSUInteger)run;
- (WESampleLook)lookOfRun:(NSUInteger)run;
@end

NS_ASSUME_NONNULL_END
