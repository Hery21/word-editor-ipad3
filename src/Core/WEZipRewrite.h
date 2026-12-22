// Builds the new .docx zip for the saver (PLAN.md 6.4 step 4, task 1.5): every entry of the
// original in its order, copied still compressed, except the one part that changed.
#import <Foundation/Foundation.h>

#import "RDZipArchive.h"
#import "WEZipWriter.h"

NS_ASSUME_NONNULL_BEGIN

/// Errors from writing; the code is a WEZipWriteStatus. Errors from reading the original keep
/// RDZipErrorDomain.
extern NSString *const WEZipWriteErrorDomain;

/// A new zip holding every entry of `archive`, in its order, copied still compressed. When
/// `replacedName` is given, that entry's content becomes `replacement`, deflated and dated `date`
/// (local time); its name, extra field, comment and attributes stay. Returns nil with an error if
/// any entry cannot be copied faithfully.
NSData *_Nullable WEZipRewrite(RDZipArchive *archive, NSString *_Nullable replacedName,
                               NSData *_Nullable replacement, NSDate *date, NSError **error);

/// The same for several parts, each replaced, or added at the end when the archive has none of
/// that name.
NSData *_Nullable WEZipRewriteParts(RDZipArchive *archive,
                                    NSDictionary<NSString *, NSData *> *parts, NSDate *date,
                                    NSError **error);

NS_ASSUME_NONNULL_END
