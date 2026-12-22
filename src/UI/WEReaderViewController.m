#import "WEReaderViewController.h"

#import "WETextBuilder.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kMargin = 48;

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

@interface WEReaderViewController () <UISearchBarDelegate>
@end

@implementation WEReaderViewController {
    WEDocumentStore *_store;
    WEStoredDocument *_document;
    UITextView *_textView;
    NSMutableAttributedString *_original; // what is shown, without any find highlight
    NSMutableArray<NSNumber *> *_blockStarts;
    NSMutableArray<WEHeading *> *_headings;
    dispatch_queue_t _building;
    UISearchBar *_search;
    NSRange _found;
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
    _textView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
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
    self.navigationItem.prompt = document.readOnlyMessage;
    [self goToBlock:_document.position];
}

- (void)append:(WEBuiltText *)rest {
    [_original appendAttributedString:rest.text];
    [_blockStarts addObjectsFromArray:rest.blockStarts];
    [_headings addObjectsFromArray:rest.headings];
    [_textView.textStorage appendAttributedString:rest.text];
}

/// The opening time, where the PC can fetch it.
- (void)report:(NSString *)line {
    NSLog(@"WE %@", line);
    [line writeToFile:@"/var/mobile/Media/WordEditor/open.txt"
           atomically:YES
             encoding:NSUTF8StringEncoding
                error:NULL];
}

- (void)goToLocation:(NSUInteger)location {
    if (location >= _textView.textStorage.length)
        return;
    [_textView.layoutManager ensureLayoutForCharacterRange:NSMakeRange(location, 1)];
    CGRect line = [_textView.layoutManager
        boundingRectForGlyphRange:[_textView.layoutManager
                                      glyphRangeForCharacterRange:NSMakeRange(location, 1)
                                             actualCharacterRange:NULL]
                  inTextContainer:_textView.textContainer];
    _textView.contentOffset = CGPointMake(0, MAX(0, CGRectGetMinY(line)));
}

- (void)goToBlock:(NSInteger)block {
    if (block > 0 && (NSUInteger)block < _blockStarts.count)
        [self goToLocation:_blockStarts[block].unsignedIntegerValue];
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

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self remember];
}

- (void)showHeadings:(UIBarButtonItem *)button {
    WEHeadingsViewController *list = [[WEHeadingsViewController alloc] init];
    list.headings = _headings;
    __weak typeof(self) weakSelf = self;
    list.chosen = ^(WEHeading *heading) {
        [weakSelf dismissViewControllerAnimated:YES completion:nil];
        [weakSelf goToLocation:heading.location];
    };
    list.modalPresentationStyle = UIModalPresentationPopover;
    list.popoverPresentationController.barButtonItem = button;
    [self presentViewController:list animated:YES completion:nil];
}

- (void)find {
    if (_search) {
        [_search removeFromSuperview];
        _search = nil;
        self.navigationItem.titleView = nil;
        [self show:NSMakeRange(0, 0)];
        return;
    }
    _search = [[UISearchBar alloc] init];
    _search.placeholder = @"Find";
    _search.delegate = self;
    self.navigationItem.titleView = _search;
    [_search becomeFirstResponder];
}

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
    [self goToLocation:range.location];
}

/// Return goes to the next match, and round to the first after the last.
- (void)searchBarSearchButtonClicked:(UISearchBar *)bar {
    NSString *all = _original.string;
    NSUInteger from = _found.length ? NSMaxRange(_found) : 0;
    NSRange next = [all rangeOfString:bar.text
                              options:NSCaseInsensitiveSearch
                                range:NSMakeRange(from, all.length - from)];
    if (next.location == NSNotFound)
        next = [all rangeOfString:bar.text options:NSCaseInsensitiveSearch];
    [self show:next.location == NSNotFound ? NSMakeRange(0, 0) : next];
}

- (void)viewWillTransitionToSize:(CGSize)size
       withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    [self remember];
    [coordinator
        animateAlongsideTransition:nil
                        completion:^(id<UIViewControllerTransitionCoordinatorContext> done) {
                            [self goToBlock:self->_document.position];
                        }];
}

@end
