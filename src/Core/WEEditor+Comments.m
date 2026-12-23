#import "WEEditor+Comments.h"
#import "WEComments.h"
#import "WEParagraphEdit.h"

// The editor's own way to swap in changed copies with an Undo step, as WEFormat.m uses it.
@interface WEEditor (WEChangeSteps)
- (WEChange *)change:(NSArray *)replacement
                  at:(NSUInteger)at
               caret:(WEPosition)caret
             joining:(BOOL)joining;
@end

static WEObject *Marker(NSString *name, NSString *identifier, NSUInteger index) {
    WEObject *marker = [[WEObject alloc] init];
    marker.index = index;
    marker.bytes = [[NSString stringWithFormat:@"<w:%@ w:id=\"%@\"/>", name, identifier]
        dataUsingEncoding:NSUTF8StringEncoding];
    marker.inRun = NO;
    return marker;
}

/// Puts a marker among the others at its place: before those already there, or after them.
static void AddMarker(WEParagraph *p, WEObject *marker, BOOL before) {
    NSUInteger at = 0;
    while (at < p.markers.count) {
        NSUInteger index = [[p.markers objectAtIndex:at] index];
        if (before ? index >= marker.index : index > marker.index)
            break;
        at++;
    }
    [p.markers insertObject:marker atIndex:at];
}

@implementation WEEditor (WEComments)

- (WEChange *)markComment:(NSString *)identifier from:(WEPosition)from to:(WEPosition)to {
    if ([self refusalFrom:from to:to])
        return nil;
    NSArray *paragraphs = self.paragraphs;
    WEParagraph *last = [[paragraphs objectAtIndex:to.block] copy];
    if (from.offset > [[paragraphs objectAtIndex:from.block] text].length ||
        to.offset > last.text.length)
        return nil;
    // The reference goes right after the text, inside a run as Word writes it.
    [last insertAtom:WECommentReferenceAtom(identifier) atIndex:to.offset];
    for (WEObject *atom in last.atoms)
        if (atom.index == to.offset)
            atom.inRun = YES;
    AddMarker(last, Marker(@"commentRangeEnd", identifier, to.offset), NO);
    WEParagraph *first =
        from.block == to.block ? last : [[paragraphs objectAtIndex:from.block] copy];
    AddMarker(first, Marker(@"commentRangeStart", identifier, from.offset), YES);
    NSMutableArray *replacement = [NSMutableArray array];
    for (NSUInteger i = from.block; i <= to.block; i++)
        [replacement addObject:i == from.block ? first
                               : i == to.block ? last
                                               : [paragraphs objectAtIndex:i]];
    return [self change:replacement
                     at:from.block
                  caret:WEAt(to.block, to.offset + 1)
                joining:NO];
}

- (BOOL)placeOfComment:(NSString *)identifier from:(WEPosition *)from to:(WEPosition *)to {
    NSData *start = [@"commentRangeStart" dataUsingEncoding:NSUTF8StringEncoding];
    BOOL started = NO, ended = NO;
    NSArray *paragraphs = self.paragraphs;
    for (NSUInteger i = 0; i < paragraphs.count; i++) {
        WEParagraph *p = [paragraphs objectAtIndex:i];
        if (p.lock)
            continue;
        for (WEObject *marker in p.markers) {
            if (![WECommentIdOf(marker.bytes) isEqualToString:identifier])
                continue;
            NSData *bytes = marker.bytes;
            BOOL isStart = [bytes rangeOfData:start options:0 range:NSMakeRange(0, bytes.length)]
                               .location != NSNotFound;
            if (isStart && !started) {
                *from = WEAt(i, marker.index);
                started = YES;
            } else if (!isStart && !ended) {
                *to = WEAt(i, marker.index);
                ended = YES;
            }
        }
    }
    return started && ended;
}

- (WEChange *)unmarkComment:(NSString *)identifier caret:(WEPosition)caret {
    NSArray *paragraphs = self.paragraphs;
    NSMutableDictionary *changed = [NSMutableDictionary dictionary];
    NSUInteger first = NSNotFound, last = 0;
    for (NSUInteger i = 0; i < paragraphs.count; i++) {
        WEParagraph *p = [paragraphs objectAtIndex:i];
        if (p.lock) // a locked paragraph is written as it was, comment marks and all
            continue;
        WEParagraph *copy = nil;
        for (NSUInteger k = p.markers.count; k > 0; k--)
            if ([WECommentIdOf([[p.markers objectAtIndex:k - 1] bytes]) isEqualToString:identifier]) {
                if (!copy)
                    copy = [p copy];
                [copy.markers removeObjectAtIndex:k - 1];
            }
        for (NSUInteger k = p.atoms.count; k > 0; k--) {
            WEObject *atom = [p.atoms objectAtIndex:k - 1];
            if ([WECommentIdOf(atom.bytes) isEqualToString:identifier]) {
                if (!copy)
                    copy = [p copy];
                [copy deleteRange:NSMakeRange(atom.index, 1)];
            }
        }
        if (!copy)
            continue;
        [changed setObject:copy forKey:[NSNumber numberWithUnsignedInteger:i]];
        first = MIN(first, i);
        last = i;
    }
    if (first == NSNotFound)
        return nil;
    NSMutableArray *replacement = [NSMutableArray array];
    for (NSUInteger i = first; i <= last; i++) {
        WEParagraph *copy = [changed objectForKey:[NSNumber numberWithUnsignedInteger:i]];
        [replacement addObject:copy ? copy : [paragraphs objectAtIndex:i]];
    }
    return [self change:replacement at:first caret:caret joining:NO];
}

@end
