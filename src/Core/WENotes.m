#import "WENotes.h"
#import "WEElement.h"

static NSData *Data(NSString *text) {
    return [text dataUsingEncoding:NSUTF8StringEncoding];
}

NSString *WENotesPartType(WENoteKind kind) {
    return kind == WENoteEndnote ? @"endnotes" : @"footnotes";
}

static NSString *Single(WENoteKind kind) {
    return kind == WENoteEndnote ? @"endnote" : @"footnote";
}

/// Where the end tag of an element starts, or NSNotFound when it is written <x/>.
static NSUInteger EndTagStart(NSData *data, NSRange range) {
    const char *b = (const char *)data.bytes;
    NSUInteger end = NSMaxRange(range);
    if (end < 2 || end > data.length || b[end - 2] == '/')
        return NSNotFound;
    NSUInteger at = end;
    while (at > range.location && b[at - 1] != '<')
        at--;
    return at > range.location ? at - 1 : NSNotFound;
}

/// What to write for a paragraph: its own bytes while it says what it said, else new ones.
static NSData *BytesOf(WEParagraph *p) {
    NSData *changed = [p changedData];
    if (changed)
        return changed;
    return p.original ? p.original : [p XMLData];
}

/// `data` with `range` replaced by `bytes`.
static NSData *Spliced(NSData *data, NSRange range, NSData *bytes) {
    NSMutableData *out =
        [NSMutableData dataWithData:[data subdataWithRange:NSMakeRange(0, range.location)]];
    [out appendData:bytes];
    NSUInteger after = NSMaxRange(range);
    [out appendData:[data subdataWithRange:NSMakeRange(after, data.length - after)]];
    return out;
}

@implementation WENote

@synthesize identifier = _identifier, type = _type, paragraphs = _paragraphs,
            blockRanges = _blockRanges, range = _range, content = _content;

- (BOOL)isNormal {
    return !_type || [_type isEqualToString:@"normal"];
}

- (NSString *)text {
    NSMutableArray *texts = [NSMutableArray arrayWithCapacity:_paragraphs.count];
    for (WEParagraph *p in _paragraphs)
        [texts addObject:p.text];
    return [texts componentsJoinedByString:@"\n"];
}

@end

@implementation WENotes

@synthesize data = _data, kind = _kind, notes = _notes;

+ (instancetype)notesWithData:(NSData *)data kind:(WENoteKind)kind {
    WEElement *root = [WEElement rootOfData:data];
    NSString *plural = [@"w:" stringByAppendingString:WENotesPartType(kind)];
    if (!root || ![root.name isEqualToString:plural])
        return nil;
    NSString *single = [@"w:" stringByAppendingString:Single(kind)];
    NSMutableArray *notes = [NSMutableArray array];
    for (WEElement *element in root.children) {
        NSString *identifier = [element.attributes objectForKey:@"w:id"];
        if (![element.name isEqualToString:single] || !identifier)
            continue;
        WENote *note = [[WENote alloc] init];
        note.identifier = identifier;
        note.type = [element.attributes objectForKey:@"w:type"];
        note.range = element.range;
        NSMutableArray *paragraphs = [NSMutableArray array];
        NSMutableArray *ranges = [NSMutableArray array];
        for (WEElement *block in element.children) {
            [paragraphs addObject:[WEParagraph paragraphWithData:[data subdataWithRange:block.range]]];
            [ranges addObject:[NSValue valueWithRange:block.range]];
        }
        note.paragraphs = paragraphs;
        note.blockRanges = ranges;
        if (ranges.count) {
            NSRange first = [[ranges objectAtIndex:0] rangeValue];
            NSRange last = [[ranges lastObject] rangeValue];
            note.content = NSMakeRange(first.location, NSMaxRange(last) - first.location);
        } else {
            note.content = NSMakeRange(EndTagStart(data, element.range), 0);
        }
        [notes addObject:note];
    }
    WENotes *all = [[WENotes alloc] init];
    all->_data = data;
    all->_kind = kind;
    all->_notes = notes;
    all->_root = root.range;
    return all;
}

- (WENote *)noteWithIdentifier:(NSString *)identifier {
    for (WENote *note in _notes)
        if ([note.identifier isEqualToString:identifier])
            return note;
    return nil;
}

- (NSData *)dataWithNote:(NSString *)identifier paragraphs:(NSArray<WEParagraph *> *)paragraphs {
    WENote *note = [self noteWithIdentifier:identifier];
    if (!note || ![note isNormal] || note.content.location == NSNotFound || !paragraphs.count)
        return nil;
        return WEBlocksReplaced(_data, note.blockRanges, note.content, paragraphs);
}

- (NSData *)dataWithNewNote:(NSString **)identifier {
    NSInteger next = 1;
    for (WENote *note in _notes)
        next = MAX(next, [note.identifier integerValue] + 1);
    NSUInteger end = EndTagStart(_data, _root);
    if (end == NSNotFound)
        return nil;
    NSString *name = Single(_kind);
    NSString *style = _kind == WENoteEndnote ? @"Endnote" : @"Footnote";
    NSString *number = [NSString stringWithFormat:@"%ld", (long)next];
    NSString *xml = [NSString
        stringWithFormat:@"<w:%@ w:id=\"%@\"><w:p><w:pPr><w:pStyle w:val=\"%@Text\"/></w:pPr><w:r>"
                         @"<w:rPr><w:rStyle w:val=\"%@Reference\"/></w:rPr><w:%@Ref/></w:r><w:r>"
                         @"<w:t xml:space=\"preserve\"> </w:t></w:r></w:p></w:%@>",
                         name, number, style, style, name, name];
    if (identifier)
        *identifier = number;
    return Spliced(_data, NSMakeRange(end, 0), Data(xml));
}

@end

/// The first element called `name` at or below `element`, looking `depth` levels down.
static WEElement *Find(WEElement *element, NSString *name, int depth) {
    if ([element.name isEqualToString:name])
        return element;
    if (depth <= 0)
        return nil;
    for (WEElement *child in element.children) {
        WEElement *found = Find(child, name, depth - 1);
        if (found)
            return found;
    }
    return nil;
}

BOOL WENoteReference(NSData *atom, WENoteKind *kind, NSString **identifier) {
    WEElement *root = [WEElement rootOfData:atom];
    for (int k = WENoteFootnote; k <= WENoteEndnote; k++) {
        NSString *name = [NSString stringWithFormat:@"w:%@Reference", Single((WENoteKind)k)];
        WEElement *reference = root ? Find(root, name, 3) : nil;
        NSString *number = [reference.attributes objectForKey:@"w:id"];
        if (!number)
            continue;
        if (kind)
            *kind = (WENoteKind)k;
        if (identifier)
            *identifier = number;
        return YES;
    }
    return NO;
}

NSData *WENoteReferenceAtom(WENoteKind kind, NSString *identifier) {
    return Data([NSString
        stringWithFormat:@"<w:%@Reference w:id=\"%@\"/>", Single(kind), identifier]);
}
NSUInteger WEEndTagStart(NSData *data, NSRange range) {
    return EndTagStart(data, range);
}

NSData *WEBlocksReplaced(NSData *data, NSArray<NSValue *> *blockRanges, NSRange content,
                         NSArray<WEParagraph *> *paragraphs) {
    if (paragraphs.count == blockRanges.count) {
        // Block by block, so what lies between them stays; unchanged blocks keep their bytes.
        NSMutableData *out = [NSMutableData data];
        NSUInteger at = 0;
        for (NSUInteger i = 0; i < paragraphs.count; i++) {
            NSRange block = [[blockRanges objectAtIndex:i] rangeValue];
            [out appendData:[data subdataWithRange:NSMakeRange(at, block.location - at)]];
            [out appendData:BytesOf([paragraphs objectAtIndex:i])];
            at = NSMaxRange(block);
        }
        [out appendData:[data subdataWithRange:NSMakeRange(at, data.length - at)]];
        return [out isEqualToData:data] ? data : out;
    }
    NSMutableData *blocks = [NSMutableData data];
    for (WEParagraph *p in paragraphs)
        [blocks appendData:BytesOf(p)];
    return Spliced(data, content, blocks);
}
