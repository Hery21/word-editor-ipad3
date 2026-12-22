#import "WEUndoLog.h"

/// "The `length` characters at `location` replaced `removed`."
@interface WEUndoStep : NSObject {
  @private
    NSUInteger _location;
    NSUInteger _length;
    NSAttributedString *_removed;
}
@property (nonatomic, assign) NSUInteger location;
@property (nonatomic, assign) NSUInteger length;
@property (nonatomic, copy) NSAttributedString *removed;
@end

@implementation WEUndoStep
@synthesize location = _location;
@synthesize length = _length;
@synthesize removed = _removed;
@end

static BOOL IsSpaceAt(NSString *string, NSUInteger index) {
    return [[NSCharacterSet whitespaceAndNewlineCharacterSet]
        characterIsMember:[string characterAtIndex:index]];
}

// shortcut: the log has no size limit, add one if long sessions show it in memory use.
@implementation WEUndoLog

- (instancetype)init {
    self = [super init];
    if (self) {
        _undoSteps = [[NSMutableArray alloc] init];
        _redoSteps = [[NSMutableArray alloc] init];
    }
    return self;
}

- (BOOL)canUndo {
    return _undoSteps.count > 0;
}

- (BOOL)canRedo {
    return _redoSteps.count > 0;
}

- (void)closeStep {
    _newestIsClosed = YES;
}

- (void)recordReplacing:(NSAttributedString *)removed
             atLocation:(NSUInteger)location
             withString:(NSString *)inserted {
    if (_applying || (removed.length == 0 && inserted.length == 0))
        return;
    [_redoSteps removeAllObjects];

    BOOL startsWord = removed.length == 0 && _endedWithSpace && !IsSpaceAt(inserted, 0);
    if (_newestIsClosed || startsWord ||
        ![self joinNewestStepReplacing:removed atLocation:location withLength:inserted.length]) {
        WEUndoStep *step = [[WEUndoStep alloc] init];
        step.location = location;
        step.length = inserted.length;
        step.removed = removed;
        [_undoSteps addObject:step];
    }
    _newestIsClosed = NO;
    _endedWithSpace = inserted.length > 0 && IsSpaceAt(inserted, inserted.length - 1);
}

- (BOOL)joinNewestStepReplacing:(NSAttributedString *)removed
                     atLocation:(NSUInteger)location
                     withLength:(NSUInteger)length {
    WEUndoStep *step = _undoSteps.lastObject;
    if (!step)
        return NO;
    NSUInteger end = location + removed.length;
    if (location >= step.location && end <= step.location + step.length) {
        step.length = step.length - removed.length + length;
        return YES;
    }
    BOOL continuesBackspacing = length == 0 && step.length == 0 && end == step.location;
    if (continuesBackspacing) {
        NSMutableAttributedString *both =
            [[NSMutableAttributedString alloc] initWithAttributedString:removed];
        [both appendAttributedString:step.removed];
        step.removed = both;
        step.location = location;
        return YES;
    }
    return NO;
}

- (NSRange)undoInText:(NSMutableAttributedString *)text {
    return [self moveStepFrom:_undoSteps to:_redoSteps inText:text];
}

- (NSRange)redoInText:(NSMutableAttributedString *)text {
    return [self moveStepFrom:_redoSteps to:_undoSteps inText:text];
}

/// Swaps the step's text with what is in its place now; the result is the step that goes back.
- (NSRange)moveStepFrom:(NSMutableArray *)source
                     to:(NSMutableArray *)destination
                 inText:(NSMutableAttributedString *)text {
    WEUndoStep *step = source.lastObject;
    if (!step)
        return NSMakeRange(NSNotFound, 0);
    NSRange current = NSMakeRange(step.location, step.length);
    NSAttributedString *restored = step.removed;
    NSAttributedString *replaced = [text attributedSubstringFromRange:current];

    _applying = YES;
    [text replaceCharactersInRange:current withAttributedString:restored];
    _applying = NO;

    step.length = restored.length;
    step.removed = replaced;
    [destination addObject:step];
    [source removeLastObject];
    [self closeStep];
    return NSMakeRange(step.location, step.length);
}

@end
