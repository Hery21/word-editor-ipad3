#import "WEScrollMeter.h"

#import <QuartzCore/QuartzCore.h>

@implementation WEScrollMeter {
    __weak UIScrollView *_view;
    CADisplayLink *_link;
    CFTimeInterval _last;
    NSUInteger _frames, _slow, _verySlow;
    double _worst;
    BOOL _moving;
}

- (instancetype)initWithScrollView:(UIScrollView *)view {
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

- (void)frame:(CADisplayLink *)link {
    BOOL moving = _view.dragging || _view.decelerating;
    if (moving && _moving) {
        double seconds = link.timestamp - _last;
        _frames++;
        _slow += seconds > 0.025; // a frame missed
        _verySlow += seconds > 0.1;
        _worst = MAX(_worst, seconds);
    } else if (!moving && _moving && _frames) {
        NSString *line = [NSString
            stringWithFormat:@"scrolled %lu frames: %lu late, %lu over 100 ms, worst %.0f ms. %@\n",
                             (unsigned long)_frames, (unsigned long)_slow, (unsigned long)_verySlow,
                             _worst * 1000, self.note];
        NSLog(@"WE %@", line);
        [line writeToFile:@"/var/mobile/Media/WordEditor/scroll.txt"
               atomically:YES
                 encoding:NSUTF8StringEncoding
                    error:NULL];
    }
    _moving = moving;
    _last = link.timestamp;
}

@end
