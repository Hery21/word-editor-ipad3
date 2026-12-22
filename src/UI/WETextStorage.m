#import "WETextStorage.h"
#import "WEUndoLog.h"

@implementation WETextStorage {
    NSMutableAttributedString *_text;
}

- (instancetype)initWithText:(NSAttributedString *)text {
    self = [super init];
    if (self) {
        _text = [text mutableCopy];
        _undoLog = [[WEUndoLog alloc] init];
    }
    return self;
}

- (NSString *)string {
    return _text.string;
}

- (NSDictionary<NSString *, id> *)attributesAtIndex:(NSUInteger)index
                                     effectiveRange:(NSRangePointer)range {
    return [_text attributesAtIndex:index effectiveRange:range];
}

- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)string {
    [self.undoLog recordReplacing:[_text attributedSubstringFromRange:range]
                       atLocation:range.location
                       withString:string];
    [_text replaceCharactersInRange:range withString:string];
    [self edited:NSTextStorageEditedCharacters | NSTextStorageEditedAttributes
                 range:range
        changeInLength:(NSInteger)string.length - (NSInteger)range.length];
}

// Not recorded: UIKit calls this too, for its own font fixes. Our formatting uses formatRange:.
- (void)setAttributes:(NSDictionary<NSString *, id> *)attributes range:(NSRange)range {
    [_text setAttributes:attributes range:range];
    [self edited:NSTextStorageEditedAttributes range:range changeInLength:0];
}

- (void)formatRange:(NSRange)range changes:(void (^)(void))changes {
    [self.undoLog closeStep];
    [self.undoLog recordReplacing:[_text attributedSubstringFromRange:range]
                       atLocation:range.location
                       withString:[_text.string substringWithRange:range]];
    [self.undoLog closeStep];
    [self beginEditing];
    changes();
    [self endEditing];
}

@end
