// Changes one property in a <w:rPr>, <w:pPr> or <w:numPr> by splicing its bytes, so everything else
// stays as it was (PLAN.md task 2.5). A new element goes where the schema wants it: Word can reject
// a file whose properties are out of order.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// The element `name`, such as "w:b", inside `properties`, or nil.
NSData *_Nullable WEPropertyElement(NSData *_Nullable properties, NSString *name);

/// `properties` with `name` set to `element`, or removed when `element` is nil. `container` is
/// "w:rPr", "w:pPr" or "w:numPr". Returns nil when nothing is left, and `properties` unchanged when
/// they cannot be read.
NSData *_Nullable WEPropertySet(NSData *_Nullable properties, NSString *container, NSString *name,
                                NSString *_Nullable element);

NS_ASSUME_NONNULL_END
