// Writes an imported document (WEImport.h) as a new .docx (PLAN.md D28, task 9.6). It starts from
// WEBlankDocument and adds pictures, lists and notes through WEParts, as editing does, so the new
// file is made of the same pieces the app already writes and reads.
#import <Foundation/Foundation.h>

#import "WEImport.h"

NS_ASSUME_NONNULL_BEGIN

/// The .docx bytes; nil if they could not be made. What the writer itself has to leave out, such
/// as a picture in a header, is added to `document.report`.
NSData *_Nullable WEDocxFromImport(WEImportDocument *document);

/// The XML of one paragraph, without notes or pictures, for the tests.
NSString *WEDocxParagraphXML(WEImportParagraph *paragraph);

/// The nearest of Word's highlight colours to RRGGBB, such as @"yellow".
NSString *WEDocxHighlightName(NSString *rgb);

NS_ASSUME_NONNULL_END
