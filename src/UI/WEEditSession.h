// An open document on screen (PLAN.md Phase 4): keeps the text view, the paragraphs and the map
// between them in step, and saves.
#import <UIKit/UIKit.h>

#import "WEDocumentStore.h"
#import "WEFormat.h"
#import "WEComments.h"
#import "WEHeaderFooter.h"
#import "WETextBuilder.h"
#import "WETextView.h"

NS_ASSUME_NONNULL_BEGIN

@protocol WEEditSessionDelegate <NSObject>
/// The text is about to change: take off anything laid over it.
- (void)sessionWillEdit;
/// Something could not be done; say why.
- (void)sessionRefused:(NSString *)why;
/// There are changes not yet in the file, or they have just been written.
- (void)sessionUnsaved:(BOOL)unsaved;
/// Undo or redo became possible or impossible.
- (void)sessionChanged;
@end

@interface WEEditSession : NSObject <UITextViewDelegate, NSTextStorageDelegate, WEClipboard>
- (instancetype)initWithTextView:(WETextView *)textView
                        document:(WEDocument *)document
                         builder:(WETextBuilder *)builder
                            data:(NSData *)data
                           store:(WEDocumentStore *)store
                      identifier:(NSString *)identifier;
@property (nonatomic, weak, nullable) id<WEEditSessionDelegate> delegate;
/// Adds a built stretch of the document to the end of the screen.
- (void)append:(WEBuiltText *)built;

@property (nonatomic, readonly) BOOL canUndo, canRedo;
- (void)undo;
- (void)redo;
/// Replaces a stretch of the screen's text, for find and replace. NO when refused.
- (BOOL)replace:(NSRange)range with:(NSString *)words;

/// The block at a character, and where a block starts.
- (NSUInteger)blockAt:(NSUInteger)index;
- (NSUInteger)startOfBlock:(NSUInteger)block;
- (NSArray<WEHeading *> *)headings;

/// Saves what has not been saved, now.
- (void)saveNow;
/// The same, but returns only when the file is written: for when the app is being left, and could
/// be closed at any moment.
- (void)saveBeforeLeaving;

#pragma mark - Formatting

@property (nonatomic, readonly) WEStyles *styles;
/// With nothing selected, this and setRun: apply to what is typed next.
- (void)toggle:(WEToggle)toggle;
- (void)setRun:(NSDictionary<NSString *, NSString *> *)properties;
- (void)clearFormatting;
- (void)setStyle:(NSString *)styleId;
- (void)setAlignment:(NSString *)alignment;
- (void)indentBy:(int)twips;
- (void)setLineSpacing:(int)line;
- (void)setSpaceAfter:(int)twips;
- (void)listWithBullets:(BOOL)bullets restart:(BOOL)restart;
- (void)changeListLevel:(int)step;
- (void)leaveList;
- (void)insertPageBreak;
/// Links the selection, or inserts the address and links that; nil takes a link away.
- (void)linkTo:(nullable NSString *)address;
- (void)insertPicture:(UIImage *)picture;
- (void)resizePicture:(double)scale;
@property (nonatomic, readonly) BOOL selectionHasLink, selectionIsPicture;

/// For the self test: nothing is written while YES.
@property (nonatomic) BOOL holdSaving;
/// What disagrees between the screen and the paragraphs, or nil.
- (nullable NSString *)mismatch;
/// A block whose paragraph can be edited and has at least `length` characters, from `block` on.
- (NSUInteger)editableBlockFrom:(NSUInteger)block length:(NSUInteger)length list:(BOOL)list;
#pragma mark - Footnotes and endnotes (D24)

/// Whether the character at `index` is the mark of a footnote or endnote.
- (BOOL)isNoteAt:(NSUInteger)index;
/// The note whose mark is at `index`, as text to show, and "Footnote" or "Endnote" in `title`.
/// It becomes the note that changeNoteTo: changes. nil when there is no note there.
- (nullable NSAttributedString *)noteAt:(NSUInteger)index title:(NSString *_Nullable *_Nullable)title;
/// Whether the note last shown can be edited here: plain paragraphs only, no list labels.
@property (nonatomic, readonly) BOOL noteIsEditable;
/// Gives the note last shown this text. Returns why not, or nil. Not part of Undo.
- (nullable NSString *)changeNoteTo:(NSString *)text;
/// A new, empty note of this kind, with its mark at the cursor.
- (void)insertNote:(WENoteKind)kind;

#pragma mark - Headers and footers (D25)

/// Those the sections name, in order.
- (NSArray<WEHeaderFooterReference *> *)headersAndFooters;
/// One as text to show; `*plain` says whether changeHeaderFooter:to: can work an edit out.
- (nullable NSAttributedString *)textOfHeaderFooter:(WEHeaderFooterReference *)reference
                                              plain:(nullable BOOL *)plain;
/// Gives it this text. Returns why not, or nil. Not part of Undo; saved like a note.
- (nullable NSString *)changeHeaderFooter:(WEHeaderFooterReference *)reference
                                       to:(NSString *)text;

#pragma mark - Comments (D26, D29)

/// The document's comments, in file order; one deleted here is left out while it stays deleted.
- (NSArray<WEComment *> *)comments;
/// The block where a comment's text starts, or NSNotFound.
- (NSUInteger)blockOfComment:(NSString *)identifier;
/// A new comment on the selected text, or a reply: another comment on `identifier`'s text.
/// Marking the text is one Undo step. Returns why not, or nil.
- (nullable NSString *)addComment:(NSString *)text
                           author:(NSString *)author
                         initials:(NSString *)initials
                       replyingTo:(nullable NSString *)identifier;
- (nullable NSAttributedString *)textOfComment:(NSString *)identifier plain:(nullable BOOL *)plain;
/// New words for a comment. Not part of Undo. Returns why not, or nil.
- (nullable NSString *)changeComment:(NSString *)identifier to:(NSString *)text;
/// Takes the comment's marks out of the text (one Undo step); the save then leaves it out.
- (nullable NSString *)removeComment:(NSString *)identifier;

/// Saves a copy to `path` and returns why it failed, or nil.
- (nullable NSString *)saveCopyTo:(NSString *)path;

@end

NS_ASSUME_NONNULL_END
