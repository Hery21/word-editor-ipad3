#import "WETextStorage.h"

NS_ASSUME_NONNULL_BEGIN

/// A text view over a WETextStorage, with our undo in place of UITextView's own (PLAN.md D10).
@interface WETextView : UITextView
- (instancetype)initWithFrame:(CGRect)frame
                      storage:(WETextStorage *)storage
          nonContiguousLayout:(BOOL)nonContiguousLayout;
@property (nonatomic, readonly) WETextStorage *storage;
- (void)undoLastChange;
- (void)redoLastChange;
/// YES if UITextView recorded undo of its own after all, which must not happen.
@property (nonatomic, readonly) BOOL systemCanUndo;
@end

NS_ASSUME_NONNULL_END
