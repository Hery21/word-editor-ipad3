#import "WEPackageZip.h"

#include <string.h>

/// The entry `name`, or one that differs only in case: part names are case-insensitive.
static NSString *EntryNamed(RDZipArchive *archive, NSString *name) {
    if ([archive hasEntry:name])
        return name;
    for (NSString *entry in archive.entryNames)
        if ([entry caseInsensitiveCompare:name] == NSOrderedSame)
            return entry;
    return nil;
}

/// `context` is an array holding the archive first, then every part read so far. Keeping the parts
/// there keeps their bytes alive until the check returns, under ARC as well as without it.
static int ReadEntry(void *context, const char *name, const uint8_t **bytes, size_t *length) {
    NSMutableArray *kept = (__bridge NSMutableArray *)context;
    RDZipArchive *archive = [kept objectAtIndex:0];
    NSString *wanted = [NSString stringWithUTF8String:name];
    if (!wanted)
        return -1;
    NSString *entry = EntryNamed(archive, wanted);
    if (!entry)
        return 0;
    NSData *data = [archive dataForEntry:entry error:NULL];
    if (!data)
        return -1;
    [kept addObject:data];
    *bytes = data.length ? (const uint8_t *)data.bytes : (const uint8_t *)"";
    *length = data.length;
    return 1;
}

RDZipArchive *WEPackageCheckData(NSData *data, WEPackageResult *result) {
    memset(result, 0, sizeof *result);
    if (WEPackageLooksLikeOldWord((const uint8_t *)data.bytes, data.length)) {
        result->refusal = WEPackageRefusalOldOrEncrypted;
        return nil;
    }
    NSError *error = nil;
    RDZipArchive *archive = [RDZipArchive archiveWithData:data error:&error];
    if (!archive) {
        BOOL notAZip =
            [error.domain isEqualToString:RDZipErrorDomain] && error.code == RDZipErrorNotAnArchive;
        result->refusal = notAZip ? WEPackageRefusalNotAZip : WEPackageRefusalDamaged;
        return nil;
    }
    NSMutableArray *kept = [NSMutableArray arrayWithObject:archive];
    WEPackageSource source = {(__bridge void *)kept, ReadEntry};
    WEPackageCheck(&source, result);
    return result->refusal == WEPackageRefusalNone ? archive : nil;
}
