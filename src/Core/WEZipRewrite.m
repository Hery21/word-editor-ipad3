#import "WEZipRewrite.h"

#include <stdlib.h>
#include <time.h>

NSString *const WEZipWriteErrorDomain = @"WEZipWriteErrorDomain";

static NSData *Failed(NSError *failure, NSError **error) {
    if (error)
        *error = failure;
    return nil;
}

static NSError *WriteError(WEZipWriteStatus status, NSString *name) {
    NSString *message = name ? [NSString stringWithFormat:@"Could not write %@", name]
                             : @"Could not finish the zip";
    return [NSError errorWithDomain:WEZipWriteErrorDomain
                               code:status
                           userInfo:@{NSLocalizedDescriptionKey : message}];
}

NSData *WEZipRewrite(RDZipArchive *archive, NSString *replacedName, NSData *replacement,
                     NSDate *date, NSError **error) {
    NSError *failure = nil;
    if (replacedName && ![archive hasEntry:replacedName]) {
        [archive centralRecordForEntry:replacedName error:&failure]; // the usual "not found" error
        return Failed(failure, error);
    }
    time_t seconds = (time_t)[date timeIntervalSince1970];
    struct tm local;
    uint16_t modTime = 0, modDate = 0;
    if (localtime_r(&seconds, &local))
        WEZipDOSDateTime(local.tm_year + 1900, local.tm_mon + 1, local.tm_mday, local.tm_hour,
                         local.tm_min, local.tm_sec, &modTime, &modDate);

    WEZipWriter writer;
    WEZipWriterInit(&writer);
    for (NSString *name in archive.entryNames) {
        NSData *record = [archive centralRecordForEntry:name error:&failure];
        if (!record) {
            WEZipWriterFree(&writer);
            return Failed(failure, error);
        }
        WEZipWriteStatus status;
        if (replacedName && [name isEqualToString:replacedName]) {
            status = WEZipWriterAddDeflated(&writer, (const uint8_t *)record.bytes, record.length,
                                            modTime, modDate, (const uint8_t *)replacement.bytes,
                                            replacement.length);
        } else {
            NSData *stored = [archive rawDataForEntry:name info:NULL error:&failure];
            if (!stored) {
                WEZipWriterFree(&writer);
                return Failed(failure, error);
            }
            status = WEZipWriterAddCopy(&writer, (const uint8_t *)record.bytes, record.length,
                                        (const uint8_t *)stored.bytes, stored.length);
        }
        if (status != WEZipWriteOK) {
            WEZipWriterFree(&writer);
            return Failed(WriteError(status, name), error);
        }
    }
    uint8_t *bytes = NULL;
    size_t length = 0;
    WEZipWriteStatus status = WEZipWriterFinish(&writer, &bytes, &length);
    WEZipWriterFree(&writer);
    if (status != WEZipWriteOK)
        return Failed(WriteError(status, nil), error);
    return [NSData dataWithBytesNoCopy:bytes length:length freeWhenDone:YES];
}
