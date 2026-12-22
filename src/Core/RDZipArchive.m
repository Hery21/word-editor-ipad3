#import "RDZipArchive.h"
#import <zlib.h>

NSString *const RDZipErrorDomain = @"RDZipErrorDomain";

static const NSUInteger kMaxEntrySize = 256 * 1024 * 1024; // refuse zip bombs and lying headers

static NSError *ZipError(RDZipError code, NSString *message) {
    return [NSError errorWithDomain:RDZipErrorDomain
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey : message}];
}

static BOOL ReadU16(NSData *data, NSUInteger offset, uint16_t *value) {
    if (offset > data.length || data.length - offset < 2)
        return NO;
    const uint8_t *b = data.bytes;
    *value = (uint16_t)(b[offset] | (b[offset + 1] << 8));
    return YES;
}

static BOOL ReadU32(NSData *data, NSUInteger offset, uint32_t *value) {
    if (offset > data.length || data.length - offset < 4)
        return NO;
    const uint8_t *b = data.bytes;
    *value = (uint32_t)b[offset] | ((uint32_t)b[offset + 1] << 8) |
             ((uint32_t)b[offset + 2] << 16) | ((uint32_t)b[offset + 3] << 24);
    return YES;
}

@interface RDZipEntry : NSObject {
  @public
    uint16_t flags, method, modTime, modDate;
    uint32_t crc, compressedSize, uncompressedSize, localHeaderOffset;
    NSUInteger centralOffset, centralLength; ///< where its central directory record is
}
@end
@implementation RDZipEntry
@end

@implementation RDZipArchive

@synthesize entryNames = _entryNames;

+ (instancetype)archiveAtPath:(NSString *)path error:(NSError **)error {
#ifdef GNUSTEP
    // The host's Foundation has no mapped read; tests read the whole (small) file.
    NSData *data = [NSData dataWithContentsOfFile:path];
#else
    NSData *data = [NSData dataWithContentsOfFile:path
                                          options:NSDataReadingMappedIfSafe
                                            error:NULL];
#endif
    if (!data) {
        if (error)
            *error = ZipError(RDZipErrorIO, [NSString stringWithFormat:@"Could not read %@", path]);
        return nil;
    }
    return [self archiveWithData:data error:error];
}

+ (instancetype)archiveWithData:(NSData *)data error:(NSError **)error {
    RDZipArchive *archive = [[RDZipArchive alloc] init];
    NSError *parseError = [archive parseData:data];
    if (parseError) {
        if (error)
            *error = parseError;
        return nil;
    }
    return archive;
}

- (NSError *)parseData:(NSData *)data {
    // The end-of-central-directory record is at least 22 bytes and sits before an optional comment.
    if (data.length < 22)
        return ZipError(RDZipErrorNotAnArchive, @"Not a zip file");
    NSUInteger end = NSNotFound;
    NSUInteger lowest = data.length > 22 + 65535 ? data.length - 22 - 65535 : 0;
    for (NSUInteger i = data.length - 22 + 1; i-- > lowest;) {
        uint32_t signature;
        if (ReadU32(data, i, &signature) && signature == 0x06054b50) {
            end = i;
            break;
        }
    }
    if (end == NSNotFound)
        return ZipError(RDZipErrorNotAnArchive, @"Not a zip file");

    uint16_t count;
    uint32_t centralSize, centralOffset;
    if (!ReadU16(data, end + 10, &count) || !ReadU32(data, end + 12, &centralSize) ||
        !ReadU32(data, end + 16, &centralOffset)) {
        return ZipError(RDZipErrorTruncated, @"Truncated zip file");
    }
    if (count == 0xFFFF || centralSize == 0xFFFFFFFF || centralOffset == 0xFFFFFFFF)
        return ZipError(RDZipErrorUnsupported, @"ZIP64 is not supported");
    if ((uint64_t)centralOffset + centralSize > data.length)
        return ZipError(RDZipErrorTruncated, @"Truncated zip file");

    NSMutableArray *names = [NSMutableArray arrayWithCapacity:count];
    NSMutableDictionary *entries = [NSMutableDictionary dictionaryWithCapacity:count];
    NSUInteger position = centralOffset;
    for (uint16_t i = 0; i < count; i++) {
        uint32_t signature;
        uint16_t nameLength, extraLength, commentLength;
        RDZipEntry *entry = [[RDZipEntry alloc] init];
        if (!ReadU32(data, position, &signature) || signature != 0x02014b50)
            return ZipError(RDZipErrorCorruptEntry, @"Bad central directory");
        if (!ReadU16(data, position + 8, &entry->flags) ||
            !ReadU16(data, position + 10, &entry->method) ||
            !ReadU16(data, position + 12, &entry->modTime) ||
            !ReadU16(data, position + 14, &entry->modDate) ||
            !ReadU32(data, position + 16, &entry->crc) ||
            !ReadU32(data, position + 20, &entry->compressedSize) ||
            !ReadU32(data, position + 24, &entry->uncompressedSize) ||
            !ReadU16(data, position + 28, &nameLength) ||
            !ReadU16(data, position + 30, &extraLength) ||
            !ReadU16(data, position + 32, &commentLength) ||
            !ReadU32(data, position + 42, &entry->localHeaderOffset)) {
            return ZipError(RDZipErrorTruncated, @"Truncated zip file");
        }
        if (position + 46 + nameLength > data.length)
            return ZipError(RDZipErrorTruncated, @"Truncated zip file");
        NSData *nameBytes = [data subdataWithRange:NSMakeRange(position + 46, nameLength)];
        NSString *name = [[NSString alloc] initWithData:nameBytes encoding:NSUTF8StringEncoding]
                             ?: [[NSString alloc] initWithData:nameBytes
                                                      encoding:NSISOLatin1StringEncoding];
        entry->centralOffset = position;
        entry->centralLength = 46 + (NSUInteger)nameLength + extraLength + commentLength;
        [names addObject:name];
        [entries setObject:entry forKey:name];
        position += 46 + nameLength + extraLength + commentLength;
    }
    _data = data;
    _entryNames = [names copy];
    _entries = [entries copy];
    return nil;
}

- (BOOL)hasEntry:(NSString *)name {
    return [_entries objectForKey:name] != nil;
}

- (NSData *)dataForEntry:(NSString *)name error:(NSError **)error {
    RDZipEntry *entry = [_entries objectForKey:name];
    NSError *failure = nil;
    NSData *result = nil;
    if (!entry) {
        failure = ZipError(RDZipErrorEntryNotFound,
                           [NSString stringWithFormat:@"No entry named %@", name]);
    } else if (entry->flags & 1) {
        failure = ZipError(RDZipErrorUnsupported, @"Encrypted entries are not supported");
    } else if (entry->uncompressedSize > kMaxEntrySize || entry->compressedSize > kMaxEntrySize) {
        failure = ZipError(RDZipErrorUnsupported, @"Entry is too large");
    } else {
        result = [self readEntry:entry error:&failure];
    }
    if (!result && error)
        *error = failure;
    return result;
}

/// Raw deflate into exactly `size` bytes, or nil if the stream is damaged or the size is wrong.
- (NSData *)inflate:(NSData *)compressed expectedSize:(NSUInteger)size {
    if (size == 0)
        return [NSData data];
    NSMutableData *out = [NSMutableData dataWithLength:size];
    z_stream stream;
    memset(&stream, 0, sizeof stream);
    if (inflateInit2(&stream, -15) != Z_OK)
        return nil;
    stream.next_in = (Bytef *)compressed.bytes;
    stream.avail_in = (uInt)compressed.length;
    stream.next_out = out.mutableBytes;
    stream.avail_out = (uInt)size;
    int status = inflate(&stream, Z_FINISH);
    uLong produced = stream.total_out;
    inflateEnd(&stream);
    return status == Z_STREAM_END && produced == size ? out : nil;
}

/// An entry name is safe if it is relative and never steps up with "..".
static BOOL IsSafeEntryName(NSString *name) {
    if (name.length == 0 || [name hasPrefix:@"/"] ||
        [name rangeOfString:@"\\"].location != NSNotFound)
        return NO;
    // Includes NUL, which would cut the path short in C file APIs.
    if ([name rangeOfCharacterFromSet:[NSCharacterSet controlCharacterSet]].location != NSNotFound)
        return NO;
    for (NSString *part in [name componentsSeparatedByString:@"/"]) {
        if ([part isEqualToString:@".."])
            return NO;
    }
    return YES;
}

- (BOOL)extractToDirectory:(NSString *)directory error:(NSError **)error {
    for (NSString *name in _entryNames) {
        if (!IsSafeEntryName(name)) {
            if (error)
                *error = ZipError(RDZipErrorUnsafePath,
                                  [NSString stringWithFormat:@"Unsafe entry name: %@", name]);
            return NO;
        }
    }
    NSFileManager *files = [NSFileManager defaultManager];
    for (NSString *name in _entryNames) {
        NSString *path = [directory stringByAppendingPathComponent:name];
        NSError *failure = nil;
        if ([name hasSuffix:@"/"]) {
            if (![files createDirectoryAtPath:path
                    withIntermediateDirectories:YES
                                     attributes:nil
                                          error:&failure]) {
                if (error)
                    *error = ZipError(RDZipErrorIO,
                                      [NSString stringWithFormat:@"Could not create %@", path]);
                return NO;
            }
            continue;
        }
        NSData *data = [self dataForEntry:name error:&failure];
        if (!data) {
            if (error)
                *error = failure;
            return NO;
        }
        if (![files createDirectoryAtPath:[path stringByDeletingLastPathComponent]
                withIntermediateDirectories:YES
                                 attributes:nil
                                      error:NULL] ||
            ![data writeToFile:path atomically:YES]) {
            if (error)
                *error =
                    ZipError(RDZipErrorIO, [NSString stringWithFormat:@"Could not write %@", path]);
            return NO;
        }
    }
    return YES;
}

/// Where the entry's stored bytes are: after its local header, and inside the archive.
- (BOOL)storedRangeOfEntry:(RDZipEntry *)entry range:(NSRange *)range error:(NSError **)error {
    uint32_t signature;
    uint16_t nameLength, extraLength;
    if (!ReadU32(_data, entry->localHeaderOffset, &signature) || signature != 0x04034b50 ||
        !ReadU16(_data, entry->localHeaderOffset + 26, &nameLength) ||
        !ReadU16(_data, entry->localHeaderOffset + 28, &extraLength)) {
        *error = ZipError(RDZipErrorCorruptEntry, @"Bad local header");
        return NO;
    }
    uint64_t start = (uint64_t)entry->localHeaderOffset + 30 + nameLength + extraLength;
    if (start + entry->compressedSize > _data.length) {
        *error = ZipError(RDZipErrorTruncated, @"Truncated zip file");
        return NO;
    }
    *range = NSMakeRange((NSUInteger)start, entry->compressedSize);
    return YES;
}

- (NSData *)rawDataForEntry:(NSString *)name info:(RDZipEntryInfo *)info error:(NSError **)error {
    RDZipEntry *entry = [_entries objectForKey:name];
    NSError *failure = nil;
    NSRange range = NSMakeRange(0, 0);
    if (!entry) {
        failure = ZipError(RDZipErrorEntryNotFound,
                           [NSString stringWithFormat:@"No entry named %@", name]);
    } else if (entry->flags & 1) {
        failure = ZipError(RDZipErrorUnsupported, @"Encrypted entries are not supported");
    } else if (entry->uncompressedSize > kMaxEntrySize || entry->compressedSize > kMaxEntrySize) {
        failure = ZipError(RDZipErrorUnsupported, @"Entry is too large");
    } else if (entry->method != 0 && entry->method != 8) {
        failure = ZipError(RDZipErrorUnsupported, @"Unsupported compression method");
    } else if (entry->method == 0 && entry->compressedSize != entry->uncompressedSize) {
        failure = ZipError(RDZipErrorCorruptEntry, @"Size mismatch");
    } else {
        [self storedRangeOfEntry:entry range:&range error:&failure];
    }
    if (failure) {
        if (error)
            *error = failure;
        return nil;
    }
    if (info) {
        info->flags = entry->flags;
        info->method = entry->method;
        info->modTime = entry->modTime;
        info->modDate = entry->modDate;
        info->crc = entry->crc;
        info->compressedSize = entry->compressedSize;
        info->uncompressedSize = entry->uncompressedSize;
    }
    return [_data subdataWithRange:range];
}

- (NSData *)centralRecordForEntry:(NSString *)name error:(NSError **)error {
    RDZipEntry *entry = [_entries objectForKey:name];
    NSError *failure = nil;
    if (!entry) {
        failure = ZipError(RDZipErrorEntryNotFound,
                           [NSString stringWithFormat:@"No entry named %@", name]);
    } else if (entry->centralOffset > _data.length ||
               _data.length - entry->centralOffset < entry->centralLength) {
        failure = ZipError(RDZipErrorTruncated, @"Truncated zip file");
    }
    if (failure) {
        if (error)
            *error = failure;
        return nil;
    }
    return [_data subdataWithRange:NSMakeRange(entry->centralOffset, entry->centralLength)];
}

- (NSData *)readEntry:(RDZipEntry *)entry error:(NSError **)error {
    NSRange range;
    if (![self storedRangeOfEntry:entry range:&range error:error])
        return nil;
    NSData *stored = [_data subdataWithRange:range];
    NSData *result = nil;
    if (entry->method == 0) {
        if (entry->compressedSize != entry->uncompressedSize) {
            *error = ZipError(RDZipErrorCorruptEntry, @"Size mismatch");
            return nil;
        }
        result = stored;
    } else if (entry->method == 8) {
        result = [self inflate:stored expectedSize:entry->uncompressedSize];
        if (!result) {
            *error = ZipError(RDZipErrorCorruptEntry, @"Corrupt compressed data");
            return nil;
        }
    } else {
        *error = ZipError(RDZipErrorUnsupported, @"Unsupported compression method");
        return nil;
    }
    uint32_t crc = (uint32_t)crc32(0, result.length ? result.bytes : NULL, (uInt)result.length);
    if (crc != entry->crc) {
        *error = ZipError(RDZipErrorCorruptEntry, @"Checksum mismatch");
        return nil;
    }
    return result;
}

@end
