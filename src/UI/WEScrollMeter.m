#import "WEScrollMeter.h"

#import <QuartzCore/QuartzCore.h>

static NSString *const kFolder = @"/var/mobile/Media/WordEditor";
static const NSUInteger kBenchFrames = 200;
static const CGFloat kBenchStep = 40; // points a frame: a quick flick

@implementation WEScrollMeter {
    __weak UITextView *_view;
    CADisplayLink *_link;
    CFTimeInterval _last;
    NSUInteger _frames, _slow, _verySlow, _bench;
    double _worst;
    BOOL _moving;
    NSAttributedString *_asItWas; // while the benchmark shows the plain setting
}

- (instancetype)initWithTextView:(UITextView *)view {
    self = [super init];
    if (self) {
        _view = view;
        _note = @"";
        _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(frame:)];
        [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    }
    return self;
}

- (void)stop {
    [_link invalidate];
    _link = nil;
}

- (void)log:(NSString *)line {
    NSLog(@"WE %@", line);
    NSString *path = [kFolder stringByAppendingPathComponent:@"scroll.txt"];
    NSString *before = [NSString stringWithContentsOfFile:path
                                                 encoding:NSUTF8StringEncoding
                                                    error:NULL];
    [[NSString stringWithFormat:@"%@%@\n", before ?: @"", line] writeToFile:path
                                                                 atomically:YES
                                                                   encoding:NSUTF8StringEncoding
                                                                      error:NULL];
}

- (BOOL)runBenchmarkIfAsked {
    NSString *flag = [kFolder stringByAppendingPathComponent:@"bench"];
    if (![[NSFileManager defaultManager] fileExistsAtPath:flag])
        return NO;
    [[NSFileManager defaultManager] removeItemAtPath:flag error:NULL];
    _view.contentOffset = CGPointZero;
    _view.userInteractionEnabled = NO;
    _bench = 1;
    _last = 0;
    return YES;
}

- (void)count:(double)seconds {
    _frames++;
    _slow += seconds > 0.025; // a frame missed
    _verySlow += seconds > 0.1;
    _worst = MAX(_worst, seconds);
}

- (void)report:(NSString *)what {
    [self log:[NSString stringWithFormat:@"%@: %lu frames, %lu late, %lu over 100 ms, worst %.0f "
                                         @"ms. %@",
                                         what, (unsigned long)_frames, (unsigned long)_slow,
                                         (unsigned long)_verySlow, _worst * 1000, self.note]];
    _frames = _slow = _verySlow = 0;
    _worst = 0;
}

- (void)frame:(CADisplayLink *)link {
    double seconds = _last ? link.timestamp - _last : 0;
    _last = link.timestamp;
    if (_bench) {
        [self benchmark:seconds];
        return;
    }
    BOOL moving = _view.dragging || _view.decelerating;
    if (moving && _moving)
        [self count:seconds];
    else if (!moving && _moving && _frames)
        [self report:@"by hand"];
    _moving = moving;
}

- (void)benchmark:(double)seconds {
    if (seconds)
        [self count:seconds];
    if (_frames < kBenchFrames) {
        _view.contentOffset = CGPointMake(0, _view.contentOffset.y + kBenchStep);
        return;
    }
    [self report:_bench == 1 ? @"auto, as it is" : @"auto, left aligned and single spaced"];
    _view.contentOffset = CGPointZero;
    _last = 0;
    if (_bench++ == 1) {
        // The same text set plainly: tells whether justifying and line spacing are the cost.
        NSTextStorage *storage = _view.textStorage;
        _asItWas = [storage copy];
        [storage enumerateAttribute:NSParagraphStyleAttributeName
                            inRange:NSMakeRange(0, storage.length)
                            options:0
                         usingBlock:^(NSParagraphStyle *style, NSRange range, BOOL *stop) {
                             NSMutableParagraphStyle *plain = [style mutableCopy];
                             plain.alignment = NSTextAlignmentLeft;
                             plain.lineHeightMultiple = 0;
                             [storage addAttribute:NSParagraphStyleAttributeName
                                             value:plain ?: [NSParagraphStyle defaultParagraphStyle]
                                             range:range];
                         }];
        [_view.layoutManager
            ensureLayoutForCharacterRange:NSMakeRange(0, MIN((NSUInteger)60000, storage.length))];
    } else {
        [_view.textStorage setAttributedString:_asItWas];
        _asItWas = nil;
        _view.userInteractionEnabled = YES;
        _bench = 0;
        [self log:@"benchmark done"];
    }
}

@end
