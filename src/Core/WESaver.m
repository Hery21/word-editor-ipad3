#import "WESaver.h"
#import "WEPackageZip.h"
#import "WEZipRewrite.h"

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

NSString *const WESaveErrorDomain = @"WESaveErrorDomain";

void (*WESaveTestAfterWrite)(NSString *temporary) = NULL;

static BOOL Fail(WESaveError code, NSString *message, NSError **error) {
    if (error)
        *error = [NSError errorWithDomain:WESaveErrorDomain
                                     code:code
                                 userInfo:@{NSLocalizedDescriptionKey : message}];
    return NO;
}

/// The new zip, or nil. `*mainName` and `*mainData` get the main part it must hold.
static NSData *Build(NSData *original, const WEBodyPiece *pieces, size_t count,
                     NSDictionary *others, NSDate *date, NSString **mainName, NSData **mainData,
                     NSError **error) {
    WEPackageResult result;
    RDZipArchive *archive = WEPackageCheckData(original, &result);
    NSData *zip = nil;
    if (!archive) {
        Fail(WESaveErrorRefused, @"The original document cannot be opened", error);
    } else if (result.readOnlyReasons) {
        Fail(WESaveErrorReadOnly, @"This document can only be read", error);
    } else {
        NSString *name =
            WEPackageEntryName(archive, [NSString stringWithUTF8String:result.mainPart]);
        NSData *before = [archive dataForEntry:name error:error];
        uint8_t *bytes = NULL;
        size_t length = 0;
        if (!before) {
            // the zip's error says why
        } else if (WEBodyWrite((const uint8_t *)before.bytes, before.length, &result.blocks, pieces,
                               count, &bytes, &length) != WEBodyWriteOK) {
            Fail(WESaveErrorBadPieces, @"The changed text could not be written", error);
        } else {
            NSData *after = [NSData dataWithBytesNoCopy:bytes length:length freeWhenDone:YES];
            // An unchanged part is copied like the others, so nothing in the zip moves.
            NSMutableDictionary *parts = [NSMutableDictionary dictionaryWithDictionary:others];
            if (![after isEqualToData:before])
                [parts setObject:after forKey:name];
            zip = WEZipRewriteParts(archive, parts, date, error);
            *mainName = name;
            *mainData = after;
        }
    }
    WEPackageResultFree(&result);
    return zip;
}

/// Writes `data` to `path` and has it reach the storage before returning.
static BOOL WriteDurably(NSData *data, NSString *path) {
    int file = open([path fileSystemRepresentation], O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (file < 0)
        return NO;
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    size_t left = data.length;
    while (left > 0) {
        ssize_t written = write(file, bytes, left);
        if (written < 0 && errno == EINTR)
            continue;
        if (written <= 0)
            break;
        bytes += written;
        left -= (size_t)written;
    }
    BOOL ok = left == 0 && fsync(file) == 0;
    return close(file) == 0 && ok;
}

/// Reads the file back: it must open for editing, every entry must pass its checksum, and the main
/// part must be the one meant.
static BOOL ReadsBack(NSString *path, NSString *mainName, NSData *mainData, NSDictionary *others) {
    NSData *written = [NSData dataWithContentsOfFile:path];
    if (!written)
        return NO;
    WEPackageResult result;
    RDZipArchive *archive = WEPackageCheckData(written, &result);
    BOOL ok = archive && !result.readOnlyReasons;
    WEPackageResultFree(&result);
    for (NSString *name in archive.entryNames)
        ok = ok && [archive dataForEntry:name error:NULL] != nil;
    for (NSString *name in others)
        ok = ok && [[archive dataForEntry:name
                                    error:NULL] isEqualToData:[others objectForKey:name]];
    return ok && [[archive dataForEntry:mainName error:NULL] isEqualToData:mainData];
}

/// A version is named after the moment it was replaced, in milliseconds: "1798000000000.docx".
static BOOL IsVersionName(NSString *name) {
    NSCharacterSet *others =
        [[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet];
    return name.length == 18 && [name hasSuffix:@".docx"] &&
           [[name substringToIndex:13] rangeOfCharacterFromSet:others].location == NSNotFound;
}

static BOOL KeepVersion(NSString *path, NSString *versions, NSDate *date) {
    NSFileManager *files = [NSFileManager defaultManager];
    if (![files fileExistsAtPath:path])
        return YES;
    if (![files createDirectoryAtPath:versions
            withIntermediateDirectories:YES
                             attributes:nil
                                  error:NULL])
        return NO;
    NSString *name = [NSString
        stringWithFormat:@"%013lld.docx", (long long)([date timeIntervalSince1970] * 1000)];
    NSString *version = [versions stringByAppendingPathComponent:name];
    // One already there is an older state: keep it.
    return [files fileExistsAtPath:version] || [files copyItemAtPath:path
                                                              toPath:version
                                                               error:NULL];
}

static void DropOldVersions(NSString *versions) {
    NSFileManager *files = [NSFileManager defaultManager];
    NSMutableArray *kept = [NSMutableArray array];
    for (NSString *name in [files contentsOfDirectoryAtPath:versions error:NULL])
        if (IsVersionName(name))
            [kept addObject:name];
    [kept sortUsingSelector:@selector(compare:)];
    for (NSUInteger i = 0; i + WEVersionsKept < kept.count; i++)
        [files removeItemAtPath:[versions stringByAppendingPathComponent:[kept objectAtIndex:i]]
                          error:NULL];
}

static BOOL Save(NSData *original, const WEBodyPiece *pieces, size_t count, NSDictionary *others,
                 NSString *path, NSString *versions, NSDate *date, NSError **error) {
    NSString *mainName = nil;
    NSData *mainData = nil;
    NSData *zip = Build(original, pieces, count, others, date, &mainName, &mainData, error);
    if (!zip)
        return NO;
    NSString *temporary = [path stringByAppendingString:@".saving"];
    BOOL saved = NO;
    BOOL written = WriteDurably(zip, temporary);
    if (written && WESaveTestAfterWrite)
        WESaveTestAfterWrite(temporary);
    if (!written)
        Fail(WESaveErrorIO, @"Could not write the document", error);
    else if (!ReadsBack(temporary, mainName, mainData, others))
        Fail(WESaveErrorVerify, @"The written document did not read back correctly", error);
    else if (versions && !KeepVersion(path, versions, date))
        Fail(WESaveErrorIO, @"Could not keep the old version", error);
    else if (rename([temporary fileSystemRepresentation], [path fileSystemRepresentation]) != 0)
        Fail(WESaveErrorIO, @"Could not replace the document", error);
    else
        saved = YES;
    if (!saved)
        unlink([temporary fileSystemRepresentation]);
    else if (versions)
        DropOldVersions(versions);
    return saved;
}

BOOL WESaveDocument(NSData *original, const WEBodyPiece *pieces, size_t count, NSString *path,
                    NSString *versions, NSDate *date, NSError **error) {
    return Save(original, pieces, count, nil, path, versions, date, error);
}

BOOL WESaveParagraphs(NSData *original, NSArray<WEParagraph *> *paragraphs, NSString *path,
                      NSString *versions, NSDate *date, NSError **error) {
    return WESaveParagraphsAndParts(original, paragraphs, nil, path, versions, date, error);
}

BOOL WESaveParagraphsAndParts(NSData *original, NSArray<WEParagraph *> *paragraphs,
                              NSDictionary<NSString *, NSData *> *parts, NSString *path,
                              NSString *versions, NSDate *date, NSError **error) {
    NSUInteger count = paragraphs.count;
    NSMutableData *pieces = [NSMutableData dataWithLength:(count + 1) * sizeof(WEBodyPiece)];
    WEBodyPiece *piece = (WEBodyPiece *)pieces.mutableBytes;
    NSMutableArray *kept = [NSMutableArray array]; // the new bytes must outlive the save
    for (WEParagraph *p in paragraphs) {
        piece->source = p.block;
        NSData *xml = p.block == WEBodyNew ? [p XMLData] : p.pristine ? nil : [p changedData];
        if (xml) {
            [kept addObject:xml];
            piece->bytes = (const uint8_t *)xml.bytes;
            piece->length = xml.length;
        }
        piece++;
    }
    return Save(original, (const WEBodyPiece *)pieces.bytes, count, parts, path, versions, date,
                error);
}
