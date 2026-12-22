#import "WEFormat.h"

#import "WEElement.h"
#import "WEProperties.h"

@interface WEEditor (FormatSupport)
- (WEChange *)change:(NSArray *)replacement
                  at:(NSUInteger)at
               caret:(WEPosition)caret
             joining:(BOOL)joining;
@end

/// The element that switches a toggle on, its name, and the one that says "off" against a style.
static NSString *const WENames[] = {@"w:b",      @"w:i",         @"w:u",
                                    @"w:strike", @"w:vertAlign", @"w:vertAlign"};
static NSString *const WEOn[] = {@"<w:b/>",
                                 @"<w:i/>",
                                 @"<w:u w:val=\"single\"/>",
                                 @"<w:strike/>",
                                 @"<w:vertAlign w:val=\"superscript\"/>",
                                 @"<w:vertAlign w:val=\"subscript\"/>"};
static NSString *const WEOff[] = {@"<w:b w:val=\"0\"/>",
                                  @"<w:i w:val=\"0\"/>",
                                  @"<w:u w:val=\"none\"/>",
                                  @"<w:strike w:val=\"0\"/>",
                                  @"<w:vertAlign w:val=\"baseline\"/>",
                                  @"<w:vertAlign w:val=\"baseline\"/>"};

static BOOL LookHas(WELook *look, WEToggle toggle) {
    switch (toggle) {
    case WEToggleBold:
        return look.bold;
    case WEToggleItalic:
        return look.italic;
    case WEToggleUnderline:
        return look.underline;
    case WEToggleStrike:
        return look.strike;
    case WEToggleSuperscript:
        return look.verticalAlign > 0;
    case WEToggleSubscript:
        return look.verticalAlign < 0;
    }
    return NO;
}

/// The part of paragraph `i` that lies between the two places.
static NSRange PartOf(WEParagraph *p, NSUInteger i, WEPosition from, WEPosition to) {
    NSUInteger start = i == from.block ? MIN(from.offset, p.text.length) : 0;
    NSUInteger end = i == to.block ? MIN(to.offset, p.text.length) : p.text.length;
    return NSMakeRange(start, end > start ? end - start : 0);
}

@implementation WEEditor (Format)

- (BOOL)isOn:(WEToggle)toggle from:(WEPosition)from to:(WEPosition)to styles:(WEStyles *)styles {
    BOOL any = NO;
    for (NSUInteger i = from.block; i <= to.block && i < self.paragraphs.count; i++) {
        WEParagraph *p = [self.paragraphs objectAtIndex:i];
        NSRange part = PartOf(p, i, from, to);
        NSUInteger at = 0;
        for (WERun *run in p.runs) {
            if (NSIntersectionRange(NSMakeRange(at, run.length), part).length) {
                if (!LookHas([styles lookForRun:run.properties paragraph:p.properties], toggle))
                    return NO;
                any = YES;
            }
            at += run.length;
        }
    }
    return any;
}

/// Copies of the paragraphs between the two places, for changing; nil when one is locked.
- (NSMutableArray *)copiesFrom:(WEPosition)from to:(WEPosition)to {
    if (from.block > to.block || to.block >= self.paragraphs.count)
        return nil;
    NSMutableArray *copies = [NSMutableArray array];
    for (NSUInteger i = from.block; i <= to.block; i++) {
        WEParagraph *p = [self.paragraphs objectAtIndex:i];
        if (p.lock == WELockNone)
            [copies addObject:[p copy]];
        else if (from.block == to.block)
            return nil;
        else
            [copies addObject:p]; // locked ones in the middle of a selection stay as they are
    }
    return copies;
}

- (WEChange *)toggle:(WEToggle)toggle
                from:(WEPosition)from
                  to:(WEPosition)to
              styles:(WEStyles *)styles {
    BOOL on = [self isOn:toggle from:from to:to styles:styles];
    NSMutableArray *copies = [self copiesFrom:from to:to];
    BOOL something = NO;
    for (NSUInteger i = 0; i < copies.count; i++) {
        WEParagraph *p = [copies objectAtIndex:i];
        NSRange part = PartOf(p, from.block + i, from, to);
        if (p.lock || !part.length)
            continue;
        something = YES;
        if (!on) {
            [p setRunProperty:WENames[toggle] element:WEOn[toggle] range:part];
            continue;
        }
        // Take the direct setting away; where the style still switches it on, say "off".
        [p setRunProperty:WENames[toggle] element:nil range:part];
        NSUInteger at = 0;
        NSMutableArray *still = [NSMutableArray array];
        for (WERun *run in p.runs) {
            NSRange here = NSIntersectionRange(NSMakeRange(at, run.length), part);
            if (here.length &&
                LookHas([styles lookForRun:run.properties paragraph:p.properties], toggle))
                [still addObject:[NSValue valueWithRange:here]];
            at += run.length;
        }
        for (NSValue *range in still)
            [p setRunProperty:WENames[toggle] element:WEOff[toggle] range:range.rangeValue];
    }
    return something ? [self change:copies at:from.block caret:to joining:NO] : nil;
}

- (WEChange *)setRunProperties:(NSDictionary<NSString *, NSString *> *)properties
                          from:(WEPosition)from
                            to:(WEPosition)to
                       joining:(BOOL)joining {
    NSMutableArray *copies = [self copiesFrom:from to:to];
    BOOL something = NO;
    for (NSUInteger i = 0; i < copies.count; i++) {
        WEParagraph *p = [copies objectAtIndex:i];
        NSRange part = PartOf(p, from.block + i, from, to);
        if (p.lock || !part.length)
            continue;
        something = YES;
        for (NSString *name in properties) {
            NSString *element = [properties objectForKey:name];
            [p setRunProperty:name element:element.length ? element : nil range:part];
        }
    }
    return something ? [self change:copies at:from.block caret:to joining:joining] : nil;
}

- (WEChange *)clearFormattingFrom:(WEPosition)from to:(WEPosition)to {
    NSMutableArray *copies = [self copiesFrom:from to:to];
    BOOL something = NO;
    for (NSUInteger i = 0; i < copies.count; i++) {
        WEParagraph *p = [copies objectAtIndex:i];
        NSRange part = PartOf(p, from.block + i, from, to);
        if (p.lock || !part.length)
            continue;
        something = YES;
        for (NSString *name in
             [@"w:rStyle w:rFonts w:b w:bCs w:i w:iCs w:caps w:smallCaps "
              @"w:strike w:dstrike w:color w:spacing w:w w:kern w:position w:sz "
              @"w:szCs w:highlight w:u w:shd w:vertAlign" componentsSeparatedByString:@" "])
            [p setRunProperty:name element:nil range:part];
    }
    return something ? [self change:copies at:from.block caret:to joining:NO] : nil;
}

#pragma mark - Paragraphs

- (WEChange *)setProperty:(NSString *)name
                  element:(NSString *)element
                     from:(WEPosition)from
                       to:(WEPosition)to {
    NSMutableArray *copies = [self copiesFrom:from to:to];
    for (WEParagraph *p in copies)
        [p setProperty:name element:element];
    return copies.count ? [self change:copies at:from.block caret:to joining:NO] : nil;
}

- (WEChange *)setStyle:(NSString *)styleId from:(WEPosition)from to:(WEPosition)to {
    NSMutableArray *copies = [self copiesFrom:from to:to];
    for (WEParagraph *p in copies)
        [p setStyle:styleId];
    return copies.count ? [self change:copies at:from.block caret:to joining:NO] : nil;
}

- (WEChange *)setAlignment:(NSString *)alignment from:(WEPosition)from to:(WEPosition)to {
    return [self setProperty:@"w:jc"
                     element:[NSString stringWithFormat:@"<w:jc w:val=\"%@\"/>", alignment]
                        from:from
                          to:to];
}

/// Sets some attributes of a paragraph property such as <w:spacing>, keeping its others.
static void Merge(WEParagraph *p, NSString *name, NSDictionary *changes) {
    NSData *old = WEPropertyElement(p.properties, name);
    NSMutableDictionary *attributes =
        [NSMutableDictionary dictionaryWithDictionary:[WEElement rootOfData:old].attributes];
    [attributes addEntriesFromDictionary:changes];
    NSMutableString *element = [NSMutableString stringWithFormat:@"<%@", name];
    for (NSString *key in [[attributes allKeys] sortedArrayUsingSelector:@selector(compare:)])
        [element appendFormat:@" %@=\"%@\"", key, [attributes objectForKey:key]];
    [element appendString:@"/>"];
    [p setProperty:name element:element];
}

- (WEChange *)indentBy:(int)twips
                  from:(WEPosition)from
                    to:(WEPosition)to
                styles:(WEStyles *)styles {
    NSMutableArray *copies = [self copiesFrom:from to:to];
    for (WEParagraph *p in copies) {
        int left = [styles layoutForParagraph:p.properties listLevel:nil].indentLeft + twips;
        Merge(p, @"w:ind", @{@"w:left" : [NSString stringWithFormat:@"%d", MAX(0, left)]});
    }
    return copies.count ? [self change:copies at:from.block caret:to joining:NO] : nil;
}

- (WEChange *)setLineSpacing:(int)line from:(WEPosition)from to:(WEPosition)to {
    NSMutableArray *copies = [self copiesFrom:from to:to];
    for (WEParagraph *p in copies)
        Merge(p, @"w:spacing",
              @{@"w:line" : [NSString stringWithFormat:@"%d", line], @"w:lineRule" : @"auto"});
    return copies.count ? [self change:copies at:from.block caret:to joining:NO] : nil;
}

- (WEChange *)setSpaceAfter:(int)twips from:(WEPosition)from to:(WEPosition)to {
    NSMutableArray *copies = [self copiesFrom:from to:to];
    for (WEParagraph *p in copies)
        Merge(p, @"w:spacing", @{@"w:after" : [NSString stringWithFormat:@"%d", twips]});
    return copies.count ? [self change:copies at:from.block caret:to joining:NO] : nil;
}

- (WEChange *)setList:(int)numberingId level:(int)level from:(WEPosition)from to:(WEPosition)to {
    NSMutableArray *copies = [self copiesFrom:from to:to];
    for (WEParagraph *p in copies)
        [p setList:numberingId level:level];
    return copies.count ? [self change:copies at:from.block caret:to joining:NO] : nil;
}

- (WEChange *)setLink:(NSData *)link from:(WEPosition)from to:(WEPosition)to {
    NSMutableArray *copies = [self copiesFrom:from to:to];
    BOOL something = NO;
    for (NSUInteger i = 0; i < copies.count; i++) {
        WEParagraph *p = [copies objectAtIndex:i];
        NSRange part = PartOf(p, from.block + i, from, to);
        if (p.lock || !part.length)
            continue;
        something = YES;
        [p setLink:link range:part];
        [p setRunProperty:@"w:color"
                  element:link ? @"<w:color w:val=\"0563C1\"/>" : nil
                    range:part];
        [p setRunProperty:@"w:u" element:link ? @"<w:u w:val=\"single\"/>" : nil range:part];
    }
    return something ? [self change:copies at:from.block caret:to joining:NO] : nil;
}

- (WEChange *)replaceAtom:(NSData *)bytes at:(WEPosition)place {
    NSMutableArray *copies = [self copiesFrom:place to:place];
    if (!copies.count || ![[copies lastObject] replaceAtomAtIndex:place.offset with:bytes])
        return nil;
    return [self change:copies at:place.block caret:place joining:NO];
}

- (WEChange *)insertAtom:(NSData *)bytes at:(WEPosition)place {
    NSMutableArray *copies = [self copiesFrom:place to:place];
    if (!copies.count)
        return nil;
    WEParagraph *p = [copies lastObject];
    NSUInteger before = p.text.length;
    [p insertAtom:bytes atIndex:place.offset];
    WEPosition caret = WEAt(place.block, place.offset + p.text.length - before);
    return [self change:copies at:place.block caret:caret joining:NO];
}

@end
