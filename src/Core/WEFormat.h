// Formatting a stretch of an open document (PLAN.md Phase 5). Each call is one undo step.
#import "WEEditor.h"
#import "WEStyles.h"

NS_ASSUME_NONNULL_BEGIN

/// What can be switched on and off for text.
typedef enum {
    WEToggleBold,
    WEToggleItalic,
    WEToggleUnderline,
    WEToggleStrike,
    WEToggleSuperscript,
    WEToggleSubscript,
} WEToggle;

@interface WEEditor (Format)

/// Whether every character between the two places already looks that way.
- (BOOL)isOn:(WEToggle)toggle from:(WEPosition)from to:(WEPosition)to styles:(WEStyles *)styles;
/// Switches it off when it is on everywhere, else on.
- (nullable WEChange *)toggle:(WEToggle)toggle
                         from:(WEPosition)from
                           to:(WEPosition)to
                       styles:(WEStyles *)styles;
/// Sets run properties, given as name then element ("w:sz", "<w:sz w:val=\"24\"/>"); an empty
/// element removes one. `joining` adds the change to the step before, for text just typed.
- (nullable WEChange *)setRunProperties:(NSDictionary<NSString *, NSString *> *)properties
                                   from:(WEPosition)from
                                     to:(WEPosition)to
                                joining:(BOOL)joining;
/// Removes all direct formatting of the text.
- (nullable WEChange *)clearFormattingFrom:(WEPosition)from to:(WEPosition)to;

/// The paragraphs the two places are in.
- (nullable WEChange *)setStyle:(nullable NSString *)styleId
                           from:(WEPosition)from
                             to:(WEPosition)to;
/// "left", "center", "right" or "both".
- (nullable WEChange *)setAlignment:(NSString *)alignment from:(WEPosition)from to:(WEPosition)to;
/// Moves the left indent by `twips`, not below zero.
- (nullable WEChange *)indentBy:(int)twips
                           from:(WEPosition)from
                             to:(WEPosition)to
                         styles:(WEStyles *)styles;
/// Line spacing in 240ths of a line: 240 is single, 480 double. Space before and after stay.
- (nullable WEChange *)setLineSpacing:(int)line from:(WEPosition)from to:(WEPosition)to;
/// Space after each paragraph, in twips.
- (nullable WEChange *)setSpaceAfter:(int)twips from:(WEPosition)from to:(WEPosition)to;

/// Joins list `numberingId` at `level`; 0 takes the paragraphs out of their lists.
- (nullable WEChange *)setList:(int)numberingId
                         level:(int)level
                          from:(WEPosition)from
                            to:(WEPosition)to;
/// Makes the text a link (a <w:hyperlink> start tag from WEParts), or no link when nil. A link is
/// shown blue and underlined.
- (nullable WEChange *)setLink:(nullable NSData *)link from:(WEPosition)from to:(WEPosition)to;
/// Puts another atom in place of the one at `place`, such as a resized picture.
- (nullable WEChange *)replaceAtom:(NSData *)bytes at:(WEPosition)place;
/// Puts one atom, such as a page break or a picture, at a place.
- (nullable WEChange *)insertAtom:(NSData *)bytes at:(WEPosition)place;

@end

NS_ASSUME_NONNULL_END
