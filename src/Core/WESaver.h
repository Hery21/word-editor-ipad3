// Saves a document without ever leaving a damaged file behind (PLAN.md 6.4, task 1.6): write beside
// the file, read it back and check it, keep the old version, then swap with one rename.
#import <Foundation/Foundation.h>

#import "WEBodyWriter.h"
#import "WEParagraph.h"

NS_ASSUME_NONNULL_BEGIN

/// Errors from saving. Errors from the zip keep their own domains.
extern NSString *const WESaveErrorDomain;

typedef enum {
    WESaveErrorRefused = 1, ///< the original cannot be opened
    WESaveErrorReadOnly,    ///< the original may only be read
    WESaveErrorBadPieces,   ///< WEBodyWrite refused the new body
    WESaveErrorVerify,      ///< the written file did not read back as meant
    WESaveErrorIO,          ///< a file or folder could not be written
} WESaveError;

/// How many old versions a versions folder keeps.
enum { WEVersionsKept = 5 };

/// Writes `original`, with its body rebuilt from `pieces`, to `path`. `original` is the file as it
/// was opened: every save of one session splices into the same bytes, so undoing an edit brings the
/// old bytes back. When `versions` is given and a file is already at `path`, that file is first
/// copied there; give it on the first save of a session. On failure the file at `path` is
/// untouched.
BOOL WESaveDocument(NSData *original, const WEBodyPiece *pieces, size_t count, NSString *path,
                    NSString *_Nullable versions, NSDate *date, NSError **error);

/// The same for the paragraphs on screen (PLAN.md 6.4 steps 1 and 2): each block of the body, in
/// order. One that says what it said before is written as its original bytes.
BOOL WESaveParagraphs(NSData *original, NSArray<WEParagraph *> *paragraphs, NSString *path,
                      NSString *_Nullable versions, NSDate *date, NSError **error);

/// The same, also writing other parts of the file (WEParts): replaced, or added when new.
BOOL WESaveParagraphsAndParts(NSData *original, NSArray<WEParagraph *> *paragraphs,
                              NSDictionary<NSString *, NSData *> *_Nullable parts, NSString *path,
                              NSString *_Nullable versions, NSDate *date, NSError **error);

/// Tests only: called with the written file before it is read back, to damage it.
extern void (*_Nullable WESaveTestAfterWrite)(NSString *temporary);

NS_ASSUME_NONNULL_END
