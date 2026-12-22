#import "WESpeedTestViewController.h"
#import "WESampleText.h"
#import "WETextView.h"
#import "WETimings.h"
#import "WEUndoLog.h"
#import <mach/mach.h>

static NSString *const kFolder = @"/var/mobile/Media/WordEditor";
static const NSUInteger kKeysPerPlace = 40;
static const NSTimeInterval kKeyInterval = 0.12; // a fast typist
static const CGFloat kScrollPerFrame = 40;       // points: a quick flick
static const NSUInteger kScrollFrames = 300;

typedef void (^WEDone)(void);

static double MegabytesInUse(void) {
    task_vm_info_data_t info;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &count) != KERN_SUCCESS)
        return -1;
    return info.phys_footprint / 1048576.0;
}

static NSAttributedString *StyledSample(NSUInteger paragraphs) {
    WESampleText *sample = [[WESampleText alloc] initWithParagraphCount:paragraphs];
    NSMutableParagraphStyle *spacing = [[NSMutableParagraphStyle alloc] init];
    spacing.lineSpacing = 3;
    spacing.paragraphSpacing = 6;
    NSArray *looks = @[
        @{NSFontAttributeName : [UIFont fontWithName:@"Georgia" size:17]},
        @{NSFontAttributeName : [UIFont fontWithName:@"Georgia-Italic" size:17]},
        @{NSFontAttributeName : [UIFont fontWithName:@"Georgia-Bold" size:17]},
        @{
            NSFontAttributeName : [UIFont fontWithName:@"Georgia" size:11],
            NSBaselineOffsetAttributeName : @6
        },
    ];
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc]
        initWithString:sample.string
            attributes:@{
                NSFontAttributeName : [UIFont fontWithName:@"Georgia" size:17],
                NSParagraphStyleAttributeName : spacing
            }];
    for (NSUInteger run = 0; run < sample.runCount; run++)
        [text addAttributes:looks[[sample lookOfRun:run]] range:[sample rangeOfRun:run]];
    return text;
}

@interface WESpeedTestViewController () <UITextViewDelegate>
@end

@implementation WESpeedTestViewController {
    WETextView *_textView;
    NSAttributedString *_original;
    NSMutableString *_report;
    WETimings *_handTimings; // nil while the automatic part runs
    CFTimeInterval _keyStart;
    CADisplayLink *_displayLink;
    WETimings *_frames;
    CFTimeInterval _lastFrame;
    WEDone _scrollDone;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor whiteColor];
    self.navigationItem.prompt = @"Starting...";
    self.navigationController.navigationBar.translucent = NO;
    self.navigationItem.rightBarButtonItems = @[
        [self buttonNamed:@"Check undo" action:@selector(checkUndo)],
        [self buttonNamed:@"Bold" action:@selector(makeBold)],
        [self buttonNamed:@"Redo" action:@selector(redo)],
        [self buttonNamed:@"Undo" action:@selector(undo)],
    ];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(keyboardChanged:)
                                                 name:UIKeyboardWillChangeFrameNotification
                                               object:nil];
    _report = [NSMutableString string];
}

- (UIBarButtonItem *)buttonNamed:(NSString *)name action:(SEL)action {
    return [[UIBarButtonItem alloc] initWithTitle:name
                                            style:UIBarButtonItemStylePlain
                                           target:self
                                           action:action];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_report.length > 0)
        return;
    [self log:@"speed test begins, %.0f MB", MegabytesInUse()];
    [self after:1
             do:^{
                 [self testParagraphs:300
                        nonContiguous:YES
                                 done:^{
                                     [self testParagraphs:1484
                                            nonContiguous:YES
                                                     done:^{
                                                         [self testParagraphs:1484
                                                                nonContiguous:NO
                                                                         done:^{
                                                                             [self handOver];
                                                                         }];
                                                     }];
                                 }];
             }];
}

- (void)after:(NSTimeInterval)seconds do:(WEDone)block {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), block);
}

- (void)log:(NSString *)format, ... NS_FORMAT_FUNCTION(1, 2) {
    va_list arguments;
    va_start(arguments, format);
    NSString *line = [[NSString alloc] initWithFormat:format arguments:arguments];
    va_end(arguments);
    NSLog(@"WE %@", line);
    [_report appendFormat:@"%@\n", line];
    self.navigationItem.prompt = line;
    // Written after every line, so a crash still leaves the results so far.
    [[NSFileManager defaultManager] createDirectoryAtPath:kFolder
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    NSError *error = nil;
    if (![_report writeToFile:[kFolder stringByAppendingPathComponent:@"speed-test.txt"]
                   atomically:YES
                     encoding:NSUTF8StringEncoding
                        error:&error])
        NSLog(@"WE could not write the report: %@", error);
}

/// The main thread's time to make a change and draw it. What the graphics chip does after is not
/// counted.
- (double)secondsFor:(WEDone)change {
    CFTimeInterval start = CACurrentMediaTime();
    change();
    [CATransaction flush];
    return CACurrentMediaTime() - start;
}

#pragma mark - The automatic part

- (void)testParagraphs:(NSUInteger)paragraphs nonContiguous:(BOOL)nonContiguous done:(WEDone)done {
    NSString *name = [NSString
        stringWithFormat:@"%lu %@", (unsigned long)paragraphs, nonContiguous ? @"lazy" : @"full"];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        CFTimeInterval start = CACurrentMediaTime();
        NSAttributedString *text = StyledSample(paragraphs);
        double build = CACurrentMediaTime() - start;
        dispatch_async(dispatch_get_main_queue(), ^{
            [self->_textView removeFromSuperview];
            self->_textView = nil;
            self->_original = text;
            double show = [self secondsFor:^{
                [self showText:text nonContiguous:nonContiguous];
            }];
            [self log:@"[%@] build %.0f ms, show %.0f ms, %.0f MB", name, build * 1000, show * 1000,
                      MegabytesInUse()];
            [self after:1
                     do:^{
                         [self typeIn:name
                               places:@[ @0, @0.5, @1 ]
                                 done:^{
                                     [self undoAllIn:name];
                                     [self scrollIn:name done:done];
                                 }];
                     }];
        });
    });
}

- (void)showText:(NSAttributedString *)text nonContiguous:(BOOL)nonContiguous {
    _textView = [[WETextView alloc] initWithFrame:self.view.bounds
                                          storage:[[WETextStorage alloc] initWithText:text]
                              nonContiguousLayout:nonContiguous];
    _textView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _textView.textContainerInset = UIEdgeInsetsMake(24, 60, 24, 60);
    _textView.delegate = self;
    [self.view addSubview:_textView];
    [_textView becomeFirstResponder];
}

- (void)typeIn:(NSString *)name places:(NSArray<NSNumber *> *)places done:(WEDone)done {
    if (places.count == 0) {
        done();
        return;
    }
    NSUInteger location =
        (NSUInteger)(places.firstObject.doubleValue * _textView.textStorage.length);
    double jump = [self secondsFor:^{
        self->_textView.selectedRange = NSMakeRange(location, 0);
        [self->_textView scrollRangeToVisible:self->_textView.selectedRange];
    }];
    WETimings *keys = [[WETimings alloc] init];
    [self typeKeysInto:keys
                  done:^{
                      [self log:@"[%@] at %.0f%%: jump %.0f ms, keys %@", name,
                                places.firstObject.doubleValue * 100, jump * 1000, keys.summary];
                      [self typeIn:name
                            places:[places subarrayWithRange:NSMakeRange(1, places.count - 1)]
                              done:done];
                  }];
}

- (void)typeKeysInto:(WETimings *)keys done:(WEDone)done {
    if (keys.count == kKeysPerPlace) {
        done();
        return;
    }
    // Letters and spaces, with a new paragraph and a backspace on the way.
    static NSString *const kTyped = @"some new words\n typed ";
    NSUInteger index = keys.count % (kTyped.length + 1);
    [keys add:[self secondsFor:^{
              if (index == kTyped.length)
                  [self->_textView deleteBackward];
              else
                  [self->_textView insertText:[kTyped substringWithRange:NSMakeRange(index, 1)]];
          }]];
    [self after:kKeyInterval
             do:^{
                 [self typeKeysInto:keys done:done];
             }];
}

- (void)undoAllIn:(NSString *)name {
    WETimings *steps = [[WETimings alloc] init];
    NSString *typed = [_textView.text copy];
    while (_textView.storage.undoLog.canUndo)
        [steps add:[self secondsFor:^{
                   [self->_textView undoLastChange];
               }]];
    BOOL undone = [_textView.text isEqualToString:_original.string];
    while (_textView.storage.undoLog.canRedo)
        [_textView redoLastChange];
    BOOL redone = [_textView.text isEqualToString:typed];
    [self log:@"[%@] undo all: %@, redo all: %@, steps %@, system undo: %@", name,
              undone ? @"PASS" : @"FAIL", redone ? @"PASS" : @"FAIL", steps.summary,
              _textView.systemCanUndo ? @"RECORDING" : @"off"];
}

- (void)scrollIn:(NSString *)name done:(WEDone)done {
    [_textView resignFirstResponder];
    _textView.contentOffset = CGPointZero;
    _frames = [[WETimings alloc] init];
    _lastFrame = 0;
    __weak typeof(self) weakSelf = self;
    _scrollDone = ^{
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf)
            return;
        [strongSelf log:@"[%@] scroll frames %@ (17 is smooth), %.0f MB", name,
                        strongSelf->_frames.summary, MegabytesInUse()];
        done();
    };
    _displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(scrollFrame:)];
    [_displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

- (void)scrollFrame:(CADisplayLink *)link {
    if (_lastFrame > 0)
        [_frames add:link.timestamp - _lastFrame];
    _lastFrame = link.timestamp;
    if (_frames.count == kScrollFrames) {
        [_displayLink invalidate];
        _displayLink = nil;
        _scrollDone();
        return;
    }
    CGPoint offset = _textView.contentOffset;
    offset.y += kScrollPerFrame;
    _textView.contentOffset = offset;
}

#pragma mark - By hand

- (void)handOver {
    [self log:@"automatic part done"];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSAttributedString *text = StyledSample(1484);
        dispatch_async(dispatch_get_main_queue(), ^{
            [self->_textView removeFromSuperview];
            self->_original = text;
            [self showText:text nonContiguous:YES];
            self->_handTimings = [[WETimings alloc] init];
            self.navigationItem.prompt = @"Done. Now type by hand, then tap Check undo.";
        });
    });
}

- (BOOL)textView:(UITextView *)textView
    shouldChangeTextInRange:(NSRange)range
            replacementText:(NSString *)text {
    _keyStart = CACurrentMediaTime();
    return YES;
}

- (void)textViewDidChange:(UITextView *)textView {
    if (!_handTimings)
        return;
    [CATransaction flush];
    [_handTimings add:CACurrentMediaTime() - _keyStart];
    if (_handTimings.count % 25 == 0)
        [self log:@"typed by hand: %@", _handTimings.summary];
}

- (void)undo {
    [_textView undoLastChange];
}

- (void)redo {
    [_textView redoLastChange];
}

- (void)makeBold {
    NSRange range = _textView.selectedRange;
    if (range.length == 0)
        return;
    WETextStorage *storage = _textView.storage;
    [storage formatRange:range
                 changes:^{
                     [storage addAttribute:NSFontAttributeName
                                     value:[UIFont fontWithName:@"Georgia-Bold" size:17]
                                     range:range];
                 }];
}

/// Undoes everything typed by hand and compares with the text as it was; then redoes it all.
- (void)checkUndo {
    if (_handTimings)
        [self undoAllIn:@"by hand"];
}

- (void)keyboardChanged:(NSNotification *)notification {
    CGRect keyboard = [notification.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGRect covered =
        CGRectIntersection([self.view convertRect:keyboard fromView:nil], self.view.bounds);
    UIEdgeInsets insets = UIEdgeInsetsMake(0, 0, CGRectGetHeight(covered), 0);
    _textView.contentInset = insets;
    _textView.scrollIndicatorInsets = insets;
}

@end
