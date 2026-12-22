#import <UIKit/UIKit.h>

/// Times the frames while a scroll view moves and writes them where the PC can fetch them, so
/// "it feels slow" can be measured.
@interface WEScrollMeter : NSObject
- (instancetype)initWithScrollView:(UIScrollView *)view;
/// Must be called before the meter is let go: the display link holds on to it.
- (void)stop;
/// Added to the report: what else was going on.
@property (nonatomic, copy) NSString *note;
@end
