#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Undo and redo for one attributed text. Every change is a replacement: some text went out, some
/// came in. A change of formatting is a replacement of the same length.
///
/// Typing is grouped by word: changes that continue the newest step join it, until a new word
/// starts. Changes inside the text that step just inserted (keyboard corrections, composing with an
/// input method, backspacing a typo) join it too.
@interface WEUndoLog : NSObject {
  @private
    NSMutableArray *_undoSteps;
    NSMutableArray *_redoSteps;
    BOOL _applying;
    BOOL _newestIsClosed;
    BOOL _endedWithSpace;
}

/// Call for each change, with the text that went out (attributes included) and the text that came
/// in. Ignored while the log itself is undoing or redoing. Clears what could be redone.
- (void)recordReplacing:(NSAttributedString *)removed
             atLocation:(NSUInteger)location
             withString:(NSString *)inserted;

/// The next change starts a new step, even if it continues this one. Call it around formatting.
- (void)closeStep;

@property (nonatomic, readonly) BOOL canUndo;
@property (nonatomic, readonly) BOOL canRedo;

/// Applies the newest step to `text`, which must hold what the log recorded. Returns the text put
/// back, for the selection; its location is NSNotFound if there was nothing to do.
- (NSRange)undoInText:(NSMutableAttributedString *)text;
- (NSRange)redoInText:(NSMutableAttributedString *)text;
@end

NS_ASSUME_NONNULL_END
