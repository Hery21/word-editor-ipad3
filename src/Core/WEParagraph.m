#import "WEParagraph.h"

#import "WEBlockIndex.h"
#import "WEBodyWriter.h"

#include <string.h>

static const unichar WEAtomCharacter = 0xFFFC;
static const unichar WELineBreak = 0x2028;
static const unichar WENoBreakHyphen = 0x2011;
static const unichar WESoftHyphen = 0x00AD;

static BOOL Same(id a, id b) {
    return a == b || [a isEqual:b];
}

static NSData *Slice(const uint8_t *b, size_t from, size_t to) {
    return [NSData dataWithBytes:b + from length:to - from];
}

static BOOL NameIs(const uint8_t *b, const WEXMLToken *t, const char *name) {
    return WEXMLBytesEqual(b, t->nameStart, t->nameLength, name);
}

static BOOL NameIn(const uint8_t *b, const WEXMLToken *t, const char *const *names, size_t count) {
    for (size_t i = 0; i < count; i++)
        if (NameIs(b, t, names[i]))
            return YES;
    return NO;
}

#define NAME_IN(b, t, names) NameIn(b, t, names, sizeof names / sizeof names[0])

static const char *const MarkerNames[] = {
    "w:bookmarkStart",    "w:bookmarkEnd",      "w:commentRangeStart", "w:commentRangeEnd",
    "w:permStart",        "w:permEnd",          "w:proofErr",          "w:moveFromRangeStart",
    "w:moveFromRangeEnd", "w:moveToRangeStart", "w:moveToRangeEnd"};

static const char *const ChangeNames[] = {
    "w:ins", "w:del", "w:moveFrom", "w:moveTo", "w:rPrChange", "w:pPrChange", "w:numberingChange"};

#pragma mark - Model

@implementation WERun
@synthesize length = _length, properties = _properties, link = _link;

- (id)copyWithZone:(NSZone *)zone {
    WERun *run = [[WERun allocWithZone:zone] init];
    run.length = _length;
    run.properties = _properties;
    run.link = _link;
    return run;
}

- (BOOL)isEqual:(id)other {
    if (![other isKindOfClass:[WERun class]])
        return NO;
    WERun *run = other;
    return run.length == _length && Same(run.properties, _properties) && Same(run.link, _link);
}

- (NSUInteger)hash {
    return _length;
}
@end

@implementation WEObject
@synthesize index = _index, bytes = _bytes, inRun = _inRun;

- (id)copyWithZone:(NSZone *)zone {
    WEObject *object = [[WEObject allocWithZone:zone] init];
    object.index = _index;
    object.bytes = _bytes;
    object.inRun = _inRun;
    return object;
}

- (BOOL)isEqual:(id)other {
    if (![other isKindOfClass:[WEObject class]])
        return NO;
    WEObject *object = other;
    return object.index == _index && object.inRun == _inRun && Same(object.bytes, _bytes);
}

- (NSUInteger)hash {
    return _index;
}
@end

#pragma mark - Reading

/// The state while one paragraph is read.
typedef struct {
    const uint8_t *b;
    WEXMLScanner *scanner;
    WEParagraph *paragraph;
    NSData *link; // the hyperlink we are inside, or nil
    int fieldDepth;
    size_t fieldStart; // where the run that opened the field starts
} Reader;

/// Reads to the end tag of the element `start` opened, and returns where it ends. Sets *text when
/// there is a <w:t> inside.
static size_t Skip(Reader *r, const WEXMLToken *start, BOOL *text) {
    if (start->selfClosing)
        return start->end;
    WEXMLToken t;
    WEXMLTokenKind kind;
    while ((kind = WEXMLScannerNext(r->scanner, &t)) != WEXMLTokenEnd) {
        if (kind == WEXMLTokenError)
            break;
        if (text && kind == WEXMLTokenStartTag && NameIs(r->b, &t, "w:t"))
            *text = YES;
        if (kind == WEXMLTokenEndTag && t.depth == start->depth)
            return t.end;
    }
    return start->end;
}

static void Lock(Reader *r, WELock lock) {
    if (!r->paragraph.lock)
        r->paragraph.lock = lock;
}

static void Append(Reader *r, NSString *text, NSData *properties) {
    if (!text.length)
        return;
    [r->paragraph.text appendString:text];
    WERun *run = [[WERun alloc] init];
    run.length = text.length;
    run.properties = properties;
    run.link = r->link;
    [r->paragraph.runs addObject:run];
}

static void AppendCharacter(Reader *r, unichar c, NSData *properties) {
    Append(r, [NSString stringWithCharacters:&c length:1], properties);
}

static void AppendObject(NSMutableArray *list, NSUInteger index, NSData *bytes, BOOL inRun) {
    WEObject *object = [[WEObject alloc] init];
    object.index = index;
    object.bytes = bytes;
    object.inRun = inRun;
    [list addObject:object];
}

static void AppendAtom(Reader *r, size_t from, size_t to, BOOL inRun, NSData *properties) {
    AppendObject(r->paragraph.atoms, r->paragraph.text.length, Slice(r->b, from, to), inRun);
    AppendCharacter(r, WEAtomCharacter, properties);
}

/// The text of a <w:t> element, decoded as an XML reader would.
static NSString *TextOf(Reader *r, const WEXMLToken *start) {
    NSMutableString *text = [NSMutableString string];
    if (start->selfClosing)
        return text;
    BOOL preserve = r->paragraph.preservesSpace;
    size_t cursor = 0;
    WEXMLAttribute a;
    while (WEXMLNextAttribute(r->b, start, &cursor, &a))
        if (WEXMLBytesEqual(r->b, a.nameStart, a.nameLength, "xml:space"))
            preserve = WEXMLBytesEqual(r->b, a.valueStart, a.valueLength, "preserve");
    WEXMLToken t;
    WEXMLTokenKind kind;
    while ((kind = WEXMLScannerNext(r->scanner, &t)) != WEXMLTokenEndTag && kind != WEXMLTokenEnd &&
           kind != WEXMLTokenError) {
        if (kind != WEXMLTokenText && kind != WEXMLTokenCDATA)
            continue;
        const uint8_t *bytes = r->b + t.contentStart;
        size_t length = t.contentLength;
        NSMutableData *decoded = [NSMutableData dataWithLength:length];
        if (kind == WEXMLTokenText) {
            if (!WEXMLDecode(r->b, t.contentStart, t.contentLength, (uint8_t *)decoded.mutableBytes,
                             &length))
                continue;
            bytes = (const uint8_t *)decoded.bytes;
        }
        NSString *piece = [[NSString alloc] initWithBytes:bytes
                                                   length:length
                                                 encoding:NSUTF8StringEncoding];
        if (piece)
            [text appendString:piece];
    }
    // A line end here is white space, not a new line or paragraph.
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if (c == '\n' || c == '\r')
            [text replaceCharactersInRange:NSMakeRange(i, 1) withString:@" "];
    }
    if (!preserve) {
        NSCharacterSet *space = [NSCharacterSet characterSetWithCharactersInString:@" \t"];
        return [text stringByTrimmingCharactersInSet:space];
    }
    return text;
}

/// 1 for a field's begin mark, -1 for its end, 0 otherwise.
static int FieldStep(const uint8_t *b, const WEXMLToken *t) {
    if (!NameIs(b, t, "w:fldChar"))
        return 0;
    size_t cursor = 0;
    WEXMLAttribute a;
    while (WEXMLNextAttribute(b, t, &cursor, &a)) {
        if (!WEXMLBytesEqual(b, a.nameStart, a.nameLength, "w:fldCharType"))
            continue;
        if (WEXMLBytesEqual(b, a.valueStart, a.valueLength, "begin"))
            return 1;
        if (WEXMLBytesEqual(b, a.valueStart, a.valueLength, "end"))
            return -1;
    }
    return 0;
}

/// A run, or a whole field once one begins: everything up to its end becomes one atom.
static void ReadRun(Reader *r, const WEXMLToken *run) {
    NSData *properties = nil;
    NSUInteger textBefore = r->paragraph.text.length;
    NSUInteger runsBefore = r->paragraph.runs.count;
    NSUInteger atomsBefore = r->paragraph.atoms.count;
    int depthBefore = r->fieldDepth;
    BOOL opened = NO;
    WEXMLToken t;
    WEXMLTokenKind kind = WEXMLTokenEnd;
    while (!run->selfClosing) {
        kind = WEXMLScannerNext(r->scanner, &t);
        if (kind == WEXMLTokenEnd || kind == WEXMLTokenError ||
            (kind == WEXMLTokenEndTag && t.depth == run->depth))
            break;
        if (kind != WEXMLTokenStartTag)
            continue;
        int step = FieldStep(r->b, &t);
        if (step > 0 && r->fieldDepth == 0) {
            r->fieldStart = run->start;
            opened = YES;
        }
        r->fieldDepth += step;
        if (r->fieldDepth < 0) { // the end of a field that began earlier
            Lock(r, WELockField);
            r->fieldDepth = 0;
        }
        if (NameIs(r->b, &t, "w:rPr")) {
            size_t end = Skip(r, &t, NULL);
            properties = Slice(r->b, t.start, end);
        } else if (NameIs(r->b, &t, "w:t")) {
            NSString *text = TextOf(r, &t);
            if (!r->fieldDepth)
                Append(r, text, properties);
        } else {
            unichar c = 0;
            if (NameIs(r->b, &t, "w:tab"))
                c = '\t';
            else if (NameIs(r->b, &t, "w:noBreakHyphen"))
                c = WENoBreakHyphen;
            else if (NameIs(r->b, &t, "w:softHyphen"))
                c = WESoftHyphen;
            else if (NameIs(r->b, &t, "w:br") && t.contentLength == 0)
                c = WELineBreak;
            BOOL cached = NameIs(r->b, &t, "w:lastRenderedPageBreak"); // a layout hint
            size_t end = Skip(r, &t, NULL);
            if (r->fieldDepth || cached || step) {
                // inside a field, kept with it
            } else if (c) {
                AppendCharacter(r, c, properties);
            } else {
                AppendAtom(r, t.start, end, YES, properties);
            }
        }
    }
    size_t runEnd = run->selfClosing ? run->end : t.end;
    if (opened || depthBefore > 0 || r->fieldDepth > 0) {
        // Drop what this run added: the field's bytes hold it.
        [r->paragraph.text
            deleteCharactersInRange:NSMakeRange(textBefore, r->paragraph.text.length - textBefore)];
        while (r->paragraph.runs.count > runsBefore)
            [r->paragraph.runs removeLastObject];
        while (r->paragraph.atoms.count > atomsBefore)
            [r->paragraph.atoms removeLastObject];
        if (r->fieldDepth == 0)
            AppendAtom(r, r->fieldStart, runEnd, NO, nil);
    }
}

/// An element that sits directly in the paragraph or in a hyperlink and is not a run.
static void ReadOther(Reader *r, const WEXMLToken *t) {
    BOOL text = NO;
    size_t end;
    if (NAME_IN(r->b, t, MarkerNames)) {
        end = Skip(r, t, NULL);
        if (!r->fieldDepth)
            AppendObject(r->paragraph.markers, r->paragraph.text.length, Slice(r->b, t->start, end),
                         NO);
        return;
    }
    BOOL atom = NameIs(r->b, t, "w:fldSimple") || NameIs(r->b, t, "m:oMath") ||
                NameIs(r->b, t, "m:oMathPara");
    end = Skip(r, t, &text);
    if (r->fieldDepth)
        return;
    if (atom || !text) {
        AppendAtom(r, t->start, end, NO, nil);
    } else {
        Lock(r, WELockUnknown); // show the text inside, edit none of it
    }
}

/// Collects the text of everything, for a paragraph that is shown but not edited.
static NSString *PlainText(NSData *bytes, WEParagraph *paragraph) {
    NSMutableString *text = [NSMutableString string];
    WEXMLScanner *scanner =
        (WEXMLScanner *)[[NSMutableData dataWithLength:sizeof *scanner] mutableBytes];
    Reader r = {(const uint8_t *)bytes.bytes, scanner, paragraph, nil, 0, 0};
    WEXMLScannerInit(scanner, r.b, bytes.length);
    WEXMLToken t;
    WEXMLTokenKind kind;
    while ((kind = WEXMLScannerNext(scanner, &t)) != WEXMLTokenEnd && kind != WEXMLTokenError) {
        if (kind != WEXMLTokenStartTag)
            continue;
        if (NameIs(r.b, &t, "w:t"))
            [text appendString:TextOf(&r, &t)];
        else if (NameIs(r.b, &t, "w:tab") && t.depth > 2)
            [text appendString:@"\t"];
    }
    return text;
}

static void Read(Reader *r, NSData *bytes) {
    WEXMLToken root, t;
    if (WEXMLScannerNext(r->scanner, &root) != WEXMLTokenStartTag) {
        Lock(r, WELockDamaged);
        return;
    }
    if (!NameIs(r->b, &root, "w:p")) {
        Lock(r, WELockNotParagraph);
        return;
    }
    size_t attributesEnd = root.contentStart + root.contentLength;
    while (attributesEnd > root.contentStart && r->b[attributesEnd - 1] <= ' ')
        attributesEnd--;
    if (attributesEnd > root.contentStart)
        r->paragraph.attributes = Slice(r->b, root.contentStart, attributesEnd);
    size_t linkStartLength = 0;
    WEXMLTokenKind kind = root.selfClosing ? WEXMLTokenEndTag : WEXMLTokenStartTag;
    while (!root.selfClosing) {
        kind = WEXMLScannerNext(r->scanner, &t);
        if (kind == WEXMLTokenEnd || kind == WEXMLTokenError)
            break;
        if (kind == WEXMLTokenEndTag) {
            if (t.depth == 0)
                break;
            if (t.depth == 1 && r->link) { // the hyperlink ends
                if (r->paragraph.text.length == linkStartLength)
                    Lock(r, WELockUnknown); // an empty link would be lost
                r->link = nil;
            }
            continue;
        }
        if (kind != WEXMLTokenStartTag)
            continue;
        if (NameIs(r->b, &t, "w:pPr") && t.depth == 1) {
            size_t end = Skip(r, &t, NULL);
            r->paragraph.properties = Slice(r->b, t.start, end);
        } else if (NameIs(r->b, &t, "w:r")) {
            ReadRun(r, &t);
        } else if (NameIs(r->b, &t, "w:hyperlink") && !r->link && !t.selfClosing) {
            r->link = Slice(r->b, t.start, t.end);
            linkStartLength = r->paragraph.text.length;
        } else {
            ReadOther(r, &t);
        }
    }
    // Scan to the end, so a damaged paragraph is never taken for a whole one.
    while (kind != WEXMLTokenEnd && kind != WEXMLTokenError)
        kind = WEXMLScannerNext(r->scanner, &t);
    if (kind == WEXMLTokenError)
        r->paragraph.lock = WELockDamaged;
    else if (r->fieldDepth)
        Lock(r, WELockField);
}

/// True when a tracked change is recorded anywhere inside.
static BOOL HasTrackedChanges(NSData *bytes) {
    WEXMLScanner *scanner =
        (WEXMLScanner *)[[NSMutableData dataWithLength:sizeof *scanner] mutableBytes];
    const uint8_t *b = (const uint8_t *)bytes.bytes;
    WEXMLScannerInit(scanner, b, bytes.length);
    WEXMLToken t;
    WEXMLTokenKind kind;
    while ((kind = WEXMLScannerNext(scanner, &t)) != WEXMLTokenEnd && kind != WEXMLTokenError)
        if (kind == WEXMLTokenStartTag && NAME_IN(b, &t, ChangeNames))
            return YES;
    return NO;
}

#pragma mark - Writing

static void AddBytes(NSMutableData *out, const char *text) {
    [out appendBytes:text length:strlen(text)];
}

/// Adds `text` as XML character data, leaving out what XML cannot hold.
static void AddEscaped(NSMutableData *out, NSString *text) {
    NSMutableString *clean = [NSMutableString stringWithCapacity:text.length];
    NSUInteger n = text.length;
    for (NSUInteger i = 0; i < n; i++) {
        unichar c = [text characterAtIndex:i];
        if (c >= 0xD800 && c <= 0xDFFF) {
            unichar low = i + 1 < n ? [text characterAtIndex:i + 1] : 0;
            if (c <= 0xDBFF && low >= 0xDC00 && low <= 0xDFFF) {
                [clean appendString:[text substringWithRange:NSMakeRange(i, 2)]];
                i++;
            }
        } else if (c == '&') {
            [clean appendString:@"&amp;"];
        } else if (c == '<') {
            [clean appendString:@"&lt;"];
        } else if (c == '>') {
            [clean appendString:@"&gt;"];
        } else if (c >= 0x20 && c < 0xFFFE) {
            [clean appendFormat:@"%C", c];
        }
    }
    [out appendData:[clean dataUsingEncoding:NSUTF8StringEncoding]];
}

static void AddText(NSMutableData *out, NSString *text) {
    if (!text.length)
        return;
    BOOL outerSpace =
        [text characterAtIndex:0] == ' ' || [text characterAtIndex:text.length - 1] == ' ';
    AddBytes(out, outerSpace ? "<w:t xml:space=\"preserve\">" : "<w:t>");
    AddEscaped(out, text);
    AddBytes(out, "</w:t>");
}

/// The inside of one run: text, with the characters that are elements of their own.
static void AddRunText(NSMutableData *out, NSString *text) {
    NSUInteger from = 0;
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        const char *element = c == '\t'              ? "<w:tab/>"
                              : c == WELineBreak     ? "<w:br/>"
                              : c == WENoBreakHyphen ? "<w:noBreakHyphen/>"
                              : c == WESoftHyphen    ? "<w:softHyphen/>"
                                                     : NULL;
        if (!element)
            continue;
        AddText(out, [text substringWithRange:NSMakeRange(from, i - from)]);
        AddBytes(out, element);
        from = i + 1;
    }
    AddText(out, [text substringFromIndex:from]);
}

@implementation WEParagraph

@synthesize pristine = _pristine, block = _block, preservesSpace = _preservesSpace, lock = _lock,
            original = _original, attributes = _attributes, properties = _properties, text = _text,
            runs = _runs, atoms = _atoms, markers = _markers;

+ (instancetype)paragraphWithProperties:(NSData *)properties {
    WEParagraph *p = [[self alloc] init];
    p.properties = properties;
    p.block = WEBodyNew;
    p.text = [NSMutableString string];
    p.runs = [NSMutableArray array];
    p.atoms = [NSMutableArray array];
    p.markers = [NSMutableArray array];
    return p;
}

+ (instancetype)paragraphWithData:(NSData *)bytes {
    return [self paragraphWithData:bytes preservingSpace:NO];
}

+ (instancetype)paragraphWithData:(NSData *)bytes preservingSpace:(BOOL)preserve {
    WEParagraph *p = [self paragraphWithProperties:nil];
    p.preservesSpace = preserve;
    p.original = bytes;
    WEXMLScanner *scanner =
        (WEXMLScanner *)[[NSMutableData dataWithLength:sizeof *scanner] mutableBytes];
    Reader r = {(const uint8_t *)bytes.bytes, scanner, p, nil, 0, 0};
    WEXMLScannerInit(scanner, r.b, bytes.length);
    Read(&r, bytes);
    if ((p.lock == WELockNone || p.lock == WELockUnknown) && HasTrackedChanges(bytes))
        p.lock = WELockTrackedChanges;
    if (p.lock) {
        [p.text setString:PlainText(bytes, p)];
        [p.runs removeAllObjects];
        [p.atoms removeAllObjects];
        [p.markers removeAllObjects];
    } else {
        [p coalesceRuns];
    }
    return p;
}

- (id)copyWithZone:(NSZone *)zone {
    WEParagraph *p = [[WEParagraph allocWithZone:zone] init];
    p.lock = _lock;
    p.block = _block;
    p.preservesSpace = _preservesSpace;
    p.original = _original;
    p.attributes = _attributes;
    p.properties = _properties;
    p.text = [NSMutableString stringWithString:_text];
    p.runs = [NSMutableArray arrayWithCapacity:_runs.count];
    for (WERun *run in _runs)
        [p.runs addObject:[run copyWithZone:zone]];
    p.atoms = [NSMutableArray arrayWithCapacity:_atoms.count];
    for (WEObject *atom in _atoms)
        [p.atoms addObject:[atom copyWithZone:zone]];
    p.markers = [NSMutableArray arrayWithCapacity:_markers.count];
    for (WEObject *marker in _markers)
        [p.markers addObject:[marker copyWithZone:zone]];
    return p;
}

- (void)coalesceRuns {
    for (NSUInteger i = 0; i < _runs.count;) {
        WERun *run = [_runs objectAtIndex:i];
        WERun *before = i ? [_runs objectAtIndex:i - 1] : nil;
        if (!run.length) {
            [_runs removeObjectAtIndex:i];
        } else if (before && Same(before.properties, run.properties) &&
                   Same(before.link, run.link)) {
            before.length += run.length;
            [_runs removeObjectAtIndex:i];
        } else {
            i++;
        }
    }
}

- (BOOL)isEqualToParagraph:(WEParagraph *)other {
    return _lock == other.lock && Same(_attributes, other.attributes) &&
           Same(_properties, other.properties) && [_text isEqualToString:other.text] &&
           [_runs isEqualToArray:other.runs] && [_atoms isEqualToArray:other.atoms] &&
           [_markers isEqualToArray:other.markers];
}

- (NSData *)XMLData {
    NSMutableData *out = [NSMutableData data];
    AddBytes(out, "<w:p");
    [out appendData:_attributes ? _attributes : [NSData data]];
    if (!_properties && !_text.length && !_markers.count) {
        AddBytes(out, "/>");
        return out;
    }
    AddBytes(out, ">");
    if (_properties)
        [out appendData:_properties];

    NSData *link = nil;
    NSUInteger run = 0, runEnd = 0, atom = 0, marker = 0, at = 0;
    NSUInteger length = _text.length;
    WERun *current = nil;
    while (YES) {
        while (at >= runEnd && run < _runs.count) {
            current = [_runs objectAtIndex:run++];
            runEnd += current.length;
        }
        NSData *wanted = at < length ? current.link : nil;
        if (link && !Same(link, wanted)) {
            AddBytes(out, "</w:hyperlink>");
            link = nil;
        }
        while (marker < _markers.count && [[_markers objectAtIndex:marker] index] <= at)
            [out appendData:[[_markers objectAtIndex:marker++] bytes]];
        if (at >= length)
            break;
        if (wanted && !link) {
            [out appendData:wanted];
            link = wanted;
        }
        WEObject *object = atom < _atoms.count ? [_atoms objectAtIndex:atom] : nil;
        if (object && object.index == at) {
            if (object.inRun) {
                AddBytes(out, "<w:r>");
                if (current.properties)
                    [out appendData:current.properties];
                [out appendData:object.bytes];
                AddBytes(out, "</w:r>");
            } else {
                [out appendData:object.bytes];
            }
            atom++;
            at++;
            continue;
        }
        NSUInteger end = MIN(runEnd, length);
        if (object)
            end = MIN(end, object.index);
        if (marker < _markers.count)
            end = MIN(end, [[_markers objectAtIndex:marker] index]);
        if (end <= at) // runs that do not cover the text: write the rest plainly
            end = length;
        AddBytes(out, "<w:r>");
        if (current.properties)
            [out appendData:current.properties];
        AddRunText(out, [_text substringWithRange:NSMakeRange(at, end - at)]);
        AddBytes(out, "</w:r>");
        at = end;
    }
    AddBytes(out, "</w:p>");
    return out;
}

- (NSData *)changedData {
    if (_lock)
        return nil;
    if (_original && [self isEqualToParagraph:[WEParagraph paragraphWithData:_original
                                                             preservingSpace:_preservesSpace]])
        return nil;
    return [self XMLData];
}

@end

/// What xml:space the root and <w:body> leave in force for the blocks.
static BOOL BodyPreservesSpace(const uint8_t *b, size_t length, WEXMLScanner *scanner) {
    BOOL preserve = NO;
    WEXMLScannerInit(scanner, b, length);
    WEXMLToken t;
    WEXMLTokenKind kind;
    while ((kind = WEXMLScannerNext(scanner, &t)) != WEXMLTokenEnd && kind != WEXMLTokenError) {
        BOOL body = kind == WEXMLTokenStartTag && t.depth == 1 && NameIs(b, &t, "w:body");
        if (!body && !(kind == WEXMLTokenStartTag && t.depth == 0))
            continue;
        size_t cursor = 0;
        WEXMLAttribute a;
        while (WEXMLNextAttribute(b, &t, &cursor, &a))
            if (WEXMLBytesEqual(b, a.nameStart, a.nameLength, "xml:space"))
                preserve = WEXMLBytesEqual(b, a.valueStart, a.valueLength, "preserve");
        if (body)
            break;
    }
    return preserve;
}

NSArray<WEParagraph *> *WEParagraphsOfBody(NSData *document) {
    const uint8_t *b = (const uint8_t *)document.bytes;
    WEBlockIndex index;
    NSMutableArray *paragraphs = [NSMutableArray array];
    if (WEBlockIndexBuild(&index, b, document.length) != WEBlockIndexOK) {
        WEBlockIndexFree(&index);
        return paragraphs;
    }
    WEXMLScanner *scanner =
        (WEXMLScanner *)[[NSMutableData dataWithLength:sizeof *scanner] mutableBytes];
    int field = 0; // how many fields are open where a block starts
    BOOL preserve = BodyPreservesSpace(b, document.length, scanner);
    for (size_t i = 0; i < index.count; i++) {
        size_t start = index.blocks[i].start, length = index.blocks[i].end - start;
        WEParagraph *p = [WEParagraph paragraphWithData:Slice(b, start, start + length)
                                        preservingSpace:preserve];
        int before = field;
        WEXMLScannerInit(scanner, b + start, length);
        WEXMLToken t;
        WEXMLTokenKind kind;
        while ((kind = WEXMLScannerNext(scanner, &t)) != WEXMLTokenEnd && kind != WEXMLTokenError)
            if (kind == WEXMLTokenStartTag)
                field += FieldStep(b + start, &t);
        if (field < 0)
            field = 0;
        if ((before || field) && p.lock != WELockNotParagraph && p.lock != WELockField) {
            p.lock = WELockField;
            [p.text setString:PlainText(p.original, p)];
            [p.runs removeAllObjects];
            [p.atoms removeAllObjects];
            [p.markers removeAllObjects];
        }
        p.block = (long)i;
        p.pristine = YES;
        [paragraphs addObject:p];
    }
    WEBlockIndexFree(&index);
    return paragraphs;
}
