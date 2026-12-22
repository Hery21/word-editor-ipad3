// What was typed since the last save, written after every change, so that closing the app in the
// middle of typing loses nothing. A save takes a second or more; this takes milliseconds: it holds
// only the paragraphs that differ from the saved file, and which of the others to keep.
#import <Foundation/Foundation.h>

#import "WEParagraph.h"

NS_ASSUME_NONNULL_BEGIN

/// A short mark of a file's content, so a recovery is only ever applied to the file it belongs to.
NSString *WEFileStamp(NSData *file);

/// How to get from `saved`, the paragraphs of the file with this stamp, to `current`. Paragraphs
/// that are the same object are only referred to. `parts` are the other parts not yet in the file.
/// Nil when nothing differs.
NSData *_Nullable WERecoveryData(NSString *stamp, NSArray<WEParagraph *> *saved,
                                 NSArray<WEParagraph *> *current,
                                 NSDictionary<NSString *, NSData *> *_Nullable parts);

/// If there is a recovery at `recovery` that belongs to the document at `path`, saves it into the
/// document, keeping the old state in `versions`. The recovery is removed once it is in the file or
/// does not belong to it. Returns YES when changes were brought back.
BOOL WERecover(NSString *path, NSString *recovery, NSString *_Nullable versions);

NS_ASSUME_NONNULL_END
