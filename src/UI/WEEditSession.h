// An open document on screen (PLAN.md Phase 4): keeps the text view, the paragraphs and the map
// between them in step, and saves.
#import <UIKit/UIKit.h>

#import "WEDocumentStore.h"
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

/// For the self test: nothing is written while YES.
@property (nonatomic) BOOL holdSaving;
/// What disagrees between the screen and the paragraphs, or nil.
- (nullable NSString *)mismatch;
/// A block whose paragraph can be edited and has at least `length` characters, from `block` on.
- (NSUInteger)editableBlockFrom:(NSUInteger)block length:(NSUInteger)length list:(BOOL)list;
/// Saves a copy to `path` and returns why it failed, or nil.
- (nullable NSString *)saveCopyTo:(NSString *)path;

@end

NS_ASSUME_NONNULL_END
