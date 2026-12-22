// Works out how text looks (PLAN.md task 2.2): document defaults, then the style and the styles it
// is based on, then direct formatting. Theme fonts are followed; colours use the value Word writes
// beside the theme name.
#import <Foundation/Foundation.h>

#import "WEElement.h"

NS_ASSUME_NONNULL_BEGIN

/// The look of a stretch of text.
@interface WELook : NSObject {
  @private
    NSString *_font, *_color, *_highlight;
    int _halfPoints, _verticalAlign;
    BOOL _bold, _italic, _underline, _strike, _caps, _smallCaps, _hidden;
}
@property (nonatomic, retain, nullable) NSString *font;      ///< nil: not said anywhere
@property (nonatomic, retain, nullable) NSString *color;     ///< "FF0000"; nil for automatic
@property (nonatomic, retain, nullable) NSString *highlight; ///< "yellow" and so on
@property (nonatomic, assign) int halfPoints;                ///< 0: not said
@property (nonatomic, assign) int verticalAlign;             ///< 1 superscript, -1 subscript
@property (nonatomic, assign) BOOL bold, italic, underline, strike, caps, smallCaps, hidden;
@end

/// The layout of a paragraph. Lengths are twips, 1440 to the inch.
@interface WEParagraphLook : NSObject {
  @private
    NSString *_alignment;
    int _indentLeft, _indentRight, _indentFirst, _spaceBefore, _spaceAfter, _line;
    int _numberingId, _numberingLevel, _outlineLevel;
    BOOL _lineIsExact, _pageBreakBefore;
}
@property (nonatomic, retain) NSString *alignment; ///< "left", "center", "right" or "both"
@property (nonatomic, assign) int indentLeft, indentRight;
@property (nonatomic, assign) int indentFirst; ///< first line; negative hangs
@property (nonatomic, assign) int spaceBefore, spaceAfter;
/// Line spacing: 240ths of a line, or twips when `lineIsExact`; 0 when not said.
@property (nonatomic, assign) int line;
@property (nonatomic, assign) BOOL lineIsExact, pageBreakBefore;
@property (nonatomic, assign) int numberingId;    ///< 0: not in a list
@property (nonatomic, assign) int numberingLevel; ///< 0 to 8
@property (nonatomic, assign) int outlineLevel;   ///< 0 to 8 for a heading; -1 for body text
@end

@interface WEStyles : NSObject {
  @private
    NSMutableDictionary *_styles, *_looks, *_elements;
    NSString *_defaultParagraph;
    WEElement *_defaultRun, *_defaultParagraphProperties;
    NSString *_majorFont, *_minorFont;
}
/// Either part may be missing or damaged; what cannot be read is left out.
+ (instancetype)stylesWithData:(nullable NSData *)styles theme:(nullable NSData *)theme;

/// Ids of the paragraph styles, sorted by name, for a style menu.
- (NSArray<NSString *> *)paragraphStyleIds;
/// The name a person sees, or the id itself.
- (NSString *)nameOfStyle:(NSString *)styleId;

/// The same formatting gives the same object, which must not be changed.
/// The look of text with <w:rPr> `run` in a paragraph with <w:pPr> `paragraph`.
- (WELook *)lookForRun:(nullable NSData *)run paragraph:(nullable NSData *)paragraph;
/// The layout of a paragraph. `level` is the list level's <w:pPr>, or nil: its indents sit between
/// the style's and the paragraph's own.
- (WEParagraphLook *)layoutForParagraph:(nullable NSData *)paragraph
                              listLevel:(nullable WEElement *)level;

@end

NS_ASSUME_NONNULL_END
