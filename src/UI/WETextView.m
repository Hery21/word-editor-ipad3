#import "WETextView.h"

@implementation WETextView {
    CGPoint _touch;
    BOOL _touched;
}

- (void)aimAt:(CGPoint)point {
    _touch = point;
    _touched = YES;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.editable && !self.isFirstResponder)
        [self aimAt:point];
    return [super hitTest:point withEvent:event];
}

/// UITextView brings up the keyboard with the cursor where it last was, the top of the document at
/// first, and scrolls there, before the tap has its say. So the cursor is put where the finger was,
/// and the screen is held where it was.
- (BOOL)becomeFirstResponder {
    CGPoint place = self.contentOffset;
    BOOL became = [super becomeFirstResponder];
    if (!became || !self.editable || !_touched)
        return became;
    _touched = NO;
    UITextPosition *here = [self closestPositionToPoint:_touch];
    if (here)
        self.selectedTextRange = [self textRangeFromPosition:here toPosition:here];
    [self setContentOffset:place animated:NO];
    __weak WETextView *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf setContentOffset:place animated:NO];
    });
    return became;
}

// With no undo manager UITextView has nowhere to record its own undo.
- (NSUndoManager *)undoManager {
    return nil;
}

- (void)copy:(id)sender {
    [self.clipboard copySelection];
}

- (void)cut:(id)sender {
    [self.clipboard cutSelection];
}

- (void)paste:(id)sender {
    [self.clipboard pasteOverSelection];
}

- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
    if (action == @selector(paste:))
        return self.editable && [UIPasteboard generalPasteboard].string.length > 0;
    if (action == @selector(cut:))
        return self.editable && self.selectedRange.length > 0;
    return [super canPerformAction:action withSender:sender];
}

@end
