#import "WEEditSession.h"

NS_ASSUME_NONNULL_BEGIN

@interface WEEditSession (SelfTest)
/// When the PC has put a file called "selftest" in /WordEditor: edits the open document through the
/// text view, checking after every step that screen and paragraphs agree, then undoes everything.
/// Nothing is saved over the document. The report goes to /WordEditor/selftest.txt.
- (BOOL)runSelfTestIfAsked;
@end

NS_ASSUME_NONNULL_END
