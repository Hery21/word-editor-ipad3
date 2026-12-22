#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const RDZipErrorDomain;

typedef NS_ENUM(NSInteger, RDZipError) {
    RDZipErrorNotAnArchive = 1,
    RDZipErrorTruncated,
    RDZipErrorUnsupported,  ///< encryption, ZIP64, an unknown compression method, or an oversized
                            ///< entry
    RDZipErrorCorruptEntry, ///< a size or checksum that does not match
    RDZipErrorEntryNotFound,
    RDZipErrorUnsafePath, ///< an entry name that would escape the extraction directory
    RDZipErrorIO,
};

/// What a raw copy of an entry needs to write it into another archive unchanged.
typedef struct {
    uint16_t flags;
    uint16_t method;           ///< 0 stored, 8 deflated
    uint16_t modTime, modDate; ///< MS-DOS time and date, as in the archive
    uint32_t crc;
    uint32_t compressedSize, uncompressedSize;
} RDZipEntryInfo;

/// A read-only zip archive, enough for EPUB: stored and deflated entries, no encryption, no ZIP64.
/// Archives come from outside the app, so every offset and size is checked.
@interface RDZipArchive : NSObject {
  @private
    NSData *_data;
    NSArray *_entryNames;
    NSDictionary *_entries;
}

+ (nullable instancetype)archiveWithData:(NSData *)data error:(NSError **)error;

/// Maps the file instead of reading it all into memory.
+ (nullable instancetype)archiveAtPath:(NSString *)path error:(NSError **)error;

/// Entry names in the order of the central directory.
@property (nonatomic, readonly) NSArray<NSString *> *entryNames;

- (BOOL)hasEntry:(NSString *)name;

/// The entry's bytes, with size and checksum verified.
- (nullable NSData *)dataForEntry:(NSString *)name error:(NSError **)error;

/// The entry's bytes exactly as stored, still compressed if deflated, and what is needed to copy
/// them into another archive (WordEditor, task 1.2). The name, encryption, method, sizes and
/// offsets are checked as for dataForEntry:error:, but nothing is inflated and the checksum is not
/// verified: the saver verifies the archive it writes.
- (nullable NSData *)rawDataForEntry:(NSString *)name
                                info:(nullable RDZipEntryInfo *)info
                               error:(NSError **)error;

/// The entry's central directory record exactly as stored: 46 bytes, then its name, extra field and
/// comment. The zip writer copies it, so a rewritten archive keeps every field (WordEditor, task
/// 1.5).
- (nullable NSData *)centralRecordForEntry:(NSString *)name error:(NSError **)error;

/// Extracts every entry under `directory`, creating it if needed. All names are validated first, so
/// a name that is absolute or climbs out with `..` fails with RDZipErrorUnsafePath before anything
/// is written.
- (BOOL)extractToDirectory:(NSString *)directory error:(NSError **)error;

@end

NS_ASSUME_NONNULL_END
