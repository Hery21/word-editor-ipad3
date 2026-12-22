#import "WEUndoLog.h"

@implementation WEUndoLog
- (void)recordReplacing:(NSAttributedString *)removed
             atLocation:(NSUInteger)location
             withString:(NSString *)inserted {
}
- (void)closeStep {
}
- (BOOL)canUndo {
    return NO;
}
- (BOOL)canRedo {
    return NO;
}
- (NSRange)undoInText:(NSMutableAttributedString *)text {
    return NSMakeRange(NSNotFound, 0);
}
- (NSRange)redoInText:(NSMutableAttributedString *)text {
    return NSMakeRange(NSNotFound, 0);
}
@end
