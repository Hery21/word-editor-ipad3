// Comments (PLAN.md D26, task 9.4): the comments part (comments.xml) read into comments, and
// written back with one comment changed, added or removed; every other byte as it was (D2). Where
// a comment sits in the body is in markers and an atom; WEEditor+Comments adds and removes those.
#import <Foundation/Foundation.h>

#import "WENotes.h"

NS_ASSUME_NONNULL_BEGIN

@interface WEComment : NSObject {
  @private
    NSString *_identifier, *_author, *_initials, *_date;
    NSArray *_paragraphs, *_blockRanges;
    NSRange _range, _content;
}
@property (nonatomic, copy) NSString *identifier;          ///< w:id, such as "0"
@property (nonatomic, copy) NSString *author;              ///< "" when the file names none
@property (nonatomic, copy, nullable) NSString *initials;
@property (nonatomic, copy, nullable) NSString *date;      ///< as written, such as 2026-12-20T09:30:00Z
@property (nonatomic, retain) NSArray<WEParagraph *> *paragraphs;
@property (nonatomic, retain) NSArray<NSValue *> *blockRanges;
@property (nonatomic, assign) NSRange range;   ///< the whole <w:comment>, in bytes
@property (nonatomic, assign) NSRange content; ///< first block to the end of the last
/// The paragraphs' text, joined by "\n". Word's mark for the comment is an atom (U+FFFC) at the start.
- (NSString *)text;
@end

@interface WEComments : NSObject {
  @private
    NSData *_data;
    NSArray *_comments;
    NSRange _root;
}
/// nil when the bytes are not a comments part.
+ (nullable instancetype)commentsWithData:(nullable NSData *)data;
@property (nonatomic, readonly) NSData *data;
@property (nonatomic, readonly) NSArray<WEComment *> *comments; ///< in file order
- (nullable WEComment *)commentWithIdentifier:(NSString *)identifier;
/// The part with one comment's paragraphs replaced; the same bytes when nothing changed.
- (nullable NSData *)dataWithComment:(NSString *)identifier
                          paragraphs:(NSArray<WEParagraph *> *)paragraphs;
/// The part with a new comment at the end, numbered one past the highest. Each line of `text` is
/// a paragraph.
- (nullable NSData *)dataWithNewComment:(NSString *)text
                                 author:(NSString *)author
                               initials:(NSString *)initials
                                   date:(NSDate *)date
                             identifier:(NSString *_Nullable *_Nullable)identifier;
/// The part without that comment; nil when it is not there.
- (nullable NSData *)dataWithoutComment:(NSString *)identifier;
/// The part without any of these comments (those the text no longer marks); the same bytes for none.
- (NSData *)dataWithoutComments:(NSSet<NSString *> *)identifiers;
@end

/// The comment a marker or reference belongs to (commentRangeStart, commentRangeEnd,
/// commentReference), or nil for anything else.
NSString *_Nullable WECommentIdOf(NSData *bytes);
/// The block where each comment's range starts, by comment id.
NSDictionary<NSString *, NSNumber *> *WECommentStarts(NSArray<WEParagraph *> *paragraphs);
/// The comments the paragraphs mark, by id (markers and references; locked paragraphs not read).
NSSet<NSString *> *WECommentIdsIn(NSArray<WEParagraph *> *paragraphs);
/// The bytes of a reference to a comment, to go inside a run as an atom.
NSData *WECommentReferenceAtom(NSString *identifier);

NS_ASSUME_NONNULL_END
