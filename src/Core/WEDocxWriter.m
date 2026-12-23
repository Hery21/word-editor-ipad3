#import "WEDocxWriter.h"

#import "WENotes.h"
#import "WEParts.h"
#import "WEZipRewrite.h"

#define WENS_W "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
#define WENS_R "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
#define WEML "application/vnd.openxmlformats-officedocument.wordprocessingml."
#define XMLHEAD "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"

/// A4 with 2.54 cm margins, as in WEBlankDocument: the width text can use, in twips.
static const int kTextWidth = 9026;
static const double kMaxPictureWidth = 451, kMaxPictureHeight = 650; // points

/// Text made safe for XML: no characters XML forbids, and &, < and > escaped.
static NSString *Escaped(NSString *text) {
    NSMutableString *out = [NSMutableString stringWithCapacity:text.length];
    NSUInteger n = text.length;
    for (NSUInteger i = 0; i < n; i++) {
        unichar c = [text characterAtIndex:i];
        if (c == '&') {
            [out appendString:@"&amp;"];
        } else if (c == '<') {
            [out appendString:@"&lt;"];
        } else if (c == '>') {
            [out appendString:@"&gt;"];
        } else if (c == '"') {
            [out appendString:@"&quot;"];
        } else if (c < 0x20 || c == 0xFFFE || c == 0xFFFF) {
            continue;
        } else if (c >= 0xD800 && c <= 0xDBFF) {
            if (i + 1 < n) {
                unichar next = [text characterAtIndex:i + 1];
                if (next >= 0xDC00 && next <= 0xDFFF) {
                    [out appendFormat:@"%C%C", c, next];
                    i++;
                    continue;
                }
            }
            [out appendFormat:@"%C", (unichar)0xFFFD];
        } else if (c >= 0xDC00 && c <= 0xDFFF) {
            [out appendFormat:@"%C", (unichar)0xFFFD];
        } else {
            [out appendFormat:@"%C", c];
        }
    }
    return out;
}

NSString *WEDocxHighlightName(NSString *rgb) {
    static const struct {
        const char *name;
        int r, g, b;
    } colours[] = {{"yellow", 255, 255, 0},    {"green", 0, 255, 0},      {"cyan", 0, 255, 255},
                   {"magenta", 255, 0, 255},   {"blue", 0, 0, 255},       {"red", 255, 0, 0},
                   {"darkBlue", 0, 0, 128},    {"darkCyan", 0, 128, 128}, {"darkGreen", 0, 128, 0},
                   {"darkMagenta", 128, 0, 128}, {"darkRed", 128, 0, 0}, {"darkYellow", 128, 128, 0},
                   {"darkGray", 128, 128, 128}, {"lightGray", 192, 192, 192}, {"black", 0, 0, 0},
                   {"white", 255, 255, 255}};
    unsigned value = 0;
    [[NSScanner scannerWithString:rgb] scanHexInt:&value];
    int r = (value >> 16) & 255, g = (value >> 8) & 255, b = value & 255;
    int best = 0;
    long bestDistance = -1;
    for (int i = 0; i < (int)(sizeof colours / sizeof colours[0]); i++) {
        long dr = r - colours[i].r, dg = g - colours[i].g, db = b - colours[i].b;
        long distance = dr * dr + dg * dg + db * db;
        if (bestDistance < 0 || distance < bestDistance) {
            bestDistance = distance;
            best = i;
        }
    }
    return [NSString stringWithUTF8String:colours[best].name];
}

/// Properties in the order the standard requires (PLAN.md appendix A).
static NSString *RunProperties(WEImportRun *run) {
    NSMutableString *p = [NSMutableString string];
    if (run.font.length) {
        NSString *font = Escaped(run.font);
        [p appendFormat:@"<w:rFonts w:ascii=\"%@\" w:hAnsi=\"%@\" w:cs=\"%@\"/>", font, font, font];
    }
    if (run.bold)
        [p appendString:@"<w:b/>"];
    if (run.italic)
        [p appendString:@"<w:i/>"];
    if (run.strike)
        [p appendString:@"<w:strike/>"];
    if (run.color.length == 6)
        [p appendFormat:@"<w:color w:val=\"%@\"/>", run.color.uppercaseString];
    if (run.halfPoints > 0)
        [p appendFormat:@"<w:sz w:val=\"%d\"/><w:szCs w:val=\"%d\"/>", run.halfPoints,
                        run.halfPoints];
    if (run.highlight.length == 6)
        [p appendFormat:@"<w:highlight w:val=\"%@\"/>", WEDocxHighlightName(run.highlight)];
    if (run.underline)
        [p appendString:@"<w:u w:val=\"single\"/>"];
    if (run.vertAlign == 1 || run.vertAlign == 2)
        [p appendFormat:@"<w:vertAlign w:val=\"%@\"/>",
                        run.vertAlign == 1 ? @"superscript" : @"subscript"];
    return p.length ? [NSString stringWithFormat:@"<w:rPr>%@</w:rPr>", p] : @"";
}

static NSString *ParagraphProperties(WEImportParagraph *paragraph, int list) {
    NSMutableString *p = [NSMutableString string];
    if (paragraph.heading >= 1 && paragraph.heading <= 9)
        [p appendFormat:@"<w:pStyle w:val=\"Heading%d\"/>", MIN(paragraph.heading, 6)];
    if (paragraph.pageBreakBefore)
        [p appendString:@"<w:pageBreakBefore/>"];
    if (list > 0)
        [p appendFormat:@"<w:numPr><w:ilvl w:val=\"%d\"/><w:numId w:val=\"%d\"/></w:numPr>",
                        MAX(0, MIN(8, paragraph.listLevel)), list];
    else if (paragraph.leftIndent || paragraph.firstIndent) {
        int first = paragraph.firstIndent;
        if (first < 0)
            [p appendFormat:@"<w:ind w:left=\"%d\" w:hanging=\"%d\"/>", paragraph.leftIndent,
                            -first];
        else
            [p appendFormat:@"<w:ind w:left=\"%d\" w:firstLine=\"%d\"/>", paragraph.leftIndent,
                            first];
    }
    NSString *const jc[] = {nil, @"center", @"right", @"both"};
    if (paragraph.alignment > WEImportLeft && paragraph.alignment <= WEImportJustified)
        [p appendFormat:@"<w:jc w:val=\"%@\"/>", jc[paragraph.alignment]];
    return p.length ? [NSString stringWithFormat:@"<w:pPr>%@</w:pPr>", p] : @"";
}

/// Builds the parts while the document is written.
@interface WEDocxBuilder : NSObject {
  @public
    WEParts *_parts;
    WEImportReport *_report;
    NSMutableString *_footnotes, *_endnotes;
    int _nextFootnote, _nextEndnote, _bullets, _numbers;
    BOOL _inPart, _inNote, _lastWasList;
}
@end

@implementation WEDocxBuilder
@end

/// A picture's size in pixels from its header, for when the file gives no size.
static BOOL PictureSize(NSData *data, double *width, double *height) {
    const uint8_t *b = (const uint8_t *)data.bytes;
    NSUInteger n = data.length;
    if (n >= 24 && b[0] == 0x89 && b[1] == 'P' && b[12] == 'I' && b[13] == 'H') {
        *width = (uint32_t)b[16] << 24 | (uint32_t)b[17] << 16 | (uint32_t)b[18] << 8 | b[19];
        *height = (uint32_t)b[20] << 24 | (uint32_t)b[21] << 16 | (uint32_t)b[22] << 8 | b[23];
        return *width > 0 && *height > 0;
    }
    if (n < 4 || b[0] != 0xFF || b[1] != 0xD8)
        return NO;
    NSUInteger i = 2;
    while (i + 9 < n) {
        if (b[i] != 0xFF) {
            i++;
            continue;
        }
        uint8_t marker = b[i + 1];
        NSUInteger length = b[i + 2] << 8 | b[i + 3];
        if (marker >= 0xC0 && marker <= 0xCF && marker != 0xC4 && marker != 0xC8 &&
            marker != 0xCC) {
            *height = b[i + 5] << 8 | b[i + 6];
            *width = b[i + 7] << 8 | b[i + 8];
            return *width > 0 && *height > 0;
        }
        if (length < 2)
            return NO;
        i += 2 + length;
    }
    return NO;
}

static NSString *ParagraphXML(WEDocxBuilder *builder, WEImportParagraph *paragraph);

static NSString *RunXML(WEDocxBuilder *builder, WEImportRun *run) {
    NSString *look = RunProperties(run);
    switch (run.kind) {
    case WEImportText:
        if (!run.text.length)
            return @"";
        return [NSString stringWithFormat:@"<w:r>%@<w:t xml:space=\"preserve\">%@</w:t></w:r>",
                                          look, Escaped(run.text)];
    case WEImportTab:
        return [NSString stringWithFormat:@"<w:r>%@<w:tab/></w:r>", look];
    case WEImportLineBreak:
        return [NSString stringWithFormat:@"<w:r>%@<w:br/></w:r>", look];
    case WEImportPageBreak:
        if (builder && (builder->_inPart || builder->_inNote))
            return @"";
        return [NSString stringWithFormat:@"<w:r>%@<w:br w:type=\"page\"/></w:r>", look];
    case WEImportPicture: {
        if (!builder)
            return @"";
        if (builder->_inNote) { // a note's part has relationships of its own
            [builder->_report lost:@"picture in a note or comment"
                              many:@"pictures in notes or comments"];
            return @"";
        }
        if (builder->_inPart) {
            [builder->_report lost:@"picture in a header or footer"
                              many:@"pictures in headers or footers"];
            return @"";
        }
        NSString *type = [run.pictureType isEqualToString:@"png"] ? @"png" : @"jpeg";
        double width = run.width, height = run.height;
        if (width <= 0 || height <= 0) {
            double w = 0, h = 0;
            if (PictureSize(run.picture, &w, &h)) {
                width = w * 0.75; // pixels at 96 per inch, in points
                height = h * 0.75;
            } else {
                width = height = 100;
            }
        }
        double scale = MIN(1.0, MIN(kMaxPictureWidth / width, kMaxPictureHeight / height));
        NSData *drawing = [builder->_parts pictureWith:run.picture
                                             extension:type
                                                 width:width * scale
                                                height:height * scale];
        NSString *xml = [[NSString alloc] initWithData:drawing encoding:NSUTF8StringEncoding];
        return [NSString stringWithFormat:@"<w:r>%@%@</w:r>", look, xml ? xml : @""];
    }
    case WEImportCommentStart:
        if (!builder || builder->_inPart || builder->_inNote)
            return @"";
        return [NSString stringWithFormat:@"<w:commentRangeStart w:id=\"%d\"/>", run.comment];
    case WEImportCommentEnd:
        if (!builder || builder->_inPart || builder->_inNote)
            return @"";
        return [NSString stringWithFormat:@"<w:commentRangeEnd w:id=\"%d\"/><w:r>"
                                          @"<w:commentReference w:id=\"%d\"/></w:r>",
                                          run.comment, run.comment];
    case WEImportNote: {
        if (!builder || builder->_inPart || builder->_inNote) {
            if (builder)
                [builder->_report lost:@"note inside a note or header"
                                  many:@"notes inside notes or headers"];
            return @"";
        }
        BOOL endnote = run.endnote;
        int identifier = endnote ? builder->_nextEndnote++ : builder->_nextFootnote++;
        NSString *kind = endnote ? @"endnote" : @"footnote";
        NSMutableString *notes = endnote ? builder->_endnotes : builder->_footnotes;
        [notes appendFormat:@"<w:%@ w:id=\"%d\">", kind, identifier];
        builder->_inNote = YES;
        BOOL first = YES;
        NSArray *paragraphs = run.note.count ? run.note : [NSArray arrayWithObject:
                                                              [[WEImportParagraph alloc] init]];
        for (WEImportParagraph *p in paragraphs) {
            NSString *xml = ParagraphXML(builder, p);
            if (first) {
                // Word's number at the start of the note.
                NSString *mark = [NSString
                    stringWithFormat:@"<w:r><w:rPr><w:vertAlign w:val=\"superscript\"/></w:rPr>"
                                     @"<w:%@Ref/></w:r><w:r><w:t xml:space=\"preserve\"> </w:t>"
                                     @"</w:r>",
                                     kind];
                NSRange end = [xml rangeOfString:@"</w:pPr>"];
                NSUInteger at = end.location != NSNotFound ? NSMaxRange(end) : 5; // after <w:p>
                xml = [NSString stringWithFormat:@"%@%@%@", [xml substringToIndex:at], mark,
                                                 [xml substringFromIndex:at]];
                first = NO;
            }
            [notes appendString:xml];
        }
        builder->_inNote = NO;
        [notes appendFormat:@"</w:%@>", kind];
        NSData *atom = WENoteReferenceAtom(endnote ? WENoteEndnote : WENoteFootnote,
                                           [NSString stringWithFormat:@"%d", identifier]);
        NSString *reference = [[NSString alloc] initWithData:atom encoding:NSUTF8StringEncoding];
        return [NSString
            stringWithFormat:@"<w:r><w:rPr><w:vertAlign w:val=\"superscript\"/></w:rPr>%@</w:r>",
                             reference ? reference : @""];
    }
    }
    return @"";
}

/// The list number a paragraph uses, made when a list starts.
static int ListOf(WEDocxBuilder *builder, WEImportParagraph *paragraph) {
    if (!builder || paragraph.list == 0 || builder->_inPart || builder->_inNote) {
        if (builder && !builder->_inPart && !builder->_inNote)
            builder->_lastWasList = NO;
        return 0;
    }
    BOOL bullets = paragraph.list == 1;
    BOOL starts = paragraph.listRestart; // the reader says when a list counts from 1 again
    builder->_lastWasList = YES;
    if (bullets) {
        if (!builder->_bullets)
            builder->_bullets = [builder->_parts listWithBullets:YES restart:NO];
        return builder->_bullets;
    }
    if (starts || !builder->_numbers)
        builder->_numbers = [builder->_parts listWithBullets:NO restart:builder->_numbers != 0];
    return builder->_numbers;
}

static NSString *ParagraphXML(WEDocxBuilder *builder, WEImportParagraph *paragraph) {
    NSMutableString *xml = [NSMutableString stringWithString:@"<w:p>"];
    [xml appendString:ParagraphProperties(paragraph, ListOf(builder, paragraph))];
    NSString *link = nil;
    for (WEImportRun *run in paragraph.runs) {
        NSString *wanted = builder && !builder->_inPart && !builder->_inNote ? run.link : nil;
        if (run.kind == WEImportNote || run.kind == WEImportPicture)
            wanted = nil;
        if (link && ![link isEqualToString:wanted ? wanted : @""]) {
            [xml appendString:@"</w:hyperlink>"];
            link = nil;
        }
        if (wanted.length && !link) {
            NSData *start = [builder->_parts linkTo:wanted];
            NSString *tag = [[NSString alloc] initWithData:start encoding:NSUTF8StringEncoding];
            if (tag) {
                [xml appendString:tag];
                link = wanted;
            }
        }
        [xml appendString:RunXML(builder, run)];
    }
    if (link)
        [xml appendString:@"</w:hyperlink>"];
    [xml appendString:@"</w:p>"];
    return xml;
}

NSString *WEDocxParagraphXML(WEImportParagraph *paragraph) {
    return ParagraphXML(nil, paragraph);
}

static NSString *TableXML(WEDocxBuilder *builder, WEImportTable *table) {
    NSUInteger columns = 0;
    for (NSArray *row in table.rows)
        columns = MAX(columns, row.count);
    if (!columns)
        return @"";
    NSMutableArray *widths = [NSMutableArray array];
    int total = 0;
    BOOL given = table.widths.count == columns;
    for (NSNumber *w in table.widths) {
        if (w.intValue <= 0)
            given = NO;
        total += w.intValue;
    }
    for (NSUInteger i = 0; i < columns; i++) {
        int w = (int)(kTextWidth / columns);
        if (given) {
            w = [[table.widths objectAtIndex:i] intValue];
            if (total > kTextWidth)
                w = (int)((long long)w * kTextWidth / total);
        }
        [widths addObject:[NSNumber numberWithInt:MAX(w, 100)]];
    }
    NSMutableString *xml = [NSMutableString
        stringWithString:@"<w:tbl><w:tblPr><w:tblW w:w=\"0\" w:type=\"auto\"/><w:tblBorders>"];
    NSString *const sides[] = {@"top", @"left", @"bottom", @"right", @"insideH", @"insideV"};
    for (int i = 0; i < 6; i++)
        [xml appendFormat:@"<w:%@ w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"auto\"/>",
                          sides[i]];
    [xml appendString:@"</w:tblBorders><w:tblLayout w:type=\"fixed\"/></w:tblPr><w:tblGrid>"];
    for (NSNumber *w in widths)
        [xml appendFormat:@"<w:gridCol w:w=\"%d\"/>", w.intValue];
    [xml appendString:@"</w:tblGrid>"];
    for (NSArray *row in table.rows) {
        [xml appendString:@"<w:tr>"];
        for (NSUInteger i = 0; i < columns; i++) {
            [xml appendFormat:@"<w:tc><w:tcPr><w:tcW w:w=\"%d\" w:type=\"dxa\"/></w:tcPr>",
                              [[widths objectAtIndex:i] intValue]];
            NSArray *cell = i < row.count ? [row objectAtIndex:i] : nil;
            if (cell.count)
                for (WEImportParagraph *p in cell)
                    [xml appendString:ParagraphXML(builder, p)];
            else
                [xml appendString:@"<w:p/>"];
            [xml appendString:@"</w:tc>"];
        }
        [xml appendString:@"</w:tr>"];
    }
    [xml appendString:@"</w:tbl>"];
    if (table.merged)
        [builder->_report simplified:@"table with merged cells" many:@"tables with merged cells"];
    return xml;
}

static NSData *Data(NSString *text) {
    return [text dataUsingEncoding:NSUTF8StringEncoding];
}

static NSString *Text(NSData *data) {
    return data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
}

/// `xml` with `text` put in before the last `closing` tag.
static NSString *BeforeLast(NSString *xml, NSString *closing, NSString *text) {
    if (!xml)
        return nil;
    NSRange at = [xml rangeOfString:closing options:NSBackwardsSearch];
    if (at.location == NSNotFound)
        return nil;
    return [NSString stringWithFormat:@"%@%@%@", [xml substringToIndex:at.location], text,
                                      [xml substringFromIndex:at.location]];
}

/// Fills a notes part WEParts made with its separators.
static BOOL AddNotes(WEDocxBuilder *builder, WENoteKind kind, NSString *notes) {
    if (!notes.length)
        return YES;
    NSString *part = [builder->_parts addNotesPart:kind];
    NSString *xml = Text([builder->_parts partNamed:part ? part : @""]);
    xml = BeforeLast(xml, [NSString stringWithFormat:@"</w:%@>", WENotesPartType(kind)], notes);
    if (!xml)
        return NO;
    [builder->_parts setData:Data(xml) ofPart:part];
    return YES;
}

/// A header or footer part with its content type and relationship; returns the relationship id.
static NSString *AddHeaderPart(WEDocxBuilder *builder, NSArray *paragraphs, BOOL footer) {
    if (!paragraphs.count)
        return nil;
    NSString *kind = footer ? @"footer" : @"header";
    NSString *file = [kind stringByAppendingString:@"1.xml"];
    NSString *root = footer ? @"w:ftr" : @"w:hdr";
    NSMutableString *xml = [NSMutableString
        stringWithFormat:@XMLHEAD "<%@ xmlns:w=\"" WENS_W "\" xmlns:r=\"" WENS_R "\">", root];
    builder->_inPart = YES;
    for (WEImportParagraph *p in paragraphs)
        [xml appendString:ParagraphXML(builder, p)];
    builder->_inPart = NO;
    [xml appendFormat:@"</%@>", root];
    [builder->_parts setData:Data(xml) ofPart:[@"word/" stringByAppendingString:file]];

    NSString *identifier = footer ? @"rIdWEFooter1" : @"rIdWEHeader1";
    NSString *rels = Text([builder->_parts partNamed:@"word/_rels/document.xml.rels"]);
    rels = BeforeLast(rels, @"</Relationships>",
                      [NSString stringWithFormat:@"<Relationship Id=\"%@\" Type=\"" WENS_R
                                                 "/%@\" Target=\"%@\"/>",
                                                 identifier, kind, file]);
    NSString *types = Text([builder->_parts partNamed:@"[Content_Types].xml"]);
    types = BeforeLast(types, @"</Types>",
                       [NSString stringWithFormat:@"<Override PartName=\"/word/%@\" "
                                                  @"ContentType=\"" WEML "%@+xml\"/>",
                                                  file, kind]);
    if (!rels || !types)
        return nil;
    [builder->_parts setData:Data(rels) ofPart:@"word/_rels/document.xml.rels"];
    [builder->_parts setData:Data(types) ofPart:@"[Content_Types].xml"];
    return identifier;
}

/// Headings 4 to 6, which WEBlankDocument does not have.
static BOOL AddHeadingStyles(WEDocxBuilder *builder) {
    NSString *styles = Text([builder->_parts partNamed:@"word/styles.xml"]);
    NSMutableString *more = [NSMutableString string];
    for (int level = 4; level <= 6; level++)
        [more appendFormat:@"<w:style w:type=\"paragraph\" w:styleId=\"Heading%d\"><w:name "
                           @"w:val=\"heading %d\"/><w:basedOn w:val=\"Normal\"/><w:next "
                           @"w:val=\"Normal\"/><w:qFormat/><w:pPr><w:keepNext/><w:spacing "
                           @"w:before=\"160\" w:after=\"80\"/><w:outlineLvl w:val=\"%d\"/>"
                           @"</w:pPr><w:rPr><w:b/>%@<w:color w:val=\"2F5496\"/><w:sz "
                           @"w:val=\"22\"/></w:rPr></w:style>",
                           level, level, level - 1, level == 5 ? @"" : @"<w:i/>"];
    styles = BeforeLast(styles, @"</w:styles>", more);
    if (!styles)
        return NO;
    [builder->_parts setData:Data(styles) ofPart:@"word/styles.xml"];
    return YES;
}

/// The comments part: each comment's paragraphs, with Word's mark at the start of the first.
static BOOL AddComments(WEDocxBuilder *builder, NSArray *comments) {
    if (!comments.count)
        return YES;
    NSString *part = [builder->_parts addCommentsPart];
    NSString *xml = Text([builder->_parts partNamed:part ? part : @""]);
    NSMutableString *all = [NSMutableString string];
    builder->_inNote = YES;
    for (NSUInteger i = 0; i < comments.count; i++) {
        WEImportComment *comment = [comments objectAtIndex:i];
        [all appendFormat:@"<w:comment w:id=\"%lu\" w:author=\"%@\"", (unsigned long)i,
                          Escaped(comment.author ? comment.author : @"")];
        if (comment.date.length)
            [all appendFormat:@" w:date=\"%@\"", Escaped(comment.date)];
        if (comment.initials.length)
            [all appendFormat:@" w:initials=\"%@\"", Escaped(comment.initials)];
        [all appendString:@">"];
        NSArray *paragraphs = comment.paragraphs.count
                                  ? comment.paragraphs
                                  : [NSArray arrayWithObject:[[WEImportParagraph alloc] init]];
        BOOL first = YES;
        for (WEImportParagraph *p in paragraphs) {
            NSString *one = ParagraphXML(builder, p);
            if (first) {
                NSRange end = [one rangeOfString:@"</w:pPr>"];
                NSUInteger at = end.location != NSNotFound ? NSMaxRange(end) : 5; // after <w:p>
                one = [NSString stringWithFormat:@"%@<w:r><w:annotationRef/></w:r>%@",
                                                 [one substringToIndex:at],
                                                 [one substringFromIndex:at]];
                first = NO;
            }
            [all appendString:one];
        }
        [all appendString:@"</w:comment>"];
    }
    builder->_inNote = NO;
    xml = BeforeLast(xml, @"</w:comments>", all);
    if (!xml || !part)
        return NO;
    [builder->_parts setData:Data(xml) ofPart:part];
    return YES;
}

NSData *WEDocxFromImport(WEImportDocument *document) {
    NSData *blank = WEBlankDocument();
    WEDocxBuilder *builder = [[WEDocxBuilder alloc] init];
    builder->_parts = [WEParts partsOfDocument:blank];
    builder->_report = document.report;
    builder->_footnotes = [[NSMutableString alloc] init];
    builder->_endnotes = [[NSMutableString alloc] init];
    builder->_nextFootnote = builder->_nextEndnote = 1;
    if (!builder->_parts || !AddHeadingStyles(builder))
        return nil;

    NSMutableString *body = [NSMutableString string];
    NSUInteger count = document.blocks.count;
    for (NSUInteger i = 0; i < count; i++) {
        id block = [document.blocks objectAtIndex:i];
        if ([block isKindOfClass:[WEImportTable class]]) {
            builder->_lastWasList = NO;
            [body appendString:TableXML(builder, block)];
            // Word joins tables that touch, and wants a paragraph before the section's settings.
            if (i + 1 == count || [[document.blocks objectAtIndex:i + 1]
                                      isKindOfClass:[WEImportTable class]])
                [body appendString:@"<w:p/>"];
        } else {
            [body appendString:ParagraphXML(builder, block)];
        }
    }
    if (!body.length)
        [body appendString:@"<w:p/>"];

    if (!AddNotes(builder, WENoteFootnote, builder->_footnotes) ||
        !AddNotes(builder, WENoteEndnote, builder->_endnotes))
        return nil;
    if (!AddComments(builder, document.comments))
        return nil;
    NSMutableString *references = [NSMutableString string];
    NSString *header = AddHeaderPart(builder, document.header, NO);
    NSString *footer = AddHeaderPart(builder, document.footer, YES);
    if (header)
        [references appendFormat:@"<w:headerReference w:type=\"default\" r:id=\"%@\"/>", header];
    if (footer)
        [references appendFormat:@"<w:footerReference w:type=\"default\" r:id=\"%@\"/>", footer];

    NSString *main = Text([builder->_parts partNamed:@"word/document.xml"]);
    if (!main)
        return nil;
    NSString *empty = @"<w:body><w:p/><w:sectPr>";
    if ([main rangeOfString:empty].location == NSNotFound)
        return nil;
    main = [main stringByReplacingOccurrencesOfString:empty
                                           withString:[NSString stringWithFormat:@"<w:body>%@<w:sectPr>%@",
                                                                                 body, references]];
    NSData *mainData = Data(main);
    if (!mainData)
        return nil;
    [builder->_parts setData:mainData ofPart:@"word/document.xml"];
    RDZipArchive *archive = [RDZipArchive archiveWithData:blank error:NULL];
    if (!archive)
        return nil;
    return WEZipRewriteParts(archive, builder->_parts.changed, [NSDate date], NULL);
}
