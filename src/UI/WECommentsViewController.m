#import "WECommentsViewController.h"
#import "WENoteViewController.h"
#import "WETheme.h"
#import "WEType.h"

static NSString *const kAuthor = @"WECommentAuthor";
static NSString *const kInitials = @"WECommentInitials";

/// The words of a comment, without Word's mark for it.
static NSString *WordsOf(WEComment *comment) {
    NSString *mark = [NSString stringWithFormat:@"%C", (unichar)0xFFFC];
    return [[comment.text stringByReplacingOccurrencesOfString:mark withString:@""]
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

@implementation WECommentsViewController {
    __weak WEEditSession *_session;
    BOOL _editable;
    void (^_jump)(NSUInteger);
    NSArray<WEComment *> *_comments;
}

+ (UIViewController *)popUpWithSession:(WEEditSession *)session
                              editable:(BOOL)editable
                                  from:(id)source
                                  jump:(void (^)(NSUInteger))jump {
    WECommentsViewController *list = [[WECommentsViewController alloc] initWithStyle:UITableViewStylePlain];
    list->_session = session;
    list->_editable = editable;
    list->_jump = [jump copy];
    list->_comments = [session comments];
    list.title = @"Comments";
    list.preferredContentSize = CGSizeMake(420, 420);
    UINavigationController *panel = [[UINavigationController alloc] initWithRootViewController:list];
    panel.modalPresentationStyle = UIModalPresentationPopover;
    panel.modalInPopover = editable; // a tap outside must not lose what was typed
    if ([source isKindOfClass:[UIBarButtonItem class]]) {
        panel.popoverPresentationController.barButtonItem = source;
    } else if ([source isKindOfClass:[UIView class]]) {
        panel.popoverPresentationController.sourceView = source;
        panel.popoverPresentationController.sourceRect = [(UIView *)source bounds];
    }
    return panel;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = [WETheme pageColor];
    self.tableView.tableFooterView = [[UIView alloc] init];
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 64;
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                      target:self
                                                      action:@selector(close)];
    if (_editable) {
        UIBarButtonItem *add =
            [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                          target:self
                                                          action:@selector(addComment)];
        add.accessibilityLabel = @"Comment on the selected text";
        self.navigationItem.leftBarButtonItem = add;
    }
}

- (void)close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)reload {
    _comments = [_session comments];
    [self.tableView reloadData];
}

- (void)say:(NSString *)why {
    if (!why)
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

#pragma mark - The list

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return _comments.count;
}

- (NSString *)tableView:(UITableView *)table titleForFooterInSection:(NSInteger)section {
    NSString *how = _editable ? @"Select some text, then + to comment on it."
                              : @"To add or change comments, tap Edit first.";
    return _comments.count ? (_editable ? nil : how)
                           : [@"No comments. " stringByAppendingString:how];
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell =
        [table dequeueReusableCellWithIdentifier:@"comment"]
            ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                      reuseIdentifier:@"comment"];
    WEComment *comment = _comments[path.row];
    NSString *day = comment.date.length >= 10 ? [comment.date substringToIndex:10] : @"";
    cell.backgroundColor = [WETheme pageColor];
    cell.textLabel.font = WEListDetailFont();
    cell.textLabel.textColor = [WETheme secondaryTextColor];
    cell.textLabel.text = [NSString
        stringWithFormat:@"%@%@%@", comment.author.length ? comment.author : @"Someone",
                         day.length ? @", " : @"", day];
    cell.detailTextLabel.font = WEListFont();
    cell.detailTextLabel.textColor = [WETheme textColor];
    cell.detailTextLabel.numberOfLines = 4;
    cell.detailTextLabel.text = WordsOf(comment);
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    WEComment *comment = _comments[path.row];
    if (_editable) {
        [self actionsFor:comment from:[table cellForRowAtIndexPath:path]];
        return;
    }
    NSUInteger block = [_session blockOfComment:comment.identifier];
    void (^jump)(NSUInteger) = _jump;
    [self dismissViewControllerAnimated:YES
                             completion:^{
                                 if (jump && block != NSNotFound)
                                     jump(block);
                             }];
}

#pragma mark - Editing

- (BOOL)isOwn:(WEComment *)comment {
    NSString *mine = [[NSUserDefaults standardUserDefaults] stringForKey:kAuthor];
    return mine.length && [comment.author isEqualToString:mine];
}

- (void)actionsFor:(WEComment *)comment from:(UIView *)cell {
    UIAlertController *sheet =
        [UIAlertController alertControllerWithTitle:nil
                                            message:nil
                                     preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"Reply"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
                                                [weakSelf replyTo:comment];
                                            }]];
    if ([self isOwn:comment]) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Change"
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
                                                    [weakSelf change:comment];
                                                }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"Delete"
                                                  style:UIAlertActionStyleDestructive
                                                handler:^(UIAlertAction *action) {
                                                    [weakSelf remove:comment];
                                                }]];
    }
    sheet.popoverPresentationController.sourceView = cell;
    sheet.popoverPresentationController.sourceRect = cell.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

/// The name and initials new comments carry, asked for once.
- (void)withAuthor:(void (^)(NSString *author, NSString *initials))then {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *author = [defaults stringForKey:kAuthor];
    if (author.length) {
        then(author, [defaults stringForKey:kInitials] ?: @"");
        return;
    }
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:@"Your name"
                                            message:@"Comments you write carry it. Asked once."
                                     preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"Name";
        field.autocapitalizationType = UITextAutocapitalizationTypeWords;
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"Initials";
        field.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
    }];
    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel"
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
                                                NSString *name = [weakAlert.textFields[0].text
                                                    stringByTrimmingCharactersInSet:
                                                        [NSCharacterSet whitespaceCharacterSet]];
                                                NSString *initials = weakAlert.textFields[1].text;
                                                if (!name.length)
                                                    return;
                                                [defaults setObject:name forKey:kAuthor];
                                                [defaults setObject:initials ?: @""
                                                             forKey:kInitials];
                                                then(name, initials ?: @"");
                                            }]];
    [self presentViewController:alert animated:YES completion:nil];
}

/// Writes a new comment: on the selected text, or as a reply on `comment`'s text.
- (void)write:(NSString *)title replyingTo:(WEComment *)comment {
    __weak typeof(self) weakSelf = self;
    [self withAuthor:^(NSString *author, NSString *initials) {
        WENoteViewController *write =
            [[WENoteViewController alloc] initWithText:[[NSAttributedString alloc] init]
                                                 title:title
                                              editable:YES];
        write.finished = ^(NSString *text) {
            typeof(self) me = weakSelf;
            if (!me)
                return;
            NSString *why = text.length ? [me->_session addComment:text
                                                            author:author
                                                          initials:initials
                                                        replyingTo:comment.identifier]
                                        : nil;
            [me.navigationController popViewControllerAnimated:YES];
            [me reload];
            [me say:why];
        };
        [weakSelf.navigationController pushViewController:write animated:YES];
    }];
}

- (void)addComment {
    [self write:@"New comment" replyingTo:nil];
}

- (void)replyTo:(WEComment *)comment {
    [self write:[NSString stringWithFormat:@"Reply to %@",
                                           comment.author.length ? comment.author : @"comment"]
        replyingTo:comment];
}

- (void)change:(WEComment *)comment {
    BOOL plain = NO;
    NSAttributedString *text = [_session textOfComment:comment.identifier plain:&plain];
    if (!text || !plain) {
        [self say:@"This comment cannot be changed here."];
        return;
    }
    WENoteViewController *edit = [[WENoteViewController alloc] initWithText:text
                                                                      title:@"Change comment"
                                                                   editable:YES];
    __weak typeof(self) weakSelf = self;
    edit.finished = ^(NSString *changed) {
        typeof(self) me = weakSelf;
        if (!me)
            return;
        NSString *why = changed ? [me->_session changeComment:comment.identifier to:changed] : nil;
        [me.navigationController popViewControllerAnimated:YES];
        [me reload];
        [me say:why];
    };
    [self.navigationController pushViewController:edit animated:YES];
}

- (void)remove:(WEComment *)comment {
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:@"Delete this comment?"
                                            message:@"Undo brings it back."
                                     preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel"
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Delete"
                                              style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction *action) {
                                                typeof(self) me = weakSelf;
                                                if (!me)
                                                    return;
                                                NSString *why =
                                                    [me->_session removeComment:comment.identifier];
                                                [me reload];
                                                [me say:why];
                                            }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
