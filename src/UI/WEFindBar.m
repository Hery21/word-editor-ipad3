#import "WEFindBar.h"
#import "WEType.h"
#import "WETheme.h"

static const CGFloat kButtons = 280; // the count and the three buttons
static const CGFloat kRow = 44;

@interface WEFindBar () <UISearchBarDelegate>
@end

@implementation WEFindBar {
    UISearchBar *_field;
    UILabel *_count;
    UITextField *_replacement;
    UIView *_replaceRow;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self)
        return nil;
    self.backgroundColor = [WETheme barColor];
    CGFloat width = frame.size.width, height = kRow;
    self.clipsToBounds = YES;
    _field = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, width - kButtons, height)];
    _field.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _field.searchBarStyle = UISearchBarStyleMinimal;
    _field.placeholder = @"Find";
_field.delegate = self;
_field.keyboardAppearance = [WETheme keyboard];
if ([WETheme isDark])
    _field.barStyle = UIBarStyleBlack;
    [self addSubview:_field];
    _count = [[UILabel alloc] initWithFrame:CGRectMake(width - kButtons, 0, 100, height)];
    _count.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    _count.textAlignment = NSTextAlignmentCenter;
    _count.textColor = [WETheme secondaryTextColor];
    _count.font = WEBarSmallFont();
    [self addSubview:_count];
    [self addButton:@"\u25B2" at:width - 180 width:50 action:@selector(previous)];
    [self addButton:@"\u25BC" at:width - 130 width:50 action:@selector(next)];
    [self addButton:@"Done" at:width - 76 width:70 action:@selector(done)];

    _replaceRow = [[UIView alloc] initWithFrame:CGRectMake(0, kRow, width, kRow)];
    _replaceRow.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _replacement = [[UITextField alloc] initWithFrame:CGRectMake(10, 7, width - kButtons - 10, 30)];
    _replacement.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _replacement.borderStyle = UITextBorderStyleRoundedRect;
_replacement.placeholder = @"Replace with";
_replacement.keyboardAppearance = [WETheme keyboard];
    [_replaceRow addSubview:_replacement];
    [self addSubview:_replaceRow];
    [_replaceRow addSubview:[self buttonNamed:@"Replace"
                                           at:width - 230
                                        width:100
                                       action:@selector(replaceOne)]];
    [_replaceRow addSubview:[self buttonNamed:@"All"
                                           at:width - 110
                                        width:80
                                       action:@selector(replaceAll)]];
    [self textSizeChanged];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(textSizeChanged)
                                                 name:UIContentSizeCategoryDidChangeNotification
                                               object:nil];
    return self;
}

- (UIButton *)buttonNamed:(NSString *)title at:(CGFloat)x width:(CGFloat)width action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.frame = CGRectMake(x, 0, width, kRow);
    button.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    button.titleLabel.font = WEBarFont();
    [button setTitle:title forState:UIControlStateNormal];
    if ([title isEqualToString:@"\u25B2"])
        button.accessibilityLabel = @"Previous match";
    else if ([title isEqualToString:@"\u25BC"])
        button.accessibilityLabel = @"Next match";
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)addButton:(NSString *)title at:(CGFloat)x width:(CGFloat)width action:(SEL)action {
    [self addSubview:[self buttonNamed:title at:x width:width action:action]];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

/// The iPad's text size changed. The search field keeps the system's own size.
- (void)textSizeChanged {
    NSMutableArray *views = [NSMutableArray arrayWithArray:self.subviews];
    [views addObjectsFromArray:_replaceRow.subviews];
    for (UIView *view in views)
        if ([view isKindOfClass:[UIButton class]])
            ((UIButton *)view).titleLabel.font = WEBarFont();
    _count.font = WEBarSmallFont();
    _replacement.font = WEBarFont();
}

- (void)setReplacing:(BOOL)replacing {
    CGRect frame = self.frame;
    frame.size.height = replacing ? 2 * kRow : kRow;
    self.frame = frame;
}

- (void)replaceOne {
    [self.delegate findBarReplaceWith:_replacement.text ?: @"" all:NO];
}

- (void)replaceAll {
    [self.delegate findBarReplaceWith:_replacement.text ?: @"" all:YES];
}

- (void)start {
    [_field becomeFirstResponder];
    if (_field.text.length)
        [self.delegate findBarSearchFor:_field.text];
}

- (void)showMatch:(NSUInteger)match of:(NSUInteger)count {
    if (count)
        _count.text =
            [NSString stringWithFormat:@"%lu of %lu", (unsigned long)match, (unsigned long)count];
    else
        _count.text = _field.text.length ? @"Not found" : @"";
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    [self.delegate findBarSearchFor:searchText];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [self next];
}

- (void)previous {
    [self.delegate findBarStep:-1];
}

- (void)next {
    [self.delegate findBarStep:1];
}

- (void)done {
    [_field resignFirstResponder];
    [_replacement resignFirstResponder];
    [self.delegate findBarClosed];
}

@end
