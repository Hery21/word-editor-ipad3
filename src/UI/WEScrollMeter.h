#import <UIKit/UIKit.h>

/// Times the frames while a text view moves and adds them to a report the PC can fetch, so
/// "it feels slow" can be measured.
@interface WEScrollMeter : NSObject
- (instancetype)initWithTextView:(UITextView *)view;
/// Must be called before the meter is let go: the display link holds on to it.
- (void)stop;
/// Added to each line: what else was going on.
@property (nonatomic, copy) NSString *note;
/// Adds one line to /var/mobile/Media/WordEditor/scroll.txt.
- (void)log:(NSString *)line;
/// When the PC has put a file called "bench" there: scrolls the text by itself, as it is and then
/// plainly set, and reports both. Returns NO when there is no such file.
- (BOOL)runBenchmarkIfAsked;
@end
