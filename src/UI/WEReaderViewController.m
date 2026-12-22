#import "WEReaderViewController.h"

#import "WEFindBar.h"
#import "WEScrollMeter.h"
#import "WETextBuilder.h"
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
    cell.textLabel.text = heading.title;
    cell.indentationLevel = heading.level;
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    self.chosen(self.headings[path.row]);
}

@end

@interface WEReaderViewController () <WEFindBarDelegate>
@end

@implementation WEReaderViewController {
    WEDocumentStore *_store;
    WEStoredDocument *_document;
    UITextView *_textView;
    NSMutableAttributedString *_original; // what is shown, without any find highlight
    NSMutableArray<NSNumber *> *_blockStarts;
    NSMutableArray<WEHeading *> *_headings;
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
    self.view.backgroundColor = [UIColor whiteColor];
    self.navigationController.navigationBar.translucent = NO;

    _textView = [[UITextView alloc] initWithFrame:self.view.bounds];
    _textView.editable = NO;
    _textView.textContainerInset = UIEdgeInsetsMake(24, kMargin, 24, kMargin);
    _textView.layoutManager.allowsNonContiguousLayout = YES; // D18
    _textView.text = @"Opening...";
    [self.view addSubview:_textView];

    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSearch
                                                      target:self
                                                      action:@selector(find)],
        [[UIBarButtonItem alloc] initWithTitle:@"Headings"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(showHeadings:)]
    ];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(remember)
                                                 name:UIApplicationWillResignActiveNotification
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
            [self showStart:start of:document];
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
                                         (unsigned long)self->_original.length, shown - began,
                                         read - began, CACurrentMediaTime() - began,
                                         CACurrentMediaTime() - ready]];
                });
            });
        });
    });
}

- (void)showStart:(WEBuiltText *)start of:(WEDocument *)document {
    _original = [start.text mutableCopy];
    _blockStarts = [start.blockStarts mutableCopy];
    _headings = [start.headings mutableCopy];
    _textView.attributedText = start.text;
    _laid = 0;
    self.navigationItem.prompt = document.readOnlyMessage;
    [self goToBlock:_document.position];
}

- (void)append:(WEBuiltText *)rest {
    [_original appendAttributedString:rest.text];
    [_blockStarts addObjectsFromArray:rest.blockStarts];
    [_headings addObjectsFromArray:rest.headings];
    [_textView.textStorage appendAttributedString:rest.text];
    if (_words.length)
        [self findAll];
    [self layOutAhead];
}

/// Lays out the rest of the text a slice at a time, so scrolling only has to draw and every place
/// has its true position. Waits while a finger or a scroll is moving the text.
- (void)layOutAhead {
    if (_laying)
        return;
    _laying = YES;
    _layStarted = CACurrentMediaTime();
    _worstSlice = 0;
    [self layOutSlice];
}

- (void)layOutSlice {
    NSUInteger length = _textView.textStorage.length;
    if (_laid >= length || !_textView.window) {
        _laying = NO;
        if (_laid >= length && _blockStarts.count > kFirstBlocks) {
            _meter.note = @"All laid out.";
            [_meter log:[NSString stringWithFormat:@"laid out %lu characters in %.1f s, longest "
                                                   @"slice %.0f ms",
                                                   (unsigned long)length,
                                                   CACurrentMediaTime() - _layStarted,
                                                   _worstSlice * 1000]];
            [_meter runBenchmarkIfAsked];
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
    if (block > 0 && (NSUInteger)block < _blockStarts.count)
        [self goToLocation:_blockStarts[block].unsignedIntegerValue down:0];
}

/// The block at the top of the screen, kept for next time.
- (void)remember {
    if (!_blockStarts)
        return;
    CGPoint top =
        CGPointMake(0, MAX(0, _textView.contentOffset.y - _textView.textContainerInset.top + 1));
    NSUInteger character = [_textView.layoutManager characterIndexForPoint:top
                                                           inTextContainer:_textView.textContainer
                                  fractionOfDistanceBetweenInsertionPoints:NULL];
    NSInteger block = 0;
    while ((NSUInteger)block + 1 < _blockStarts.count &&
           _blockStarts[block + 1].unsignedIntegerValue <= character)
        block++;
    _document.position = block;
    [_store setPosition:block ofDocument:_document.identifier];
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
    list.headings = _headings;
    __weak typeof(self) weakSelf = self;
    list.chosen = ^(WEHeading *heading) {
        // Jump once the list is gone: the text view ignores some of what it is told before.
        [weakSelf dismissViewControllerAnimated:YES
                                     completion:^{
                                         [weakSelf goToLocation:heading.location down:0];
                                     }];
    };
    list.modalPresentationStyle = UIModalPresentationPopover;
    list.popoverPresentationController.barButtonItem = button;
    [self presentViewController:list animated:YES completion:nil];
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
    NSString *all = _original.string;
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
    if (_found.length && NSMaxRange(_found) <= _textView.textStorage.length)
        [_textView.textStorage
            replaceCharactersInRange:_found
                withAttributedString:[_original attributedSubstringFromRange:_found]];
    _found = range;
    if (!range.length)
        return;
    [_textView.textStorage addAttribute:NSBackgroundColorAttributeName
                                  value:[UIColor orangeColor]
                                  range:range];
    [self goToLocation:range.location down:0.33];
}

/// Between the find bar and the keyboard: nothing found can hide behind either.
- (void)placeText {
    CGFloat top = _findBar ? kFindBarHeight : 0;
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
