#import "WENoteViewController.h"
#import "WETheme.h"
#import "WEType.h"

@implementation WENoteViewController {
    NSAttributedString *_text;
    BOOL _editable;
    UITextView *_textView;
}

- (instancetype)initWithText:(NSAttributedString *)text
                       title:(NSString *)title
                    editable:(BOOL)editable {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _text = [text copy];
        _editable = editable;
        self.title = title;
        self.preferredContentSize = CGSizeMake(420, 280);
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _textView = [[UITextView alloc] initWithFrame:self.view.bounds];
    _textView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _textView.attributedText = _text;
    if (!_text.length) { // nothing to take a look from: what is typed gets the list text's
        _textView.font = WEListFont();
        _textView.textColor = [WETheme textColor];
    }
    _textView.editable = _editable;
    _textView.backgroundColor = [WETheme pageColor];
    _textView.keyboardAppearance = [WETheme keyboard];
    _textView.textContainerInset = UIEdgeInsetsMake(12, 12, 12, 12);
    self.view.backgroundColor = [WETheme pageColor];
    [self.view addSubview:_textView];
    UIBarButtonItem *done =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                      target:self
                                                      action:@selector(done)];
    self.navigationItem.rightBarButtonItem = done;
    if (_editable)
        self.navigationItem.leftBarButtonItem =
            [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
                                                          target:self
                                                          action:@selector(cancel)];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_editable)
        [_textView becomeFirstResponder];
}

- (void)finish:(NSString *)changed {
    void (^finished)(NSString *) = self.finished;
    self.finished = nil;
    if (finished)
        finished(changed);
}

- (void)done {
    [self finish:_editable ? _textView.text : nil];
}

- (void)cancel {
    [self finish:nil];
}

@end
