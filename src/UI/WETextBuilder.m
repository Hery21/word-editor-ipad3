#import "WETextBuilder.h"

#import <ImageIO/ImageIO.h>

/// The page is drawn a little larger than on paper: 11 pt is small to read on this screen.
static const CGFloat kZoom = 1.3;
static const CGFloat kTwipsPerPoint = 20;
static const CGFloat kEMUPerPoint = 12700;

@implementation WEHeading
@end
@implementation WEBuiltText
@end

static UIColor *ColorFromHex(NSString *hex) {
    unsigned value = 0;
    if (hex.length != 6 || ![[NSScanner scannerWithString:hex] scanHexInt:&value])
        return nil;
    return [UIColor colorWithRed:((value >> 16) & 0xFF) / 255.0
                           green:((value >> 8) & 0xFF) / 255.0
                            blue:(value & 0xFF) / 255.0
                           alpha:1];
}

static UIColor *HighlightColor(NSString *name) {
    NSDictionary<NSString *, NSString *> *colors = @{
        @"yellow" : @"FFFF00",
        @"green" : @"00FF00",
        @"cyan" : @"00FFFF",
        @"magenta" : @"FF00FF",
        @"blue" : @"6699FF",
        @"red" : @"FF6666",
        @"darkBlue" : @"9999CC",
        @"darkCyan" : @"66AAAA",
        @"darkGreen" : @"66AA66",
        @"darkMagenta" : @"AA66AA",
        @"darkRed" : @"CC7777",
        @"darkYellow" : @"CCCC66",
        @"darkGray" : @"999999",
        @"lightGray" : @"CCCCCC",
        @"black" : @"777777"
    };
    return ColorFromHex(colors[name]);
}

/// Calibri and Cambria are not on the iPad: Carlito and Caladea have the same widths (D11: only
/// the display changes, never the name in the file).
static UIFont *FontFor(NSString *name, CGFloat size, BOOL bold, BOOL italic) {
    if ([name hasPrefix:@"Calibri"] || !name)
        name = @"Carlito";
    else if ([name hasPrefix:@"Cambria"])
        name = @"Caladea";
    if (![UIFont fontNamesForFamilyName:name].count)
        name = @"Carlito";
    UIFontDescriptor *descriptor = [UIFontDescriptor
        fontDescriptorWithFontAttributes:@{UIFontDescriptorFamilyAttribute : name}];
    UIFontDescriptorSymbolicTraits traits =
        (bold ? UIFontDescriptorTraitBold : 0) | (italic ? UIFontDescriptorTraitItalic : 0);
    UIFontDescriptor *styled = [descriptor fontDescriptorWithSymbolicTraits:traits];
    UIFont *font = [UIFont fontWithDescriptor:styled ?: descriptor size:size];
    return font ?: [UIFont systemFontOfSize:size];
}

static NSDictionary *MakeAttributes(WELook *look) {
    CGFloat size = (look.halfPoints ? look.halfPoints / 2.0 : 10) * kZoom;
    NSMutableDictionary *attributes = [NSMutableDictionary dictionary];
    if (look.verticalAlign) {
        attributes[NSBaselineOffsetAttributeName] =
            @(look.verticalAlign > 0 ? size * 0.35 : -size * 0.15);
        size *= 0.65;
    }
    attributes[NSFontAttributeName] = FontFor(look.font, size, look.bold, look.italic);
    UIColor *color = ColorFromHex(look.color);
    if (color)
        attributes[NSForegroundColorAttributeName] = color;
    UIColor *highlight = HighlightColor(look.highlight);
    if (highlight)
        attributes[NSBackgroundColorAttributeName] = highlight;
    if (look.underline)
        attributes[NSUnderlineStyleAttributeName] = @(NSUnderlineStyleSingle);
    if (look.strike)
        attributes[NSStrikethroughStyleAttributeName] = @(NSUnderlineStyleSingle);
    return attributes;
}

/// Making a font is slow, and WEStyles gives the same look for the same formatting: once each.
static NSDictionary *AttributesFor(WELook *look, NSMapTable *made) {
    NSDictionary *attributes = [made objectForKey:look];
    if (!attributes) {
        attributes = MakeAttributes(look);
        [made setObject:attributes forKey:look];
    }
    return attributes;
}

static NSParagraphStyle *StyleFor(WEParagraphLook *look, BOOL list) {
    NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
    style.alignment = [look.alignment isEqualToString:@"center"]  ? NSTextAlignmentCenter
                      : [look.alignment isEqualToString:@"right"] ? NSTextAlignmentRight
                      : [look.alignment isEqualToString:@"both"]  ? NSTextAlignmentJustified
                                                                  : NSTextAlignmentLeft;
    CGFloat scale = kZoom / kTwipsPerPoint;
    CGFloat left = MAX(0, look.indentLeft * scale);
    style.headIndent = left;
    style.firstLineHeadIndent = MAX(0, left + look.indentFirst * scale);
    style.tailIndent = -MAX(0, look.indentRight * scale);
    style.paragraphSpacingBefore = look.spaceBefore * scale;
    style.paragraphSpacing = look.spaceAfter * scale;
    if (look.line && look.lineIsExact) {
        style.minimumLineHeight = style.maximumLineHeight = look.line * scale;
    } else if (look.line) {
        style.lineHeightMultiple = look.line / 240.0;
    }
    if (list) // the label sits in the hanging part, and a tab takes the text to the indent
        style.tabStops = @[ [[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentLeft
                                                            location:left
                                                             options:@{}] ];
    return style;
}

/// A picture no larger than it will be shown, so a photo does not cost its full size in memory.
static UIImage *ImageFrom(NSData *data, CGFloat points) {
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (!source)
        return nil;
    NSDictionary *options = @{
        (__bridge id)kCGImageSourceCreateThumbnailFromImageAlways : @YES,
        (__bridge id)kCGImageSourceCreateThumbnailWithTransform : @YES,
        (__bridge id)kCGImageSourceThumbnailMaxPixelSize : @(points * [UIScreen mainScreen].scale)
    };
    CGImageRef thumbnail =
        CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    if (!thumbnail)
        return nil;
    UIImage *image = [UIImage imageWithCGImage:thumbnail];
    CGImageRelease(thumbnail);
    return image;
}

static NSAttributedString *Attachment(UIImage *image, CGSize size) {
    NSTextAttachment *attachment = [[NSTextAttachment alloc] init];
    attachment.image = image;
    attachment.bounds = CGRectMake(0, 0, size.width, size.height);
    return [NSAttributedString attributedStringWithAttachment:attachment];
}

/// One row of a table as a picture of a grid: iOS 9 text has no tables.
static NSAttributedString *RowOfTable(NSArray<NSString *> *cells, CGFloat width) {
    if (!cells.count)
        return [[NSAttributedString alloc] init];
    NSDictionary *attributes = @{NSFontAttributeName : FontFor(nil, 13, NO, NO)};
    CGFloat cell = floor(width / cells.count), height = 24;
    for (NSString *text in cells) {
        CGRect box = [text boundingRectWithSize:CGSizeMake(MAX(10, cell - 8), 2000)
                                        options:NSStringDrawingUsesLineFragmentOrigin
                                     attributes:attributes
                                        context:nil];
        height = MAX(height, ceil(box.size.height) + 8);
    }
    CGSize size = CGSizeMake(cell * cells.count, height);
    UIGraphicsBeginImageContextWithOptions(size, YES, 0);
    [[UIColor whiteColor] setFill];
    UIRectFill(CGRectMake(0, 0, size.width, size.height));
    [[UIColor lightGrayColor] setStroke];
    for (NSUInteger i = 0; i < cells.count; i++) {
        CGRect frame = CGRectMake(i * cell, 0, cell, height);
        UIRectFrame(frame);
        [cells[i] drawInRect:CGRectInset(frame, 4, 4) withAttributes:attributes];
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return Attachment(image, size);
}

static NSDictionary *NoteAttributes(void) {
    return @{
        NSFontAttributeName : FontFor(nil, 14, NO, NO),
        NSForegroundColorAttributeName : [UIColor grayColor],
        NSBackgroundColorAttributeName : [UIColor colorWithWhite:0.93 alpha:1]
    };
}

static NSAttributedString *Note(NSString *text) {
    return [[NSAttributedString alloc] initWithString:text attributes:NoteAttributes()];
}

/// Words that cannot be edited, drawn so that they are one character in the text.
static NSAttributedString *Drawn(NSString *words, CGFloat width) {
    NSDictionary *attributes = NoteAttributes();
    CGRect box = [words boundingRectWithSize:CGSizeMake(width, 2000)
                                     options:NSStringDrawingUsesLineFragmentOrigin
                                  attributes:attributes
                                     context:nil];
    CGSize size = CGSizeMake(MAX(1, ceil(box.size.width)), MAX(1, ceil(box.size.height)));
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    [words drawInRect:CGRectMake(0, 0, size.width, size.height) withAttributes:attributes];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return Attachment(image, size);
}

static NSAttributedString *AtomText(WEDocument *document, NSData *bytes, CGFloat width,
                                    NSMutableDictionary *images) {
    WEAtom *atom = [WEAtom atomWithData:bytes];
    switch (atom.kind) {
    case WEAtomImage: {
        CGFloat wanted = atom.width ? atom.width / kEMUPerPoint * kZoom : width;
        UIImage *image = images[atom.relationship];
        if (!image) {
            NSData *data = [document dataForRelationship:atom.relationship];
            image = data ? ImageFrom(data, MIN(wanted, width)) : nil;
            if (image)
                images[atom.relationship] = image;
        }
        if (!image)
            return Drawn(@"[picture]", width);
        CGFloat shown = MIN(wanted, width);
        CGFloat height = atom.width && atom.height
                             ? shown * atom.height / atom.width
                             : shown * image.size.height / MAX(1, image.size.width);
        return Attachment(image, CGSizeMake(shown, height));
    }
    case WEAtomText:
        return Drawn(atom.text, width);
    case WEAtomPageBreak:
        return Drawn(@"\u2014\u2014 page break \u2014\u2014", width);
    case WEAtomNote:
        return Drawn(@"[note]", width);
    case WEAtomOther:
        break;
    }
    return Drawn(@"\u25A2", width); // a drawn shape
}

/// The text of a list label, with the private-use bullets of the Symbol fonts made visible.
static NSString *Visible(NSString *label) {
    for (NSUInteger i = 0; i < label.length; i++) {
        unichar c = [label characterAtIndex:i];
        if (c >= 0xE000 && c <= 0xF8FF)
            return @"\u2022";
    }
    return label;
}

@implementation WETextBuilder {
    WEDocument *_document;
    CGFloat _width;
    NSUInteger _next;
    NSArray<NSString *> *_labels;
    NSMutableDictionary *_images;
    NSMapTable *_made;
}

- (instancetype)initWithDocument:(WEDocument *)document width:(CGFloat)width {
    self = [super init];
    if (self) {
        _document = document;
        _width = width;
        _images = [NSMutableDictionary dictionary];
        _made = [NSMapTable strongToStrongObjectsMapTable];
    }
    return self;
}

/// The layout of a paragraph, with its list level's indents when it is in a list.
- (WEParagraphLook *)layoutFor:(WEParagraph *)p {
    WEStyles *styles = _document.styles;
    WEParagraphLook *layout = [styles layoutForParagraph:p.properties listLevel:nil];
    if (layout.numberingId > 0)
        layout = [styles layoutForParagraph:p.properties
                                  listLevel:[_document.numbering
                                                paragraphPropertiesOfList:layout.numberingId
                                                                    level:layout.numberingLevel]];
    return layout;
}

- (NSArray<NSString *> *)labelsFor:(NSArray<WEParagraph *> *)paragraphs {
    NSMutableArray *labels = [NSMutableArray arrayWithCapacity:paragraphs.count];
    [_document.numbering restart];
    for (WEParagraph *p in paragraphs) {
        NSString *label = @"";
        if (p.lock != WELockNotParagraph) {
            WEParagraphLook *layout = [self layoutFor:p];
            if (layout.numberingId > 0)
                label = [_document.numbering nextLabelForList:layout.numberingId
                                                        level:layout.numberingLevel];
        }
        [labels addObject:label];
    }
    return labels;
}

- (BOOL)isListParagraph:(WEParagraph *)p {
    return p.lock != WELockNotParagraph && [self layoutFor:p].numberingId > 0;
}

/// A table, or a content control or other wrapper: shown, never hidden, never edited.
- (NSAttributedString *)textForBlock:(WEParagraph *)p {
    NSMutableAttributedString *out = [[NSMutableAttributedString alloc] init];
    NSArray<NSArray<NSString *> *> *rows = WETableRows(p.original);
    for (NSArray *cells in rows) {
        [out appendAttributedString:RowOfTable(cells, _width)];
        [out appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n"]];
    }
    NSString *words = rows.count ? @"" : [WEAtom atomWithData:p.original].text;
    if (words.length)
        [out appendAttributedString:Note([words stringByAppendingString:@"\n"])];
    return out;
}

- (NSAttributedString *)textFor:(WEParagraph *)p
                          label:(NSString *)label
                     decoration:(NSUInteger *)decoration {
    *decoration = 0;
    if (p.lock == WELockNotParagraph)
        return [self textForBlock:p];
    WEStyles *styles = _document.styles;
    WEParagraphLook *layout = [self layoutFor:p];
    NSMutableAttributedString *out = [[NSMutableAttributedString alloc] init];
    NSDictionary *mark = AttributesFor([styles lookForRun:nil paragraph:p.properties], _made);
    if (layout.pageBreakBefore)
        [out appendAttributedString:Note(@"\u2014\u2014 page break \u2014\u2014\u2028")];
    if (label.length)
        [out
            appendAttributedString:[[NSAttributedString alloc]
                                       initWithString:[Visible(label) stringByAppendingString:@"\t"]
                                           attributes:mark]];
    *decoration = out.length;
    if (p.lock) {
        NSMutableDictionary *grey = [mark mutableCopy];
        grey[NSBackgroundColorAttributeName] = [UIColor colorWithWhite:0.93 alpha:1];
        [out appendAttributedString:[[NSAttributedString alloc] initWithString:p.text
                                                                    attributes:grey]];
    } else {
        NSUInteger at = 0, atom = 0;
        for (WERun *run in p.runs) {
            WELook *look = [styles lookForRun:run.properties paragraph:p.properties];
            NSDictionary *attributes = AttributesFor(look, _made);
            NSString *address = run.link ? [_document addressOfLink:run.link] : nil;
            NSURL *url = address ? [NSURL URLWithString:address] : nil;
            if (url || look.hidden) {
                NSMutableDictionary *changed = [attributes mutableCopy];
                if (url)
                    changed[NSLinkAttributeName] = url;
                if (look.hidden)
                    changed[NSForegroundColorAttributeName] = [UIColor lightGrayColor];
                attributes = changed;
            }
            NSUInteger end = at + run.length;
            while (at < end) {
                WEObject *object = atom < p.atoms.count ? p.atoms[atom] : nil;
                if (object && object.index == at) {
                    NSMutableAttributedString *one =
                        [AtomText(_document, object.bytes, _width, _images) mutableCopy];
                    [one addAttributes:@{NSFontAttributeName : attributes[NSFontAttributeName]}
                                 range:NSMakeRange(0, one.length)];
                    [out appendAttributedString:one];
                    atom++;
                    at++;
                    continue;
                }
                NSUInteger stop = object ? MIN(end, object.index) : end;
                NSString *piece = [p.text substringWithRange:NSMakeRange(at, stop - at)];
                // Capitals only when that keeps one character for one.
                if ((look.caps || look.smallCaps) && piece.uppercaseString.length == piece.length)
                    piece = piece.uppercaseString;
                [out appendAttributedString:[[NSAttributedString alloc] initWithString:piece
                                                                            attributes:attributes]];
                at = stop;
            }
        }
    }
    [out appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n" attributes:mark]];
    [out addAttribute:NSParagraphStyleAttributeName
                value:StyleFor(layout, label.length > 0)
                range:NSMakeRange(0, out.length)];
    return out;
}

- (WEBuiltText *)buildNext:(NSUInteger)count {
    NSArray<WEParagraph *> *blocks = _document.paragraphs;
    if (!_labels)
        _labels = [self labelsFor:blocks];
    WEBuiltText *built = [[WEBuiltText alloc] init];
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] init];
    NSMutableArray *lengths = [NSMutableArray array];
    NSMutableArray *decorations = [NSMutableArray array];
    NSUInteger end = count < blocks.count - _next ? _next + count : blocks.count;
    for (; _next < end; _next++) {
        @autoreleasepool {
            NSUInteger decoration = 0;
            NSAttributedString *one = [self textFor:blocks[_next]
                                              label:_labels[_next]
                                         decoration:&decoration];
            [text appendAttributedString:one];
            [lengths addObject:@(one.length)];
            [decorations addObject:@(decoration)];
        }
    }
    built.text = text;
    built.lengths = lengths;
    built.decorations = decorations;
    return built;
}

@end
