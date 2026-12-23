#import "WEDocument.h"

#import "WEElement.h"
#import "WEPackageZip.h"

#include <string.h>

/// Decoded character data of the XML in `bytes` between two positions.
static NSString *Characters(const uint8_t *b, const WEXMLToken *t) {
    NSMutableData *out = [NSMutableData dataWithLength:t->contentLength];
    size_t length = 0;
    if (!WEXMLDecode(b, t->contentStart, t->contentLength, (uint8_t *)out.mutableBytes, &length))
        return @"";
    NSString *text = [[NSString alloc] initWithBytes:out.bytes
                                              length:length
                                            encoding:NSUTF8StringEncoding];
    return text ? text : @"";
}

static BOOL NameIs(const uint8_t *b, const WEXMLToken *t, const char *name) {
    return WEXMLBytesEqual(b, t->nameStart, t->nameLength, name);
}

static NSString *AttributeOf(const uint8_t *b, const WEXMLToken *t, const char *name) {
    size_t cursor = 0;
    WEXMLAttribute a;
    while (WEXMLNextAttribute(b, t, &cursor, &a))
        if (WEXMLBytesEqual(b, a.nameStart, a.nameLength, name)) {
            WEXMLToken value = *t;
            value.contentStart = a.valueStart;
            value.contentLength = a.valueLength;
            return Characters(b, &value);
        }
    return nil;
}

/// What a walk over one element finds.
@interface WEFound : NSObject {
  @public
    NSMutableString *text;
    NSString *picture, *first;
    long width, height;
    BOOL pageBreak, note;
}
@end
@implementation WEFound
@end

/// Walks an element once. The old-reader copy inside <mc:Fallback> is skipped.
static WEFound *Walk(NSData *bytes) {
    WEFound *found = [[WEFound alloc] init];
    found->text = [NSMutableString string];
    WEXMLScanner *scanner =
        (WEXMLScanner *)[[NSMutableData dataWithLength:sizeof *scanner] mutableBytes];
    const uint8_t *b = (const uint8_t *)bytes.bytes;
    WEXMLScannerInit(scanner, b, bytes.length);
    WEXMLToken t;
    WEXMLTokenKind kind;
    int skip = -1; // the depth of the <mc:Fallback> we are inside
    BOOL inText = NO;
    while ((kind = WEXMLScannerNext(scanner, &t)) != WEXMLTokenEnd && kind != WEXMLTokenError) {
        if (skip >= 0) {
            if (kind == WEXMLTokenEndTag && t.depth == skip)
                skip = -1;
            continue;
        }
        if (kind == WEXMLTokenText && inText) {
            [found->text appendString:Characters(b, &t)];
            continue;
        }
        if (kind == WEXMLTokenEndTag) {
            inText = NO;
            if (NameIs(b, &t, "w:p") && found->text.length)
                [found->text appendString:@"\n"];
            continue;
        }
        if (kind != WEXMLTokenStartTag)
            continue;
        if (!found->first)
            found->first = [[NSString alloc] initWithBytes:b + t.nameStart
                                                    length:t.nameLength
                                                  encoding:NSUTF8StringEncoding];
        if (NameIs(b, &t, "mc:Fallback") && !t.selfClosing) {
            skip = t.depth;
        } else if (NameIs(b, &t, "w:t")) {
            inText = !t.selfClosing;
        } else if (NameIs(b, &t, "w:tab")) {
            [found->text appendString:@"\t"];
        } else if (NameIs(b, &t, "a:blip")) {
            found->picture = AttributeOf(b, &t, "r:embed");
        } else if (NameIs(b, &t, "v:imagedata")) {
            found->picture = AttributeOf(b, &t, "r:id");
        } else if (NameIs(b, &t, "wp:extent")) {
            found->width = (long)[AttributeOf(b, &t, "cx") longLongValue];
            found->height = (long)[AttributeOf(b, &t, "cy") longLongValue];
        } else if (NameIs(b, &t, "w:br")) {
            NSString *type = AttributeOf(b, &t, "w:type");
            found->pageBreak = [type isEqualToString:@"page"] || [type isEqualToString:@"column"];
        } else if (NameIs(b, &t, "w:footnoteReference") || NameIs(b, &t, "w:endnoteReference") ||
                   NameIs(b, &t, "w:commentReference")) {
            found->note = YES;
        }
    }
    while ([found->text hasSuffix:@"\n"])
        [found->text deleteCharactersInRange:NSMakeRange(found->text.length - 1, 1)];
    return found;
}

@implementation WEAtom
@synthesize kind = _kind, relationship = _relationship, text = _text, width = _width,
            height = _height;

+ (instancetype)atomWithData:(NSData *)bytes {
    WEFound *found = Walk(bytes);
    WEAtom *atom = [[WEAtom alloc] init];
    atom.text = found->text;
    atom.relationship = found->picture;
    atom.width = found->width;
    atom.height = found->height;
    if (found->pageBreak)
        atom.kind = WEAtomPageBreak;
    else if (found->note)
        atom.kind = WEAtomNote;
    else if (found->picture)
        atom.kind = WEAtomImage;
    else if (found->text.length)
        atom.kind = WEAtomText;
    return atom;
}
@end

NSArray<NSArray<NSString *> *> *WETableRows(NSData *table) {
    NSMutableArray *rows = [NSMutableArray array];
    for (WEElement *row in [WEElement rootOfData:table].children) {
        if (![row.name isEqualToString:@"w:tr"])
            continue;
        NSMutableArray *cells = [NSMutableArray array];
        for (WEElement *cell in row.children)
            if ([cell.name isEqualToString:@"w:tc"])
                [cells addObject:Walk([table subdataWithRange:cell.range])->text];
        [rows addObject:cells];
    }
    return rows;
}

static NSString *const WERefusalMessages[] = {
    @"",
    @"This is an old Word file (.doc) or it is protected with a password.",
    @"This is not a Word document.",
    @"This file is damaged, so it was not opened.",
    @"This file has no document in it.",
    @"This file has more than one document in it.",
    @"This is not a Word document.",
    @"There is not enough memory to open this file."};

static NSString *ReadOnlyMessage(unsigned reasons) {
    static const char *const names[] = {"it is signed",
                                        "it has macros",
                                        "it is a template",
                                        "it is protected",
                                        "it needs a password to change",
                                        "it uses the Strict format",
                                        "it is written in an unusual way",
                                        "its text encoding is unusual"};
    for (int i = 0; i < 8; i++)
        if (reasons & (1u << i))
            return [NSString stringWithFormat:@"Read only: %s.", names[i]];
    return nil;
}

@implementation WEDocument

@synthesize paragraphs = _paragraphs, styles = _styles, numbering = _numbering,
            readOnlyMessage = _readOnlyMessage;

+ (instancetype)documentWithData:(NSData *)data message:(NSString **)why {
    WEPackageResult result;
    RDZipArchive *archive = WEPackageCheckData(data, &result);
    if (!archive) {
        if (why)
            *why = WERefusalMessages[result.refusal];
        WEPackageResultFree(&result);
        return nil;
    }
    WEDocument *document = [[WEDocument alloc] init];
    [document readArchive:archive mainPart:result.mainPart];
    document.readOnlyMessage = ReadOnlyMessage(result.readOnlyReasons);
    WEPackageResultFree(&result);
    return document;
}

- (void)useParts:(NSDictionary<NSString *, NSData *> *)parts {
    _overlay = [parts copy];
    [self readParts];
}

- (NSData *)entry:(NSString *)name {
    NSData *changed = name ? [_overlay objectForKey:name] : nil;
    if (changed)
        return changed;
    NSString *entry = name ? WEPackageEntryName(_archive, name) : nil;
    return entry ? [_archive dataForEntry:entry error:NULL] : nil;
}

- (void)readArchive:(RDZipArchive *)archive mainPart:(const char *)mainPart {
    _archive = archive;
    _mainPart = [[NSString alloc] initWithUTF8String:mainPart];
    [self readParts];
    self.paragraphs = WEParagraphsOfBody([self entry:_mainPart]);
}

/// Relationships, styles and lists: everything but the text.
- (void)readParts {
    NSString *main = _mainPart;
    const char *mainPart = [main UTF8String];
    NSString *relationships = [[[main stringByDeletingLastPathComponent]
        stringByAppendingPathComponent:@"_rels"]
        stringByAppendingPathComponent:[[main lastPathComponent] stringByAppendingString:@".rels"]];
    NSMutableDictionary *targets = [[NSMutableDictionary alloc] init];
    NSMutableDictionary *externals = [[NSMutableDictionary alloc] init];
    NSMutableDictionary *byType = [NSMutableDictionary dictionary];
    for (WEElement *r in [WEElement rootOfData:[self entry:relationships]].children) {
        NSString *identifier = [r.attributes objectForKey:@"Id"];
        NSString *target = [r.attributes objectForKey:@"Target"];
        if (!identifier || !target)
            continue;
        if ([[r.attributes objectForKey:@"TargetMode"] isEqualToString:@"External"]) {
            [externals setObject:target forKey:identifier];
            continue;
        }
        NSData *utf8 = [target dataUsingEncoding:NSUTF8StringEncoding];
        char name[WEPartNameMax + 1];
        if (!WEResolvePartName(mainPart, (const uint8_t *)utf8.bytes, utf8.length, name))
            continue;
        NSString *part = [NSString stringWithUTF8String:name];
        [targets setObject:part forKey:identifier];
        NSString *type = [[r.attributes objectForKey:@"Type"] lastPathComponent];
        if (type)
            [byType setObject:part forKey:type];
    }
    _targets = targets;
_externals = externals;
_byType = [byType copy];
    self.styles = [WEStyles stylesWithData:[self entry:[byType objectForKey:@"styles"]]
                                     theme:[self entry:[byType objectForKey:@"theme"]]];
    self.numbering =
        [WENumbering numberingWithData:[self entry:[byType objectForKey:@"numbering"]]];
}

- (NSData *)dataForRelationship:(NSString *)relationshipId {
    return [self entry:[_targets objectForKey:relationshipId]];
}

- (NSString *)partOfRelationship:(NSString *)relationshipId {
    return [_targets objectForKey:relationshipId];
}

- (NSString *)partOfType:(NSString *)type {
    return [_byType objectForKey:type];
}

- (NSData *)dataOfPart:(NSString *)name {
    return [self entry:name];
}

- (NSString *)addressOfLink:(NSData *)link {
    NSMutableData *closed = [NSMutableData dataWithData:link];
    [closed appendBytes:"</w:hyperlink>" length:14];
    NSString *identifier = [[WEElement rootOfData:closed].attributes objectForKey:@"r:id"];
    return identifier ? [_externals objectForKey:identifier] : nil;
}

@end
