// The parts of a .docx besides its text, for what formatting adds to them: a link or a picture
// needs a relationship, a picture its file and content type, a list its definition (PLAN.md Phase
// 5). Holds only what differs from the file that was opened; a save writes those beside the text.
#import <Foundation/Foundation.h>

#import "RDZipArchive.h"
#import "WENotes.h"

NS_ASSUME_NONNULL_BEGIN

@interface WEParts : NSObject {
  @private
    RDZipArchive *_archive;
    NSString *_main;
    NSMutableDictionary *_changed;
}
/// `file` is the document as opened; nil when it cannot be.
+ (nullable instancetype)partsOfDocument:(NSData *)file;

/// Entry name to new content: what a save has to write.
@property (nonatomic, retain) NSMutableDictionary<NSString *, NSData *> *changed;

/// The <w:hyperlink> start tag of a link to `address`.
- (NSData *)linkTo:(NSString *)address;
/// A <w:drawing> showing `picture` ("jpeg" or "png") at this size in points.
- (NSData *)pictureWith:(NSData *)picture
              extension:(NSString *)extension
                  width:(double)width
                 height:(double)height;
/// The number of a bulleted or numbered list. `restart` gives a new one that counts from 1.
- (int)listWithBullets:(BOOL)bullets restart:(BOOL)restart;
/// A part as it is now: changed here, or as in the file.
- (nullable NSData *)partNamed:(NSString *)name;
/// Replaces a part, such as footnotes.xml after a note was edited.
- (void)setData:(NSData *)data ofPart:(NSString *)name;
/// Adds an empty footnotes or endnotes part (the two separators Word expects), with its content
/// type and relationship. Returns its name; nil when the document already has one.
- (nullable NSString *)addNotesPart:(WENoteKind)kind;
/// Adds an empty comments part with its content type and relationship. Returns its name; nil
/// when the document already has one.
- (nullable NSString *)addCommentsPart;
/// The name the file's zip uses for a part (part names ignore case), or `name` for a new one.
- (NSString *)entryNameOfPart:(NSString *)name;

@end

/// The <w:drawing> `drawing` at another size, keeping its shape when both are scaled alike.
NSData *WEResizedDrawing(NSData *drawing, double scale);

/// A new, empty document with our own styles.
NSData *WEBlankDocument(void);

NS_ASSUME_NONNULL_END
