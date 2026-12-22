#import <UIKit/UIKit.h>

@class WEUndoLog;

NS_ASSUME_NONNULL_BEGIN

/// The text being edited. Every change to its characters goes through one method here, whoever
/// makes it (keyboard, autocorrect, paste), so that is where undo is recorded.
@interface WETextStorage : NSTextStorage
- (instancetype)initWithText:(NSAttributedString *)text;
@property (nonatomic, readonly) WEUndoLog *undoLog;
/// Runs `changes`, which may only change attributes inside `range`, as one undo step.
- (void)formatRange:(NSRange)range changes:(void (^)(void))changes;
@end

NS_ASSUME_NONNULL_END
