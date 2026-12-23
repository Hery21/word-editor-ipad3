#import "WEListLabels.h"

@interface WEListLabels ()
@property (nonatomic, retain) WEDocument *document;
@property (nonatomic, retain) WEStyles *styles;
@property (nonatomic, retain) WENumbering *numbering;
@property (nonatomic, retain) NSMapTable *lists;
@end

/// Keyed by the paragraph object itself, not by what it contains.
static NSMapTable *NewTable(void) {
    return [[[NSMapTable alloc]
        initWithKeyOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPointerPersonality
              valueOptions:NSPointerFunctionsStrongMemory
                  capacity:0] autorelease];
}

@implementation WEListLabels

@synthesize document = _document, styles = _styles, numbering = _numbering, lists = _lists,
            layoutsWorkedOut = _worked;

- (instancetype)initWithDocument:(WEDocument *)document {
    self = [super init];
    if (self) {
        self.document = document;
        self.lists = NewTable();
    }
    return self;
}

- (void)dealloc {
    [_document release];
    [_styles release];
    [_numbering release];
    [_lists release];
    [super dealloc];
}

/// The styles or the lists were read again (a list was added, say): nothing kept still holds.
- (void)forgetIfChanged {
    if (_document.styles == _styles && _document.numbering == _numbering)
        return;
    self.styles = _document.styles;
    self.numbering = _document.numbering;
    self.lists = NewTable();
}

/// The list and level of a paragraph, as numberingId * 16 + level, or 0 when it is in none. The
/// same steps as WETextBuilder's layout: the paragraph's own layout, then again with its list
/// level's indents, whose numbering is the one that counts.
- (NSNumber *)listOf:(WEParagraph *)p {
    NSNumber *known = [_lists objectForKey:p];
    if (known)
        return known;
    _worked++;
    long long value = 0;
    if (p.lock != WELockNotParagraph) {
        WEParagraphLook *layout = [_styles layoutForParagraph:p.properties listLevel:nil];
        if (layout.numberingId > 0)
            layout = [_styles layoutForParagraph:p.properties
                                       listLevel:[_numbering
                                                     paragraphPropertiesOfList:layout.numberingId
                                                                         level:layout.numberingLevel]];
        if (layout.numberingId > 0)
            value = (long long)layout.numberingId * 16 + layout.numberingLevel;
    }
    known = [NSNumber numberWithLongLong:value];
    [_lists setObject:known forKey:p];
    return known;
}

- (NSArray<NSString *> *)labelsFor:(NSArray<WEParagraph *> *)paragraphs {
    [self forgetIfChanged];
    NSMapTable *kept = NewTable(); // only what is still in use, so the table does not grow
    NSMutableArray *labels = [NSMutableArray arrayWithCapacity:paragraphs.count];
    [_numbering restart];
    for (WEParagraph *p in paragraphs) {
        NSNumber *list = [self listOf:p];
        [kept setObject:list forKey:p];
        long long value = [list longLongValue];
        [labels addObject:value ? [_numbering nextLabelForList:(int)(value / 16)
                                                         level:(int)(value % 16)]
                                : @""];
    }
    self.lists = kept;
    return labels;
}

- (BOOL)isListParagraph:(WEParagraph *)paragraph {
    [self forgetIfChanged];
    return [[self listOf:paragraph] longLongValue] != 0;
}

@end
