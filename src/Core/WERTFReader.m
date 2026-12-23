#import "WERTFReader.h"

#import "WERTFScan.h"

#include <string.h>

/// What the scanner reports, built into the document.
@interface WERTFBuilder : NSObject {
  @public
    WEImportDocument *_document;
    NSMutableArray *_containers; ///< paragraph lists: the body, then a note or header being read
    NSMutableArray *_current;    ///< the paragraph being filled in each container
    NSMutableArray *_endnotes;   ///< for each note being read, whether it is an endnote
    NSMutableArray *_cell, *_row;
    WEImportTable *_table;
    NSString *_link;
    BOOL _discardPart;
    int _parts; ///< headers and footers being read
}
@end

@implementation WERTFBuilder
@end

static WERTFBuilder *Builder(void *context) {
    return (__bridge WERTFBuilder *)context;
}

static WEImportParagraph *Current(WERTFBuilder *b) {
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

static void AddRun(WERTFBuilder *b, WEImportRun *run) {
    run.link = b->_link;
    [Current(b).runs addObject:run];
}

static void OnText(void *context, const uint16_t *units, size_t count, const WERTFLook *look) {
    WERTFBuilder *b = Builder(context);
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

static WEImportParagraph *Finish(WERTFBuilder *b, const WERTFParagraph *p) {
    WEImportParagraph *done = Current(b);
    done.alignment = (WEImportAlignment)p->alignment;
    done.heading = p->heading > 6 ? 6 : p->heading;
    done.leftIndent = p->leftIndent;
    done.firstIndent = p->firstIndent;
    done.pageBreakBefore = p->pageBreakBefore;
    [b->_current removeLastObject];
    [b->_current addObject:[[WEImportParagraph alloc] init]];
    return done;
}

static void CloseTable(WERTFBuilder *b) {
    if (b->_cell.count) {
        if (!b->_row)
            b->_row = [[NSMutableArray alloc] init];
        [b->_row addObject:b->_cell];
    }
    if (b->_row.count) {
        if (!b->_table) {
            b->_table = [[WEImportTable alloc] init];
            [b->_document.blocks addObject:b->_table];
        }
        [b->_table.rows addObject:b->_row];
    }
    b->_cell = nil;
    b->_row = nil;
    b->_table = nil; // merged cells are counted when the table is written
}

static BOOL InBody(WERTFBuilder *b) {
    return b->_containers.count == 1;
}

static void OnParagraph(void *context, const WERTFParagraph *p) {
    WERTFBuilder *b = Builder(context);
    WEImportParagraph *done = Finish(b, p);
    if (InBody(b) && p->inTable) {
        if (!b->_cell)
            b->_cell = [[NSMutableArray alloc] init];
        [b->_cell addObject:done];
        return;
    }
    if (InBody(b) && (b->_table || b->_cell || b->_row))
        CloseTable(b);
    [[b->_containers lastObject] addObject:done];
}

static void OnCell(void *context, const WERTFParagraph *p) {
    WERTFBuilder *b = Builder(context);
    WEImportParagraph *done = Finish(b, p);
    if (!b->_cell)
        b->_cell = [[NSMutableArray alloc] init];
    [b->_cell addObject:done];
    if (!b->_row)
        b->_row = [[NSMutableArray alloc] init];
    [b->_row addObject:b->_cell];
    b->_cell = nil;
}

static void OnRow(void *context, const int *edges, int count, int merged) {
    WERTFBuilder *b = Builder(context);
    if (b->_cell.count) {
        if (!b->_row)
            b->_row = [[NSMutableArray alloc] init];
        [b->_row addObject:b->_cell];
    }
    b->_cell = nil;
    if (!b->_row.count)
        return;
    if (!b->_table) {
        b->_table = [[WEImportTable alloc] init];
        [b->_document.blocks addObject:b->_table];
        int left = 0;
        for (int i = 0; i < count; i++) {
            [b->_table.widths addObject:[NSNumber numberWithInt:edges[i] - left]];
            left = edges[i];
        }
    }
    if (merged)
        b->_table.merged = YES;
    [b->_table.rows addObject:b->_row];
    b->_row = nil;
}

static void Push(WERTFBuilder *b) {
    [b->_containers addObject:[NSMutableArray array]];
    [b->_current addObject:[[WEImportParagraph alloc] init]];
}

/// The paragraphs read since Push; a last one that was not ended is kept when it has anything.
static NSMutableArray *Pop(WERTFBuilder *b) {
    NSMutableArray *paragraphs = [b->_containers lastObject];
    WEImportParagraph *open = Current(b);
    if (open.runs.count)
        [paragraphs addObject:open];
    [b->_containers removeLastObject];
    [b->_current removeLastObject];
    return paragraphs;
}

static void OnNoteStart(void *context, int endnote, const WERTFLook *look) {
    WERTFBuilder *b = Builder(context);
    [b->_endnotes addObject:[NSNumber numberWithBool:endnote != 0]];
    Push(b);
}

static void OnNoteEnd(void *context) {
    WERTFBuilder *b = Builder(context);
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
    WERTFBuilder *b = Builder(context);
    NSMutableArray *kept = part == WERTFFooter ? b->_document.footer : b->_document.header;
    b->_discardPart = kept.count > 0; // a later section's: the first one is kept
    b->_parts = part == WERTFFooter ? 2 : 1;
    Push(b);
}

static void OnPartEnd(void *context) {
    WERTFBuilder *b = Builder(context);
    if (b->_containers.count < 2)
        return;
    NSMutableArray *paragraphs = Pop(b);
    if (!b->_discardPart)
        [(b->_parts == 2 ? b->_document.footer : b->_document.header)
            addObjectsFromArray:paragraphs];
    b->_parts = 0;
}

static void OnLinkStart(void *context, const char *address, size_t length) {
    WERTFBuilder *b = Builder(context);
    NSString *link = [[NSString alloc] initWithBytes:address
                                              length:length
                                            encoding:NSUTF8StringEncoding];
    if (!link)
        link = [[NSString alloc] initWithBytes:address
                                        length:length
                                      encoding:NSISOLatin1StringEncoding];
    b->_link = link.length ? link : nil;
}

static void OnLinkEnd(void *context) {
    Builder(context)->_link = nil;
}

static void OnPicture(void *context, WERTFPictureFormat format, const uint8_t *bytes,
                      size_t length, int width, int height) {
    WEImportRun *run = [WEImportRun runOfKind:WEImportPicture];
    run.picture = [NSData dataWithBytes:bytes length:length];
    run.pictureType = format == WERTFPicturePNG ? @"png" : @"jpeg";
    run.width = width / 20.0;
    run.height = height / 20.0;
    AddRun(Builder(context), run);
}

static void OnLost(void *context, WERTFLoss loss) {
    WEImportReport *report = Builder(context)->_document.report;
    switch (loss) {
    case WERTFLostShape:
        [report lost:@"shape or text box" many:@"shapes or text boxes"];
        break;
    case WERTFLostObject:
        [report lost:@"embedded object" many:@"embedded objects"];
        break;
    case WERTFLostPictureFormat:
        [report lost:@"picture in another format" many:@"pictures in other formats"];
        break;
    case WERTFLostComment:
        [report lost:@"comment" many:@"comments"];
        break;
    case WERTFLostTrackedChange:
        [report simplified:@"paragraph with tracked changes, now accepted"
                      many:@"paragraphs with tracked changes, now accepted"];
        break;
    case WERTFLostNestedTable:
        [report simplified:@"table inside a table, as text" many:@"tables inside tables, as text"];
        break;
    case WERTFLostField:
        [report simplified:@"field, as its text" many:@"fields, as their text"];
        break;
    case WERTFLostListItem:
        [report simplified:@"list item, numbered as text" many:@"list items, numbered as text"];
        break;
    case WERTFLostHeaderVariant:
        [report lost:@"first-page or left/right header or footer"
                many:@"first-page or left/right headers or footers"];
        break;
    case WERTFLostColumns:
        [report simplified:@"text in columns, as one column" many:@"texts in columns, as one column"];
        break;
    case WERTFLostCharacters:
        [report lost:@"paragraph with characters in an unsupported encoding"
                many:@"paragraphs with characters in an unsupported encoding"];
        break;
    case WERTFLostHiddenText:
        [report lost:@"paragraph with hidden text" many:@"paragraphs with hidden text"];
        break;
    default:
        break;
    }
}

BOOL WELooksLikeRTF(NSData *data) {
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    NSUInteger i = 0, n = data.length;
    while (i < n && (bytes[i] == ' ' || bytes[i] == '\r' || bytes[i] == '\n' || bytes[i] == '\t'))
        i++;
    return n - i >= 5 && memcmp(bytes + i, "{\\rtf", 5) == 0;
}

WEImportDocument *WEImportRTF(NSData *data, NSString **why) {
    if (!WELooksLikeRTF(data)) {
        if (why)
            *why = @"This is not an RTF file.";
        return nil;
    }
    WERTFBuilder *b = [[WERTFBuilder alloc] init];
    b->_document = [WEImportDocument document];
    b->_containers = [[NSMutableArray alloc] init];
    b->_current = [[NSMutableArray alloc] init];
    b->_endnotes = [[NSMutableArray alloc] init];
    [b->_containers addObject:b->_document.blocks];
    [b->_current addObject:[[WEImportParagraph alloc] init]];
    WERTFHandler handler = {(__bridge void *)b, OnText,      OnMark,      OnParagraph, OnCell,
                            OnRow,              OnNoteStart, OnNoteEnd,   OnPartStart, OnPartEnd,
                            OnLinkStart,        OnLinkEnd,   OnPicture,   OnLost};
    WERTFStatus status = WERTFScan((const uint8_t *)data.bytes, data.length, &handler);
    if (status != WERTFOK) {
        if (why)
            *why = status == WERTFOutOfMemory ? @"The file is too large to convert on this iPad."
                                              : @"This is not an RTF file.";
        return nil;
    }
    while (b->_containers.count > 1) { // a note or header the file never closed
        [b->_containers removeLastObject];
        [b->_current removeLastObject];
    }
    if (b->_table || b->_cell || b->_row)
        CloseTable(b);
    if (Current(b).runs.count)
        [b->_document.blocks addObject:Current(b)];
    return b->_document;
}
