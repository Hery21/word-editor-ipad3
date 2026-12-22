#import "WESelfTest.h"

#import <QuartzCore/QuartzCore.h>

static NSString *const kFolder = @"/var/mobile/Media/WordEditor";

typedef BOOL (^WEStepBlock)(void); // returns NO when it could not be done

@implementation WEEditSession (SelfTest)

/// The keyboard's part: ask, and let the text view make the change if it is left to it.
- (BOOL)type:(NSString *)text at:(NSRange)range in:(UITextView *)view {
    view.selectedRange = range;
    if (![self textView:view shouldChangeTextInRange:range replacementText:text])
        return YES;
    UITextPosition *start = [view positionFromPosition:view.beginningOfDocument
                                                offset:range.location];
    UITextPosition *end = [view positionFromPosition:start offset:range.length];
    [view replaceRange:[view textRangeFromPosition:start toPosition:end] withText:text];
    return YES;
}

- (BOOL)runSelfTestIfAsked {
    NSString *flag = [kFolder stringByAppendingPathComponent:@"selftest"];
    if (![[NSFileManager defaultManager] fileExistsAtPath:flag])
        return NO;
    [[NSFileManager defaultManager] removeItemAtPath:flag error:NULL];
    self.holdSaving = YES;
    // A moment for the caller to put the screen into editing.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       [self selfTest];
                   });
    return YES;
}

- (void)selfTest {
    UITextView *view = (UITextView *)[self valueForKey:@"view"];
    NSString *before = [view.text copy];
    NSMutableString *report = [NSMutableString string];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSMutableArray<WEStepBlock> *steps = [NSMutableArray array];
    void (^step)(NSString *, WEStepBlock) = ^(NSString *name, WEStepBlock block) {
        [names addObject:name];
        [steps addObject:[block copy]];
    };

    NSUInteger total = [self blockAt:before.length];
    NSUInteger places[] = {0, total / 2, total * 9 / 10};
    for (int i = 0; i < 4; i++) {
        BOOL list = i == 3;
        NSUInteger block = [self editableBlockFrom:list ? 0 : places[i] length:8 list:list];
        if (block == NSNotFound)
            continue;
        NSString *where = [NSString
            stringWithFormat:@"block %lu%@", (unsigned long)block, list ? @" (list)" : @""];
        NSUInteger (^at)(NSUInteger) = ^(NSUInteger offset) {
            return [self startOfBlock:block] + offset;
        };
        step([where stringByAppendingString:@": type"], ^{
            return [self type:@"abc " at:NSMakeRange(at(3), 0) in:view];
        });
        step([where stringByAppendingString:@": backspace"], ^{
            return [self type:@"" at:NSMakeRange(at(5), 1) in:view];
        });
        step([where stringByAppendingString:@": type at the start"], ^{
            return [self type:@"Z" at:NSMakeRange(at(0), 0) in:view];
        });
        step([where stringByAppendingString:@": replace a selection"], ^{
            return [self type:@"yy" at:NSMakeRange(at(2), 3) in:view];
        });
        step([where stringByAppendingString:@": return"], ^{
            return [self type:@"\n" at:NSMakeRange(at(4), 0) in:view];
        });
        step([where stringByAppendingString:@": join again"], ^{
            NSUInteger next = [self startOfBlock:block + 1];
            NSUInteger end = [self startOfBlock:block] + 4;
            return [self type:@"" at:NSMakeRange(end, next - end) in:view];
        });
        step([where stringByAppendingString:@": copy and paste"], ^{
            view.selectedRange = NSMakeRange(at(0), 6);
            [self copySelection];
            view.selectedRange = NSMakeRange(at(1), 0);
            [self pasteOverSelection];
            return YES;
        });
        if (list)
            step([where stringByAppendingString:@": backspace at the list item's start"], ^{
                return [self type:@"" at:NSMakeRange(at(0) - 1, 1) in:view];
            });
    }
    NSUInteger plain = [self editableBlockFrom:total / 3 length:20 list:NO];
    if (plain != NSNotFound) {
        NSUInteger (^at)(NSUInteger) = ^(NSUInteger offset) {
            return [self startOfBlock:plain] + offset;
        };
        NSArray<NSString *> *what = @[
            @"bold", @"italic off and on", @"size and colour", @"style", @"centre and double space",
            @"bullets", @"level in", @"numbers", @"leave the list", @"page break", @"link",
            @"picture", @"smaller picture", @"clear formatting"
        ];
        void (^select)(void) = ^{
            view.selectedRange = NSMakeRange(at(2), 6);
        };
        NSArray<WEStepBlock> *does = @[
            ^{
                select();
                [self toggle:WEToggleBold];
                return YES;
            },
            ^{
                select();
                [self toggle:WEToggleItalic];
                [self toggle:WEToggleItalic];
                return YES;
            },
            ^{
                select();
                [self setRun:@{
                    @"w:sz" : @"<w:sz w:val=\"32\"/>",
                    @"w:color" : @"<w:color w:val=\"C00000\"/>"
                }];
                return YES;
            },
            ^{
                select();
                [self setStyle:[self.styles paragraphStyleIds].firstObject];
                return YES;
            },
            ^{
                select();
                [self setAlignment:@"center"];
                [self setLineSpacing:480];
                return YES;
            },
            ^{
                select();
                [self listWithBullets:YES restart:NO];
                return YES;
            },
            ^{
                view.selectedRange = NSMakeRange(at(2), 0);
                [self changeListLevel:1];
                return YES;
            },
            ^{
                select();
                [self listWithBullets:NO restart:NO];
                return YES;
            },
            ^{
                select();
                [self leaveList];
                return YES;
            },
            ^{
                view.selectedRange = NSMakeRange(at(10), 0);
                [self insertPageBreak];
                return YES;
            },
            ^{
                select();
                [self linkTo:@"https://example.com/"];
                return self.selectionHasLink;
            },
            ^{
                view.selectedRange = NSMakeRange(at(1), 0);
                UIGraphicsBeginImageContextWithOptions(CGSizeMake(200, 100), YES, 1);
                [[UIColor orangeColor] setFill];
                UIRectFill(CGRectMake(0, 0, 200, 100));
                UIImage *picture = UIGraphicsGetImageFromCurrentImageContext();
                UIGraphicsEndImageContext();
                [self insertPicture:picture];
                return YES;
            },
            ^{
                view.selectedRange = NSMakeRange(at(1), 1);
                BOOL picture = self.selectionIsPicture;
                [self resizePicture:0.5];
                return picture;
            },
            ^{
                view.selectedRange = NSMakeRange(at(2), 8);
                [self clearFormatting];
                return YES;
            }
        ];
        for (NSUInteger i = 0; i < what.count; i++)
            step(what[i], does[i]);
    }
    step(@"undo everything", ^{
        while (self.canUndo)
            [self undo];
        return YES;
    });
    step(@"redo everything", ^{
        while (self.canRedo)
            [self redo];
        return YES;
    });
    step(@"save a copy", ^{
        CFTimeInterval began = CACurrentMediaTime();
        NSString *why = [self saveCopyTo:[kFolder stringByAppendingPathComponent:@"selftest.docx"]];
        [report appendFormat:@"saving took %.1f s%@\n", CACurrentMediaTime() - began,
                             why ? [@" and FAILED: " stringByAppendingString:why] : @""];
        return (BOOL)(why == nil);
    });
    step(@"undo everything again", ^{
        while (self.canUndo)
            [self undo];
        return (BOOL)[view.text isEqualToString:before];
    });
    [self run:0 of:steps named:names report:report view:view];
}

/// One step at a time, with a pause for what the text view does afterwards.
- (void)run:(NSUInteger)i
         of:(NSArray<WEStepBlock> *)steps
      named:(NSArray<NSString *> *)names
     report:(NSMutableString *)report
       view:(UITextView *)view {
    if (i == steps.count) {
        [report appendString:@"self test done\n"];
        self.holdSaving = NO;
        [report writeToFile:[kFolder stringByAppendingPathComponent:@"selftest.txt"]
                 atomically:YES
                   encoding:NSUTF8StringEncoding
                      error:NULL];
        return;
    }
    CFTimeInterval began = CACurrentMediaTime();
    BOOL done = steps[i]();
    double seconds = CACurrentMediaTime() - began;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       NSString *wrong = [self mismatch];
                       [report appendFormat:@"%@ %@ (%.0f ms)%@\n",
                                            done && !wrong ? @"ok  " : @"FAIL", names[i],
                                            seconds * 1000,
                                            wrong ? [@": " stringByAppendingString:wrong] : @""];
                       [report writeToFile:[kFolder stringByAppendingPathComponent:@"selftest.txt"]
                                atomically:YES
                                  encoding:NSUTF8StringEncoding
                                     error:NULL];
                       [self run:i + 1 of:steps named:names report:report view:view];
                   });
}

@end
