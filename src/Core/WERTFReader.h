// An .rtf file read into an import (PLAN.md D28, D30, task 9.6), with WERTFScan doing the reading.
// Lists become paragraphs that keep their bullet or number as text (D31's table); what is left out
// is counted in the document's report.
#import <Foundation/Foundation.h>

#import "WEImport.h"

NS_ASSUME_NONNULL_BEGIN

/// Nil with a message a person can read when the bytes are not RTF.
WEImportDocument *_Nullable WEImportRTF(NSData *data, NSString *_Nullable *_Nullable why);

/// Whether the bytes start like an RTF file, ignoring leading spaces.
BOOL WELooksLikeRTF(NSData *data);

NS_ASSUME_NONNULL_END
