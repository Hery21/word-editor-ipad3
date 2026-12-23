#import "WEReaderViewController.h"
#import "WEType.h"
#import "WETheme.h"
#import "WENoteViewController.h"
#import "WEHeadersViewController.h"
#import "WECommentsViewController.h"

#import "WEEditSession.h"
#import "WEFindBar.h"
#import "WEFormatting.h"
#import "WERecovery.h"
#import "WEScrollMeter.h"
#import "WESelfTest.h"
#import "WEVersionsViewController.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kMargin = 48;
static const CGFloat kFindBarHeight = 44;
/// Characters laid out in one slice: short enough not to be felt.
static const NSUInteger kLayoutSlice = 1500;

@interface WEHeadingsViewController : UITableViewController
@property (nonatomic, copy) NSArray<WEHeading *> *headings;
@property (nonatomic, copy) void (^chosen)(WEHeading *);
@end

@implementation WEHeadingsViewController

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return self.headings.count;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell =
        [table dequeueReusableCellWithIdentifier:@"heading"]
            ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                      reuseIdentifier:@"heading"];
    WEHeading *heading = self.headings[path.row];
    cell.textLabel.font = WEListFont();
    cell.textLabel.textColor = [WETheme textColor];
    cell.textLabel.text = heading.title;
    cell.indentationLevel = heading.level;
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    self.chosen(self.headings[path.row]);
}

@end

@interface WEReaderViewController () <WEFindBarDelegate, WEEditSessionDelegate,
                                       UIGestureRecognizerDelegate>
@end

@implementation WEReaderViewController {
    WEDocumentStore *_store;
    WEStoredDocument *_document;
    WETextView *_textView;
    WEEditSession *_session;
    WEFormatting *_formatting;
    BOOL _loaded; // every block is on screen
    NSUInteger _blockCount;
    NSString *_readOnly;
    NSAttributedString *_under; // what the highlight covers, to put back
    dispatch_queue_t _building;
    WEFindBar *_findBar;
    NSMutableArray<NSValue *> *_matches;
    NSUInteger _match;
    NSString *_words;
    NSRange _found; // the highlighted match
    WEScrollMeter *_meter;
    NSUInteger _laid; // characters laid out from the start
    BOOL _laying;
    CGFloat _keyboard; // points of this screen it covers
    CFTimeInterval _layStarted;
double _worstSlice;
UITapGestureRecognizer *_noteTap; // on a footnote or endnote mark
}

- (instancetype)initWithStore:(WEDocumentStore *)store document:(WEStoredDocument *)document {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _store = store;
        _document = document;
        self.title = document.title;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [WETheme pageColor];
    self.navigationController.navigationBar.translucent = NO;

    _textView = [[WETextView alloc] initWithFrame:self.view.bounds];
    _textView.editable = NO;
_textView.backgroundColor = [WETheme pageColor];
_textView.textColor = [WETheme textColor];
_textView.keyboardAppearance = [WETheme keyboard];
_textView.indicatorStyle =
    [WETheme isDark] ? UIScrollViewIndicatorStyleWhite : UIScrollViewIndicatorStyleDefault;
_textView.textContainerInset = UIEdgeInsetsMake(24, kMargin, 24, kMargin);
    _textView.layoutManager.allowsNonContiguousLayout = YES; // D18
    _textView.text = @"Opening...";
[self.view addSubview:_textView];
_noteTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(noteTapped:)];
_noteTap.delegate = self;
[_textView addGestureRecognizer:_noteTap];
[self preferNoteTap];

    [self buttons];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(leaving)
                                                 name:UIApplicationWillResignActiveNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(leaving)
                                                 name:UIApplicationDidEnterBackgroundNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(keyboardMoved:)
                                                 name:UIKeyboardWillChangeFrameNotification
                                               object:nil];
    [self open];
}

/// Blocks built before anything is shown: a few screens, and as far as the place last read.
static const NSUInteger kFirstBlocks = 80;

- (void)open {
    CFTimeInterval began = CACurrentMediaTime();
    NSString *path = [_store pathOfDocument:_document.identifier];
    // Pictures and tables are sized for the width now; rotating keeps them.
    CGFloat width =
        self.view.bounds.size.width - 2 * kMargin - 2 * _textView.textContainer.lineFragmentPadding;
    NSUInteger first = MAX(kFirstBlocks, (NSUInteger)MAX(0, _document.position) + 40);
    _building = dispatch_queue_create("we.build", DISPATCH_QUEUE_SERIAL);
    dispatch_set_target_queue(_building,
                              dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0));
    dispatch_async(_building, ^{
        // Typing that did not reach the file last time goes into it first.
        WERecover(path, [self->_store recoveryPathOfDocument:self->_document.identifier],
                  [self->_store versionsFolderOfDocument:self->_document.identifier]);
        NSString *why = nil;
        NSData *data = [NSData dataWithContentsOfFile:path];
        WEDocument *document = data ? [WEDocument documentWithData:data message:&why] : nil;
        if (!document) {
            dispatch_async(dispatch_get_main_queue(), ^{
                self->_textView.text = why ?: @"The document could not be read.";
            });
            return;
        }
        CFTimeInterval read = CACurrentMediaTime();
        WETextBuilder *builder = [[WETextBuilder alloc] initWithDocument:document width:width];
        WEBuiltText *start = [builder buildNext:first];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self showStart:start of:document builder:builder data:data];
            [CATransaction flush];
            CFTimeInterval shown = CACurrentMediaTime();
            dispatch_async(self->_building, ^{
                WEBuiltText *rest = [builder buildNext:NSUIntegerMax];
                dispatch_async(dispatch_get_main_queue(), ^{
                    CFTimeInterval ready = CACurrentMediaTime();
                    [self append:rest];
                    [CATransaction flush];
                    [self report:[NSString
                                     stringWithFormat:
                                         @"opened %lu blocks, %lu characters: first text %.2f s "
                                         @"(read %.2f), all %.2f s, adding the rest froze %.2f\n",
                                         (unsigned long)document.paragraphs.count,
                                         (unsigned long)self->_textView.textStorage.length,
                                         shown - began, read - began, CACurrentMediaTime() - began,
                                         CACurrentMediaTime() - ready]];
                });
            });
        });
    });
}

- (void)showStart:(WEBuiltText *)start
               of:(WEDocument *)document
          builder:(WETextBuilder *)builder
             data:(NSData *)data {
    _session = [[WEEditSession alloc] initWithTextView:_textView
                                              document:document
                                               builder:builder
                                                  data:data
                                                 store:_store
                                            identifier:_document.identifier];
    _session.delegate = self;
    _blockCount = document.paragraphs.count;
    [_session append:start];
    _laid = 0;
    _readOnly = document.readOnlyMessage;
    self.navigationItem.prompt = _readOnly;
    [self goToBlock:_document.position];
}

- (void)append:(WEBuiltText *)rest {
    [_session append:rest];
    _loaded = YES;
    [self buttons];
    if (_words.length)
        [self findAll];
    [self layOutAhead];
}

#pragma mark - Buttons

- (UIBarButtonItem *)button:(NSString *)title action:(SEL)action {
    return [[UIBarButtonItem alloc] initWithTitle:title
                                            style:UIBarButtonItemStylePlain
                                           target:self
                                           action:action];
}

/// Right to left: the first is at the edge.
- (void)buttons {
    UIBarButtonItem *find =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSearch
                                                      target:self
                                                      action:@selector(find)];
    UIBarButtonItem *headings = [self button:@"Headings" action:@selector(showHeadings:)];
    if (_textView.editable) {
        UIBarButtonItem *undo = [self button:@"Undo" action:@selector(undo)];
        UIBarButtonItem *redo = [self button:@"Redo" action:@selector(redo)];
        undo.enabled = _session.canUndo;
        redo.enabled = _session.canRedo;
        self.navigationItem.rightBarButtonItems =
            @[ [self button:@"Done" action:@selector(done)], redo, undo, find, headings ];
        return;
    }
    UIBarButtonItem *edit = [self button:@"Edit" action:@selector(edit)];
    UIBarButtonItem *share =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAction
                                                      target:self
                                                      action:@selector(more:)];
    edit.enabled = _loaded && !_readOnly;
    share.enabled = _loaded;
    UIBarButtonItem *comments = [self button:@"Comments" action:@selector(showComments:)];
    comments.enabled = _loaded;
    self.navigationItem.rightBarButtonItems = @[ edit, share, find, headings, comments ];
}

/// Editing starts where the reader is. The keyboard comes when a place is tapped: bringing it up
/// here would mean choosing a cursor position, and the screen follows the cursor.
- (void)edit {
    CGPoint place = _textView.contentOffset;
    if (!_formatting)
        _formatting = [[WEFormatting alloc] initWithSession:_session
                                                  presenter:self
                                                      width:self.view.bounds.size.width];
    _textView.inputAccessoryView = _formatting.bar;
_textView.editable = YES;
[self preferNoteTap];
    [_findBar setReplacing:YES];
    [self placeText];
    [self buttons];
    [self keepPlace:place];
    // For the PC: whether the screen stayed where it was.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       [[NSString stringWithFormat:@"edit: was at %.0f, now at %.0f\n", place.y,
                                                   self->_textView.contentOffset.y]
                           writeToFile:@"/var/mobile/Media/WordEditor/edit.txt"
                            atomically:YES
                              encoding:NSUTF8StringEncoding
                                 error:NULL];
                   });
}

/// Part of the self test: the keyboard comes up as if the middle of the screen had been tapped,
/// and what that did to the place is noted.
- (void)tryATap {
    CGFloat before = _textView.contentOffset.y;
    [_textView aimAt:CGPointMake(200, before + 200)];
    [_textView becomeFirstResponder];
    dispatch_after(
        dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(),
        ^{
            CGRect cursor =
                [self->_textView caretRectForPosition:self->_textView.selectedTextRange.end];
            [[NSString stringWithFormat:@"tap: was at %.0f, now at %.0f, cursor at %.0f\n", before,
                                        self->_textView.contentOffset.y, CGRectGetMinY(cursor)]
                writeToFile:@"/var/mobile/Media/WordEditor/tap.txt"
                 atomically:YES
                   encoding:NSUTF8StringEncoding
                      error:NULL];
        });
}

/// Puts the text back where it was, now and again after UITextView has had its say.
- (void)keepPlace:(CGPoint)place {
    [_textView setContentOffset:place animated:NO];
    __weak UITextView *view = _textView;
    dispatch_async(dispatch_get_main_queue(), ^{
        [view setContentOffset:place animated:NO];
    });
}

/// Scrolls only if the cursor is out of sight, such as under the keyboard that just came up.
- (void)showCursor {
    UITextRange *selected = _textView.selectedTextRange;
    if (!selected)
        return;
    CGRect cursor = [_textView caretRectForPosition:selected.end];
    CGFloat top = _textView.contentOffset.y, height = _textView.bounds.size.height;
    if (CGRectIsNull(cursor) || CGRectIsInfinite(cursor) ||
        (CGRectGetMinY(cursor) >= top && CGRectGetMaxY(cursor) <= top + height))
        return;
    [_textView setContentOffset:CGPointMake(0, MAX(0, CGRectGetMinY(cursor) - height / 2))
                       animated:NO];
}

- (void)done {
    [_textView resignFirstResponder];
    _textView.editable = NO;
    _textView.inputAccessoryView = nil;
    [_findBar setReplacing:NO];
    [self placeText];
    [self buttons];
    [_session saveNow];
}

- (void)undo {
    [self show:NSMakeRange(0, 0)];
    [_session undo];
}

- (void)redo {
    [self show:NSMakeRange(0, 0)];
    [_session redo];
}

- (void)sessionChanged {
    NSArray *buttons = self.navigationItem.rightBarButtonItems;
    if (_textView.editable && buttons.count == 5) {
        [buttons[2] setEnabled:_session.canUndo];
        [buttons[1] setEnabled:_session.canRedo];
    }
}

// Shortcuts for a hardware keyboard.
- (NSArray<UIKeyCommand *> *)keyCommands {
    NSArray *keys = @[
        @[ @"b", @(UIKeyModifierCommand), @"bold" ], @[ @"i", @(UIKeyModifierCommand), @"italic" ],
        @[ @"u", @(UIKeyModifierCommand), @"underline" ],
        @[ @"z", @(UIKeyModifierCommand), @"undo" ],
        @[ @"z", @(UIKeyModifierCommand | UIKeyModifierShift), @"redo" ],
        @[ @"f", @(UIKeyModifierCommand), @"find" ]
    ];
    NSMutableArray *commands = [NSMutableArray array];
    for (NSArray *key in keys)
        [commands addObject:[UIKeyCommand keyCommandWithInput:key[0]
                                                modifierFlags:[key[1] integerValue]
                                                       action:NSSelectorFromString(key[2])]];
    return commands;
}

- (void)bold {
    if (_textView.editable)
        [_session toggle:WEToggleBold];
}

- (void)italic {
    if (_textView.editable)
        [_session toggle:WEToggleItalic];
}

- (void)underline {
    if (_textView.editable)
        [_session toggle:WEToggleUnderline];
}

- (void)sessionUnsaved:(BOOL)unsaved {
    self.navigationItem.title =
        unsaved ? [@"\u2022 " stringByAppendingString:_document.title] : _document.title;
}

- (void)sessionWillEdit {
    [self show:NSMakeRange(0, 0)];
}

- (void)sessionRefused:(NSString *)why {
    if (self.presentedViewController)
        return;
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:nil
                                            message:why
                                     preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK"
                                              style:UIAlertActionStyleDefault
                                            handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

/// Older versions, and ways to get the file out.
- (void)more:(UIBarButtonItem *)button {
    UIAlertController *sheet =
        [UIAlertController alertControllerWithTitle:nil
                                            message:nil
                                     preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"Older versions"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
                                                [weakSelf showVersions];
                                            }]];
[sheet addAction:[UIAlertAction actionWithTitle:@"Headers and footers"
                                          style:UIAlertActionStyleDefault
                                        handler:^(UIAlertAction *action) {
                                            [weakSelf showHeadersFrom:button];
                                        }]];
[sheet addAction:[UIAlertAction actionWithTitle:@"Send to PC"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
                                                [weakSelf sendToPC];
                                            }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Share..."
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
                                                [weakSelf share:button];
                                            }]];
    sheet.popoverPresentationController.barButtonItem = button;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)showVersions {
    [self.navigationController
        pushViewController:[[WEVersionsViewController alloc] initWithStore:_store
                                                                  document:_document.identifier]
                  animated:YES];
}

/// A copy of the file under the document's title, in `folder`.
- (NSString *)copyInto:(NSString *)folder {
    NSFileManager *files = [NSFileManager defaultManager];
    NSString *name = [[_document.title stringByReplacingOccurrencesOfString:@"/" withString:@"-"]
        stringByAppendingPathExtension:@"docx"];
    NSString *copy = [folder stringByAppendingPathComponent:name];
    [files createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    [files removeItemAtPath:copy error:NULL];
    BOOL copied = [files copyItemAtPath:[_store pathOfDocument:_document.identifier]
                                 toPath:copy
                                  error:NULL];
    return copied ? copy : nil;
}

- (void)sendToPC {
    BOOL sent = [self copyInto:@"/var/mobile/Media/WordEditor/Outbox"] != nil;
    [self sessionRefused:sent ? @"Ready. On the PC, run ./pull-docs.sh"
                              : @"Could not copy the file."];
}

- (void)share:(UIBarButtonItem *)button {
    NSString *copy = [self copyInto:NSTemporaryDirectory()];
    if (!copy)
        return;
    UIActivityViewController *share =
        [[UIActivityViewController alloc] initWithActivityItems:@[ [NSURL fileURLWithPath:copy] ]
                                          applicationActivities:nil];
    share.popoverPresentationController.barButtonItem = button;
    [self presentViewController:share animated:YES completion:nil];
}

- (void)findBarReplaceWith:(NSString *)words all:(BOOL)all {
    if (!_textView.editable || !_matches.count)
        return;
    NSArray<NSValue *> *targets = all ? [_matches copy] : @[ _matches[_match] ];
    [self show:NSMakeRange(0, 0)];
    // From the end, so that the earlier places stay where they are.
    // shortcut: each replacement is its own undo step; group them if Replace All is used much
    for (NSValue *target in targets.reverseObjectEnumerator)
        if (![_session replace:target.rangeValue with:words])
            break;
    [self findBarSearchFor:_words];
}

- (void)layOutAhead {
    if (_laying)
        return;
    _laying = YES;
    _layStarted = CACurrentMediaTime();
    _worstSlice = 0;
    [self layOutSlice];
}

/// Lays out the rest of the text a slice at a time, so scrolling only has to draw and every place
/// has its true position. Waits while a finger or a scroll is moving the text.
- (void)layOutSlice {
    NSUInteger length = _textView.textStorage.length;
    if (_laid >= length || !_textView.window) {
        _laying = NO;
        if (_laid >= length && _loaded) {
            _meter.note = @"All laid out.";
            [_meter log:[NSString stringWithFormat:@"laid out %lu characters in %.1f s, longest "
                                                   @"slice %.0f ms",
                                                   (unsigned long)length,
                                                   CACurrentMediaTime() - _layStarted,
                                                   _worstSlice * 1000]];
            if (![_meter runBenchmarkIfAsked] && !_readOnly && [_session runSelfTestIfAsked]) {
                [self goToBlock:(NSInteger)_blockCount / 2]; // so that Edit has a place to keep
                [self edit];
                [self tryATap];
            }
        }
        return;
    }
    if (!_textView.dragging && !_textView.decelerating) {
        NSUInteger count = MIN(kLayoutSlice, length - _laid);
        CFTimeInterval began = CACurrentMediaTime();
        [_textView.layoutManager ensureLayoutForCharacterRange:NSMakeRange(_laid, count)];
        _worstSlice = MAX(_worstSlice, CACurrentMediaTime() - began);
        _laid += count;
        _meter.note =
            [NSString stringWithFormat:@"Laid out %lu%%.", (unsigned long)(100 * _laid / length)];
    }
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.03 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       [weakSelf layOutSlice];
                   });
}

/// The opening time, where the PC can fetch it.
- (void)report:(NSString *)line {
    NSLog(@"WE %@", line);
    [line writeToFile:@"/var/mobile/Media/WordEditor/open.txt"
           atomically:YES
             encoding:NSUTF8StringEncoding
                error:NULL];
}

/// Puts `location` near the top of what can be seen, or `down` of the way down it.
- (void)goToLocation:(NSUInteger)location down:(CGFloat)down {
    NSUInteger length = _textView.textStorage.length;
    if (location >= length)
        return;
    // Everything before must be laid out, or the position is only a guess.
    NSLayoutManager *layout = _textView.layoutManager;
    [layout ensureLayoutForCharacterRange:NSMakeRange(0, location + 1)];
    _laid = MAX(_laid, location + 1);
    NSRange glyphs = [layout glyphRangeForCharacterRange:NSMakeRange(location, 1)
                                    actualCharacterRange:NULL];
    CGRect line = [layout boundingRectForGlyphRange:glyphs inTextContainer:_textView.textContainer];
    CGFloat visible = _textView.bounds.size.height;
    CGFloat y = CGRectGetMinY(line) + _textView.textContainerInset.top;
    [_textView layoutIfNeeded];
    // UITextView is late to learn its new height, and would pull the offset back.
    if (_textView.contentSize.height < y + visible)
        _textView.contentSize = CGSizeMake(_textView.contentSize.width, y + visible);
    CGPoint offset = CGPointMake(0, MAX(0, y - visible * down - 8));
    [_textView setContentOffset:offset animated:NO];
    // UITextView sometimes scrolls on its own after a change to its text: have the last word.
    __weak UITextView *view = _textView;
    dispatch_async(dispatch_get_main_queue(), ^{
        [view setContentOffset:offset animated:NO];
    });
}

- (void)goToBlock:(NSInteger)block {
    if (block > 0)
        [self goToLocation:[_session startOfBlock:block] down:0];
}

/// The block at the top of the screen, kept for next time.
- (void)remember {
    [_session saveNow];
    if (!_session)
        return;
    CGPoint top =
        CGPointMake(0, MAX(0, _textView.contentOffset.y - _textView.textContainerInset.top + 1));
    NSUInteger character = [_textView.layoutManager characterIndexForPoint:top
                                                           inTextContainer:_textView.textContainer
                                  fractionOfDistanceBetweenInsertionPoints:NULL];
    _document.position = [_session blockAt:character];
    [_store setPosition:_document.position ofDocument:_document.identifier];
}

/// The app is being left, and may be closed before anything else gets to run.
- (void)leaving {
    [self remember];
    [_session saveBeforeLeaving];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    _meter = [[WEScrollMeter alloc] initWithTextView:_textView];
    [self layOutAhead];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self remember];
    [_meter stop];
    _meter = nil;
}

- (void)showHeadings:(UIBarButtonItem *)button {
    WEHeadingsViewController *list = [[WEHeadingsViewController alloc] init];
    list.headings = [_session headings];
    list.tableView.rowHeight = UITableViewAutomaticDimension;
    list.tableView.estimatedRowHeight = 44;
    __weak typeof(self) weakSelf = self;
    list.chosen = ^(WEHeading *heading) {
        // Jump once the list is gone: the text view ignores some of what it is told before.
        [weakSelf dismissViewControllerAnimated:YES
                                     completion:^{
                                         [weakSelf goToBlock:heading.block];
                                     }];
    };
    list.modalPresentationStyle = UIModalPresentationPopover;
    list.popoverPresentationController.barButtonItem = button;
    [self presentViewController:list animated:YES completion:nil];
}

/// The comments, to read and go to (D26); adding and changing them is from the formatting bar.
- (void)showComments:(UIBarButtonItem *)button {
    if (!_session)
        return;
    __weak typeof(self) weakSelf = self;
    [self presentViewController:[WECommentsViewController popUpWithSession:_session
                                                                  editable:NO
                                                                      from:button
                                                                      jump:^(NSUInteger block) {
                                                                          [weakSelf goToBlock:block];
                                                                      }]
                       animated:YES
                     completion:nil];
}

/// Headers and footers to read (D25); editing them is from the formatting bar.
- (void)showHeadersFrom:(UIBarButtonItem *)button {
    if (_session)
        [self presentViewController:[WEHeadersViewController popUpWithSession:_session
                                                                     editable:NO
                                                                         from:button]
                           animated:YES
                         completion:nil];
}

#pragma mark - Footnotes and endnotes

/// The text view's own taps wait for ours, which gives up at once unless a note mark was tapped.
- (void)preferNoteTap {
    for (UIGestureRecognizer *other in _textView.gestureRecognizers)
        if (other != _noteTap)
            [other requireGestureRecognizerToFail:_noteTap];
}

/// The character of a note mark under `point` (in the text view), or NSNotFound.
- (NSUInteger)noteIndexAt:(CGPoint)point rect:(CGRect *)rect {
    if (!_session || !_textView.textStorage.length)
        return NSNotFound;
    UIEdgeInsets inset = _textView.textContainerInset;
    CGPoint inText = CGPointMake(point.x - inset.left, point.y - inset.top);
    NSLayoutManager *layout = _textView.layoutManager;
    NSUInteger glyph = [layout glyphIndexForPoint:inText inTextContainer:_textView.textContainer];
    CGRect box = [layout boundingRectForGlyphRange:NSMakeRange(glyph, 1)
                                   inTextContainer:_textView.textContainer];
    if (!CGRectContainsPoint(CGRectInset(box, -6, -6), inText))
        return NSNotFound;
    NSUInteger index = [layout characterIndexForGlyphAtIndex:glyph];
    if (![_session isNoteAt:index])
        return NSNotFound;
    if (rect)
        *rect = CGRectOffset(box, inset.left, inset.top);
    return index;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
    if (recognizer != _noteTap)
        return YES;
    return [self noteIndexAt:[recognizer locationInView:_textView] rect:NULL] != NSNotFound;
}

- (void)noteTapped:(UITapGestureRecognizer *)tap {
    CGRect mark = CGRectZero;
    NSUInteger index = [self noteIndexAt:[tap locationInView:_textView] rect:&mark];
    NSString *title = nil;
    NSAttributedString *text = index == NSNotFound ? nil : [_session noteAt:index title:&title];
    if (!text)
        return;
    BOOL editable = _textView.editable && _session.noteIsEditable;
    WENoteViewController *note =
        [[WENoteViewController alloc] initWithText:text title:title editable:editable];
    __weak typeof(self) weakSelf = self;
    note.finished = ^(NSString *changed) {
        typeof(self) me = weakSelf;
        if (!me)
            return;
        NSString *why = changed ? [me->_session changeNoteTo:changed] : nil;
        [me dismissViewControllerAnimated:YES
                               completion:^{
                                   if (why)
                                       [me sessionRefused:why];
                               }];
    };
    UINavigationController *panel = [[UINavigationController alloc] initWithRootViewController:note];
    panel.modalPresentationStyle = UIModalPresentationPopover;
    panel.modalInPopover = editable; // a tap outside must not lose what was typed
    panel.popoverPresentationController.sourceView = _textView;
    panel.popoverPresentationController.sourceRect = mark;
    [self presentViewController:panel animated:YES completion:nil];
}

#pragma mark - Find

- (void)find {
    if (_findBar) {
        [_findBar start];
        return;
    }
    CGRect bounds = self.view.bounds;
    _findBar =
        [[WEFindBar alloc] initWithFrame:CGRectMake(0, 0, bounds.size.width, kFindBarHeight)];
    _findBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _findBar.delegate = self;
    [_findBar setReplacing:_textView.editable];
    [self.view addSubview:_findBar];
    [self placeText];
    [_findBar start];
}

- (void)findBarClosed {
    [self show:NSMakeRange(0, 0)];
    _words = nil;
    _matches = nil;
    [_findBar removeFromSuperview];
    _findBar = nil;
    [self placeText];
}

- (void)findAll {
    _matches = [NSMutableArray array];
    NSString *all = _textView.textStorage.string;
    NSRange from = NSMakeRange(0, all.length);
    while (_words.length && from.length) {
        NSRange found = [all rangeOfString:_words options:NSCaseInsensitiveSearch range:from];
        if (found.location == NSNotFound)
            break;
        [_matches addObject:[NSValue valueWithRange:found]];
        from = NSMakeRange(NSMaxRange(found), all.length - NSMaxRange(found));
    }
}

- (void)findBarSearchFor:(NSString *)words {
    _words = [words copy];
    [self findAll];
    // Start with the first match from where the reader is.
    NSUInteger top =
        [_textView.layoutManager characterIndexForPoint:CGPointMake(0, _textView.contentOffset.y)
                                        inTextContainer:_textView.textContainer
               fractionOfDistanceBetweenInsertionPoints:NULL];
    _match = 0;
    while (_match < _matches.count && _matches[_match].rangeValue.location < top)
        _match++;
    if (_match == _matches.count)
        _match = 0;
    [self showCurrentMatch];
}

- (void)findBarStep:(NSInteger)step {
    if (!_matches.count)
        return;
    _match = (_match + _matches.count + step) % _matches.count;
    [self showCurrentMatch];
}

- (void)showCurrentMatch {
    [self show:_matches.count ? _matches[_match].rangeValue : NSMakeRange(0, 0)];
    [_findBar showMatch:_match + 1 of:_matches.count];
}

/// Highlights `range`, taking the highlight off the one before, and brings it into view.
- (void)show:(NSRange)range {
    NSTextStorage *storage = _textView.textStorage;
    if (_under && NSMaxRange(_found) <= storage.length) {
        [_under enumerateAttributesInRange:NSMakeRange(0, _under.length)
                                   options:0
                                usingBlock:^(NSDictionary *attributes, NSRange part, BOOL *stop) {
                                    part.location += self->_found.location;
                                    [storage setAttributes:attributes range:part];
                                }];
    }
    _under = nil;
    _found = range;
    if (!range.length)
        return;
    _under = [storage attributedSubstringFromRange:range];
    [_textView.textStorage addAttribute:NSBackgroundColorAttributeName
                                  value:[UIColor orangeColor]
                                  range:range];
    [self goToLocation:range.location down:0.33];
}

/// Between the find bar and the keyboard: nothing found can hide behind either.
- (void)placeText {
    CGFloat top = _findBar ? _findBar.frame.size.height : 0;
    CGSize size = self.view.bounds.size;
    CGRect frame =
        CGRectMake(0, top, size.width, MAX(kFindBarHeight, size.height - top - _keyboard));
    if (!CGRectEqualToRect(frame, _textView.frame))
        _textView.frame = frame;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self placeText];
}

// shortcut: assumes the keyboard is docked at the bottom; handle a split or floating one if used
- (void)keyboardMoved:(NSNotification *)notification {
    CGRect keyboard = [notification.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGRect own = [self.view convertRect:keyboard fromView:nil];
    CGFloat covered = CGRectGetMaxY(self.view.bounds) - CGRectGetMinY(own);
    _keyboard = MAX(0, MIN(covered, self.view.bounds.size.height));
    [self placeText];
    if (_found.length)
        [self goToLocation:_found.location down:0.33];
    else if (_textView.editable && _textView.isFirstResponder)
        [self showCursor];
}

- (void)viewWillTransitionToSize:(CGSize)size
       withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    [self remember];
    _laid = 0; // another width: everything moves
    [coordinator
        animateAlongsideTransition:nil
                        completion:^(id<UIViewControllerTransitionCoordinatorContext> done) {
                            [self goToBlock:self->_document.position];
                            [self layOutAhead];
                        }];
}

@end
