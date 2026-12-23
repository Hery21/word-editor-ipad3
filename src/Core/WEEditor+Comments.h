// Where a comment sits in the body (PLAN.md D26, task 9.4): a start and an end marker around the
// text, and Word's reference mark (an atom) after the end. Each is one Undo step.
#import "WEEditor.h"

NS_ASSUME_NONNULL_BEGIN

@interface WEEditor (WEComments)

/// Marks the text between the two places as commented by comment `identifier`. nil when refused.
- (nullable WEChange *)markComment:(NSString *)identifier
                              from:(WEPosition)from
                                to:(WEPosition)to;

/// Takes every marker and reference of the comment out of the body. nil when there are none.
- (nullable WEChange *)unmarkComment:(NSString *)identifier caret:(WEPosition)caret;

/// Where a comment's marked text starts and ends, for a reply on the same text (D29). NO when
/// either marker is missing or in a locked paragraph.
- (BOOL)placeOfComment:(NSString *)identifier from:(WEPosition *)from to:(WEPosition *)to;

@end

NS_ASSUME_NONNULL_END
