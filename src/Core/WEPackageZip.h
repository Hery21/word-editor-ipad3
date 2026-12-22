// Runs the package check (WEPackageCheck.h) on a .docx held in memory: opens the zip, tells an old
// .doc or an encrypted file from a file that is no zip at all, and feeds the check the parts.
#import <Foundation/Foundation.h>

#import "RDZipArchive.h"
#import "WEPackageCheck.h"

NS_ASSUME_NONNULL_BEGIN

/// The archive's entry `name`, or one that differs only in case: part names are case-insensitive.
/// nil when there is none.
NSString *_Nullable WEPackageEntryName(RDZipArchive *archive, NSString *name);

/// Always fills `result`; call WEPackageResultFree afterwards. Returns the open archive when the
/// file was not refused, so the caller can read `result->mainPart`, which `result->blocks` indexes.
RDZipArchive *_Nullable WEPackageCheckData(NSData *data, WEPackageResult *result);

NS_ASSUME_NONNULL_END
