#import "WEEditSession.h"

#import "WEEditor.h"
#import "WEEditor+Comments.h"
#import "WEParts.h"
#import "WERecovery.h"
#import "WESaver.h"
#import "WETextMap.h"

static const NSTimeInterval kSaveAfter = 1; // seconds after typing stops
static const NSTimeInterval kSaveEvery = 5; // at most this often while typing
static const CGFloat kPictureWidth = 450;   // points: the text width of an A4 page
static const CGFloat kPicturePixels = 1600; // a photo is shrunk to this before it is stored

/// What we last copied, with its formatting, while the pasteboard still holds its words.
static NSArray<WEParagraph *> *sCopied;
static NSInteger sCopiedAt;

@implementation WEEditSession {
    __weak WETextView *_view;
    WEDocument *_document;
    WETextBuilder *_builder;
    WEDocumentStore *_store;
    NSString *_identifier;
    NSData *_data; // the file as opened: every save splices into these bytes
    WEEditor *_editor;
    WETextMap *_map;
    NSMutableString *_mirror; // the text on screen, as last seen
    NSMutableArray<NSString *> *_labels;
    BOOL _rendering;
    dispatch_queue_t _saving;
    NSUInteger _saved; // the editor's change count that is on disk
    NSArray *_onDisk;  // the paragraphs of the file as it is now, and its stamp
    NSString *_stamp;
    WEParts *_parts; // links, pictures and lists added since the file was opened
    NSMutableDictionary<NSString *, NSString *> *_pending; // formatting for what is typed next
    NSUInteger _pendingAt;
    BOOL _keptVersion;
NSTimeInterval _lastSave;
    NSMutableSet<NSString *> *_commentIds; // comments added or deleted here
NSUInteger _noteEdits, _savedNoteEdits; // note changes are not in the editor's count
WENoteKind _noteKind;                   // the note last shown
NSString *_noteId, *_noteText;
NSArray<WEParagraph *> *_noteParagraphs;
BOOL _noteEditable;
}

- (instancetype)initWithTextView:(WETextView *)textView
                        document:(WEDocument *)document
                         builder:(WETextBuilder *)builder
                            data:(NSData *)data
                           store:(WEDocumentStore *)store
                      identifier:(NSString *)identifier {
    self = [super init];
    if (self) {
        _view = textView;
        _document = document;
        _builder = builder;
        _data = data;
        _store = store;
        _identifier = [identifier copy];
        _editor = [[WEEditor alloc] initWithParagraphs:document.paragraphs];
        _onDisk = document.paragraphs;
        _stamp = WEFileStamp(data);
        _parts = [WEParts partsOfDocument:data];
        _pending = [NSMutableDictionary dictionary];
        _map = [[WETextMap alloc] init];
        _mirror = [NSMutableString string];
        _saving = dispatch_queue_create("we.save", DISPATCH_QUEUE_SERIAL);
        textView.text = @"";
        textView.delegate = self;
        textView.clipboard = self;
        textView.textStorage.delegate = self;
    }
    return self;
}

- (void)append:(WEBuiltText *)built {
    NSUInteger count = built.lengths.count;
    NSMutableData *numbers = [NSMutableData dataWithLength:count * 2 * sizeof(NSUInteger)];
    NSUInteger *lengths = (NSUInteger *)numbers.mutableBytes, *decorations = lengths + count;
    for (NSUInteger i = 0; i < count; i++) {
        lengths[i] = built.lengths[i].unsignedIntegerValue;
        decorations[i] = built.decorations[i].unsignedIntegerValue;
    }
    [_map replaceBlocks:NSMakeRange(_map.count, 0)
                lengths:lengths
            decorations:decorations
                  count:count];
    _rendering = YES;
    [_view.textStorage appendAttributedString:built.text];
    _rendering = NO;
    [_mirror appendString:built.text.string];
}

- (NSUInteger)blockAt:(NSUInteger)index {
    return [_map positionAt:index].block;
}

- (NSUInteger)startOfBlock:(NSUInteger)block {
    return [_map indexAt:WEAt(block, 0)];
}

- (NSArray<WEHeading *> *)headings {
    NSMutableArray *headings = [NSMutableArray array];
    NSArray<WEParagraph *> *paragraphs = _editor.paragraphs;
    for (NSUInteger i = 0; i < _map.count; i++) {
        WEParagraph *p = paragraphs[i];
        if (p.lock == WELockNotParagraph || !p.text.length)
            continue;
        NSInteger level =
            [_document.styles layoutForParagraph:p.properties listLevel:nil].outlineLevel;
        if (level < 0)
            continue;
        WEHeading *heading = [[WEHeading alloc] init];
        heading.title = p.text;
        heading.level = level;
        heading.block = i;
        [headings addObject:heading];
    }
    return headings;
}

#pragma mark - From paragraphs to screen

/// Draws one block again where it stands. `length` is what it covers on screen now.
- (void)render:(NSUInteger)first removing:(NSUInteger)removed adding:(NSUInteger)added {
    NSArray<WEParagraph *> *paragraphs = _editor.paragraphs;
    NSUInteger start = [_map rangeOfBlock:first].location, old = 0;
    for (NSUInteger i = first; i < first + removed; i++)
        old += [_map rangeOfBlock:i].length;
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] init];
    NSMutableData *numbers = [NSMutableData dataWithLength:added * 2 * sizeof(NSUInteger)];
    NSUInteger *lengths = (NSUInteger *)numbers.mutableBytes, *decorations = lengths + added;
    for (NSUInteger i = 0; i < added; i++) {
        NSAttributedString *one = [_builder textFor:paragraphs[first + i]
                                              label:_labels[first + i]
                                         decoration:decorations + i];
        lengths[i] = one.length;
        [text appendAttributedString:one];
    }
    [_map replaceBlocks:NSMakeRange(first, removed)
                lengths:lengths
            decorations:decorations
                  count:added];
    _rendering = YES;
    [_view.textStorage replaceCharactersInRange:NSMakeRange(start, old) withAttributedString:text];
    _rendering = NO;
    [_mirror replaceCharactersInRange:NSMakeRange(start, old) withString:text.string];
}

/// Shows what an edit did, and any list numbers that moved because of it.
- (void)show:(WEChange *)change {
    NSArray<NSString *> *before = _labels ?: [self labelsBefore:change];
    NSMutableArray *labels = [self labelsAfter:change from:before];
    _labels = labels;
    [self render:change.first removing:change.removed adding:change.inserted];
    for (NSUInteger i = 0; i < labels.count; i++) {
        if (i >= change.first && i < change.first + change.inserted)
            continue;
        NSUInteger was = i < change.first ? i : i - change.inserted + change.removed;
        if (was < before.count && ![before[was] isEqualToString:labels[i]])
            [self render:i removing:1 adding:1];
    }
    NSUInteger at = [_map indexAt:change.caret];
    _view.selectedRange = NSMakeRange(at, 0);
    [_view scrollRangeToVisible:_view.selectedRange];
}

/// The labels after an edit. Counting them all takes long enough to be felt at every Return, and is
/// only needed when a list item was there before or is there now.
- (NSMutableArray<NSString *> *)labelsAfter:(WEChange *)change from:(NSArray<NSString *> *)before {
    BOOL list = NO;
    for (NSUInteger i = change.first; i < change.first + change.removed; i++)
        list = list || before[i].length > 0;
    for (NSUInteger i = change.first; i < change.first + change.inserted; i++)
        list = list || [_builder isListParagraph:_editor.paragraphs[i]];
    if (list)
        return [[_builder labelsFor:_editor.paragraphs] mutableCopy];
    NSMutableArray *labels = [before mutableCopy];
    NSMutableArray *none = [NSMutableArray array];
    for (NSUInteger i = 0; i < change.inserted; i++)
        [none addObject:@""];
    [labels replaceObjectsInRange:NSMakeRange(change.first, change.removed)
             withObjectsFromArray:none];
    return labels;
}

/// The labels as they are on screen, before the first edit has made us keep them.
- (NSArray<NSString *> *)labelsBefore:(WEChange *)change {
    return [_builder labelsFor:_document.paragraphs];
}

#pragma mark - From screen to paragraphs

/// Puts what is not yet in the file where it survives the app being closed.
- (void)keepRecovery {
    if (self.holdSaving)
        return;
    NSString *path = [_store recoveryPathOfDocument:_identifier];
    NSData *recovery = WERecoveryData(_stamp, _onDisk, _editor.paragraphs, _parts.changed);
    if (recovery)
        [recovery writeToFile:path atomically:YES];
    else
        [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
}

- (void)changed {
    [self keepRecovery];
    [self.delegate sessionChanged];
    [self.delegate sessionUnsaved:YES];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(saveNow) object:nil];
    NSTimeInterval wait = MAX(kSaveAfter, _lastSave + kSaveEvery - CACurrentMediaTime());
    [self performSelector:@selector(saveNow) withObject:nil afterDelay:wait];
}

/// The whole edit done by us, for what the text view must not do by itself: new paragraphs,
/// joining them, and deletions that touch a list label.
- (BOOL)apply:(NSRange)range with:(NSString *)words typing:(BOOL)typing {
    WEPosition from = [_map positionAt:range.location];
    WEPosition to = range.length ? [_map positionAt:NSMaxRange(range)] : from;
    WEChange *change = nil;
    NSString *why = [_editor refusalFrom:from to:to];
    if (!why) {
        if (!words.length && range.length && [_map rangeIsDecoration:range])
            change = [_editor removeListFrom:from.block]; // backspace at the start of a list item
        else
            change = [_editor replaceFrom:from to:to with:words typing:typing];
    }
    if (!change) {
        if (why)
            [self.delegate sessionRefused:why];
        return NO;
    }
    [self show:change];
    [self changed];
    return YES;
}

- (BOOL)textView:(UITextView *)textView
    shouldChangeTextInRange:(NSRange)range
            replacementText:(NSString *)text {
    [self.delegate sessionWillEdit];
    WEPosition from = [_map positionAt:range.location];
    WEPosition to = range.length ? [_map positionAt:NSMaxRange(range)] : from;
    NSString *why = [_editor refusalFrom:from to:to];
    if (why) {
        [self.delegate sessionRefused:why];
        return NO;
    }
    NSRange block = [_map rangeOfBlock:from.block];
    NSUInteger own = [_map indexAt:WEAt(from.block, 0)];
    // Plain typing inside one paragraph is left to the text view, which keeps autocorrect and
    // input methods working; storage tells us what it did.
    BOOL inside =
        from.block == to.block && range.location >= own && NSMaxRange(range) < NSMaxRange(block);
    if (inside && [text rangeOfString:@"\n"].location == NSNotFound)
        return YES;
    [self apply:range with:text typing:YES];
    return NO;
}

- (void)textStorage:(NSTextStorage *)storage
    didProcessEditing:(NSTextStorageEditActions)actions
                range:(NSRange)edited
       changeInLength:(NSInteger)delta {
    if (_rendering || !(actions & NSTextStorageEditedCharacters))
        return;
    NSRange old = NSMakeRange(edited.location, edited.length - delta);
    NSString *was = [_mirror substringWithRange:old];
    NSString *now = [storage.string substringWithRange:edited];
    [_mirror replaceCharactersInRange:old withString:now];
    // The range can be wider than what changed: keep only the difference.
    NSUInteger head = 0, tail = 0;
    while (head < was.length && head < now.length &&
           [was characterAtIndex:head] == [now characterAtIndex:head])
        head++;
    while (tail < was.length - head && tail < now.length - head &&
           [was characterAtIndex:was.length - 1 - tail] ==
               [now characterAtIndex:now.length - 1 - tail])
        tail++;
    NSRange gone = NSMakeRange(old.location + head, was.length - head - tail);
    NSString *came = [now substringWithRange:NSMakeRange(head, now.length - head - tail)];
    if (!gone.length && !came.length)
        return;
    WEPosition from = [_map positionAt:gone.location];
    WEPosition to = gone.length ? [_map positionAt:NSMaxRange(gone)] : from;
    NSRange covered = [_map rangeOfBlock:from.block];
    NSUInteger decoration = [_map indexAt:WEAt(from.block, 0)] - covered.location;
    WEChange *change =
        from.block == to.block ? [_editor replaceFrom:from to:to with:came typing:YES] : nil;
    BOOL formatted = NO;
    if (change && came.length && _pending.count && change.inserted == 1) {
        formatted = [_editor setRunProperties:_pending
                                         from:from
                                           to:WEAt(from.block, from.offset + came.length)
                                      joining:YES] != nil;
        _pendingAt = gone.location + came.length;
    }
    // The block on screen grew or shrank with the edit.
    NSUInteger length = covered.length + came.length - gone.length;
    [_map replaceBlocks:NSMakeRange(from.block, 1) lengths:&length decorations:&decoration count:1];
    BOOL matches = NO;
    if (change && change.inserted == 1) {
        NSString *model = [_editor.paragraphs[from.block] text];
        NSUInteger start = covered.location + decoration;
        matches = start + model.length + 1 == covered.location + length &&
                  model.length == length - decoration - 1;
    }
    NSUInteger block = from.block;
    // Storage must not be changed from here: redraw afterwards if the screen needs it, such as
    // after typing at the start of a paragraph, which takes the look of the one above.
    BOOL redraw = !matches || from.offset == 0 || formatted;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (redraw && !self->_view.markedTextRange) {
            NSRange cursor = self->_view.selectedRange;
            if (!self->_labels)
                self->_labels = [[self->_builder labelsFor:self->_editor.paragraphs] mutableCopy];
            [self render:block removing:1 adding:1];
            self->_view.selectedRange =
                NSMakeRange(MIN(cursor.location, self->_view.textStorage.length), 0);
        }
        [self changed];
    });
}

- (BOOL)replace:(NSRange)range with:(NSString *)words {
    return [self apply:range with:words typing:NO];
}

- (BOOL)canUndo {
    return _editor.canUndo;
}

- (BOOL)canRedo {
    return _editor.canRedo;
}

- (void)step:(BOOL)back {
    [_view unmarkText]; // finish what an input method is composing
    if (!_labels)
        _labels = [[_builder labelsFor:_editor.paragraphs] mutableCopy];
    WEChange *change = back ? [_editor undo] : [_editor redo];
    if (!change)
        return;
    [_view.inputDelegate textWillChange:_view];
    [self show:change];
    [_view.inputDelegate textDidChange:_view];
    [self changed];
}

- (void)undo {
    [self step:YES];
}

- (void)redo {
    [self step:NO];
}

#pragma mark - Formatting

- (WEStyles *)styles {
    return _document.styles;
}

- (void)textViewDidChangeSelection:(UITextView *)textView {
    if (textView.selectedRange.length || textView.selectedRange.location != _pendingAt)
        [_pending removeAllObjects];
}

- (WEPosition)selectionStart {
    return [_map positionAt:_view.selectedRange.location];
}

- (WEPosition)selectionEnd {
    NSRange range = _view.selectedRange;
    return range.length ? [_map positionAt:NSMaxRange(range)] : [self selectionStart];
}

/// Does one formatting step on the selection, shows it, and selects the same text again.
- (void)format:(WEChange * (^)(WEPosition from, WEPosition to))step {
    [self.delegate sessionWillEdit];
    [_view unmarkText];
    WEPosition from = [self selectionStart], to = [self selectionEnd];
    NSString *why = [_editor refusalFrom:from to:from];
    if (why) {
        [self.delegate sessionRefused:why];
        return;
    }
    if (!_labels)
        _labels = [[_builder labelsFor:_editor.paragraphs] mutableCopy];
    WEChange *change = step(from, to);
    if (!change)
        return;
    CGPoint place = _view.contentOffset;
    [self show:change];
    // With nothing selected the cursor goes where the edit left it, such as after a new picture.
    BOOL selected = from.block != to.block || from.offset != to.offset;
    NSUInteger start = [_map indexAt:selected ? from : change.caret];
    NSUInteger end = selected ? [_map indexAt:to] : start;
    _view.selectedRange = NSMakeRange(start, end > start ? end - start : 0);
    [_view setContentOffset:place animated:NO];
    [self changed];
}

- (void)toggle:(WEToggle)toggle {
    if (_view.selectedRange.length) {
        [self format:^(WEPosition from, WEPosition to) {
            return [self->_editor toggle:toggle from:from to:to styles:self.styles];
        }];
        return;
    }
    // Nothing selected: the opposite of the character before goes to what is typed next.
    static NSString *const names[] = {@"w:b",      @"w:i",         @"w:u",
                                      @"w:strike", @"w:vertAlign", @"w:vertAlign"};
    static NSString *const on[] = {@"<w:b/>",
                                   @"<w:i/>",
                                   @"<w:u w:val=\"single\"/>",
                                   @"<w:strike/>",
                                   @"<w:vertAlign w:val=\"superscript\"/>",
                                   @"<w:vertAlign w:val=\"subscript\"/>"};
    WEPosition at = [self selectionStart];
    NSString *chosen = _pending[names[toggle]];
    BOOL now = chosen ? [chosen isEqualToString:on[toggle]]
                      : at.offset && [_editor isOn:toggle
                                              from:WEAt(at.block, at.offset - 1)
                                                to:at
                                            styles:self.styles];
    [self setRun:@{names[toggle] : now ? @"" : on[toggle]}];
}

- (void)setRun:(NSDictionary<NSString *, NSString *> *)properties {
    if (!_view.selectedRange.length) {
        _pendingAt = _view.selectedRange.location;
        [_pending addEntriesFromDictionary:properties];
        return;
    }
    [self format:^(WEPosition from, WEPosition to) {
        return [self->_editor setRunProperties:properties from:from to:to joining:NO];
    }];
}

- (void)clearFormatting {
    [_pending removeAllObjects];
    [self format:^(WEPosition from, WEPosition to) {
        return [self->_editor clearFormattingFrom:from to:to];
    }];
}

- (void)setStyle:(NSString *)styleId {
    [self format:^(WEPosition from, WEPosition to) {
        return [self->_editor setStyle:styleId from:from to:to];
    }];
}

- (void)setAlignment:(NSString *)alignment {
    [self format:^(WEPosition from, WEPosition to) {
        return [self->_editor setAlignment:alignment from:from to:to];
    }];
}

- (void)indentBy:(int)twips {
    [self format:^(WEPosition from, WEPosition to) {
        return [self->_editor indentBy:twips from:from to:to styles:self.styles];
    }];
}

- (void)setLineSpacing:(int)line {
    [self format:^(WEPosition from, WEPosition to) {
        return [self->_editor setLineSpacing:line from:from to:to];
    }];
}

- (void)setSpaceAfter:(int)twips {
    [self format:^(WEPosition from, WEPosition to) {
        return [self->_editor setSpaceAfter:twips from:from to:to];
    }];
}

- (void)listWithBullets:(BOOL)bullets restart:(BOOL)restart {
    int list = [_parts listWithBullets:bullets restart:restart];
    [_document useParts:_parts.changed];
    [self format:^(WEPosition from, WEPosition to) {
        return [self->_editor setList:list level:0 from:from to:to];
    }];
}

- (void)changeListLevel:(int)step {
    [self format:^WEChange *(WEPosition from, WEPosition to) {
        WEParagraphLook *look =
            [self.styles layoutForParagraph:[self->_editor.paragraphs[from.block] properties]
                                  listLevel:nil];
        if (look.numberingId <= 0)
            return nil;
        return [self->_editor setList:look.numberingId
                                level:look.numberingLevel + step
                                 from:from
                                   to:to];
    }];
}

- (void)leaveList {
    [self format:^(WEPosition from, WEPosition to) {
        return [self->_editor setList:-1 level:0 from:from to:to];
    }];
}

- (void)insertPageBreak {
    [self format:^(WEPosition from, WEPosition to) {
        NSData *br = [@"<w:br w:type=\"page\"/>" dataUsingEncoding:NSUTF8StringEncoding];
        return [self->_editor insertAtom:br at:from];
    }];
}

- (void)linkTo:(NSString *)address {
    NSData *link = address ? [_parts linkTo:address] : nil;
    [_document useParts:_parts.changed];
    if (!_view.selectedRange.length && address) {
        NSUInteger at = _view.selectedRange.location;
        if (![self apply:_view.selectedRange with:address typing:NO])
            return;
        _view.selectedRange = NSMakeRange(at, address.length);
    }
    [self format:^(WEPosition from, WEPosition to) {
        return [self->_editor setLink:link from:from to:to];
    }];
}

- (void)insertPicture:(UIImage *)picture {
    CGFloat pixels = MAX(picture.size.width, picture.size.height) * picture.scale;
    CGFloat shrink = MIN(1, kPicturePixels / MAX(1, pixels));
    CGSize size = CGSizeMake(floor(picture.size.width * picture.scale * shrink),
                             floor(picture.size.height * picture.scale * shrink));
    if (size.width < 1 || size.height < 1)
        return;
    UIGraphicsBeginImageContextWithOptions(size, YES, 1);
    [picture drawInRect:CGRectMake(0, 0, size.width, size.height)];
    NSData *jpeg = UIImageJPEGRepresentation(UIGraphicsGetImageFromCurrentImageContext(), 0.85);
    UIGraphicsEndImageContext();
    CGFloat width = MIN(kPictureWidth, size.width * 0.75); // pixels at 96 to the inch
    NSData *drawing = [_parts pictureWith:jpeg
                                extension:@"jpeg"
                                    width:width
                                   height:width * size.height / size.width];
    [_document useParts:_parts.changed];
    [self format:^(WEPosition from, WEPosition to) {
        return [self->_editor insertAtom:drawing at:from];
    }];
}

/// The atom that is selected on its own, or nil.
- (WEObject *)selectedAtom {
    if (_view.selectedRange.length != 1)
        return nil;
    WEPosition from = [self selectionStart];
    for (WEObject *atom in [_editor.paragraphs[from.block] atoms])
        if (atom.index == from.offset)
            return atom;
    return nil;
}

- (BOOL)selectionIsPicture {
    WEObject *atom = [self selectedAtom];
    return atom && [WEAtom atomWithData:atom.bytes].kind == WEAtomImage;
}

- (void)resizePicture:(double)scale {
    WEObject *atom = [self selectedAtom];
    if (!atom)
        return;
    NSData *resized = WEResizedDrawing(atom.bytes, scale);
    [self format:^(WEPosition from, WEPosition to) {
        return [self->_editor replaceAtom:resized at:from];
    }];
}

- (BOOL)selectionHasLink {
    WEPosition from = [self selectionStart];
    NSUInteger at = 0;
    for (WERun *run in [_editor.paragraphs[from.block] runs]) {
        at += run.length;
        if (from.offset < at)
            return run.link != nil;
    }
    return NO;
}

#pragma mark - Footnotes, endnotes, headers and footers

/// The bytes of the atom at a character of the screen, or nil.
- (NSData *)atomBytesAt:(NSUInteger)index {
    NSString *screen = _view.textStorage.string;
    if (index >= screen.length || [screen characterAtIndex:index] != 0xFFFC)
        return nil;
    WEPosition at = [_map positionAt:index];
    if (at.block >= _editor.paragraphs.count)
        return nil;
    for (WEObject *atom in [_editor.paragraphs[at.block] atoms])
        if (atom.index == at.offset)
            return atom.bytes;
    return nil;
}

- (BOOL)isNoteAt:(NSUInteger)index {
    NSData *atom = [self atomBytesAt:index];
    return atom && WENoteReference(atom, NULL, NULL);
}

- (WENotes *)notesOfKind:(WENoteKind)kind {
    NSString *name = [_document partOfType:WENotesPartType(kind)];
    return name ? [WENotes notesWithData:[_document dataOfPart:name] kind:kind] : nil;
}

- (BOOL)noteIsEditable {
    return _noteEditable;
}

/// The paragraphs' text, joined by "\n".
static NSString *Joined(NSArray<WEParagraph *> *paragraphs) {
    NSMutableArray *texts = [NSMutableArray arrayWithCapacity:paragraphs.count];
    for (WEParagraph *p in paragraphs)
        [texts addObject:p.text];
    return [texts componentsJoinedByString:@"\n"];
}

/// Paragraphs of a note, header or footer as text to show. `*plain` says whether an edit of that
/// text can be worked out: no locked blocks or list labels, and one character for each character.
- (NSAttributedString *)textOfParagraphs:(NSArray<WEParagraph *> *)paragraphs plain:(BOOL *)plain {
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] init];
    BOOL simple = YES;
    for (WEParagraph *p in paragraphs) {
        NSUInteger decoration = 0;
        [text appendAttributedString:[_builder textFor:p label:@"" decoration:&decoration]];
        simple = simple && !p.lock && !decoration;
    }
    if ([text.string hasSuffix:@"\n"]) // each paragraph ends with one; the last does not count
        [text deleteCharactersInRange:NSMakeRange(text.length - 1, 1)];
    if (plain)
        *plain = simple && [text.string isEqualToString:Joined(paragraphs)];
    return text;
}

/// A character of that joined text as a paragraph and offset.
static WEPosition StoryPosition(NSArray<WEParagraph *> *paragraphs, NSUInteger index) {
    NSUInteger block = 0;
    while (block + 1 < paragraphs.count && index > paragraphs[block].text.length) {
        index -= paragraphs[block].text.length + 1;
        block++;
    }
    return WEAt(block, MIN(index, paragraphs[block].text.length));
}

/// The paragraphs after their joined text `was` became `text`, edited with the same editor as the
/// body, so untouched runs, atoms and markers stay. nil, and why, when it cannot be done.
static NSArray<WEParagraph *> *Edited(NSArray<WEParagraph *> *paragraphs, NSString *was,
                                      NSString *text, NSString **why) {
    NSUInteger head = 0, tail = 0;
    while (head < was.length && head < text.length &&
           [was characterAtIndex:head] == [text characterAtIndex:head])
        head++;
    while (tail < was.length - head && tail < text.length - head &&
           [was characterAtIndex:was.length - 1 - tail] ==
               [text characterAtIndex:text.length - 1 - tail])
        tail++;
    NSRange gone = NSMakeRange(head, was.length - head - tail);
    NSString *came = [text substringWithRange:NSMakeRange(head, text.length - head - tail)];
    NSString *atom = [NSString stringWithFormat:@"%C", (unichar)0xFFFC];
    if ([[was substringWithRange:gone] rangeOfString:atom].location != NSNotFound ||
        [came rangeOfString:atom].location != NSNotFound) {
        *why = @"Numbers, fields and pictures cannot be removed or added here.";
        return nil;
    }
    WEEditor *editor = [[WEEditor alloc] initWithParagraphs:paragraphs];
    WEPosition from = StoryPosition(paragraphs, gone.location);
    WEPosition to = StoryPosition(paragraphs, NSMaxRange(gone));
    *why = [editor refusalFrom:from to:to];
    if (*why)
        return nil;
    if (![editor replaceFrom:from to:to with:came typing:NO]) {
        *why = @"The change could not be made.";
        return nil;
    }
    return [editor.paragraphs copy];
}

/// A changed part goes where a save and the recovery find it, and the document reads it again.
- (void)changePart:(NSString *)part to:(NSData *)data {
    [_parts setData:data ofPart:part];
    [_document useParts:_parts.changed];
    _noteEdits++;
    [self changed];
}

- (NSAttributedString *)noteAt:(NSUInteger)index title:(NSString **)title {
    NSData *atom = [self atomBytesAt:index];
    WENoteKind kind = WENoteFootnote;
    NSString *identifier = nil;
    if (!atom || !WENoteReference(atom, &kind, &identifier))
        return nil;
    WENote *note = [[self notesOfKind:kind] noteWithIdentifier:identifier];
    if (!note)
        return nil;
    BOOL plain = NO;
    NSAttributedString *text = [self textOfParagraphs:note.paragraphs plain:&plain];
    _noteEditable = plain && [note isNormal];
    _noteKind = kind;
    _noteId = identifier;
    _noteText = note.text;
    _noteParagraphs = note.paragraphs;
    if (title)
        *title = kind == WENoteEndnote ? @"Endnote" : @"Footnote";
    return text;
}

- (NSString *)changeNoteTo:(NSString *)text {
    if (!_noteId || !_noteEditable)
        return @"This note cannot be changed here.";
    if ([text isEqualToString:_noteText])
        return nil;
    NSString *why = nil;
    NSArray *paragraphs = Edited(_noteParagraphs, _noteText, text, &why);
    if (!paragraphs)
        return why;
    NSString *part = [_document partOfType:WENotesPartType(_noteKind)];
    NSData *data = [[self notesOfKind:_noteKind] dataWithNote:_noteId paragraphs:paragraphs];
    if (!part || !data)
        return @"The note could not be changed.";
    _noteParagraphs = paragraphs;
    _noteText = [text copy];
    [self changePart:part to:data];
    return nil;
}

- (void)insertNote:(WENoteKind)kind {
    WEPosition at = [self selectionStart];
    NSString *why = [_editor refusalFrom:at to:at];
    if (why) {
        [self.delegate sessionRefused:why];
        return;
    }
    NSString *part = [_document partOfType:WENotesPartType(kind)];
    if (!part && [_parts addNotesPart:kind]) {
        [_document useParts:_parts.changed];
        part = [_document partOfType:WENotesPartType(kind)];
    }
    NSString *identifier = nil;
    NSData *data = part ? [[self notesOfKind:kind] dataWithNewNote:&identifier] : nil;
    if (!data) {
        [self.delegate sessionRefused:@"The note could not be added."];
        return;
    }
    [_parts setData:data ofPart:part];
    [_document useParts:_parts.changed];
    NSData *reference = WENoteReferenceAtom(kind, identifier);
    [self format:^(WEPosition from, WEPosition to) {
        return [self->_editor insertAtom:reference at:from];
    }];
}

- (NSArray<WEHeaderFooterReference *> *)headersAndFooters {
    return WEHeaderFooterReferences(_editor.paragraphs);
}

- (WEHeaderFooter *)partOfReference:(WEHeaderFooterReference *)reference name:(NSString **)name {
    NSString *part = [_document partOfRelationship:reference.relationship];
    if (name)
        *name = part;
    return part ? [WEHeaderFooter headerFooterWithData:[_document dataOfPart:part]] : nil;
}

- (NSAttributedString *)textOfHeaderFooter:(WEHeaderFooterReference *)reference
                                     plain:(BOOL *)plain {
    WEHeaderFooter *part = [self partOfReference:reference name:NULL];
    if (!part) {
        if (plain)
            *plain = NO;
        return nil;
    }
    return [self textOfParagraphs:part.paragraphs plain:plain];
}

- (NSString *)changeHeaderFooter:(WEHeaderFooterReference *)reference to:(NSString *)text {
    NSString *name = nil;
    WEHeaderFooter *part = [self partOfReference:reference name:&name];
    BOOL plain = NO;
    if (part)
        [self textOfParagraphs:part.paragraphs plain:&plain];
    if (!part || !plain)
        return @"This cannot be changed here.";
    if ([text isEqualToString:[part text]])
        return nil;
    NSString *why = nil;
    NSArray *paragraphs = Edited(part.paragraphs, [part text], text, &why);
    if (!paragraphs)
        return why;
    NSData *data = [part dataWithParagraphs:paragraphs];
    if (!data)
        return @"This could not be changed.";
    [self changePart:name to:data];
    return nil;
}

#pragma mark - Comments (D26, D29)

- (WEComments *)commentsPartNamed:(NSString **)name {
    NSString *part = [_document partOfType:@"comments"];
    if (name)
        *name = part;
    return part ? [WEComments commentsWithData:[_document dataOfPart:part]] : nil;
}

- (NSArray<WEComment *> *)comments {
    NSArray *all = [self commentsPartNamed:NULL].comments;
    if (!_commentIds.count)
        return all ?: @[];
    // Comments added or deleted here count only while the text still marks them.
    NSSet *marked = WECommentIdsIn(_editor.paragraphs);
    NSMutableArray *shown = [NSMutableArray array];
    for (WEComment *comment in all)
        if (![_commentIds containsObject:comment.identifier] ||
            [marked containsObject:comment.identifier])
            [shown addObject:comment];
    return shown;
}

- (NSUInteger)blockOfComment:(NSString *)identifier {
    NSNumber *block = [WECommentStarts(_editor.paragraphs) objectForKey:identifier];
    return block ? block.unsignedIntegerValue : NSNotFound;
}

/// What a save writes: the changed parts, without the comments that were added or deleted here and
/// that the text no longer marks, so that Undo and Redo never leave a mark without its comment.
- (NSDictionary *)partsToSave {
    NSMutableDictionary *parts = [_parts.changed mutableCopy];
    NSString *name = nil;
    WEComments *comments = _commentIds.count ? [self commentsPartNamed:&name] : nil;
    if (!comments)
        return parts;
    NSMutableSet *gone = [_commentIds mutableCopy];
    [gone minusSet:WECommentIdsIn(_editor.paragraphs)];
    if (gone.count)
        [parts setObject:[comments dataWithoutComments:gone] forKey:[_parts entryNameOfPart:name]];
    return parts;
}

- (NSString *)addComment:(NSString *)text
                  author:(NSString *)author
                initials:(NSString *)initials
              replyingTo:(NSString *)identifier {
    WEPosition from = [self selectionStart], to = [self selectionEnd];
    if (identifier && ![_editor placeOfComment:identifier from:&from to:&to])
        return @"The text of that comment cannot be found.";
    NSString *why = [_editor refusalFrom:from to:to];
    if (why)
        return why;
    NSString *name = nil;
    WEComments *comments = [self commentsPartNamed:&name];
    if (!name && [_parts addCommentsPart]) {
        [_document useParts:_parts.changed];
        comments = [self commentsPartNamed:&name];
    }
    NSString *made = nil;
    NSData *data = [comments dataWithNewComment:text
                                         author:author
                                       initials:initials
                                           date:[NSDate date]
                                     identifier:&made];
    if (!data)
        return @"The comment could not be added.";
    [self.delegate sessionWillEdit];
    [_view unmarkText];
    if (!_labels)
        _labels = [[_builder labelsFor:_editor.paragraphs] mutableCopy];
    WEChange *change = [_editor markComment:made from:from to:to];
    if (!change)
        return @"The comment could not be added.";
    [_parts setData:data ofPart:name];
    [_document useParts:_parts.changed];
    if (!_commentIds)
        _commentIds = [NSMutableSet set];
    [_commentIds addObject:made];
    [self show:change];
    [self changed];
    return nil;
}

- (NSAttributedString *)textOfComment:(NSString *)identifier plain:(BOOL *)plain {
    WEComment *comment = [[self commentsPartNamed:NULL] commentWithIdentifier:identifier];
    if (!comment) {
        if (plain)
            *plain = NO;
        return nil;
    }
    return [self textOfParagraphs:comment.paragraphs plain:plain];
}

- (NSString *)changeComment:(NSString *)identifier to:(NSString *)text {
    NSString *name = nil;
    WEComments *comments = [self commentsPartNamed:&name];
    WEComment *comment = [comments commentWithIdentifier:identifier];
    BOOL plain = NO;
    if (comment)
        [self textOfParagraphs:comment.paragraphs plain:&plain];
    if (!comment || !plain)
        return @"This comment cannot be changed here.";
    if ([text isEqualToString:[comment text]])
        return nil;
    NSString *why = nil;
    NSArray *paragraphs = Edited(comment.paragraphs, [comment text], text, &why);
    if (!paragraphs)
        return why;
    NSData *data = [comments dataWithComment:identifier paragraphs:paragraphs];
    if (!data)
        return @"This comment could not be changed.";
    [self changePart:name to:data];
    return nil;
}

- (NSString *)removeComment:(NSString *)identifier {
    [self.delegate sessionWillEdit];
    [_view unmarkText];
    if (!_labels)
        _labels = [[_builder labelsFor:_editor.paragraphs] mutableCopy];
    WEChange *change = [_editor unmarkComment:identifier caret:[self selectionStart]];
    if (!change)
        return @"This comment's place in the text cannot be changed here.";
    if (!_commentIds)
        _commentIds = [NSMutableSet set];
    [_commentIds addObject:identifier];
    [self show:change];
    [self changed];
    return nil;
}

#pragma mark - Copy and paste

- (void)copySelection {
    NSRange range = _view.selectedRange;
    if (!range.length)
        return;
    WEPosition from = [_map positionAt:range.location];
    WEPosition to = [_map positionAt:NSMaxRange(range)];
    UIPasteboard *board = [UIPasteboard generalPasteboard];
    board.string = [_editor textFrom:from to:to];
    sCopied = [_editor fragmentFrom:from to:to];
    sCopiedAt = board.changeCount;
}

- (void)cutSelection {
    [self.delegate sessionWillEdit];
    [self copySelection];
    [self apply:_view.selectedRange with:@"" typing:NO];
}

- (void)pasteOverSelection {
    UIPasteboard *board = [UIPasteboard generalPasteboard];
    NSString *words = board.string;
    if (!words.length)
        return;
    [self.delegate sessionWillEdit];
    NSRange range = _view.selectedRange;
    if (!sCopied.count || board.changeCount != sCopiedAt) { // from another app: the words only
        [self apply:range with:words typing:NO];
        return;
    }
    WEPosition from = [_map positionAt:range.location];
    WEPosition to = range.length ? [_map positionAt:NSMaxRange(range)] : from;
    NSString *why = [_editor refusalFrom:from to:to];
    if (why) {
        [self.delegate sessionRefused:why];
        return;
    }
    if (!_labels)
        _labels = [[_builder labelsFor:_editor.paragraphs] mutableCopy];
    WEChange *change = [_editor replaceFrom:from to:to withFragment:sCopied];
    if (change) {
        [self show:change];
        [self changed];
    }
}

- (void)saveBeforeLeaving {
    [self saveNow];
    // The queue is serial: once an empty block has run on it, the save before it is done.
    dispatch_sync(_saving, ^{
                  });
}

#pragma mark - For the self test

- (NSString *)mismatch {
    NSString *screen = _view.textStorage.string;
    if (![screen isEqualToString:_mirror])
        return @"the mirror differs from the screen";
    if (_map.length != screen.length)
        return [NSString stringWithFormat:@"the map says %lu characters, the screen has %lu",
                                          (unsigned long)_map.length, (unsigned long)screen.length];
    if (_map.count != _editor.paragraphs.count)
        return @"the map and the paragraphs differ in number";
    for (NSUInteger i = 0; i < _map.count; i++) {
        WEParagraph *p = _editor.paragraphs[i];
        if (p.lock == WELockNotParagraph)
            continue;
        NSUInteger start = [_map indexAt:WEAt(i, 0)];
        NSRange covered = [_map rangeOfBlock:i];
        if (start + p.text.length + 1 != NSMaxRange(covered))
            return [NSString stringWithFormat:@"block %lu has the wrong length", (unsigned long)i];
        NSString *shown = [screen substringWithRange:NSMakeRange(start, p.text.length)];
        if ([shown caseInsensitiveCompare:p.text] != NSOrderedSame)
            return [NSString stringWithFormat:@"block %lu shows other words", (unsigned long)i];
    }
    return nil;
}

- (NSUInteger)editableBlockFrom:(NSUInteger)block length:(NSUInteger)length list:(BOOL)list {
    for (NSUInteger i = block; i < _editor.paragraphs.count; i++) {
        WEParagraph *p = _editor.paragraphs[i];
        BOOL inList = [_map indexAt:WEAt(i, 0)] > [_map rangeOfBlock:i].location;
        if (!p.lock && p.text.length >= length && ![p endsSection] && inList == list)
            return i;
    }
    return NSNotFound;
}

- (NSString *)saveCopyTo:(NSString *)path {
    NSError *error = nil;
    if (WESaveParagraphsAndParts(_data, _editor.paragraphs, [self partsToSave], path, nil,
                                 [NSDate date], &error))
        return nil;
    return error.localizedDescription ?: @"unknown";
}

#pragma mark - Saving

- (void)saveNow {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(saveNow) object:nil];
NSUInteger changes = _editor.changes;
NSUInteger edits = _noteEdits;
    if ((changes == _saved && edits == _savedNoteEdits) || self.holdSaving)
        return;
    _lastSave = CACurrentMediaTime();
    NSArray *paragraphs = [_editor.paragraphs copy]; // never changed in place, so safe to share
    NSDictionary *parts = [self partsToSave];
    NSData *data = _data;
    NSString *path = [_store pathOfDocument:_identifier];
    NSString *versions = _keptVersion ? nil : [_store versionsFolderOfDocument:_identifier];
    _keptVersion = YES;
    __block UIBackgroundTaskIdentifier task =
        [[UIApplication sharedApplication] beginBackgroundTaskWithExpirationHandler:^{
            [[UIApplication sharedApplication] endBackgroundTask:task];
        }];
    dispatch_async(_saving, ^{
        NSError *error = nil;
        CFTimeInterval began = CACurrentMediaTime();
        BOOL saved = WESaveParagraphsAndParts(data, paragraphs, parts, path, versions,
                                              [NSDate date], &error);
        // For the PC: how long a save takes, and whether it worked.
        [[NSString stringWithFormat:@"%@ in %.2f s\n", saved ? @"saved" : @"NOT saved",
                                    CACurrentMediaTime() - began]
            writeToFile:@"/var/mobile/Media/WordEditor/save.txt"
             atomically:YES
               encoding:NSUTF8StringEncoding
                  error:NULL];
        NSString *stamp = saved ? WEFileStamp([NSData dataWithContentsOfFile:path]) : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (saved) {
self->_saved = changes;
self->_savedNoteEdits = edits;
                self->_onDisk = paragraphs;
                self->_stamp = stamp;
                [self keepRecovery];
                [self->_store touchDocument:self->_identifier];
                if (self->_editor.changes == changes && self->_noteEdits == edits)
                    [self.delegate sessionUnsaved:NO];
            } else {
                self->_keptVersion = versions ? NO : self->_keptVersion;
                [self.delegate
                    sessionRefused:[NSString stringWithFormat:@"Not saved: %@",
                                                              error.localizedDescription]];
            }
            [[UIApplication sharedApplication] endBackgroundTask:task];
        });
    });
}

@end
