#import "WEParts.h"

#import "WEElement.h"
#import "WEPackageZip.h"
#import "WEZipRewrite.h"
#import "WEZipWriter.h"

#include <string.h>

#define WENS_W "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
#define WENS_R "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
#define WENS_PKG "http://schemas.openxmlformats.org/package/2006/"
#define WENS_A "http://schemas.openxmlformats.org/drawingml/2006/main"
#define WENS_PIC "http://schemas.openxmlformats.org/drawingml/2006/picture"
#define WENS_WP "http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"
#define WEML "application/vnd.openxmlformats-officedocument.wordprocessingml."
#define XMLHEAD "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"

static const double kEMUPerPoint = 12700;

static NSData *Data(NSString *text) {
    return [text dataUsingEncoding:NSUTF8StringEncoding];
}

static NSString *Escaped(NSString *value) {
    NSString *out = [value stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"];
    out = [out stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"];
    return [out stringByReplacingOccurrencesOfString:@"\"" withString:@"&quot;"];
}

/// `xml` with `text` put in at byte `at`.
static NSData *Inserted(NSData *xml, NSUInteger at, NSString *text) {
    NSMutableData *out = [NSMutableData dataWithData:[xml subdataWithRange:NSMakeRange(0, at)]];
    [out appendData:Data(text)];
    [out appendData:[xml subdataWithRange:NSMakeRange(at, xml.length - at)]];
    return out;
}

/// `xml` with `text` as the last thing inside its root element.
static NSData *Appended(NSData *xml, NSString *text) {
    WEElement *root = [WEElement rootOfData:xml];
    if (!root)
        return xml;
    const char *bytes = (const char *)xml.bytes;
    NSUInteger end = NSMaxRange(root.range);
    if (end >= 2 && bytes[end - 2] == '/') { // <Relationships/>: open it up
        NSMutableData *out =
            [NSMutableData dataWithData:[xml subdataWithRange:NSMakeRange(0, end - 2)]];
        [out appendData:Data([NSString stringWithFormat:@">%@</%@>", text, root.name])];
        return out;
    }
    NSUInteger close = end;
    while (close > 0 && bytes[close - 1] != '<')
        close--;
    return Inserted(xml, close - 1, text);
}

@implementation WEParts

@synthesize changed = _changed;

+ (instancetype)partsOfDocument:(NSData *)file {
    WEPackageResult result;
    RDZipArchive *archive = WEPackageCheckData(file, &result);
    WEParts *parts = nil;
    if (archive) {
        parts = [[WEParts alloc] init];
        parts->_archive = archive;
        parts->_main = [[NSString alloc] initWithUTF8String:result.mainPart];
        parts.changed = [NSMutableDictionary dictionary];
    }
    WEPackageResultFree(&result);
    return parts;
}

- (NSData *)part:(NSString *)name {
    NSData *changed = [_changed objectForKey:name];
    if (changed)
        return changed;
    NSString *entry = WEPackageEntryName(_archive, name);
    return entry ? [_archive dataForEntry:entry error:NULL] : nil;
}

/// Kept under the name the archive already uses, when it has the part.
- (void)set:(NSData *)data part:(NSString *)name {
    NSString *entry = WEPackageEntryName(_archive, name);
    [_changed setObject:data forKey:entry ? entry : name];
}

- (NSString *)folder {
    return [_main stringByDeletingLastPathComponent];
}

- (NSString *)relationshipsPart {
    return [[[self folder] stringByAppendingPathComponent:@"_rels"]
        stringByAppendingPathComponent:[[_main lastPathComponent]
                                           stringByAppendingString:@".rels"]];
}

/// The id of a relationship from the main part, added when there is none yet.
- (NSString *)relationship:(NSString *)type target:(NSString *)target external:(BOOL)external {
    NSString *name = [self relationshipsPart];
    NSData *xml = [self part:name];
    if (!xml)
        xml = Data(@XMLHEAD "<Relationships xmlns=\"" WENS_PKG "relationships\"/>");
    NSString *full = [NSString stringWithFormat:@"%@/%@", @WENS_R, type];
    NSMutableArray *used = [NSMutableArray array];
    for (WEElement *r in [WEElement rootOfData:xml].children) {
        NSString *identifier = [r.attributes objectForKey:@"Id"];
        if (identifier)
            [used addObject:identifier];
        if ([[r.attributes objectForKey:@"Type"] isEqualToString:full] &&
            [[r.attributes objectForKey:@"Target"] isEqualToString:target])
            return identifier;
    }
    int n = 1;
    while ([used containsObject:[NSString stringWithFormat:@"rId%d", n]])
        n++;
    NSString *identifier = [NSString stringWithFormat:@"rId%d", n];
    [self
         set:Appended(xml,
                      [NSString
                          stringWithFormat:@"<Relationship Id=\"%@\" Type=\"%@\" Target=\"%@\"%@/>",
                                           identifier, full, Escaped(target),
                                           external ? @" TargetMode=\"External\"" : @""])
        part:name];
    return identifier;
}

/// Declares the type of a part, by its name or by its extension.
- (void)contentType:(NSString *)type forPart:(NSString *)part extension:(NSString *)extension {
    NSString *name = @"[Content_Types].xml";
    NSData *xml = [self part:name];
    NSString *key = part ? @"PartName" : @"Extension";
    NSString *value = part ? [@"/" stringByAppendingString:part] : extension;
    for (WEElement *child in [WEElement rootOfData:xml].children)
        if ([[[child.attributes objectForKey:key] lowercaseString]
                isEqualToString:value.lowercaseString])
            return;
    [self set:Appended(xml, [NSString stringWithFormat:@"<%@ %@=\"%@\" ContentType=\"%@\"/>",
                                                       part ? @"Override" : @"Default", key, value,
                                                       type])
         part:name];
}

- (NSData *)partNamed:(NSString *)name {
    return [self part:name];
}

- (void)setData:(NSData *)data ofPart:(NSString *)name {
    [self set:data part:name];
}

- (NSString *)addNotesPart:(WENoteKind)kind {
    NSString *type = WENotesPartType(kind);
    NSString *full = [NSString stringWithFormat:@"%@/%@", @WENS_R, type];
    for (WEElement *r in [WEElement rootOfData:[self part:[self relationshipsPart]]].children)
        if ([[r.attributes objectForKey:@"Type"] isEqualToString:full])
            return nil;
    NSString *file = [type stringByAppendingString:@".xml"];
    NSString *part = [[self folder] stringByAppendingPathComponent:file];
    NSString *one = kind == WENoteEndnote ? @"endnote" : @"footnote";
    NSString *xml = [NSString
        stringWithFormat:@XMLHEAD "<w:%@ xmlns:w=\"" WENS_W "\" xmlns:r=\"" WENS_R "\">"
                         "<w:%@ w:type=\"separator\" w:id=\"-1\"><w:p><w:r><w:separator/></w:r>"
                         "</w:p></w:%@><w:%@ w:type=\"continuationSeparator\" w:id=\"0\"><w:p><w:r>"
                         "<w:continuationSeparator/></w:r></w:p></w:%@></w:%@>",
                         type, one, one, one, one, type];
    [self set:Data(xml) part:part];
    [self contentType:[NSString stringWithFormat:@"%@%@+xml", @WEML, type]
              forPart:part
            extension:nil];
    [self relationship:type target:file external:NO];
    return part;
}

- (NSString *)entryNameOfPart:(NSString *)name {
    NSString *entry = WEPackageEntryName(_archive, name);
    return entry ? entry : name;
}

- (NSString *)addCommentsPart {
    NSString *full = [NSString stringWithFormat:@"%@/comments", @WENS_R];
    for (WEElement *r in [WEElement rootOfData:[self part:[self relationshipsPart]]].children)
        if ([[r.attributes objectForKey:@"Type"] isEqualToString:full])
            return nil;
    NSString *part = [[self folder] stringByAppendingPathComponent:@"comments.xml"];
    [self set:Data(@XMLHEAD "<w:comments xmlns:w=\"" WENS_W "\" xmlns:r=\"" WENS_R "\">"
                            "</w:comments>")
         part:part];
    [self contentType:@WEML "comments+xml" forPart:part extension:nil];
    [self relationship:@"comments" target:@"comments.xml" external:NO];
    return part;
}

- (NSData *)linkTo:(NSString *)address {
    NSString *identifier = [self relationship:@"hyperlink" target:address external:YES];
    return Data([NSString
        stringWithFormat:@"<w:hyperlink xmlns:r=\"%@\" r:id=\"%@\">", @WENS_R, identifier]);
}

- (NSData *)pictureWith:(NSData *)picture
              extension:(NSString *)extension
                  width:(double)width
                 height:(double)height {
    NSString *media = [[self folder] stringByAppendingPathComponent:@"media"];
    NSString *name = nil, *part = nil;
    int n = 0;
    do {
        name = [NSString stringWithFormat:@"we%d.%@", ++n, extension];
        part = [media stringByAppendingPathComponent:name];
    } while ([self part:part]);
    [self set:picture part:part];
    [self contentType:[@"image/" stringByAppendingString:extension]
              forPart:nil
            extension:extension];
    NSString *identifier = [self relationship:@"image"
                                       target:[@"media/" stringByAppendingString:name]
                                     external:NO];
    long long cx = (long long)(width * kEMUPerPoint), cy = (long long)(height * kEMUPerPoint);
    int drawing = 1000 + n; // ids of drawings must differ within a document
    return Data([NSString
        stringWithFormat:
            @"<w:drawing><wp:inline xmlns:wp=\"" WENS_WP "\" distT=\"0\" distB=\"0\" distL=\"0\" "
            @"distR=\"0\"><wp:extent cx=\"%lld\" cy=\"%lld\"/><wp:docPr id=\"%d\" "
            @"name=\"Picture %d\"/><a:graphic xmlns:a=\"" WENS_A "\"><a:graphicData uri=\"" WENS_PIC
             "\"><pic:pic xmlns:pic=\"" WENS_PIC "\"><pic:nvPicPr><pic:cNvPr id=\"%d\" "
            @"name=\"%@\"/><pic:cNvPicPr/></pic:nvPicPr><pic:blipFill><a:blip xmlns:r=\"" WENS_R
             "\" r:embed=\"%@\"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr>"
            @"<a:xfrm><a:off x=\"0\" y=\"0\"/><a:ext cx=\"%lld\" cy=\"%lld\"/></a:xfrm>"
            @"<a:prstGeom prst=\"rect\"><a:avLst/></a:prstGeom></pic:spPr></pic:pic>"
            @"</a:graphicData></a:graphic></wp:inline></w:drawing>",
            cx, cy, drawing, drawing, drawing, name, identifier, cx, cy]);
}

/// A list of nine levels: bullets, or 1. a) i.
static NSString *AbstractList(int identifier, BOOL bullets) {
    NSMutableString *xml =
        [NSMutableString stringWithFormat:@"<w:abstractNum w:abstractNumId=\"%d\">", identifier];
    for (int level = 0; level < 9; level++) {
        NSString *format, *text;
        if (bullets) {
            format = @"bullet";
            text = [NSString stringWithFormat:@"%C", (unichar)(level % 2 ? 0x25E6 : 0x2022)];
        } else {
            NSString *const formats[] = {@"decimal", @"lowerLetter", @"lowerRoman"};
            format = formats[level % 3];
            text = [NSString stringWithFormat:@"%%%d%@", level + 1, level % 3 == 1 ? @")" : @"."];
        }
        [xml appendFormat:@"<w:lvl w:ilvl=\"%d\"><w:start w:val=\"1\"/><w:numFmt w:val=\"%@\"/>"
                          @"<w:lvlText w:val=\"%@\"/><w:lvlJc w:val=\"left\"/><w:pPr>"
                          @"<w:ind w:left=\"%d\" w:hanging=\"360\"/></w:pPr></w:lvl>",
                          level, format, text, 720 * (level + 1)];
    }
    [xml appendString:@"</w:abstractNum>"];
    return xml;
}

- (int)listWithBullets:(BOOL)bullets restart:(BOOL)restart {
    NSString *name = [[self folder] stringByAppendingPathComponent:@"numbering.xml"];
    NSData *xml = [self part:name];
    if (!xml) {
        xml = Data(@XMLHEAD "<w:numbering xmlns:w=\"" WENS_W "\"></w:numbering>");
        [self contentType:@WEML "numbering+xml" forPart:name extension:nil];
        [self relationship:@"numbering" target:@"numbering.xml" external:NO];
    }
    WEElement *root = [WEElement rootOfData:xml];
    // What is there already: each abstract list's first format, and the lists that use it.
    NSMutableDictionary *formats = [NSMutableDictionary dictionary];
    int lastAbstract = -1, lastList = 0;
    NSUInteger firstList = NSNotFound;
    int reused = 0;
    NSString *wanted = nil;
    for (WEElement *child in root.children) {
        if ([child.name isEqualToString:@"w:abstractNum"]) {
            NSString *identifier = [child.attributes objectForKey:@"w:abstractNumId"];
            lastAbstract = MAX(lastAbstract, identifier.intValue);
            for (WEElement *level in child.children)
                if ([level.name isEqualToString:@"w:lvl"] &&
                    [[level.attributes objectForKey:@"w:ilvl"] intValue] == 0 &&
                    [level valueOf:@"w:numFmt"] && identifier)
                    [formats setObject:[level valueOf:@"w:numFmt"] forKey:identifier];
        } else if ([child.name isEqualToString:@"w:num"]) {
            if (firstList == NSNotFound)
                firstList = child.range.location;
            int identifier = [[child.attributes objectForKey:@"w:numId"] intValue];
            lastList = MAX(lastList, identifier);
            NSString *abstract = [child valueOf:@"w:abstractNumId"];
            if (!reused &&
                [[formats objectForKey:abstract]
                    isEqualToString:bullets ? @"bullet" : @"decimal"] &&
                ![child child:@"w:lvlOverride"]) {
                reused = identifier;
                wanted = abstract;
            }
        }
    }
    if (reused && !restart)
        return reused;
    int list = lastList + 1;
    if (!wanted) {
        wanted = [NSString stringWithFormat:@"%d", lastAbstract + 1];
        NSString *abstract = AbstractList(lastAbstract + 1, bullets);
        xml =
            firstList == NSNotFound ? Appended(xml, abstract) : Inserted(xml, firstList, abstract);
    }
    NSString *again = restart ? @"<w:lvlOverride w:ilvl=\"0\"><w:startOverride w:val=\"1\"/>"
                                @"</w:lvlOverride>"
                              : @"";
    xml = Appended(xml, [NSString stringWithFormat:@"<w:num w:numId=\"%d\"><w:abstractNumId "
                                                   @"w:val=\"%@\"/>%@</w:num>",
                                                   list, wanted, again]);
    [self set:xml part:name];
    return list;
}

@end

NSData *WEResizedDrawing(NSData *drawing, double scale) {
    NSMutableString *xml = [[NSMutableString alloc] initWithData:drawing
                                                        encoding:NSUTF8StringEncoding];
    WEElement *root = [WEElement rootOfData:drawing];
    WEElement *frame =
        [root child:@"wp:inline"] ? [root child:@"wp:inline"] : [root child:@"wp:anchor"];
    NSDictionary *size = [frame child:@"wp:extent"].attributes;
    long long cx = [[size objectForKey:@"cx"] longLongValue];
    long long cy = [[size objectForKey:@"cy"] longLongValue];
    if (!xml || cx <= 0 || cy <= 0)
        return drawing;
    NSString *old = [NSString stringWithFormat:@"cx=\"%lld\" cy=\"%lld\"", cx, cy];
    NSString *new = [
        NSString stringWithFormat : @"cx=\"%lld\" cy=\"%lld\"", (long long)(cx * scale),
        (long long)(cy * scale)
    ];
    [xml replaceOccurrencesOfString:old
                         withString:new
                            options:NSLiteralSearch
                              range:NSMakeRange(0, xml.length)];
    return Data(xml);
}

NSData *WEBlankDocument(void) {
    NSMutableString *styles = [NSMutableString
        stringWithString:@XMLHEAD
        "<w:styles xmlns:w=\"" WENS_W "\"><w:docDefaults><w:rPrDefault><w:rPr>"
        "<w:rFonts w:ascii=\"Calibri\" w:hAnsi=\"Calibri\" w:cs=\"Calibri\"/><w:sz w:val=\"22\"/>"
        "<w:szCs w:val=\"22\"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr>"
        "<w:spacing w:after=\"160\" w:line=\"259\" w:lineRule=\"auto\"/></w:pPr></w:pPrDefault>"
        "</w:docDefaults><w:style w:type=\"paragraph\" w:default=\"1\" w:styleId=\"Normal\">"
        "<w:name w:val=\"Normal\"/><w:qFormat/></w:style>"];
    // id, name, size in half points, space before, heading level or -1
    const struct {
        const char *id, *name;
        int size, before, level;
    } heads[] = {{"Title", "Title", 56, 0, -1},
                 {"Heading1", "heading 1", 32, 240, 0},
                 {"Heading2", "heading 2", 26, 160, 1},
                 {"Heading3", "heading 3", 24, 160, 2}};
    for (int i = 0; i < 4; i++) {
        [styles appendFormat:@"<w:style w:type=\"paragraph\" w:styleId=\"%s\"><w:name "
                             @"w:val=\"%s\"/><w:basedOn w:val=\"Normal\"/><w:next "
                             @"w:val=\"Normal\"/><w:qFormat/><w:pPr><w:keepNext/><w:spacing "
                             @"w:before=\"%d\" w:after=\"80\"/>",
                             heads[i].id, heads[i].name, heads[i].before];
        if (heads[i].level >= 0)
            [styles appendFormat:@"<w:outlineLvl w:val=\"%d\"/>", heads[i].level];
        [styles appendFormat:@"</w:pPr><w:rPr>%@<w:color w:val=\"2F5496\"/><w:sz w:val=\"%d\"/>"
                             @"</w:rPr></w:style>",
                             heads[i].level >= 0 ? @"<w:b/>" : @"", heads[i].size];
    }
    [styles appendString:@"</w:styles>"];

    NSArray *names =
        [NSArray arrayWithObjects:@"[Content_Types].xml", @"_rels/.rels", @"word/document.xml",
                                  @"word/styles.xml", @"word/_rels/document.xml.rels", nil];
    NSArray *contents = [NSArray
        arrayWithObjects:
            @XMLHEAD
            "<Types xmlns=\"" WENS_PKG "content-types\"><Default Extension=\"rels\" "
            "ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default "
            "Extension=\"xml\" ContentType=\"application/xml\"/><Override "
            "PartName=\"/word/document.xml\" ContentType=\"" WEML "document.main+xml\"/><Override "
            "PartName=\"/word/styles.xml\" ContentType=\"" WEML "styles+xml\"/></Types>",
            @XMLHEAD "<Relationships xmlns=\"" WENS_PKG "relationships\"><Relationship Id=\"rId1\" "
                     "Type=\"" WENS_R
                     "/officeDocument\" Target=\"word/document.xml\"/></Relationships>",
            @XMLHEAD "<w:document xmlns:w=\"" WENS_W "\" xmlns:r=\"" WENS_R "\"><w:body><w:p/>"
                     "<w:sectPr><w:pgSz w:w=\"11906\" w:h=\"16838\"/><w:pgMar w:top=\"1440\" "
                     "w:right=\"1440\" w:bottom=\"1440\" w:left=\"1440\" w:header=\"708\" "
                     "w:footer=\"708\" w:gutter=\"0\"/></w:sectPr></w:body></w:document>",
            styles,
            @XMLHEAD "<Relationships xmlns=\"" WENS_PKG "relationships\"><Relationship Id=\"rId1\" "
                     "Type=\"" WENS_R "/styles\" Target=\"styles.xml\"/></Relationships>",
            nil];
    NSMutableDictionary *parts = [NSMutableDictionary dictionary];
    for (NSUInteger i = 0; i < names.count; i++)
        [parts setObject:Data([contents objectAtIndex:i]) forKey:[names objectAtIndex:i]];
    // An archive with nothing in it, to which the parts are added.
    static const uint8_t empty[22] = {'P', 'K', 5, 6};
    RDZipArchive *none = [RDZipArchive archiveWithData:[NSData dataWithBytes:empty length:22]
                                                 error:NULL];
    return WEZipRewriteParts(none, parts, [NSDate date], NULL);
}
