// The document while it is being edited (PLAN.md Phase 4). The paragraphs are the truth: the screen
// mirrors them. A paragraph object is never changed once it is in the list — an edit puts a new one
// in its place — so undo keeps the old objects, and a save can read the list on another thread.
#import <Foundation/Foundation.h>

#import "WEParagraphEdit.h"

NS_ASSUME_NONNULL_BEGIN

/// A place in the document: a block, and a UTF-16 offset in its text.
typedef struct {
    NSUInteger block, offset;
} WEPosition;

static inline WEPosition WEAt(NSUInteger block, NSUInteger offset) {
    WEPosition p = {block, offset};
    return p;
}

/// What an edit did to the list: `removed` blocks at `first` became `inserted` blocks.
@interface WEChange : NSObject {
  @private
    NSUInteger _first, _removed, _inserted;
    WEPosition _caret;
}
@property (nonatomic, assign) NSUInteger first, removed, inserted;
@property (nonatomic, assign) WEPosition caret; ///< where the cursor belongs now
@end

@interface WEEditor : NSObject {
  @private
    NSMutableArray *_paragraphs, *_undo, *_redo;
    NSUInteger _changes;
}
- (instancetype)initWithParagraphs:(NSArray<WEParagraph *> *)paragraphs;

@property (nonatomic, retain, readonly) NSArray<WEParagraph *> *paragraphs;
/// Goes up with every change, undo and redo included: tells a saver there is something new.
@property (nonatomic, readonly) NSUInteger changes;

/// Why the text between two places may not be replaced, in words a person can read; nil if it may.
- (nullable NSString *)refusalFrom:(WEPosition)from to:(WEPosition)to;
/// Replaces it with `text`; each newline starts a paragraph. `typing` lets the change join the one
/// before it into one undo step, word by word. Nil when refused.
- (nullable WEChange *)replaceFrom:(WEPosition)from
                                to:(WEPosition)to
                              with:(NSString *)text
                            typing:(BOOL)typing;
/// Takes a paragraph out of its list.
- (nullable WEChange *)removeListFrom:(NSUInteger)block;

/// The formatted text between two places, to paste later.
- (NSArray<WEParagraph *> *)fragmentFrom:(WEPosition)from to:(WEPosition)to;
- (nullable WEChange *)replaceFrom:(WEPosition)from
                                to:(WEPosition)to
                      withFragment:(NSArray<WEParagraph *> *)fragment;
/// The words only, a newline between paragraphs.
- (NSString *)textFrom:(WEPosition)from to:(WEPosition)to;

@property (nonatomic, readonly) BOOL canUndo, canRedo;
- (nullable WEChange *)undo;
- (nullable WEChange *)redo;

@end

NS_ASSUME_NONNULL_END
