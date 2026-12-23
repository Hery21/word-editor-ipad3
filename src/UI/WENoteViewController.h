// A footnote or endnote, shown in a pop-up next to its mark (PLAN.md D24, task 9.2). In reading
// mode it only shows the note; while editing, Cancel and Done (Done writes it to the document).
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface WENoteViewController : UIViewController

- (instancetype)initWithText:(NSAttributedString *)text
                       title:(NSString *)title
                    editable:(BOOL)editable;

/// Called once: with the new text after Done while editing, or nil (Cancel, or only reading).
@property (nonatomic, copy, nullable) void (^finished)(NSString *_Nullable changed);

@end

NS_ASSUME_NONNULL_END
