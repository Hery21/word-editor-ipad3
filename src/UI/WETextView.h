#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Copy, cut and paste go to whoever knows the document, so that formatting comes along.
@protocol WEClipboard <NSObject>
- (void)copySelection;
- (void)cutSelection;
- (void)pasteOverSelection;
@end

/// The document's text view. UITextView's own undo is off: ours works on paragraphs (D20).
@interface WETextView : UITextView
@property (nonatomic, weak, nullable) id<WEClipboard> clipboard;
/// Where the next keyboard should put the cursor, as if a finger had touched there.
- (void)aimAt:(CGPoint)point;
@end

NS_ASSUME_NONNULL_END
