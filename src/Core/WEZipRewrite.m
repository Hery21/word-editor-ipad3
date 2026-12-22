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

/// A central directory record for a part the archive does not have yet.
static NSData *NewRecord(NSString *name) {
    NSData *utf8 = [name dataUsingEncoding:NSUTF8StringEncoding];
    uint8_t header[46] = {'P', 'K', 1, 2, 20, 0, 20, 0, 0, 0x08, 8, 0};
    header[28] = (uint8_t)utf8.length;
    header[29] = (uint8_t)(utf8.length >> 8);
    NSMutableData *record = [NSMutableData dataWithBytes:header length:sizeof header];
    [record appendData:utf8];
    return record;
}

NSData *WEZipRewriteParts(RDZipArchive *archive, NSDictionary<NSString *, NSData *> *parts,
                          NSDate *date, NSError **error) {
    NSError *failure = nil;
    time_t seconds = (time_t)[date timeIntervalSince1970];
    struct tm local;
    uint16_t modTime = 0, modDate = 0;
    if (localtime_r(&seconds, &local))
        WEZipDOSDateTime(local.tm_year + 1900, local.tm_mon + 1, local.tm_mday, local.tm_hour,
                         local.tm_min, local.tm_sec, &modTime, &modDate);

    NSMutableArray *names = [NSMutableArray arrayWithArray:archive.entryNames];
    for (NSString *name in [[parts allKeys] sortedArrayUsingSelector:@selector(compare:)])
        if (![archive hasEntry:name])
            [names addObject:name];
    WEZipWriter writer;
    WEZipWriterInit(&writer);
    for (NSString *name in names) {
        NSData *record = [archive hasEntry:name]
                             ? [archive centralRecordForEntry:name error:&failure]
                             : NewRecord(name);
        if (!record) {
            WEZipWriterFree(&writer);
            return Failed(failure, error);
        }
        NSData *replacement = [parts objectForKey:name];
        WEZipWriteStatus status;
        if (replacement) {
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

NSData *WEZipRewrite(RDZipArchive *archive, NSString *replacedName, NSData *replacement,
                     NSDate *date, NSError **error) {
    NSError *failure = nil;
    if (replacedName && ![archive hasEntry:replacedName]) {
        [archive centralRecordForEntry:replacedName error:&failure]; // the usual "not found" error
        return Failed(failure, error);
    }
    NSDictionary *parts = replacedName
                              ? [NSDictionary dictionaryWithObject:replacement forKey:replacedName]
                              : [NSDictionary dictionary];
    return WEZipRewriteParts(archive, parts, date, error);
}
