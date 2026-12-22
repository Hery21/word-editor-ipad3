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

/// Extracts every entry under `directory`, creating it if needed. All names are validated first, so
/// a name that is absolute or climbs out with `..` fails with RDZipErrorUnsafePath before anything
/// is written.
- (BOOL)extractToDirectory:(NSString *)directory error:(NSError **)error;

@end

NS_ASSUME_NONNULL_END
