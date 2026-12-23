// An .odt file read into an import (PLAN.md D28, D30, task 9.6), with WEODTScan doing the reading:
// real lists, tables, notes, comments, pictures, and the first page style's header and footer.
#import <Foundation/Foundation.h>

#import "WEImport.h"

NS_ASSUME_NONNULL_BEGIN

/// Nil with a message a person can read when the file cannot be converted: not a zip, not a text
/// document, protected by a password, or damaged.
WEImportDocument *_Nullable WEImportODT(NSData *data, NSString *_Nullable *_Nullable why);

/// "2026-12-20T09:30:00.123" as Word writes a date, "2026-12-20T09:30:00Z"; nil when it is not one.
NSString *_Nullable WEODTCommentDate(NSString *date);

/// Up to three capitals from a name: "Ana Maria Bell" gives "AMB".
NSString *WEODTInitials(NSString *author);

NS_ASSUME_NONNULL_END
