#import "WEEditor.h"

@implementation WEChange
@synthesize first = _first, removed = _removed, inserted = _inserted, caret = _caret;
@end

/// One undo step: `before` went where `count` blocks now are, from `at`.
@interface WEStep : NSObject {
  @public
    NSArray *before;
    NSUInteger at, count;
    WEPosition caretBefore, caretAfter;
    BOOL typing;
    BOOL wordEnded; // a space was the last thing typed
}
@end
@implementation WEStep
@end

@implementation WEEditor

@synthesize paragraphs = _paragraphs, changes = _changes;

- (instancetype)initWithParagraphs:(NSArray<WEParagraph *> *)paragraphs {
    self = [super init];
    if (self) {
        _paragraphs = [[NSMutableArray alloc] initWithArray:paragraphs];
        _undo = [[NSMutableArray alloc] init];
        _redo = [[NSMutableArray alloc] init];
    }
    return self;
}

- (BOOL)canUndo {
    return _undo.count > 0;
}

- (BOOL)canRedo {
    return _redo.count > 0;
}

- (NSString *)refusalFrom:(WEPosition)from to:(WEPosition)to {
    if (from.block >= _paragraphs.count || to.block >= _paragraphs.count || to.block < from.block)
        return @"That is outside the document.";
    for (NSUInteger i = from.block; i <= to.block; i++) {
        WEParagraph *p = [_paragraphs objectAtIndex:i];
        if (p.lock == WELockNotParagraph)
            return @"Tables and similar blocks cannot be edited yet.";
        if (p.lock == WELockTrackedChanges)
            return @"This paragraph has tracked changes, so it cannot be edited.";
        if (p.lock == WELockField)
            return @"This is made by Word, such as a table of contents, and cannot be edited.";
        if (p.lock)
            return @"This paragraph holds something that cannot be edited yet.";
        if (from.block != to.block && [p endsSection])
            return @"A section ends here. Its page settings would be lost, so these paragraphs "
                   @"cannot be joined.";
    }
    return nil;
}

/// Puts `replacement` where the blocks from `at` were, remembers how to go back, and says what
/// happened.
- (WEChange *)put:(NSArray *)replacement
               at:(NSUInteger)at
            count:(NSUInteger)count
           before:(WEPosition)before
            after:(WEPosition)after
           typing:(BOOL)typing {
    NSRange range = NSMakeRange(at, count);
    WEStep *last = [_undo lastObject];
    BOOL joins = typing && last && last->typing && count == 1 && replacement.count == 1 &&
                 last->count == 1 && last->at == at;
    if (joins) {
        last->caretAfter = after;
    } else {
        WEStep *step = [[WEStep alloc] init];
        step->before = [_paragraphs subarrayWithRange:range];
        step->at = at;
        step->count = replacement.count;
        step->caretBefore = before;
        step->caretAfter = after;
        step->typing = typing;
        [_undo addObject:step];
    }
    [_paragraphs replaceObjectsInRange:range withObjectsFromArray:replacement];
    [_redo removeAllObjects];
    _changes++;
    WEChange *change = [[WEChange alloc] init];
    change.first = at;
    change.removed = count;
    change.inserted = replacement.count;
    change.caret = after;
    return change;
}

/// For formatting (WEFormat.m): puts changed copies where the blocks from `at` were. `joining`
/// keeps the step before as the way back.
- (WEChange *)change:(NSArray *)replacement
                  at:(NSUInteger)at
               caret:(WEPosition)caret
             joining:(BOOL)joining {
    WEStep *last = [_undo lastObject];
    if (joining && last && replacement.count == 1 && last->count == 1 && last->at == at) {
        [_paragraphs replaceObjectAtIndex:at withObject:[replacement lastObject]];
        _changes++;
        WEChange *change = [[WEChange alloc] init];
        change.first = at;
        change.removed = change.inserted = 1;
        change.caret = caret;
        return change;
    }
    WEChange *change = [self put:replacement
                              at:at
                           count:replacement.count
                          before:caret
                           after:caret
                          typing:NO];
    return change;
}

/// One paragraph holding what is left when the text between the two places is gone. Markers of the
/// paragraphs in between move to the join, so that pairs stay complete.
- (WEParagraph *)without:(WEPosition)from to:(WEPosition)to {
    WEParagraph *first = [[_paragraphs objectAtIndex:from.block] copy];
    if (from.block == to.block) {
        [first deleteRange:NSMakeRange(from.offset, to.offset - from.offset)];
        return first;
    }
    [first deleteRange:NSMakeRange(from.offset, first.text.length - from.offset)];
    for (NSUInteger i = from.block + 1; i < to.block; i++)
        for (WEObject *marker in [[_paragraphs objectAtIndex:i] markers]) {
            WEObject *moved = [marker copy];
            moved.index = first.text.length;
            [first.markers addObject:moved];
        }
    WEParagraph *last = [[_paragraphs objectAtIndex:to.block] copy];
    [last deleteRange:NSMakeRange(0, to.offset)];
    [first appendParagraph:last];
    return first;
}

/// Offsets past the end of their text are brought back to it.
- (WEPosition)within:(WEPosition)p {
    if (p.block < _paragraphs.count)
        p.offset = MIN(p.offset, [[_paragraphs objectAtIndex:p.block] text].length);
    return p;
}

- (WEChange *)replaceFrom:(WEPosition)from
                       to:(WEPosition)to
                     with:(NSString *)text
                   typing:(BOOL)typing {
    from = [self within:from];
    to = [self within:to];
    if ([self refusalFrom:from to:to] || (from.block == to.block && to.offset < from.offset))
        return nil;
    NSMutableString *clean = [NSMutableString stringWithString:text];
    [clean replaceOccurrencesOfString:@"\r\n"
                           withString:@"\n"
                              options:NSLiteralSearch
                                range:NSMakeRange(0, clean.length)];
    NSArray *lines = [clean componentsSeparatedByString:@"\n"];
    // Words and backspaces join the step before them; a space ends the word.
    BOOL plain = typing && lines.count == 1 && from.block == to.block;
    BOOL oneTyped = plain && from.offset == to.offset && text.length;
    BOOL oneDeleted = plain && !text.length && to.offset - from.offset <= 2;
    BOOL space = [text hasPrefix:@" "];
    WEStep *last = [_undo lastObject];
    WEPosition caretBefore = to;
    BOOL follows = last && last->typing && last->caretAfter.block == to.block &&
                   last->caretAfter.offset == to.offset;
    BOOL grouped = follows && (oneDeleted || (oneTyped && !(last->wordEnded && !space)));

    WEParagraph *current = [self without:from to:to];
    NSMutableArray *result = [NSMutableArray arrayWithObject:current];
    NSUInteger at = from.offset;
    for (NSUInteger i = 0; i < lines.count; i++) {
        NSString *line = [lines objectAtIndex:i];
        NSUInteger before = current.text.length;
        [current insertText:line atIndex:at];
        at += current.text.length - before;
        if (i + 1 == lines.count)
            break;
        current = [current splitAtIndex:at];
        [result addObject:current];
        at = 0;
    }
    WEChange *change = [self put:result
                              at:from.block
                           count:to.block - from.block + 1
                          before:caretBefore
                           after:WEAt(from.block + result.count - 1, at)
                          typing:grouped];
    // A step that did not join one may still be joined by the next keystroke.
    if (oneTyped || oneDeleted) {
        ((WEStep *)[_undo lastObject])->typing = YES;
        ((WEStep *)[_undo lastObject])->wordEnded = oneTyped && space;
    }
    return change;
}

- (WEChange *)removeListFrom:(NSUInteger)block {
    if ([self refusalFrom:WEAt(block, 0) to:WEAt(block, 0)])
        return nil;
    WEParagraph *p = [[_paragraphs objectAtIndex:block] copy];
    [p setList:0 level:0];
    return [self put:[NSArray arrayWithObject:p]
                  at:block
               count:1
              before:WEAt(block, 0)
               after:WEAt(block, 0)
              typing:NO];
}

- (NSArray<WEParagraph *> *)fragmentFrom:(WEPosition)from to:(WEPosition)to {
    NSMutableArray *fragment = [NSMutableArray array];
    from = [self within:from];
    to = [self within:to];
    for (NSUInteger i = from.block; i <= to.block && i < _paragraphs.count; i++) {
        WEParagraph *p = [[_paragraphs objectAtIndex:i] copy];
        if (p.lock)
            continue;
        if (i == to.block)
            [p deleteRange:NSMakeRange(to.offset, p.text.length - to.offset)];
        if (i == from.block)
            [p deleteRange:NSMakeRange(0, from.offset)];
        // What belongs to the place it was copied from stays there.
        [p.markers removeAllObjects];
        [p setProperty:@"w:sectPr" element:nil];
        [fragment addObject:p];
    }
    return fragment;
}

- (NSString *)textFrom:(WEPosition)from to:(WEPosition)to {
    NSString *atom = [NSString stringWithFormat:@"%C", (unichar)0xFFFC];
    NSMutableArray *lines = [NSMutableArray array];
    from = [self within:from];
    to = [self within:to];
    for (NSUInteger i = from.block; i <= to.block && i < _paragraphs.count; i++) {
        NSString *text = [[_paragraphs objectAtIndex:i] text];
        NSUInteger start = i == from.block ? from.offset : 0;
        NSUInteger end = i == to.block ? to.offset : text.length;
        NSString *part =
            [text substringWithRange:NSMakeRange(start, end > start ? end - start : 0)];
        [lines addObject:[part stringByReplacingOccurrencesOfString:atom withString:@""]];
    }
    return [lines componentsJoinedByString:@"\n"];
}

- (WEChange *)replaceFrom:(WEPosition)from
                       to:(WEPosition)to
             withFragment:(NSArray<WEParagraph *> *)fragment {
    from = [self within:from];
    to = [self within:to];
    if (!fragment.count || [self refusalFrom:from to:to])
        return nil;
    WEParagraph *first = [self without:from to:to];
    WEParagraph *rest = [first splitAtIndex:from.offset];
    NSMutableArray *result = [NSMutableArray arrayWithObject:first];
    // The first pasted paragraph joins the text before the cursor, the others follow as they are.
    for (NSUInteger i = 0; i < fragment.count; i++) {
        WEParagraph *piece = [[fragment objectAtIndex:i] copy];
        piece.block = -1;
        piece.original = nil;
        piece.attributes = nil;
        if (i == 0)
            [first appendParagraph:piece];
        else
            [result addObject:piece];
    }
    WEParagraph *end = [result lastObject];
    WEPosition caret = WEAt(from.block + result.count - 1, end.text.length);
    if ([rest endsSection]) {
        // The section break stays at the end of what follows.
        [rest setProperty:@"w:sectPr" element:nil];
        WEParagraph *original = [_paragraphs objectAtIndex:to.block];
        [end appendParagraph:rest];
        end.properties = original.properties;
    } else {
        [end appendParagraph:rest];
    }
    return [self put:result
                  at:from.block
               count:to.block - from.block + 1
              before:to
               after:caret
              typing:NO];
}

/// Swaps a step's blocks back in, and turns the step around.
- (WEChange *)apply:(NSMutableArray *)from to:(NSMutableArray *)other {
    WEStep *step = [from lastObject];
    if (!step)
        return nil;
    NSRange range = NSMakeRange(step->at, step->count);
    WEStep *back = [[WEStep alloc] init];
    back->before = [_paragraphs subarrayWithRange:range];
    back->at = step->at;
    back->count = step->before.count;
    back->caretBefore = step->caretAfter;
    back->caretAfter = step->caretBefore;
    back->typing = NO;
    WEChange *change = [[WEChange alloc] init];
    change.first = step->at;
    change.removed = step->count;
    change.inserted = step->before.count;
    change.caret = step->caretBefore;
    [_paragraphs replaceObjectsInRange:range withObjectsFromArray:step->before];
    [from removeLastObject];
    [other addObject:back];
    _changes++;
    return change;
}

- (WEChange *)undo {
    return [self apply:_undo to:_redo];
}

- (WEChange *)redo {
    return [self apply:_redo to:_undo];
}

@end
