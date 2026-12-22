#import "WETextView.h"
#import "WEUndoLog.h"

@implementation WETextView

- (instancetype)initWithFrame:(CGRect)frame
                      storage:(WETextStorage *)storage
          nonContiguousLayout:(BOOL)nonContiguousLayout {
    NSLayoutManager *layoutManager = [[NSLayoutManager alloc] init];
    layoutManager.allowsNonContiguousLayout = nonContiguousLayout;
    NSTextContainer *container =
        [[NSTextContainer alloc] initWithSize:CGSizeMake(frame.size.width, CGFLOAT_MAX)];
    container.widthTracksTextView = YES;
    [layoutManager addTextContainer:container];
    [storage addLayoutManager:layoutManager];

    self = [super initWithFrame:frame textContainer:container];
    if (self)
        _storage = storage;
    return self;
}

// With no undo manager UITextView has nowhere to record its own undo.
- (NSUndoManager *)undoManager {
    return nil;
}

- (BOOL)systemCanUndo {
    return super.undoManager.canUndo;
}

- (void)undoLastChange {
    [self applyFromLog:^NSRange {
        return [self.storage.undoLog undoInText:self.storage];
    }];
}

- (void)redoLastChange {
    [self applyFromLog:^NSRange {
        return [self.storage.undoLog redoInText:self.storage];
    }];
}

- (void)applyFromLog:(NSRange (^)(void))change {
    [self unmarkText]; // finish what an input method is composing, or it would edit stale text
    // The keyboard keeps its own idea of the text around the cursor: tell it the text changed.
    [self.inputDelegate textWillChange:self];
    [self.storage beginEditing]; // one layout pass for the whole step
    NSRange restored = change();
    [self.storage endEditing];
    [self.inputDelegate textDidChange:self];
    if (restored.location == NSNotFound)
        return;
    self.selectedRange = NSMakeRange(NSMaxRange(restored), 0);
    [self scrollRangeToVisible:self.selectedRange];
}

- (NSArray<UIKeyCommand *> *)keyCommands {
    return @[
        [UIKeyCommand keyCommandWithInput:@"z"
                            modifierFlags:UIKeyModifierCommand
                                   action:@selector(undoLastChange)],
        [UIKeyCommand keyCommandWithInput:@"z"
                            modifierFlags:UIKeyModifierCommand | UIKeyModifierShift
                                   action:@selector(redoLastChange)],
    ];
}

@end
