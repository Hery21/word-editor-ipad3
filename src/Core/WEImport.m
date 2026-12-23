#import "WEImport.h"

@implementation WEImportRun

@synthesize kind = _kind, text = _text, bold = _bold, italic = _italic, underline = _underline,
            strike = _strike, halfPoints = _halfPoints, vertAlign = _vertAlign, font = _font,
            color = _color, highlight = _highlight, link = _link, picture = _picture,
            pictureType = _pictureType, width = _width, height = _height, endnote = _endnote,
            note = _note, comment = _comment;

+ (instancetype)runOfKind:(WEImportRunKind)kind {
    WEImportRun *run = [[WEImportRun alloc] init];
    run.kind = kind;
    return run;
}

static BOOL Same(NSString *a, NSString *b) {
    return a == b || [a isEqualToString:b];
}

- (BOOL)looksLike:(WEImportRun *)other {
    return _bold == other.bold && _italic == other.italic && _underline == other.underline &&
           _strike == other.strike && _halfPoints == other.halfPoints &&
           _vertAlign == other.vertAlign && Same(_font, other.font) &&
           Same(_color, other.color) && Same(_highlight, other.highlight) &&
           Same(_link, other.link);
}

@end

@implementation WEImportParagraph

@synthesize runs = _runs, heading = _heading, alignment = _alignment, list = _list,
            listLevel = _listLevel, listRestart = _listRestart, leftIndent = _leftIndent,
            firstIndent = _firstIndent, pageBreakBefore = _pageBreakBefore;

- (instancetype)init {
    self = [super init];
    if (self)
        _runs = [[NSMutableArray alloc] init];
    return self;
}

- (NSString *)text {
    NSMutableString *text = [NSMutableString string];
    for (WEImportRun *run in _runs)
        if (run.kind == WEImportText && run.text)
            [text appendString:run.text];
    return text;
}

@end

@implementation WEImportTable

@synthesize rows = _rows, widths = _widths, merged = _merged;

- (instancetype)init {
    self = [super init];
    if (self) {
        _rows = [[NSMutableArray alloc] init];
        _widths = [[NSMutableArray alloc] init];
    }
    return self;
}

@end

@implementation WEImportReport

- (instancetype)init {
    self = [super init];
    if (self) {
        _lostOrder = [[NSMutableArray alloc] init];
        _simplifiedOrder = [[NSMutableArray alloc] init];
        _lost = [[NSMutableDictionary alloc] init];
        _simplified = [[NSMutableDictionary alloc] init];
        _plurals = [[NSMutableDictionary alloc] init];
    }
    return self;
}

static void Count(NSMutableDictionary *counts, NSMutableArray *order, NSString *one) {
    NSNumber *n = [counts objectForKey:one];
    if (!n)
        [order addObject:one];
    [counts setObject:[NSNumber numberWithUnsignedInteger:n.unsignedIntegerValue + 1] forKey:one];
}

- (void)lost:(NSString *)one many:(NSString *)many {
    [_plurals setObject:many forKey:one];
    Count(_lost, _lostOrder, one);
}

- (void)simplified:(NSString *)one many:(NSString *)many {
    [_plurals setObject:many forKey:one];
    Count(_simplified, _simplifiedOrder, one);
}

- (NSUInteger)countLost:(NSString *)one {
    return [[_lost objectForKey:one] unsignedIntegerValue];
}

- (NSUInteger)countSimplified:(NSString *)one {
    return [[_simplified objectForKey:one] unsignedIntegerValue];
}

- (BOOL)isEmpty {
    return !_lostOrder.count && !_simplifiedOrder.count;
}

- (NSString *)listOf:(NSArray *)order counts:(NSDictionary *)counts {
    NSMutableArray *items = [NSMutableArray array];
    for (NSString *one in order) {
        NSUInteger n = [[counts objectForKey:one] unsignedIntegerValue];
        [items addObject:[NSString stringWithFormat:@"%lu %@", (unsigned long)n,
                                                    n == 1 ? one : [_plurals objectForKey:one]]];
    }
    return [items componentsJoinedByString:@", "];
}

- (NSString *)message {
    NSMutableArray *parts = [NSMutableArray array];
    if (_lostOrder.count)
        [parts addObject:[NSString stringWithFormat:@"Not brought over: %@.",
                                                    [self listOf:_lostOrder counts:_lost]]];
    if (_simplifiedOrder.count)
        [parts addObject:[NSString stringWithFormat:@"Simplified: %@.",
                                                    [self listOf:_simplifiedOrder
                                                          counts:_simplified]]];
    return [parts componentsJoinedByString:@" "];
}

@end

@implementation WEImportComment
@synthesize author = _author, initials = _initials, date = _date, paragraphs = _paragraphs;
@end

@implementation WEImportDocument

@synthesize blocks = _blocks, header = _header, footer = _footer, comments = _comments,
            report = _report;

+ (instancetype)document {
    WEImportDocument *document = [[WEImportDocument alloc] init];
    document.blocks = [NSMutableArray array];
    document.header = [NSMutableArray array];
    document.footer = [NSMutableArray array];
    document.comments = [NSMutableArray array];
    document.report = [[WEImportReport alloc] init];
    return document;
}

@end
