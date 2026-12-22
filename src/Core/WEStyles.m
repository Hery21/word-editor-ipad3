#import "WEStyles.h"

@implementation WELook
@synthesize font = _font, color = _color, highlight = _highlight, halfPoints = _halfPoints,
            verticalAlign = _verticalAlign, bold = _bold, italic = _italic, underline = _underline,
            strike = _strike, caps = _caps, smallCaps = _smallCaps, hidden = _hidden;
@end

@implementation WEParagraphLook
@synthesize alignment = _alignment, indentLeft = _indentLeft, indentRight = _indentRight,
            indentFirst = _indentFirst, spaceBefore = _spaceBefore, spaceAfter = _spaceAfter,
            line = _line, lineIsExact = _lineIsExact, pageBreakBefore = _pageBreakBefore,
            numberingId = _numberingId, numberingLevel = _numberingLevel,
            outlineLevel = _outlineLevel;
@end

/// How many styles a basedOn chain may name before we give up on it.
static const NSUInteger WEMaxChain = 20;

static NSString *Attribute(WEElement *element, NSString *name) {
    return [element.attributes objectForKey:name];
}

/// -1 when the toggle is not mentioned, else 0 or 1.
static int Toggle(WEElement *properties, NSString *name) {
    WEElement *element = [properties child:name];
    if (!element)
        return -1;
    NSString *value = Attribute(element, @"w:val");
    return !value || !([value isEqualToString:@"0"] || [value isEqualToString:@"false"] ||
                       [value isEqualToString:@"off"] || [value isEqualToString:@"none"]);
}

@interface WEStyles ()
@property (nonatomic, retain) WEElement *defaultRun, *defaultParagraphProperties;
@end

@implementation WEStyles

@synthesize defaultRun = _defaultRun, defaultParagraphProperties = _defaultParagraphProperties;

+ (instancetype)stylesWithData:(NSData *)styles theme:(NSData *)theme {
    WEStyles *s = [[self alloc] init];
    s->_looks = [[NSMutableDictionary alloc] init];
    s->_elements = [[NSMutableDictionary alloc] init];
    [s readStyles:[WEElement rootOfData:styles]];
    [s readTheme:[WEElement rootOfData:theme]];
    return s;
}

- (void)readStyles:(WEElement *)root {
    _styles = [[NSMutableDictionary alloc] init];
    for (WEElement *child in root.children) {
        if ([child.name isEqualToString:@"w:docDefaults"]) {
            self.defaultRun = [[child child:@"w:rPrDefault"] child:@"w:rPr"];
            self.defaultParagraphProperties = [[child child:@"w:pPrDefault"] child:@"w:pPr"];
        } else if ([child.name isEqualToString:@"w:style"]) {
            NSString *styleId = Attribute(child, @"w:styleId");
            if (!styleId)
                continue;
            [_styles setObject:child forKey:styleId];
            NSString *isDefault = Attribute(child, @"w:default");
            if ([isDefault isEqualToString:@"1"] &&
                [Attribute(child, @"w:type") isEqualToString:@"paragraph"])
                _defaultParagraph = [styleId copy];
        }
    }
}

- (void)readTheme:(WEElement *)root {
    WEElement *fonts = [[root child:@"a:themeElements"] child:@"a:fontScheme"];
    _majorFont = [Attribute([[fonts child:@"a:majorFont"] child:@"a:latin"], @"typeface") copy];
    _minorFont = [Attribute([[fonts child:@"a:minorFont"] child:@"a:latin"], @"typeface") copy];
}

- (NSArray<NSString *> *)paragraphStyleIds {
    NSMutableArray *ids = [NSMutableArray array];
    for (NSString *styleId in _styles)
        if ([Attribute([_styles objectForKey:styleId], @"w:type") isEqualToString:@"paragraph"])
            [ids addObject:styleId];
    NSMutableDictionary *byName = [NSMutableDictionary dictionary];
    for (NSString *styleId in ids)
        [byName setObject:[self nameOfStyle:styleId] forKey:styleId];
    return [byName keysSortedByValueUsingSelector:@selector(caseInsensitiveCompare:)];
}

- (NSString *)nameOfStyle:(NSString *)styleId {
    NSString *name = [[_styles objectForKey:styleId] valueOf:@"w:name"];
    return name ? name : styleId;
}

/// The style and those it is based on, the most basic first.
- (NSArray *)chainOf:(NSString *)styleId {
    NSMutableArray *chain = [NSMutableArray array];
    while (styleId && chain.count < WEMaxChain) {
        WEElement *style = [_styles objectForKey:styleId];
        if (!style || [chain containsObject:style])
            break;
        [chain insertObject:style atIndex:0];
        styleId = [style valueOf:@"w:basedOn"];
    }
    return chain;
}

/// Takes over what one <w:rPr> says, leaving the rest. Toggles are handled by the caller.
- (void)apply:(WEElement *)properties to:(WELook *)look {
    WEElement *fonts = [properties child:@"w:rFonts"];
    NSString *theme = Attribute(fonts, @"w:asciiTheme");
    NSString *font = nil;
    if (theme)
        font = [theme hasPrefix:@"major"] ? _majorFont : _minorFont;
    if (!font)
        font = Attribute(fonts, @"w:ascii");
    if (font)
        look.font = font;
    if ([properties valueOf:@"w:sz"])
        look.halfPoints = [[properties valueOf:@"w:sz"] intValue];
    NSString *color = [properties valueOf:@"w:color"];
    if (color)
        look.color = [color isEqualToString:@"auto"] ? nil : color;
    NSString *highlight = [properties valueOf:@"w:highlight"];
    if (highlight)
        look.highlight = [highlight isEqualToString:@"none"] ? nil : highlight;
    NSString *vertical = [properties valueOf:@"w:vertAlign"];
    if (vertical)
        look.verticalAlign = [vertical isEqualToString:@"superscript"] ? 1
                             : [vertical isEqualToString:@"subscript"] ? -1
                                                                       : 0;
    if (Toggle(properties, @"w:u") >= 0)
        look.underline = Toggle(properties, @"w:u") == 1;
}

/// What a chain says about a toggle: the nearest mention wins, -1 when none.
static int ChainToggle(NSArray *chain, NSString *name) {
    int value = -1;
    for (WEElement *style in chain) {
        int here = Toggle([style child:@"w:rPr"], name);
        if (here >= 0)
            value = here;
    }
    return value;
}

/// Between a paragraph style and a character style the two switch each other (the standard's
/// "toggle properties"); formatting on the run itself says what it says.
- (BOOL)toggle:(NSString *)name
     paragraph:(NSArray *)paragraph
     character:(NSArray *)character
        direct:(WEElement *)direct {
    int own = Toggle(direct, name);
    if (own >= 0)
        return own;
    if (Toggle(_defaultRun, name) == 1)
        return YES;
    return (ChainToggle(paragraph, name) == 1) != (ChainToggle(character, name) == 1);
}

/// `data` parsed, once for each different content.
- (WEElement *)element:(NSData *)data {
    if (!data.length)
        return nil;
    WEElement *element = [_elements objectForKey:data];
    if (!element) {
        element = [WEElement rootOfData:data];
        if (element)
            [_elements setObject:element forKey:data];
    }
    return element;
}

- (NSArray *)paragraphChain:(WEElement *)paragraph {
    NSString *styleId = [paragraph valueOf:@"w:pStyle"];
    if (!styleId || ![_styles objectForKey:styleId])
        styleId = _defaultParagraph;
    return [self chainOf:styleId];
}

- (WELook *)lookForRun:(NSData *)run paragraph:(NSData *)paragraph {
    NSData *none = [NSData data];
    NSMutableDictionary *ofParagraph = [_looks objectForKey:paragraph ? paragraph : none];
    if (!ofParagraph) {
        ofParagraph = [NSMutableDictionary dictionary];
        [_looks setObject:ofParagraph forKey:paragraph ? paragraph : none];
    }
    WELook *known = [ofParagraph objectForKey:run ? run : none];
    if (known)
        return known;
    WEElement *direct = [self element:run];
    NSArray *styles = [self paragraphChain:[self element:paragraph]];
    NSArray *character = [self chainOf:[direct valueOf:@"w:rStyle"]];
    WELook *look = [[WELook alloc] init];
    [self apply:_defaultRun to:look];
    for (WEElement *style in styles)
        [self apply:[style child:@"w:rPr"] to:look];
    for (WEElement *style in character)
        [self apply:[style child:@"w:rPr"] to:look];
    [self apply:direct to:look];
#define TOGGLE(property, name)                                                                     \
    look.property = [self toggle:name paragraph:styles character:character direct:direct]
    TOGGLE(bold, @"w:b");
    TOGGLE(italic, @"w:i");
    TOGGLE(strike, @"w:strike");
    TOGGLE(caps, @"w:caps");
    TOGGLE(smallCaps, @"w:smallCaps");
    TOGGLE(hidden, @"w:vanish");
#undef TOGGLE
    [ofParagraph setObject:look forKey:run ? run : none];
    return look;
}

static void ApplyLayout(WEElement *p, WEParagraphLook *look) {
    NSString *jc = [p valueOf:@"w:jc"];
    if (jc) {
        if ([jc isEqualToString:@"start"])
            jc = @"left";
        else if ([jc isEqualToString:@"end"])
            jc = @"right";
        else if (![jc isEqualToString:@"center"] && ![jc isEqualToString:@"left"] &&
                 ![jc isEqualToString:@"right"])
            jc = @"both"; // the justified and distributed kinds
        look.alignment = jc;
    }
    WEElement *indent = [p child:@"w:ind"];
    NSString *value;
    if ((value = Attribute(indent, @"w:left")) || (value = Attribute(indent, @"w:start")))
        look.indentLeft = [value intValue];
    if ((value = Attribute(indent, @"w:right")) || (value = Attribute(indent, @"w:end")))
        look.indentRight = [value intValue];
    if ((value = Attribute(indent, @"w:firstLine")))
        look.indentFirst = [value intValue];
    if ((value = Attribute(indent, @"w:hanging")))
        look.indentFirst = -[value intValue];
    WEElement *spacing = [p child:@"w:spacing"];
    if ((value = Attribute(spacing, @"w:before")))
        look.spaceBefore = [value intValue];
    if ((value = Attribute(spacing, @"w:after")))
        look.spaceAfter = [value intValue];
    if ((value = Attribute(spacing, @"w:line"))) {
        look.line = [value intValue];
        NSString *rule = Attribute(spacing, @"w:lineRule");
        look.lineIsExact = rule && ![rule isEqualToString:@"auto"];
    }
    if (Toggle(p, @"w:pageBreakBefore") >= 0)
        look.pageBreakBefore = Toggle(p, @"w:pageBreakBefore") == 1;
    if ([p valueOf:@"w:outlineLvl"]) {
        int level = [[p valueOf:@"w:outlineLvl"] intValue];
        look.outlineLevel = level >= 0 && level < 9 ? level : -1;
    }
    WEElement *numbering = [p child:@"w:numPr"];
    if ([numbering valueOf:@"w:numId"])
        look.numberingId = [[numbering valueOf:@"w:numId"] intValue];
    if ([numbering valueOf:@"w:ilvl"]) {
        int level = [[numbering valueOf:@"w:ilvl"] intValue];
        look.numberingLevel = level >= 0 && level < 9 ? level : 0;
    }
}

- (WEParagraphLook *)layoutForParagraph:(NSData *)paragraph listLevel:(WEElement *)level {
    WEElement *direct = [self element:paragraph];
    WEParagraphLook *look = [[WEParagraphLook alloc] init];
    look.alignment = @"left";
    look.outlineLevel = -1;
    ApplyLayout(_defaultParagraphProperties, look);
    for (WEElement *style in [self paragraphChain:direct])
        ApplyLayout([style child:@"w:pPr"], look);
    ApplyLayout(level, look);
    ApplyLayout(direct, look);
    return look;
}

@end
