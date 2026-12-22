#import "RDTest.h"
#import "WEUndoLog.h"

static NSMutableAttributedString *Text(NSString *string) {
    return [[NSMutableAttributedString alloc] initWithString:string];
}

/// Makes a change the way the text storage does, and records it.
static void Replace(WEUndoLog *log, NSMutableAttributedString *text, NSUInteger location,
                    NSUInteger length, NSString *inserted) {
    NSRange range = NSMakeRange(location, length);
    [log recordReplacing:[text attributedSubstringFromRange:range]
              atLocation:location
              withString:inserted];
    [text replaceCharactersInRange:range withString:inserted];
}

static void Type(WEUndoLog *log, NSMutableAttributedString *text, NSUInteger location,
                 NSString *typed) {
    for (NSUInteger i = 0; i < typed.length; i++)
        Replace(log, text, location + i, 0, [typed substringWithRange:NSMakeRange(i, 1)]);
}

RDTest(undoOnAnEmptyLogDoesNothing) {
    WEUndoLog *log = [[WEUndoLog alloc] init];
    NSMutableAttributedString *text = Text(@"abc");
    RDAssertTrue(!log.canUndo && !log.canRedo);
    RDAssertTrue([log undoInText:text].location == NSNotFound);
    RDAssertTrue([log redoInText:text].location == NSNotFound);
    RDAssertEqualObjects(@"abc", text.string);
}

RDTest(undoAndRedoOfAReplacement) {
    WEUndoLog *log = [[WEUndoLog alloc] init];
    NSMutableAttributedString *text = Text(@"one two three");
    Replace(log, text, 4, 3, @"2");
    RDAssertTrue(NSEqualRanges(NSMakeRange(4, 3), [log undoInText:text]));
    RDAssertEqualObjects(@"one two three", text.string);
    RDAssertTrue(!log.canUndo && log.canRedo);
    RDAssertTrue(NSEqualRanges(NSMakeRange(4, 1), [log redoInText:text]));
    RDAssertEqualObjects(@"one 2 three", text.string);
    RDAssertTrue(log.canUndo && !log.canRedo);
}

RDTest(undoOfTypingGoesWordByWord) {
    WEUndoLog *log = [[WEUndoLog alloc] init];
    NSMutableAttributedString *text = Text(@"[]");
    Type(log, text, 1, @"the quick  fox");
    [log undoInText:text];
    RDAssertEqualObjects(@"[the quick  ]", text.string);
    [log undoInText:text];
    RDAssertEqualObjects(@"[the ]", text.string);
    [log redoInText:text];
    RDAssertEqualObjects(@"[the quick  ]", text.string);
    [log undoInText:text];
    [log undoInText:text];
    RDAssertEqualObjects(@"[]", text.string);
    RDAssertTrue(!log.canUndo);
}

RDTest(undoTreatsTypingInTwoPlacesAsTwoSteps) {
    WEUndoLog *log = [[WEUndoLog alloc] init];
    NSMutableAttributedString *text = Text(@"....");
    Type(log, text, 4, @"b");
    Type(log, text, 0, @"a");
    [log undoInText:text];
    RDAssertEqualObjects(@"....b", text.string);
}

RDTest(undoGroupsRepeatedBackspaces) {
    WEUndoLog *log = [[WEUndoLog alloc] init];
    NSMutableAttributedString *text = Text(@"hello");
    Replace(log, text, 4, 1, @"");
    Replace(log, text, 3, 1, @"");
    Replace(log, text, 2, 1, @"");
    RDAssertTrue(NSEqualRanges(NSMakeRange(2, 3), [log undoInText:text]));
    RDAssertEqualObjects(@"hello", text.string);
    RDAssertTrue(!log.canUndo);
}

RDTest(undoGroupsACorrectionWithTheTypingItCorrects) {
    WEUndoLog *log = [[WEUndoLog alloc] init];
    NSMutableAttributedString *text = Text(@"[]");
    Type(log, text, 1, @"teh");
    Replace(log, text, 1, 3, @"the"); // autocorrect, or an input method composing
    Type(log, text, 4, @"n");
    Replace(log, text, 4, 1, @""); // backspace on a letter just typed
    [log undoInText:text];
    RDAssertEqualObjects(@"[]", text.string);
    [log redoInText:text];
    RDAssertEqualObjects(@"[the]", text.string);
}

RDTest(undoOfBackspacingPastTheTypedTextRestoresTheOldText) {
    WEUndoLog *log = [[WEUndoLog alloc] init];
    NSMutableAttributedString *text = Text(@"ab");
    Type(log, text, 2, @"c");
    Replace(log, text, 2, 1, @"");
    Replace(log, text, 1, 1, @"");
    while (log.canUndo)
        [log undoInText:text];
    RDAssertEqualObjects(@"ab", text.string);
    while (log.canRedo)
        [log redoInText:text];
    RDAssertEqualObjects(@"a", text.string);
}

RDTest(undoRestoresAttributes) {
    WEUndoLog *log = [[WEUndoLog alloc] init];
    NSMutableAttributedString *text = Text(@"plain");
    [text addAttribute:@"look" value:@"bold" range:NSMakeRange(1, 3)];
    NSAttributedString *before = [[NSAttributedString alloc] initWithAttributedString:text];
    Replace(log, text, 0, 5, @"x");
    [log undoInText:text];
    RDAssertTrue([text isEqualToAttributedString:before]);
}

RDTest(undoKeepsFormattingApartFromTheTypingAroundIt) {
    WEUndoLog *log = [[WEUndoLog alloc] init];
    NSMutableAttributedString *text = Text(@"");
    Type(log, text, 0, @"word");
    [log closeStep];
    NSRange all = NSMakeRange(0, 4);
    [log recordReplacing:[text attributedSubstringFromRange:all] atLocation:0 withString:@"word"];
    [text addAttribute:@"look" value:@"bold" range:all];
    [log closeStep];
    Type(log, text, 4, @"s");

    [log undoInText:text];
    RDAssertEqualObjects(@"word", text.string);
    RDAssertEqualObjects(@"bold", [text attribute:@"look" atIndex:0 effectiveRange:NULL]);
    [log undoInText:text];
    RDAssertEqualObjects(@"word", text.string);
    RDAssertTrue([text attribute:@"look" atIndex:0 effectiveRange:NULL] == nil);
    [log redoInText:text];
    RDAssertEqualObjects(@"bold", [text attribute:@"look" atIndex:0 effectiveRange:NULL]);
}

RDTest(aNewChangeClearsRedoAndStartsItsOwnStep) {
    WEUndoLog *log = [[WEUndoLog alloc] init];
    NSMutableAttributedString *text = Text(@"");
    Type(log, text, 0, @"a b");
    [log undoInText:text];
    RDAssertTrue(log.canRedo);
    Type(log, text, 2, @"c");
    RDAssertTrue(!log.canRedo);
    [log undoInText:text];
    RDAssertEqualObjects(@"a ", text.string);
}

RDTest(recordingWhatDidNotChangeAddsNoStep) {
    WEUndoLog *log = [[WEUndoLog alloc] init];
    [log recordReplacing:Text(@"") atLocation:0 withString:@""];
    RDAssertTrue(!log.canUndo);
}

RDTest(undoLogSurvivesRandomEditing) {
    unsigned seed = 7;
    for (int round = 0; round < 200; round++) {
        WEUndoLog *log = [[WEUndoLog alloc] init];
        NSMutableAttributedString *text = Text(@"some words to start with");
        for (int edit = 0; edit < 30; edit++) {
            seed = seed * 1103515245u + 12345u;
            unsigned r = seed >> 8;
            NSUInteger location = r % (text.length + 1);
            NSUInteger length = MIN((r >> 6) % 4, text.length - location);
            NSArray *choices = @[ @"", @"a", @" ", @"xyz", @"\n" ];
            Replace(log, text, location, length, [choices objectAtIndex:(r >> 9) % 5]);
            if (r % 11 == 0 && log.canUndo) {
                NSString *now = [NSString stringWithString:text.string];
                [log undoInText:text];
                [log redoInText:text];
                RDAssertEqualObjects(now, text.string);
            }
        }
        NSString *end = [NSString stringWithString:text.string];
        while (log.canUndo)
            [log undoInText:text];
        RDAssertEqualObjects(@"some words to start with", text.string);
        while (log.canRedo)
            [log redoInText:text];
        RDAssertEqualObjects(end, text.string);
    }
}

/// Reports every change to its log, the log's own ones included, like the app's text storage.
@interface WERecordingText : NSMutableAttributedString {
    NSMutableAttributedString *_text;
    WEUndoLog *_log;
}
@property (nonatomic, retain) WEUndoLog *log;
@end

@implementation WERecordingText
@synthesize log = _log;
- (instancetype)initWithString:(NSString *)string attributes:(NSDictionary *)attributes {
    // Not [super init...]: GNUstep's calls back here.
    _text = [[NSMutableAttributedString alloc] initWithString:string attributes:attributes];
    return self;
}
- (NSString *)string {
    return _text.string;
}
- (NSDictionary *)attributesAtIndex:(NSUInteger)index effectiveRange:(NSRangePointer)range {
    return [_text attributesAtIndex:index effectiveRange:range];
}
- (void)setAttributes:(NSDictionary *)attributes range:(NSRange)range {
    [_text setAttributes:attributes range:range];
}
- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)string {
    [_log recordReplacing:[_text attributedSubstringFromRange:range]
               atLocation:range.location
               withString:string];
    [_text replaceCharactersInRange:range withString:string];
}
@end

RDTest(undoDoesNotRecordItsOwnChanges) {
    WEUndoLog *log = [[WEUndoLog alloc] init];
    WERecordingText *text = [[WERecordingText alloc] initWithString:@"" attributes:nil];
    text.log = log;
    [text replaceCharactersInRange:NSMakeRange(0, 0) withString:@"abc"];
    [log undoInText:text];
    RDAssertEqualObjects(@"", text.string);
    RDAssertTrue(!log.canUndo && log.canRedo);
    [log redoInText:text];
    RDAssertEqualObjects(@"abc", text.string);
    RDAssertTrue(log.canUndo && !log.canRedo);
}
