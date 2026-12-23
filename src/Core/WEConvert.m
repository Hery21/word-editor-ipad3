#import "WEConvert.h"

#import "WEDocument.h"
#import "WEDocxWriter.h"
#import "WEODTReader.h"
#import "WERTFReader.h"

const NSUInteger WEConvertLargest = 20 * 1024 * 1024;

BOOL WEIsConvertible(NSString *name) {
    NSString *extension = name.pathExtension.lowercaseString;
    return [extension isEqualToString:@"odt"] || [extension isEqualToString:@"rtf"];
}

NSData *WEConvertToDocx(NSData *data, NSString *name, NSString **report, NSString **why) {
    NSString *problem = nil;
    WEImportDocument *imported = nil;
    BOOL odt = [name.pathExtension.lowercaseString isEqualToString:@"odt"];
    if (data.length > WEConvertLargest)
        problem = @"The file is larger than 20 MB, too large to convert on this iPad.";
    else if (WELooksLikeRTF(data))
        imported = WEImportRTF(data, &problem);
    else if (odt)
        imported = WEImportODT(data, &problem);
    else
        problem = @"This is not an RTF file.";
    NSData *docx = imported ? WEDocxFromImport(imported) : nil;
    if (imported && !docx)
        problem = @"The converted copy could not be made.";
    if (docx) {
        NSString *refused = nil;
        WEDocument *check = [WEDocument documentWithData:docx message:&refused];
        if (!check || check.readOnlyMessage) {
            docx = nil;
            problem = @"The converted copy did not open for editing, so it was not kept.";
        }
    }
    if (!docx) {
        if (why)
            *why = problem ? problem : @"The file could not be converted.";
        return nil;
    }
    if (report)
        *report = [imported.report message];
    return docx;
}
