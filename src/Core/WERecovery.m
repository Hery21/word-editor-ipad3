#import "WERecovery.h"

#import "WEPackageZip.h"
#import "WESaver.h"

#include <zlib.h>

NSString *WEFileStamp(NSData *file) {
    uLong sum = crc32(0, (const Bytef *)file.bytes, (uInt)file.length);
    return [NSString stringWithFormat:@"%lu-%08lx", (unsigned long)file.length, sum];
}

/// A run of saved paragraphs to keep.
static NSArray *Kept(NSUInteger from, NSUInteger count) {
    return [NSArray arrayWithObjects:[NSNumber numberWithUnsignedInteger:from],
                                     [NSNumber numberWithUnsignedInteger:count], nil];
}

NSData *WERecoveryData(NSString *stamp, NSArray<WEParagraph *> *saved,
                       NSArray<WEParagraph *> *current, NSDictionary<NSString *, NSData *> *parts) {
    NSUInteger old = saved.count, new = current.count;
    NSUInteger head = 0, tail = 0;
    while (head < old && head < new &&
           [saved objectAtIndex:head] == [ current objectAtIndex : head ])
        head++;
    while (tail < old - head && tail < new - head &&
           [saved objectAtIndex:old - 1 - tail] == [ current objectAtIndex : new - 1 - tail ])
        tail++;
    if (head + tail == old && old == new && !parts.count)
        return nil;
    // Between the two, a few paragraphs may still be the saved ones.
    NSMutableDictionary *where = [NSMutableDictionary dictionary];
    for (NSUInteger i = head; i < old - tail; i++)
        [where setObject:[NSNumber numberWithUnsignedInteger:i]
                  forKey:[NSValue valueWithNonretainedObject:[saved objectAtIndex:i]]];
    NSMutableArray *items = [NSMutableArray arrayWithObject:Kept(0, head)];
    for (NSUInteger i = head; i < new - tail; i++) {
        WEParagraph *p = [current objectAtIndex:i];
        NSNumber *known = [where objectForKey:[NSValue valueWithNonretainedObject:p]];
        [items addObject:known ? (id)Kept(known.unsignedIntegerValue, 1) : (id)[p XMLData]];
    }
    [items addObject:Kept(old - tail, tail)];
    NSDictionary *all =
        @{@"stamp" : stamp, @"items" : items, @"parts" : parts ? parts : [NSDictionary dictionary]};
    return [NSPropertyListSerialization dataWithPropertyList:all
                                                      format:NSPropertyListBinaryFormat_v1_0
                                                     options:0
                                                       error:NULL];
}

/// The saved file's paragraphs with the recovery applied, or nil if it does not fit them.
static NSArray *Apply(NSArray *items, NSArray *saved) {
    NSMutableArray *result = [NSMutableArray array];
    for (id item in items) {
        if ([item isKindOfClass:[NSData class]]) {
            WEParagraph *p = [WEParagraph paragraphWithData:item];
            if (p.lock == WELockDamaged)
                return nil;
            [result addObject:p];
            continue;
        }
        if (![item isKindOfClass:[NSArray class]] || [(NSArray *)item count] != 2)
            return nil;
        NSUInteger from = [[item objectAtIndex:0] unsignedIntegerValue];
        NSUInteger count = [[item objectAtIndex:1] unsignedIntegerValue];
        if (from > saved.count || count > saved.count - from)
            return nil;
        [result addObjectsFromArray:[saved subarrayWithRange:NSMakeRange(from, count)]];
    }
    return result;
}

BOOL WERecover(NSString *path, NSString *recovery, NSString *versions) {
    NSData *data = [NSData dataWithContentsOfFile:recovery];
    if (!data)
        return NO;
    NSData *file = [NSData dataWithContentsOfFile:path];
    id all = [NSPropertyListSerialization propertyListWithData:data
                                                       options:NSPropertyListImmutable
                                                        format:NULL
                                                         error:NULL];
    NSArray *paragraphs = nil;
    if (file && [all isKindOfClass:[NSDictionary class]] &&
        [[all objectForKey:@"stamp"] isEqual:WEFileStamp(file)]) {
        WEPackageResult result;
        RDZipArchive *archive = WEPackageCheckData(file, &result);
        if (archive) {
            NSString *main =
                WEPackageEntryName(archive, [NSString stringWithUTF8String:result.mainPart]);
            paragraphs = Apply([all objectForKey:@"items"],
                               WEParagraphsOfBody([archive dataForEntry:main error:NULL]));
        }
        WEPackageResultFree(&result);
    }
    NSFileManager *files = [NSFileManager defaultManager];
    NSDictionary *parts = paragraphs ? [all objectForKey:@"parts"] : nil;
    if (paragraphs &&
        !WESaveParagraphsAndParts(file, paragraphs, parts, path, versions, [NSDate date], NULL)) {
        // Keep it: it holds typing that is nowhere else. Set aside so it is not tried for ever.
        NSString *aside = [recovery stringByAppendingString:@".failed"];
        [files removeItemAtPath:aside error:NULL];
        [files moveItemAtPath:recovery toPath:aside error:NULL];
        return NO;
    }
    [files removeItemAtPath:recovery error:NULL];
    return paragraphs != nil;
}
