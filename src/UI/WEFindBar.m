#import "WEFindBar.h"

static const CGFloat kButtons = 280; // the count and the three buttons

@interface WEFindBar () <UISearchBarDelegate>
@end

@implementation WEFindBar {
    UISearchBar *_field;
    UILabel *_count;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self)
        return nil;
    self.backgroundColor = [UIColor colorWithWhite:0.94 alpha:1];
    CGFloat width = frame.size.width, height = frame.size.height;
    _field = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, width - kButtons, height)];
    _field.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _field.searchBarStyle = UISearchBarStyleMinimal;
    _field.placeholder = @"Find";
    _field.delegate = self;
    [self addSubview:_field];
    _count = [[UILabel alloc] initWithFrame:CGRectMake(width - kButtons, 0, 100, height)];
    _count.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    _count.textAlignment = NSTextAlignmentCenter;
    _count.textColor = [UIColor darkGrayColor];
    _count.font = [UIFont systemFontOfSize:14];
    [self addSubview:_count];
    [self addButton:@"\u25B2" at:width - 180 width:50 action:@selector(previous)];
    [self addButton:@"\u25BC" at:width - 130 width:50 action:@selector(next)];
    [self addButton:@"Done" at:width - 76 width:70 action:@selector(done)];
    return self;
}

- (void)addButton:(NSString *)title at:(CGFloat)x width:(CGFloat)width action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.frame = CGRectMake(x, 0, width, self.bounds.size.height);
    button.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    button.titleLabel.font = [UIFont systemFontOfSize:17];
    [button setTitle:title forState:UIControlStateNormal];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:button];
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
    [self.delegate findBarClosed];
}

@end
