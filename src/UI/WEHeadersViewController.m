#import "WEHeadersViewController.h"
#import "WENoteViewController.h"
#import "WETheme.h"
#import "WEType.h"

/// "Header, first page, section 2".
static NSString *NameOf(WEHeaderFooterReference *reference) {
    NSString *kind = reference.footer ? @"Footer" : @"Header";
    NSString *pages = [reference.type isEqualToString:@"first"]  ? @", first page"
                      : [reference.type isEqualToString:@"even"] ? @", even pages"
                                                                 : @"";
    return [NSString stringWithFormat:@"%@%@, section %lu", kind, pages,
                                      (unsigned long)reference.section];
}

@implementation WEHeadersViewController {
    __weak WEEditSession *_session;
    BOOL _editable;
    NSArray<WEHeaderFooterReference *> *_references;
}

+ (UIViewController *)popUpWithSession:(WEEditSession *)session
                              editable:(BOOL)editable
                                  from:(id)source {
    WEHeadersViewController *list = [[WEHeadersViewController alloc] initWithSession:session
                                                                            editable:editable];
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

- (instancetype)initWithSession:(WEEditSession *)session editable:(BOOL)editable {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        _session = session;
        _editable = editable;
        _references = [session headersAndFooters];
        self.title = @"Headers and footers";
        self.preferredContentSize = CGSizeMake(420, 360);
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = [WETheme pageColor];
    self.tableView.tableFooterView = [[UIView alloc] init];
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 60;
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                      target:self
                                                      action:@selector(close)];
}

- (void)close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return _references.count;
}

- (NSString *)tableView:(UITableView *)table titleForFooterInSection:(NSInteger)section {
    if (!_references.count)
        return @"This document has no headers or footers. Adding one is not possible yet.";
    return _editable ? nil : @"To change one, tap Edit first.";
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell =
        [table dequeueReusableCellWithIdentifier:@"part"]
            ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                      reuseIdentifier:@"part"];
    WEHeaderFooterReference *reference = _references[path.row];
    NSString *text = [[_session textOfHeaderFooter:reference plain:NULL] string];
    cell.backgroundColor = [WETheme pageColor];
    cell.textLabel.font = WEListFont();
    cell.textLabel.textColor = [WETheme textColor];
    cell.textLabel.text = NameOf(reference);
    cell.detailTextLabel.font = WEListDetailFont();
    cell.detailTextLabel.textColor = [WETheme secondaryTextColor];
    cell.detailTextLabel.text = text.length ? text : @"(empty)";
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    WEHeaderFooterReference *reference = _references[path.row];
    BOOL plain = NO;
    NSAttributedString *text = [_session textOfHeaderFooter:reference plain:&plain];
    if (!text)
        return;
    WENoteViewController *one = [[WENoteViewController alloc] initWithText:text
                                                                     title:NameOf(reference)
                                                                  editable:_editable && plain];
    __weak typeof(self) weakSelf = self;
    one.finished = ^(NSString *changed) {
        typeof(self) me = weakSelf;
        if (!me)
            return;
        NSString *why = changed ? [me->_session changeHeaderFooter:reference to:changed] : nil;
        [me.navigationController popViewControllerAnimated:YES];
        [me.tableView reloadData];
        if (why) {
            UIAlertController *alert =
                [UIAlertController alertControllerWithTitle:nil
                                                    message:why
                                             preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"OK"
                                                      style:UIAlertActionStyleDefault
                                                    handler:nil]];
            [me presentViewController:alert animated:YES completion:nil];
        }
    };
    [self.navigationController pushViewController:one animated:YES];
}

@end
