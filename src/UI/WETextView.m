#import "WETextView.h"

@implementation WETextView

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
