#import "WEFormatting.h"
#import "WEType.h"
#import "WETheme.h"
#import "WEHeadersViewController.h"
#import "WECommentsViewController.h"

static const CGFloat kBarHeight = 44;

/// What VoiceOver says for a button whose title is a letter or a symbol (PLAN.md task 6.5); nil
/// lets it read the title.
static NSString *Spoken(NSString *title) {
    NSDictionary *names = @{
        @"B" : @"Bold",
        @"I" : @"Italic",
        @"U" : @"Underline",
        @"S" : @"Strikethrough",
        @"x\u00B2" : @"Superscript",
        @"x\u2082" : @"Subscript"
    };
    return [names objectForKey:title];
}

typedef void (^WEChoice)(void);

@interface WEFormatting () <UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@end

@implementation WEFormatting {
    __weak WEEditSession *_session;
    __weak UIViewController *_presenter;
}

- (instancetype)initWithSession:(WEEditSession *)session
                      presenter:(UIViewController *)presenter
                          width:(CGFloat)width {
    self = [super init];
    if (!self)
        return nil;
    _session = session;
    _presenter = presenter;
    UIScrollView *bar = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 0, width, kBarHeight)];
    bar.backgroundColor = [WETheme barColor];
    bar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    bar.showsHorizontalScrollIndicator = NO;
    CGFloat x = 4;
    x = [self add:@"B" to:bar at:x action:@selector(bold)];
    x = [self add:@"I" to:bar at:x action:@selector(italic)];
    x = [self add:@"U" to:bar at:x action:@selector(underline)];
    x = [self add:@"S" to:bar at:x action:@selector(strike)];
    x = [self add:@"x\u00B2" to:bar at:x action:@selector(superscript)];
    x = [self add:@"x\u2082" to:bar at:x action:@selector(subscript)];
    x = [self add:@"Style" to:bar at:x action:@selector(styles:)];
    x = [self add:@"Font" to:bar at:x action:@selector(fonts:)];
    x = [self add:@"Size" to:bar at:x action:@selector(sizes:)];
    x = [self add:@"Colour" to:bar at:x action:@selector(colours:)];
    x = [self add:@"Align" to:bar at:x action:@selector(align:)];
    x = [self add:@"List" to:bar at:x action:@selector(lists:)];
    x = [self add:@"Spacing" to:bar at:x action:@selector(spacing:)];
x = [self add:@"Insert" to:bar at:x action:@selector(insert:)];
x = [self add:@"Headers" to:bar at:x action:@selector(headers:)];
    x = [self add:@"Comments" to:bar at:x action:@selector(comments:)];
    x = [self add:@"Clear" to:bar at:x action:@selector(clear)];
    bar.contentSize = CGSizeMake(x + 4, kBarHeight);
    _bar = bar;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(textSizeChanged)
                                                 name:UIContentSizeCategoryDidChangeNotification
                                               object:nil];
    return self;
}

- (CGFloat)add:(NSString *)title to:(UIView *)bar at:(CGFloat)x action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.titleLabel.font = WEBarFont();
    [button setTitle:title forState:UIControlStateNormal];
    button.accessibilityLabel = Spoken(title);
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    CGFloat width = MAX(
        38, ceil([title sizeWithAttributes:@{NSFontAttributeName : button.titleLabel.font}].width) +
                14);
    button.frame = CGRectMake(x, 0, width, kBarHeight);
    [bar addSubview:button];
    return x + width;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

/// The iPad's text size changed: new fonts, and button widths to match.
- (void)textSizeChanged {
    UIScrollView *bar = (UIScrollView *)_bar;
    CGFloat x = 4;
    for (UIView *view in bar.subviews) {
        if (![view isKindOfClass:[UIButton class]])
            continue; // the scroll indicators
        UIButton *button = (UIButton *)view;
        button.titleLabel.font = WEBarFont();
        CGFloat width = MAX(38, ceil([button.currentTitle sizeWithAttributes:@{
                                    NSFontAttributeName : button.titleLabel.font
                                }].width) + 14);
        button.frame = CGRectMake(x, 0, width, kBarHeight);
        x += width;
    }
    bar.contentSize = CGSizeMake(x + 4, kBarHeight);
}

/// A menu of names and what each does, hung from a button.
- (void)choose:(NSArray<NSString *> *)names
          does:(NSArray<WEChoice> *)choices
          from:(UIView *)button {
    UIAlertController *sheet =
        [UIAlertController alertControllerWithTitle:nil
                                            message:nil
                                     preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSUInteger i = 0; i < names.count; i++) {
        WEChoice choice = choices[i];
        [sheet addAction:[UIAlertAction actionWithTitle:names[i]
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
                                                    choice();
                                                }]];
    }
    sheet.popoverPresentationController.sourceView = button;
    sheet.popoverPresentationController.sourceRect = button.bounds;
    [_presenter presentViewController:sheet animated:YES completion:nil];
}

- (void)bold {
    [_session toggle:WEToggleBold];
}

- (void)italic {
    [_session toggle:WEToggleItalic];
}

- (void)underline {
    [_session toggle:WEToggleUnderline];
}

- (void)strike {
    [_session toggle:WEToggleStrike];
}

- (void)superscript {
    [_session toggle:WEToggleSuperscript];
}

- (void)subscript {
    [_session toggle:WEToggleSubscript];
}

- (void)clear {
    [_session clearFormatting];
}

- (void)styles:(UIView *)button {
    NSMutableArray *names = [NSMutableArray array];
    NSMutableArray *choices = [NSMutableArray array];
    __weak WEEditSession *session = _session;
    for (NSString *styleId in [_session.styles paragraphStyleIds]) {
        [names addObject:[_session.styles nameOfStyle:styleId]];
        [choices addObject:^{
            [session setStyle:styleId];
        }];
        if (names.count == 14) // as many as fit on the screen
            break;
    }
    [self choose:names does:choices from:button];
}

- (void)fonts:(UIView *)button {
    NSArray *names =
        @[ @"Calibri", @"Cambria", @"Arial", @"Times New Roman", @"Georgia", @"Courier New" ];
    NSMutableArray *choices = [NSMutableArray array];
    __weak WEEditSession *session = _session;
    for (NSString *name in names)
        [choices addObject:^{
            [session setRun:@{
                @"w:rFonts" : [NSString
                    stringWithFormat:@"<w:rFonts w:ascii=\"%@\" w:hAnsi=\"%@\" w:cs=\"%@\"/>", name,
                                     name, name]
            }];
        }];
    [self choose:names does:choices from:button];
}

- (void)sizes:(UIView *)button {
    NSArray *sizes = @[ @8, @9, @10, @11, @12, @14, @16, @18, @24, @36 ];
    NSMutableArray *names = [NSMutableArray array], *choices = [NSMutableArray array];
    __weak WEEditSession *session = _session;
    for (NSNumber *size in sizes) {
        int half = size.intValue * 2;
        [names addObject:size.stringValue];
        [choices addObject:^{
            [session setRun:@{
                @"w:sz" : [NSString stringWithFormat:@"<w:sz w:val=\"%d\"/>", half],
                @"w:szCs" : [NSString stringWithFormat:@"<w:szCs w:val=\"%d\"/>", half]
            }];
        }];
    }
    [self choose:names does:choices from:button];
}

- (void)colours:(UIView *)button {
    NSArray *colours = @[
        @[ @"Black text", @"w:color", @"" ],
        @[ @"Red text", @"w:color", @"<w:color w:val=\"C00000\"/>" ],
        @[ @"Blue text", @"w:color", @"<w:color w:val=\"0563C1\"/>" ],
        @[ @"Green text", @"w:color", @"<w:color w:val=\"00803C\"/>" ],
        @[ @"Grey text", @"w:color", @"<w:color w:val=\"7F7F7F\"/>" ],
        @[ @"No highlight", @"w:highlight", @"" ],
        @[ @"Yellow highlight", @"w:highlight", @"<w:highlight w:val=\"yellow\"/>" ],
        @[ @"Green highlight", @"w:highlight", @"<w:highlight w:val=\"green\"/>" ],
        @[ @"Blue highlight", @"w:highlight", @"<w:highlight w:val=\"cyan\"/>" ],
        @[ @"Pink highlight", @"w:highlight", @"<w:highlight w:val=\"magenta\"/>" ]
    ];
    NSMutableArray *names = [NSMutableArray array], *choices = [NSMutableArray array];
    __weak WEEditSession *session = _session;
    for (NSArray<NSString *> *colour in colours) {
        [names addObject:colour[0]];
        [choices addObject:^{
            [session setRun:@{colour[1] : colour[2]}];
        }];
    }
    [self choose:names does:choices from:button];
}

- (void)align:(UIView *)button {
    __weak WEEditSession *session = _session;
    [self choose:@[ @"Left", @"Centre", @"Right", @"Justified", @"Indent more", @"Indent less" ]
            does:@[
                ^{
                    [session setAlignment:@"left"];
                },
                ^{
                    [session setAlignment:@"center"];
                },
                ^{
                    [session setAlignment:@"right"];
                },
                ^{
                    [session setAlignment:@"both"];
                },
                ^{
                    [session indentBy:720];
                },
                ^{
                    [session indentBy:-720];
                }
            ]
            from:button];
}

- (void)lists:(UIView *)button {
    __weak WEEditSession *session = _session;
    [self choose:@[
        @"Bulleted", @"Numbered", @"Start again at 1", @"Level in", @"Level out", @"Not a list"
    ]
            does:@[
                ^{
                    [session listWithBullets:YES restart:NO];
                },
                ^{
                    [session listWithBullets:NO restart:NO];
                },
                ^{
                    [session listWithBullets:NO restart:YES];
                },
                ^{
                    [session changeListLevel:1];
                },
                ^{
                    [session changeListLevel:-1];
                },
                ^{
                    [session leaveList];
                }
            ]
            from:button];
}

- (void)spacing:(UIView *)button {
    __weak WEEditSession *session = _session;
    [self choose:@[ @"Single", @"1.15", @"1.5", @"Double", @"No space after", @"Space after" ]
            does:@[
                ^{
                    [session setLineSpacing:240];
                },
                ^{
                    [session setLineSpacing:276];
                },
                ^{
                    [session setLineSpacing:360];
                },
                ^{
                    [session setLineSpacing:480];
                },
                ^{
                    [session setSpaceAfter:0];
                },
                ^{
                    [session setSpaceAfter:160];
                }
            ]
            from:button];
}

- (void)insert:(UIView *)button {
    __weak typeof(self) weakSelf = self;
    __weak WEEditSession *session = _session;
    NSMutableArray *names = [@[ @"Page break", @"Link...", @"Picture..." ] mutableCopy];
    NSMutableArray *choices = [@[
        ^{
            [session insertPageBreak];
        },
        ^{
            [weakSelf askForLink];
        },
        ^{
            [weakSelf pickPicture:button];
        }
    ] mutableCopy];
[names addObjectsFromArray:@[ @"Footnote", @"Endnote" ]];
[choices addObject:^{
    [session insertNote:WENoteFootnote];
}];
[choices addObject:^{
    [session insertNote:WENoteEndnote];
}];
if (_session.selectionHasLink) {
        [names addObject:@"Remove link"];
        [choices addObject:^{
            [session linkTo:nil];
        }];
    }
    if (_session.selectionIsPicture) {
        for (NSNumber *percent in @[ @50, @75, @125, @150 ]) {
            [names addObject:[NSString stringWithFormat:@"Picture at %@%%", percent]];
            [choices addObject:^{
                [session resizePicture:percent.doubleValue / 100];
            }];
        }
    }
    [self choose:names does:choices from:button];
}

/// Comments, to add, answer, change and delete (D26).
- (void)comments:(UIView *)button {
    WEEditSession *session = _session;
    if (session)
        [_presenter presentViewController:[WECommentsViewController popUpWithSession:session
                                                                            editable:YES
                                                                                from:button
                                                                                jump:nil]
                                 animated:YES
                               completion:nil];
}

/// Headers and footers, to edit (D25).
- (void)headers:(UIView *)button {
    WEEditSession *session = _session;
    if (session)
        [_presenter presentViewController:[WEHeadersViewController popUpWithSession:session
                                                                           editable:YES
                                                                               from:button]
                                 animated:YES
                               completion:nil];
}

- (void)askForLink {
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:@"Link"
                                            message:nil
                                     preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = @"https://";
        field.keyboardType = UIKeyboardTypeURL;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    __weak UIAlertController *weakAlert = alert;
    __weak WEEditSession *session = _session;
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel"
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Link"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
                                                NSString *address =
                                                    weakAlert.textFields.firstObject.text;
                                                if (address.length)
                                                    [session linkTo:address];
                                            }]];
    [_presenter presentViewController:alert animated:YES completion:nil];
}

- (void)pickPicture:(UIView *)button {
    UIImagePickerController *picker = [[UIImagePickerController alloc] init];
    picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
    picker.delegate = self;
    picker.modalPresentationStyle = UIModalPresentationPopover;
    picker.popoverPresentationController.sourceView = button;
    picker.popoverPresentationController.sourceRect = button.bounds;
    [_presenter presentViewController:picker animated:YES completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker
    didFinishPickingMediaWithInfo:(NSDictionary<NSString *, id> *)info {
    [picker dismissViewControllerAnimated:YES completion:nil];
    UIImage *image = info[UIImagePickerControllerOriginalImage];
    if (image)
        [_session insertPicture:image];
}

@end
