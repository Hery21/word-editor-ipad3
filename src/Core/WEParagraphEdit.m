#import "WEParagraphEdit.h"

#import "WEBodyWriter.h"
#import "WEElement.h"
#import "WEProperties.h"

/// `index`, moved out of the middle of a surrogate pair and kept within the text.
static NSUInteger Whole(NSString *text, NSUInteger index) {
    if (index >= text.length)
        return text.length;
    unichar c = [text characterAtIndex:index];
    if (index && c >= 0xDC00 && c <= 0xDFFF) {
        unichar before = [text characterAtIndex:index - 1];
        if (before >= 0xD800 && before <= 0xDBFF)
            return index - 1;
    }
    return index;
}

/// `range` widened to whole characters and cut to the text.
static NSRange WholeRange(NSString *text, NSRange range) {
    NSUInteger from = Whole(text, range.location);
    NSUInteger end = range.length > text.length ? text.length : range.location + range.length;
    end = MIN(end, text.length);
    if (end < text.length && Whole(text, end) != end)
        end++;
    return NSMakeRange(from, end > from ? end - from : 0);
}

static NSString *Escaped(NSString *value) {
    NSMutableString *out = [NSMutableString stringWithString:value];
    const char *pairs[][2] = {{"&", "&amp;"}, {"<", "&lt;"}, {">", "&gt;"}, {"\"", "&quot;"}};
    for (int i = 0; i < 4; i++)
        [out replaceOccurrencesOfString:[NSString stringWithUTF8String:pairs[i][0]]
                             withString:[NSString stringWithUTF8String:pairs[i][1]]
                                options:0
                                  range:NSMakeRange(0, out.length)];
    return out;
}

@implementation WEParagraph (Editing)

/// The number of the run that starts at `index`, splitting one if `index` falls inside it.
- (NSUInteger)runStartingAt:(NSUInteger)index {
    NSUInteger at = 0;
    for (NSUInteger i = 0; i < self.runs.count; i++) {
        WERun *run = [self.runs objectAtIndex:i];
        if (index == at)
            return i;
        if (index < at + run.length) {
            WERun *rest = [run copy];
            rest.length = at + run.length - index;
            run.length = index - at;
            [self.runs insertObject:rest atIndex:i + 1];
            return i + 1;
        }
        at += run.length;
    }
    return self.runs.count;
}

- (WERun *)runAt:(NSUInteger)index {
    NSUInteger at = 0;
    for (WERun *run in self.runs) {
        at += run.length;
        if (index < at)
            return run;
    }
    return nil;
}

- (void)insertText:(NSString *)text atIndex:(NSUInteger)index {
    if (self.lock || !text.length)
        return;
    self.pristine = NO;
    index = Whole(self.text, index);
    NSMutableString *clean = [NSMutableString stringWithString:text];
    NSString *lineBreak = [NSString stringWithFormat:@"%C", (unichar)0x2028];
    const char *ends[] = {"\r\n", "\r", "\n"};
    for (int i = 0; i < 3; i++)
        [clean replaceOccurrencesOfString:[NSString stringWithUTF8String:ends[i]]
                               withString:lineBreak
                                  options:NSLiteralSearch
                                    range:NSMakeRange(0, clean.length)];
    WERun *before = index ? [self runAt:index - 1] : nil;
    WERun *after = [self runAt:index];
    WERun *run = [[WERun alloc] init];
    run.length = clean.length;
    run.properties = before ? before.properties : after.properties;
    if (before.link && [before.link isEqual:after.link])
        run.link = before.link;
    [self.runs insertObject:run atIndex:[self runStartingAt:index]];
    [self.text insertString:clean atIndex:index];
    for (WEObject *atom in self.atoms)
        if (atom.index >= index)
            atom.index += clean.length;
    for (WEObject *marker in self.markers)
        if (marker.index > index)
            marker.index += clean.length;
    [self coalesceRuns];
}

- (void)setLink:(NSData *)link range:(NSRange)range {
    if (self.lock)
        return;
    self.pristine = NO;
    range = WholeRange(self.text, range);
    if (!range.length)
        return;
    NSUInteger first = [self runStartingAt:range.location];
    NSUInteger last = [self runStartingAt:NSMaxRange(range)];
    for (NSUInteger i = first; i < last; i++)
        [(WERun *)[self.runs objectAtIndex:i] setLink:link];
    [self coalesceRuns];
}

- (BOOL)replaceAtomAtIndex:(NSUInteger)index with:(NSData *)bytes {
    if (self.lock)
        return NO;
    for (NSUInteger i = 0; i < self.atoms.count; i++) {
        WEObject *atom = [self.atoms objectAtIndex:i];
        if (atom.index != index)
            continue;
        self.pristine = NO;
        WEObject *changed = [atom copy];
        changed.bytes = bytes;
        [self.atoms replaceObjectAtIndex:i withObject:changed];
        return YES;
    }
    return NO;
}

- (void)insertAtom:(NSData *)bytes atIndex:(NSUInteger)index {
    if (self.lock)
        return;
    index = Whole(self.text, index);
    [self insertText:[NSString stringWithFormat:@"%C", (unichar)0xFFFC] atIndex:index];
    WEObject *atom = [[WEObject alloc] init];
    atom.index = index;
    atom.bytes = bytes;
    atom.inRun = YES;
    NSUInteger at = 0;
    while (at < self.atoms.count && [[self.atoms objectAtIndex:at] index] < index)
        at++;
    [self.atoms insertObject:atom atIndex:at];
}

- (void)deleteRange:(NSRange)range {
    if (self.lock)
        return;
    self.pristine = NO;
    range = WholeRange(self.text, range);
    if (!range.length)
        return;
    NSUInteger end = NSMaxRange(range);
    NSUInteger first = [self runStartingAt:range.location];
    NSUInteger last = [self runStartingAt:end];
    [self.runs removeObjectsInRange:NSMakeRange(first, last - first)];
    [self.text deleteCharactersInRange:range];
    for (NSUInteger i = self.atoms.count; i-- > 0;) {
        WEObject *atom = [self.atoms objectAtIndex:i];
        if (atom.index >= end)
            atom.index -= range.length;
        else if (atom.index >= range.location)
            [self.atoms removeObjectAtIndex:i];
    }
    for (WEObject *marker in self.markers) {
        if (marker.index >= end)
            marker.index -= range.length;
        else if (marker.index > range.location)
            marker.index = range.location;
    }
    [self coalesceRuns];
}

- (BOOL)endsSection {
    return WEPropertyElement(self.properties, @"w:sectPr") != nil;
}

- (WEParagraph *)splitAtIndex:(NSUInteger)index {
    if (self.lock)
        return nil;
    self.pristine = NO;
    index = Whole(self.text, index);
    WEParagraph *rest = [WEParagraph paragraphWithProperties:self.properties];
    rest.preservesSpace = self.preservesSpace;
    if ([self endsSection])
        self.properties = WEPropertySet(self.properties, @"w:pPr", @"w:sectPr", nil);

    NSUInteger run = [self runStartingAt:index];
    NSRange runs = NSMakeRange(run, self.runs.count - run);
    [rest.runs addObjectsFromArray:[self.runs subarrayWithRange:runs]];
    [self.runs removeObjectsInRange:runs];
    [rest.text setString:[self.text substringFromIndex:index]];
    [self.text deleteCharactersInRange:NSMakeRange(index, self.text.length - index)];
    for (NSUInteger i = 0; i < self.atoms.count;) {
        WEObject *atom = [self.atoms objectAtIndex:i];
        if (atom.index < index) {
            i++;
            continue;
        }
        atom.index -= index;
        [rest.atoms addObject:atom];
        [self.atoms removeObjectAtIndex:i];
    }
    // Markers at the cut stay with the first part.
    for (NSUInteger i = 0; i < self.markers.count;) {
        WEObject *marker = [self.markers objectAtIndex:i];
        if (marker.index <= index) {
            i++;
            continue;
        }
        marker.index -= index;
        [rest.markers addObject:marker];
        [self.markers removeObjectAtIndex:i];
    }
    return rest;
}

- (BOOL)appendParagraph:(WEParagraph *)next {
    if (self.lock || next.lock || [self endsSection] || [next endsSection])
        return NO;
    self.pristine = NO;
    NSUInteger offset = self.text.length;
    if (!offset && !self.markers.count)
        self.properties = next.properties;
    for (WERun *run in next.runs)
        [self.runs addObject:[run copy]];
    for (WEObject *atom in next.atoms) {
        WEObject *moved = [atom copy];
        moved.index += offset;
        [self.atoms addObject:moved];
    }
    for (WEObject *marker in next.markers) {
        WEObject *moved = [marker copy];
        moved.index += offset;
        [self.markers addObject:moved];
    }
    [self.text appendString:next.text];
    [self coalesceRuns];
    return YES;
}

- (void)setRunProperty:(NSString *)name element:(NSString *)element range:(NSRange)range {
    if (self.lock)
        return;
    self.pristine = NO;
    range = WholeRange(self.text, range);
    if (!range.length)
        return;
    NSUInteger first = [self runStartingAt:range.location];
    NSUInteger last = [self runStartingAt:NSMaxRange(range)];
    for (NSUInteger i = first; i < last; i++) {
        WERun *run = [self.runs objectAtIndex:i];
        run.properties = WEPropertySet(run.properties, @"w:rPr", name, element);
    }
    [self coalesceRuns];
}

- (void)setProperty:(NSString *)name element:(NSString *)element {
    if (self.lock)
        return;
    self.pristine = NO;
    self.properties = WEPropertySet(self.properties, @"w:pPr", name, element);
}

- (void)setStyle:(NSString *)styleId {
    [self setProperty:@"w:pStyle"
              element:styleId ? [NSString
                                    stringWithFormat:@"<w:pStyle w:val=\"%@\"/>", Escaped(styleId)]
                              : nil];
}

- (void)setList:(int)numberingId level:(int)level {
    NSString *numbering = nil;
    if (numberingId)
        numbering = [NSString stringWithFormat:@"<w:numPr><w:ilvl w:val=\"%d\"/>"
                                               @"<w:numId w:val=\"%d\"/></w:numPr>",
                                               MAX(0, MIN(level, 8)), MAX(numberingId, 0)];
    [self setProperty:@"w:numPr" element:numbering];
}

@end
