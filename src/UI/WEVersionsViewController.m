#import "WEVersionsViewController.h"
#import "WEType.h"
#import "WETheme.h"

@implementation WEVersionsViewController {
    WEDocumentStore *_store;
    NSString *_identifier;
    NSArray<NSString *> *_versions;
}

- (instancetype)initWithStore:(WEDocumentStore *)store document:(NSString *)identifier {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        _store = store;
        _identifier = [identifier copy];
        _versions = [store versionsOfDocument:identifier];
        self.title = @"Older versions";
        self.tableView.tableFooterView = [[UIView alloc] init];
        self.tableView.rowHeight = UITableViewAutomaticDimension;
        self.tableView.estimatedRowHeight = 44;
    }
    return self;
}

- (NSString *)nameOf:(NSString *)path {
    NSString *name = [path.lastPathComponent stringByDeletingPathExtension];
    if ([name isEqualToString:@"original"])
        return @"As you imported it";
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:name.longLongValue / 1000.0];
    return
        [@"Before " stringByAppendingString:[NSDateFormatter
                                                localizedStringFromDate:date
                                                              dateStyle:NSDateFormatterMediumStyle
                                                              timeStyle:NSDateFormatterShortStyle]];
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return _versions.count;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell =
        [table dequeueReusableCellWithIdentifier:@"version"]
            ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                      reuseIdentifier:@"version"];
    cell.textLabel.font = WEListFont();
    cell.textLabel.textColor = [WETheme textColor];
    cell.textLabel.text = [self nameOf:_versions[path.row]];
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    NSString *version = _versions[path.row];
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:@"Bring this version back?"
                                            message:@"What you have now is kept as a version too."
                                     preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel"
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Bring back"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
                                                [self->_store restoreVersion:version
                                                                  ofDocument:self->_identifier];
                                                // The list opens it afresh.
                                                [self.navigationController
                                                    popToRootViewControllerAnimated:YES];
                                            }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
