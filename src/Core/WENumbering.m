#import "WENumbering.h"

static NSString *Attribute(WEElement *element, NSString *name) {
    return [element.attributes objectForKey:name];
}

static NSString *Roman(int n) {
    static const int values[] = {1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1};
    static const char *const marks[] = {"m",  "cm", "d",  "cd", "c",  "xc", "l",
                                        "xl", "x",  "ix", "v",  "iv", "i"};
    NSMutableString *out = [NSMutableString string];
    if (n <= 0 || n >= 4000)
        return [NSString stringWithFormat:@"%d", n];
    for (int i = 0; i < 13; i++)
        for (; n >= values[i]; n -= values[i])
            [out appendFormat:@"%s", marks[i]];
    return out;
}

/// a to z, then aa, bb and so on, as Word counts.
static NSString *Letters(int n) {
    if (n <= 0 || n > 26 * 30)
        return [NSString stringWithFormat:@"%d", n];
    NSMutableString *out = [NSMutableString string];
    for (int i = 0; i <= (n - 1) / 26; i++)
        [out appendFormat:@"%c", 'a' + (n - 1) % 26];
    return out;
}

static NSString *Formatted(int n, NSString *format) {
    if ([format isEqualToString:@"lowerRoman"])
        return Roman(n);
    if ([format isEqualToString:@"upperRoman"])
        return [Roman(n) uppercaseString];
    if ([format isEqualToString:@"lowerLetter"])
        return Letters(n);
    if ([format isEqualToString:@"upperLetter"])
        return [Letters(n) uppercaseString];
    if ([format isEqualToString:@"decimalZero"])
        return [NSString stringWithFormat:@"%02d", n];
    return [NSString stringWithFormat:@"%d", n];
}

@implementation WENumbering

+ (instancetype)numberingWithData:(NSData *)data {
    WENumbering *n = [[self alloc] init];
    [n read:[WEElement rootOfData:data]];
    return n;
}

- (void)read:(WEElement *)root {
    _abstracts = [[NSMutableDictionary alloc] init];
    _nums = [[NSMutableDictionary alloc] init];
    _counts = [[NSMutableDictionary alloc] init];
    _started = [[NSMutableDictionary alloc] init];
    for (WEElement *child in root.children) {
        NSString *key;
        if ([child.name isEqualToString:@"w:abstractNum"] &&
            (key = Attribute(child, @"w:abstractNumId")))
            [_abstracts setObject:child forKey:key];
        else if ([child.name isEqualToString:@"w:num"] && (key = Attribute(child, @"w:numId")))
            [_nums setObject:child forKey:[NSNumber numberWithInt:[key intValue]]];
    }
}

- (void)restart {
    [_counts removeAllObjects];
    [_started removeAllObjects];
}

- (WEElement *)numberOfList:(int)numberingId {
    return [_nums objectForKey:[NSNumber numberWithInt:numberingId]];
}

/// The <w:lvlOverride> of this list for a level, or nil.
- (WEElement *)overrideOfList:(int)numberingId level:(int)level {
    for (WEElement *child in [self numberOfList:numberingId].children)
        if ([child.name isEqualToString:@"w:lvlOverride"] &&
            [Attribute(child, @"w:ilvl") intValue] == level)
            return child;
    return nil;
}

- (WEElement *)levelOfList:(int)numberingId level:(int)level {
    if (level < 0 || level >= WEListLevels)
        return nil;
    WEElement *own = [[self overrideOfList:numberingId level:level] child:@"w:lvl"];
    if (own)
        return own;
    NSString *abstract = [[self numberOfList:numberingId] valueOf:@"w:abstractNumId"];
    for (WEElement *child in [[_abstracts objectForKey:abstract] children])
        if ([child.name isEqualToString:@"w:lvl"] &&
            [Attribute(child, @"w:ilvl") intValue] == level)
            return child;
    return nil;
}

- (WEElement *)paragraphPropertiesOfList:(int)numberingId level:(int)level {
    return [[self levelOfList:numberingId level:level] child:@"w:pPr"];
}

- (WEElement *)runPropertiesOfList:(int)numberingId level:(int)level {
    return [[self levelOfList:numberingId level:level] child:@"w:rPr"];
}

static int StartOf(WEElement *level) {
    NSString *start = [level valueOf:@"w:start"];
    return start ? [start intValue] : 1;
}

- (NSString *)nextLabelForList:(int)numberingId level:(int)level {
    WEElement *definition = [self levelOfList:numberingId level:level];
    if (!definition)
        return @"";
    // Lists that share an abstract list share its counting.
    NSString *abstract = [[self numberOfList:numberingId] valueOf:@"w:abstractNumId"];
    NSMutableDictionary *counts = [_counts objectForKey:abstract];
    if (!counts) {
        counts = [NSMutableDictionary dictionary];
        [_counts setObject:counts forKey:abstract];
    }
    NSNumber *here = [NSNumber numberWithInt:level];
    NSString *first = [NSString stringWithFormat:@"%d/%d", numberingId, level];
    NSString *override = [[self overrideOfList:numberingId level:level] valueOf:@"w:startOverride"];
    int count;
    if (override && ![_started objectForKey:first])
        count = [override intValue];
    else if ([counts objectForKey:here])
        count = [[counts objectForKey:here] intValue] + 1;
    else
        count = StartOf(definition);
    [_started setObject:here forKey:first];
    [counts setObject:[NSNumber numberWithInt:count] forKey:here];
    for (int deeper = level + 1; deeper < WEListLevels; deeper++)
        [counts removeObjectForKey:[NSNumber numberWithInt:deeper]];

    NSString *format = [definition valueOf:@"w:numFmt"];
    NSString *text = [definition valueOf:@"w:lvlText"];
    if (!text)
        return @"";
    if ([format isEqualToString:@"bullet"] || [format isEqualToString:@"none"])
        return text;
    BOOL legal = [definition child:@"w:isLgl"] != nil;
    NSMutableString *label = [NSMutableString stringWithString:text];
    for (int i = 0; i < WEListLevels; i++) {
        NSString *mark = [NSString stringWithFormat:@"%%%d", i + 1];
        if ([label rangeOfString:mark].location == NSNotFound)
            continue;
        WEElement *other = [self levelOfList:numberingId level:i];
        NSNumber *known = [counts objectForKey:[NSNumber numberWithInt:i]];
        NSString *number = Formatted(known ? [known intValue] : StartOf(other),
                                     legal ? @"decimal" : [other valueOf:@"w:numFmt"]);
        [label replaceOccurrencesOfString:mark
                               withString:number
                                  options:0
                                    range:NSMakeRange(0, label.length)];
    }
    return label;
}

@end
