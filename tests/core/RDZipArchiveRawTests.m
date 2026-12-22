// Raw entry access, added for WordEditor (task 1.2): unchanged parts are copied into the saved file
// still compressed, so they need the stored bytes and the header fields, not the inflated data.
#import "RDTest.h"
#import "RDZipArchive.h"
#import "RDZipBuilder.h"
#import <zlib.h>

static NSData *Utf8(NSString *string) {
    return [string dataUsingEncoding:NSUTF8StringEncoding];
}

static NSString *LongText(void) {
    NSMutableString *text = [NSMutableString string];
    for (int i = 0; i < 2000; i++)
        [text appendFormat:@"Paragraph %d of a document that compresses well. ", i];
    return text;
}

static NSData *OneEntry(NSString *name, NSData *data, BOOL deflate, int flags) {
    NSDictionary *entry = @{
        @"name" : name,
        @"data" : data,
        @"deflate" : [NSNumber numberWithBool:deflate],
        @"flags" : [NSNumber numberWithInt:flags]
    };
    return [RDZipBuilder zipWithEntries:@[ entry ] comment:nil];
}

/// Raw deflate back to `size` bytes, or nil.
static NSData *Inflate(NSData *raw, NSUInteger size) {
    NSMutableData *out = [NSMutableData dataWithLength:size];
    z_stream stream;
    memset(&stream, 0, sizeof stream);
    if (inflateInit2(&stream, -15) != Z_OK)
        return nil;
    stream.next_in = (Bytef *)raw.bytes;
    stream.avail_in = (uInt)raw.length;
    stream.next_out = out.mutableBytes;
    stream.avail_out = (uInt)size;
    int status = inflate(&stream, Z_FINISH);
    inflateEnd(&stream);
    return status == Z_STREAM_END ? out : nil;
}

/// Offset of the only entry's record in the central directory (one-letter name, no comment).
static NSUInteger CentralRecord(NSData *zip) {
    return zip.length - 22 - (46 + 1);
}

RDTest(zipRawGivesAStoredEntryWithItsInfo) {
    NSData *zip = OneEntry(@"a", Utf8(@"hello"), NO, 0);
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:NULL];
    RDZipEntryInfo info;
    memset(&info, 0xAB, sizeof info);
    NSError *error = nil;
    RDAssertEqualObjects(Utf8(@"hello"), [archive rawDataForEntry:@"a" info:&info error:&error]);
    RDAssertTrue(error == nil);
    RDAssertEqualInt(0, info.method);
    RDAssertEqualInt(0, info.flags);
    RDAssertEqualInt(5, info.compressedSize);
    RDAssertEqualInt(5, info.uncompressedSize);
    RDAssertEqualInt(crc32(0, (const Bytef *)"hello", 5), info.crc);
    RDAssertEqualInt(0, info.modTime); // what RDZipBuilder writes
    RDAssertEqualInt(0x21, info.modDate);
}

RDTest(zipRawGivesADeflatedEntryStillCompressed) {
    NSData *text = Utf8(LongText());
    NSData *zip = OneEntry(@"a", text, YES, 0x0800);
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:NULL];
    RDZipEntryInfo info;
    NSData *raw = [archive rawDataForEntry:@"a" info:&info error:NULL];
    RDAssertEqualInt(8, info.method);
    RDAssertEqualInt(0x0800, info.flags);
    RDAssertEqualInt(text.length, info.uncompressedSize);
    RDAssertEqualInt(raw.length, info.compressedSize);
    RDAssertTrue(raw.length < text.length / 4);
    // Exactly the bytes after the 30-byte local header and the 1-byte name.
    RDAssertEqualObjects([zip subdataWithRange:NSMakeRange(31, raw.length)], raw);
    RDAssertEqualObjects(text, Inflate(raw, text.length));
    RDAssertEqualInt(crc32(0, text.bytes, (uInt)text.length), info.crc);
}

RDTest(zipRawAcceptsNoInfo) {
    RDZipArchive *archive = [RDZipArchive archiveWithData:OneEntry(@"a", Utf8(@"x"), NO, 0)
                                                    error:NULL];
    RDAssertEqualObjects(Utf8(@"x"), [archive rawDataForEntry:@"a" info:NULL error:NULL]);
}

static NSInteger RawErrorCode(NSData *zip) {
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:NULL];
    NSError *error = nil;
    RDZipEntryInfo info;
    NSData *raw = [archive rawDataForEntry:@"a" info:&info error:&error];
    return raw ? 0 : error.code;
}

RDTest(zipRawRefusesWhatReadingRefuses) {
    RDZipArchive *archive = [RDZipArchive archiveWithData:OneEntry(@"a", Utf8(@"x"), NO, 0)
                                                    error:NULL];
    NSError *error = nil;
    RDAssertTrue([archive rawDataForEntry:@"b" info:NULL error:&error] == nil);
    RDAssertEqualInt(RDZipErrorEntryNotFound, error.code);

    RDAssertEqualInt(RDZipErrorUnsupported, RawErrorCode(OneEntry(@"a", Utf8(@"x"), NO, 1)));

    NSDictionary *unknown =
        @{@"name" : @"a", @"data" : Utf8(@"x"), @"method" : [NSNumber numberWithInt:12]};
    RDAssertEqualInt(RDZipErrorUnsupported, RawErrorCode([RDZipBuilder zipWithEntries:@[ unknown ]
                                                                              comment:nil]));

    NSMutableData *huge = [OneEntry(@"a", Utf8(@"hello"), NO, 0) mutableCopy];
    ((uint8_t *)huge.mutableBytes)[CentralRecord(huge) + 27] = 0xFF; // uncompressed size
    RDAssertEqualInt(RDZipErrorUnsupported, RawErrorCode(huge));

    NSMutableData *mismatch = [OneEntry(@"a", Utf8(@"hello"), NO, 0) mutableCopy];
    ((uint8_t *)mismatch.mutableBytes)[CentralRecord(mismatch) + 24] ^= 1; // uncompressed size
    RDAssertEqualInt(RDZipErrorCorruptEntry, RawErrorCode(mismatch));

    NSMutableData *header = [OneEntry(@"a", Utf8(@"hello"), NO, 0) mutableCopy];
    ((uint8_t *)header.mutableBytes)[0] ^= 0xFF; // local header signature
    RDAssertEqualInt(RDZipErrorCorruptEntry, RawErrorCode(header));

    NSMutableData *past = [OneEntry(@"a", Utf8(LongText()), YES, 0) mutableCopy];
    ((uint8_t *)past.mutableBytes)[CentralRecord(past) + 22] = 0x7F; // compressed size
    RDAssertEqualInt(RDZipErrorTruncated, RawErrorCode(past));
}

RDTest(zipRawDoesNotCheckTheChecksum) {
    NSMutableData *zip = [OneEntry(@"a", Utf8(@"hello"), NO, 0) mutableCopy];
    ((uint8_t *)zip.mutableBytes)[31] ^= 0xFF; // first stored byte
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:NULL];
    NSError *error = nil;
    RDAssertTrue([archive dataForEntry:@"a" error:&error] == nil);
    RDAssertEqualInt(RDZipErrorCorruptEntry, error.code);
    NSData *raw = [archive rawDataForEntry:@"a" info:NULL error:NULL];
    RDAssertEqualInt(5, raw.length); // copied as it is; the saver's check finds it
}
