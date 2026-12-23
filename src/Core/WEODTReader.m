#import "WEODTReader.h"

#import "RDZipArchive.h"
#import "WEODTScan.h"

#include <string.h>

/// What the scanner reports, built into the document.
@interface WEODTBuilder : NSObject {
  @public
    WEImportDocument *_document;
    RDZipArchive *_archive;
    NSMutableArray *_containers; ///< paragraph lists: the body, then a note, header or comment
    NSMutableArray *_current;    ///< the paragraph being filled in each container
    NSMutableArray *_endnotes;   ///< for each note being read, whether it is an endnote
    NSMutableArray *_cell, *_row;
    WEImportTable *_table;
    NSString *_link, *_commentName;
    WEImportComment *_comment;
    /// Named comments whose end has not come yet: name -> [start run, its paragraph].
    NSMutableDictionary *_open;
    BOOL _discardPart;
    int _part; ///< 1 header, 2 footer
}
@end

@implementation WEODTBuilder
@end

static WEODTBuilder *Builder(void *context) {
    return (__bridge WEODTBuilder *)context;
}

static WEImportParagraph *Current(WEODTBuilder *b) {
    return [b->_current lastObject];
}

static void Look(WEImportRun *run, const WERTFLook *look) {
    run.bold = look->bold;
    run.italic = look->italic;
    run.underline = look->underline;
    run.strike = look->strike;
    run.vertAlign = look->vertAlign;
    run.halfPoints = look->halfPoints;
    if (look->color >= 0)
        run.color = [NSString stringWithFormat:@"%06lX", (unsigned long)(look->color & 0xFFFFFF)];
    if (look->highlight >= 0)
        run.highlight =
            [NSString stringWithFormat:@"%06lX", (unsigned long)(look->highlight & 0xFFFFFF)];
    if (look->font)
        run.font = [NSString stringWithUTF8String:look->font];
}

static void AddRun(WEODTBuilder *b, WEImportRun *run) {
    run.link = b->_link;
    [Current(b).runs addObject:run];
}

static void OnText(void *context, const uint16_t *units, size_t count, const WERTFLook *look) {
    WEODTBuilder *b = Builder(context);
    WEImportRun *run = [WEImportRun runOfKind:WEImportText];
    Look(run, look);
    run.text = [NSString stringWithCharacters:units length:count];
    run.link = b->_link;
    WEImportRun *last = [Current(b).runs lastObject];
    if (last.kind == WEImportText && [last looksLike:run]) {
        last.text = [last.text stringByAppendingString:run.text];
        return;
    }
    [Current(b).runs addObject:run];
}

static void OnMark(void *context, WERTFMark mark, const WERTFLook *look) {
    WEImportRunKind kinds[] = {WEImportTab, WEImportLineBreak, WEImportPageBreak};
    WEImportRun *run = [WEImportRun runOfKind:kinds[mark]];
    Look(run, look);
    AddRun(Builder(context), run);
}

static BOOL InBody(WEODTBuilder *b) {
    return b->_containers.count == 1;
}

static void OnParagraph(void *context, const WEODTParagraph *p) {
    WEODTBuilder *b = Builder(context);
    WEImportParagraph *done = Current(b);
    done.alignment = (WEImportAlignment)p->alignment;
    done.heading = p->heading > 6 ? 6 : p->heading;
    done.leftIndent = p->leftIndent;
    done.firstIndent = p->firstIndent;
    done.pageBreakBefore = p->pageBreakBefore;
    done.list = p->list;
    done.listLevel = p->listLevel;
    done.listRestart = p->listRestart;
    [b->_current removeLastObject];
    [b->_current addObject:[[WEImportParagraph alloc] init]];
    if (InBody(b) && p->inTable && b->_table) {
        if (!b->_cell)
            b->_cell = [[NSMutableArray alloc] init];
        [b->_cell addObject:done];
        return;
    }
    [[b->_containers lastObject] addObject:done];
}

static void OnTableStart(void *context) {
    WEODTBuilder *b = Builder(context);
    b->_table = [[WEImportTable alloc] init];
    [b->_document.blocks addObject:b->_table];
    b->_row = [[NSMutableArray alloc] init];
    b->_cell = nil;
}

static void OnCellEnd(void *context) {
    WEODTBuilder *b = Builder(context);
    if (!b->_row)
        b->_row = [[NSMutableArray alloc] init];
    [b->_row addObject:b->_cell ? b->_cell : [NSMutableArray array]];
    b->_cell = nil;
}

static void OnRowEnd(void *context) {
    WEODTBuilder *b = Builder(context);
    if (b->_row.count)
        [b->_table.rows addObject:b->_row];
    b->_row = [[NSMutableArray alloc] init];
}

static void OnTableEnd(void *context, const int *widths, int count, int merged) {
    WEODTBuilder *b = Builder(context);
    BOOL given = count > 0;
    for (int i = 0; i < count; i++)
        if (widths[i] <= 0)
            given = NO;
    for (int i = 0; given && i < count; i++)
        [b->_table.widths addObject:[NSNumber numberWithInt:widths[i]]];
    b->_table.merged = merged != 0;
    if (!b->_table.rows.count) // a table with no rows writes nothing
        [b->_document.blocks removeObjectIdenticalTo:b->_table];
    b->_table = nil;
    b->_row = nil;
    b->_cell = nil;
}

static void Push(WEODTBuilder *b) {
    [b->_containers addObject:[NSMutableArray array]];
    [b->_current addObject:[[WEImportParagraph alloc] init]];
}

/// The paragraphs read since Push; a last one that was not ended is kept when it has anything.
static NSMutableArray *Pop(WEODTBuilder *b) {
    NSMutableArray *paragraphs = [b->_containers lastObject];
    WEImportParagraph *open = Current(b);
    if (open.runs.count)
        [paragraphs addObject:open];
    [b->_containers removeLastObject];
    [b->_current removeLastObject];
    return paragraphs;
}

static void OnNoteStart(void *context, int endnote) {
    WEODTBuilder *b = Builder(context);
    [b->_endnotes addObject:[NSNumber numberWithBool:endnote != 0]];
    Push(b);
}

static void OnNoteEnd(void *context) {
    WEODTBuilder *b = Builder(context);
    if (b->_containers.count < 2)
        return;
    NSMutableArray *paragraphs = Pop(b);
    WEImportRun *run = [WEImportRun runOfKind:WEImportNote];
    run.endnote = [[b->_endnotes lastObject] boolValue];
    [b->_endnotes removeLastObject];
    run.note = paragraphs;
    [Current(b).runs addObject:run];
}

static void OnPartStart(void *context, WERTFPart part) {
    WEODTBuilder *b = Builder(context);
    NSMutableArray *kept = part == WERTFFooter ? b->_document.footer : b->_document.header;
    b->_discardPart = kept.count > 0;
    b->_part = part == WERTFFooter ? 2 : 1;
    Push(b);
}

static void OnPartEnd(void *context) {
    WEODTBuilder *b = Builder(context);
    if (b->_containers.count < 2)
        return;
    NSMutableArray *paragraphs = Pop(b);
    if (!b->_discardPart)
        [(b->_part == 2 ? b->_document.footer : b->_document.header)
            addObjectsFromArray:paragraphs];
    b->_part = 0;
}

static NSString *Bytes(const char *bytes, size_t length) {
    NSString *text = [[NSString alloc] initWithBytes:bytes
                                              length:length
                                            encoding:NSUTF8StringEncoding];
    return text ? text : @"";
}

static void OnLinkStart(void *context, const char *address, size_t length) {
    NSString *link = Bytes(address, length);
    Builder(context)->_link = link.length ? link : nil;
}

static void OnLinkEnd(void *context) {
    Builder(context)->_link = nil;
}

static void OnPicture(void *context, const char *name, size_t length, int width, int height) {
    WEODTBuilder *b = Builder(context);
    NSString *entry = Bytes(name, length);
    if ([entry hasPrefix:@"./"])
        entry = [entry substringFromIndex:2];
    if ([entry rangeOfString:@"://"].location != NSNotFound || [entry hasPrefix:@"/"]) {
        [b->_document.report lost:@"linked picture" many:@"linked pictures"];
        return;
    }
    NSData *data = [b->_archive dataForEntry:entry error:NULL];
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    NSString *type = nil;
    if (data.length >= 8 && !memcmp(bytes, "\x89PNG\r\n\x1a\n", 8))
        type = @"png";
    else if (data.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF)
        type = @"jpeg";
    if (!type) {
        [b->_document.report lost:@"picture in another format" many:@"pictures in other formats"];
        return;
    }
    WEImportRun *run = [WEImportRun runOfKind:WEImportPicture];
    run.picture = data;
    run.pictureType = type;
    run.width = width / 20.0;
    run.height = height / 20.0;
    AddRun(b, run);
}

NSString *WEODTCommentDate(NSString *date) {
    if (date.length < 19)
        return nil;
    NSString *head = [date substringToIndex:19];
    const char *c = head.UTF8String;
    for (int i = 0; i < 19; i++) {
        BOOL digit = c[i] >= '0' && c[i] <= '9';
        char wanted = i == 4 || i == 7 ? '-' : i == 10 ? 'T' : i == 13 || i == 16 ? ':' : 0;
        if (wanted ? c[i] != wanted : !digit)
            return nil;
    }
    return [head stringByAppendingString:@"Z"];
}

NSString *WEODTInitials(NSString *author) {
    NSMutableString *initials = [NSMutableString string];
    NSCharacterSet *space = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    for (NSString *word in [author componentsSeparatedByCharactersInSet:space]) {
        if (!word.length || initials.length >= 3)
            continue;
        NSRange first = [word rangeOfComposedCharacterSequenceAtIndex:0];
        [initials appendString:[[word substringWithRange:first] uppercaseString]];
    }
    return initials;
}

static WEImportRun *CommentRun(WEImportRunKind kind, NSUInteger index) {
    WEImportRun *run = [WEImportRun runOfKind:kind];
    run.comment = (int)index;
    return run;
}

static void OnCommentStart(void *context, const char *name, const char *author, const char *date) {
    WEODTBuilder *b = Builder(context);
    WEImportComment *comment = [[WEImportComment alloc] init];
    comment.author = [Bytes(author, strlen(author))
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    comment.initials = WEODTInitials(comment.author);
    comment.date = WEODTCommentDate(Bytes(date, strlen(date)));
    NSUInteger index = b->_document.comments.count;
    [b->_document.comments addObject:comment];
    WEImportRun *start = CommentRun(WEImportCommentStart, index);
    WEImportParagraph *paragraph = Current(b);
    [paragraph.runs addObject:start];
    b->_commentName = Bytes(name, strlen(name));
    if (b->_commentName.length)
        [b->_open setObject:[NSArray arrayWithObjects:start, paragraph, nil]
                     forKey:b->_commentName];
    b->_comment = comment;
    Push(b);
}

static void OnCommentEnd(void *context) {
    WEODTBuilder *b = Builder(context);
    if (b->_containers.count < 2 || !b->_comment)
        return;
    b->_comment.paragraphs = Pop(b);
    if (!b->_commentName.length) // a comment on a point, not on text
        [Current(b).runs addObject:CommentRun(WEImportCommentEnd,
                                              [b->_document.comments
                                                  indexOfObjectIdenticalTo:b->_comment])];
    b->_comment = nil;
    b->_commentName = nil;
}

static void OnCommentRangeEnd(void *context, const char *name) {
    WEODTBuilder *b = Builder(context);
    NSString *key = Bytes(name, strlen(name));
    NSArray *open = [b->_open objectForKey:key];
    if (!open || !InBody(b))
        return;
    WEImportRun *start = [open objectAtIndex:0];
    [Current(b).runs addObject:CommentRun(WEImportCommentEnd, (NSUInteger)start.comment)];
    [b->_open removeObjectForKey:key];
}

static void OnLost(void *context, WEODTLoss loss) {
    WEImportReport *report = Builder(context)->_document.report;
    switch (loss) {
    case WEODTLostShape:
        [report lost:@"shape" many:@"shapes"];
        break;
    case WEODTLostTextBox:
        [report lost:@"text box" many:@"text boxes"];
        break;
    case WEODTLostObject:
        [report lost:@"embedded object" many:@"embedded objects"];
        break;
    case WEODTLostTrackedChange:
        [report simplified:@"paragraph with tracked changes, now accepted"
                      many:@"paragraphs with tracked changes, now accepted"];
        break;
    case WEODTLostNestedTable:
        [report simplified:@"table inside a table, as text" many:@"tables inside tables, as text"];
        break;
    case WEODTLostField:
        [report simplified:@"field, as its text" many:@"fields, as their text"];
        break;
    case WEODTLostIndex:
        [report simplified:@"table of contents or index, as text"
                      many:@"tables of contents or indexes, as text"];
        break;
    case WEODTLostHeaderVariant:
        [report lost:@"first-page or left/right header or footer"
                many:@"first-page or left/right headers or footers"];
        break;
    case WEODTLostHiddenText:
        [report lost:@"paragraph with hidden text" many:@"paragraphs with hidden text"];
        break;
    case WEODTLostComment:
        [report lost:@"comment inside a note, header or comment"
                many:@"comments inside notes, headers or comments"];
        break;
    default:
        break;
    }
}

static NSString *Entry(RDZipArchive *archive, NSString *name) {
    NSData *data = [archive dataForEntry:name error:NULL];
    return data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
}

WEImportDocument *WEImportODT(NSData *data, NSString **why) {
    RDZipArchive *archive = [RDZipArchive archiveWithData:data error:NULL];
    NSString *message = nil;
    NSString *type = archive ? Entry(archive, @"mimetype") : nil;
    NSString *manifest = archive ? Entry(archive, @"META-INF/manifest.xml") : nil;
    NSData *content = [archive dataForEntry:@"content.xml" error:NULL];
    if (!archive)
        message = @"This is not an .odt document, or it is damaged.";
    else if (type && ![type hasPrefix:@"application/vnd.oasis.opendocument.text"])
        message = @"This is not a text document. Only .odt text documents can be converted.";
    else if (manifest && [manifest rangeOfString:@"encryption-data"].location != NSNotFound)
        message = @"This document has a password. Remove it in LibreOffice, then send it again.";
    else if (!content)
        message = @"This document is damaged: its text is missing.";
    if (message) {
        if (why)
            *why = message;
        return nil;
    }
    NSData *styles = [archive dataForEntry:@"styles.xml" error:NULL];
    WEODTBuilder *b = [[WEODTBuilder alloc] init];
    b->_document = [WEImportDocument document];
    b->_archive = archive;
    b->_containers = [[NSMutableArray alloc] init];
    b->_current = [[NSMutableArray alloc] init];
    b->_endnotes = [[NSMutableArray alloc] init];
    b->_open = [[NSMutableDictionary alloc] init];
    [b->_containers addObject:b->_document.blocks];
    [b->_current addObject:[[WEImportParagraph alloc] init]];
    WEODTHandler handler = {(__bridge void *)b, OnText,      OnMark,         OnParagraph,
                            OnTableStart,       OnCellEnd,   OnRowEnd,       OnTableEnd,
                            OnNoteStart,        OnNoteEnd,   OnPartStart,    OnPartEnd,
                            OnLinkStart,        OnLinkEnd,   OnPicture,      OnCommentStart,
                            OnCommentEnd,       OnCommentRangeEnd,           OnLost};
    WEODTStatus status =
        WEODTScan((const uint8_t *)content.bytes, content.length, (const uint8_t *)styles.bytes,
                  styles.length, &handler);
    if (status != WEODTOK) {
        if (why)
            *why = status == WEODTOutOfMemory ? @"The file is too large to convert on this iPad."
                   : status == WEODTNotText   ? @"This is not a text document."
                                              : @"This document is damaged: its text cannot be read.";
        return nil;
    }
    while (b->_containers.count > 1) {
        [b->_containers removeLastObject];
        [b->_current removeLastObject];
    }
    if (Current(b).runs.count)
        [b->_document.blocks addObject:Current(b)];
    // A named comment whose end never came marks only its own place.
    for (NSString *name in b->_open) {
        NSArray *open = [b->_open objectForKey:name];
        WEImportRun *start = [open objectAtIndex:0];
        WEImportParagraph *paragraph = [open objectAtIndex:1];
        NSUInteger at = [paragraph.runs indexOfObjectIdenticalTo:start];
        if (at != NSNotFound)
            [paragraph.runs insertObject:CommentRun(WEImportCommentEnd, (NSUInteger)start.comment)
                                 atIndex:at + 1];
    }
    return b->_document;
}
