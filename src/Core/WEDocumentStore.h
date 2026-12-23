// The documents kept by the app (PLAN.md 6.6, task 3.1): one folder each with the current file and
// the original as imported, and docs.json with titles and last positions.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface WEStoredDocument : NSObject {
  @private
    NSString *_identifier, *_title;
    NSDate *_date;
    NSInteger _position;
}
@property (nonatomic, retain) NSString *identifier;
@property (nonatomic, retain) NSString *title;
@property (nonatomic, retain) NSDate *date;       ///< when imported or last saved
@property (nonatomic, assign) NSInteger position; ///< the block at the top when last read
@end

@interface WEDocumentStore : NSObject {
  @private
    NSString *_root;
}
+ (instancetype)storeAtPath:(NSString *)root;

/// Newest first.
- (NSArray<WEStoredDocument *> *)documents;
/// Copies a .docx in. Nil with a message when it cannot be opened; nothing is stored then.
- (nullable NSString *)importFile:(NSString *)path message:(NSString *_Nullable *_Nullable)why;
/// Imports every .docx in `folder`. One that imports is removed from it; one that is refused is
/// renamed to "….refused" so it is reported once. Returns a line for each refused file.
- (NSArray<NSString *> *)importFolder:(NSString *)folder;
/// Stores a .docx converted from an .odt or .rtf, with the file it came from kept unchanged as
/// source.odt or source.rtf (D30). Nil when it cannot be stored; nothing is kept then.
- (nullable NSString *)addConverted:(NSData *)docx
                              title:(NSString *)title
                             source:(NSData *)source
                          extension:(NSString *)extension;
/// The file a converted document came from (D30), or nil.
- (nullable NSString *)sourceOfDocument:(NSString *)identifier;
/// The .odt and .rtf files waiting in `folder`, by name. They are converted in the background.
- (NSArray<NSString *> *)convertiblesInFolder:(NSString *)folder;
- (NSString *)pathOfDocument:(NSString *)identifier;
- (void)renameDocument:(NSString *)identifier to:(NSString *)title;
- (void)setPosition:(NSInteger)position ofDocument:(NSString *)identifier;
- (void)removeDocument:(NSString *)identifier;

/// Stores a document from its bytes, such as a new blank one. Nil when it cannot be stored.
- (nullable NSString *)addDocument:(NSData *)data title:(NSString *)title;
/// Where typing not yet saved is kept (WERecovery).
- (NSString *)recoveryPathOfDocument:(NSString *)identifier;
/// Where a save keeps the states it replaces.
- (NSString *)versionsFolderOfDocument:(NSString *)identifier;
/// The older states, newest first, and last the file as it was imported.
- (NSArray<NSString *> *)versionsOfDocument:(NSString *)identifier;
/// Makes `path` the current document; what was there becomes a version.
- (BOOL)restoreVersion:(NSString *)path ofDocument:(NSString *)identifier;
/// Notes that the document was just saved, so it sorts first.
- (void)touchDocument:(NSString *)identifier;

@end

NS_ASSUME_NONNULL_END
