#import "WEDocumentsViewController.h"
#import "WEType.h"
#import "WETheme.h"

#import "WEConvert.h"
#import "WEParts.h"
#import "WEReaderViewController.h"

/// Where push-doc.sh puts files over USB (PLAN.md 6.6).
static NSString *const kInbox = @"/var/mobile/Media/WordEditor/Inbox";

@implementation WEDocumentsViewController {
    WEDocumentStore *_store;
    NSArray<WEStoredDocument *> *_documents;
    NSMutableArray<UIAlertController *> *_alerts;
    NSMutableSet<NSString *> *_converting;
    dispatch_queue_t _queue; ///< one conversion at a time
}

- (instancetype)initWithStore:(WEDocumentStore *)store {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        _store = store;
        self.title = @"Documents";
        _alerts = [NSMutableArray array];
        _converting = [NSMutableSet set];
        _queue = dispatch_queue_create("dev.local.wordeditor.convert", DISPATCH_QUEUE_SERIAL);
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[NSFileManager defaultManager] createDirectoryAtPath:kInbox
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(takeInbox)
                                                 name:UIApplicationDidBecomeActiveNotification
                                               object:nil];
    self.tableView.tableFooterView = [[UIView alloc] init];
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 60;
    [[NSNotificationCenter defaultCenter] addObserver:self.tableView
                                             selector:@selector(reloadData)
                                                 name:UIContentSizeCategoryDidChangeNotification
                                               object:nil];
    self.tableView.backgroundColor = [WETheme pageColor];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@""
                                                                         style:UIBarButtonItemStylePlain
                                                                        target:self
                                                                        action:@selector(toggleTheme)];
    [self nameThemeButton];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                      target:self
                                                      action:@selector(makeNew)];
}

/// The button says what tapping it does.
- (void)nameThemeButton {
    BOOL dark = [WETheme isDark];
    UIBarButtonItem *button = self.navigationItem.leftBarButtonItem;
    button.title = dark ? @"Light" : @"Dark";
    button.accessibilityLabel = dark ? @"Use the light theme" : @"Use the dark theme";
}

/// Light or dark (D23). Documents opened from now on take the new look.
- (void)toggleTheme {
    [WETheme setDark:![WETheme isDark]];
    [self nameThemeButton];
    self.tableView.backgroundColor = [WETheme pageColor];
    [self.tableView reloadData];
}

/// A new, empty document (PLAN.md task 5.8).
- (void)makeNew {
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:@"New document"
                                            message:nil
                                     preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"Name";
        field.autocapitalizationType = UITextAutocapitalizationTypeSentences;
    }];
    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel"
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Create"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
                                                NSString *name =
                                                    weakAlert.textFields.firstObject.text;
                                                NSString *made = [self->_store
                                                    addDocument:WEBlankDocument()
                                                          title:name.length ? name : @"Untitled"];
                                                if (!made)
                                                    [self say:@"The document could not be made."];
                                                [self reload];
                                            }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self takeInbox];
}

- (void)takeInbox {
    [self takeDocxInbox];
    [self convertInbox];
}

- (void)takeDocxInbox {
    NSArray<NSString *> *refused = [_store importFolder:kInbox];
    [self reload];
    if (refused.count)
        [self say:[refused componentsJoinedByString:@"\n"]];
}

- (void)importFile:(NSString *)path {
    if (WEIsConvertible(path.lastPathComponent)) {
        // Read now: the caller removes the file when this returns.
        [self convert:[NSData dataWithContentsOfFile:path] name:path.lastPathComponent finished:nil];
        return;
    }
    NSString *why = nil;
    if (![_store importFile:path message:&why])
        [self say:why];
    [self reload];
}

- (void)say:(NSString *)message {
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:@"Not opened"
                                            message:message
                                     preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK"
                                              style:UIAlertActionStyleDefault
                                            handler:nil]];
    [self show:alert];
}

/// Alerts wait their turn: UIKit shows one at a time, and none while a document is open.
- (void)show:(UIAlertController *)alert {
    [_alerts addObject:alert];
    [self showNext];
}

- (void)showNext {
    if (!_alerts.count || !self.view.window)
        return; // viewDidAppear: tries again
    if (self.presentedViewController) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
                           [self showNext];
                       });
        return;
    }
    UIAlertController *alert = _alerts.firstObject;
    [_alerts removeObjectAtIndex:0];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self showNext];
}

/// The title says when files are being converted.
- (void)showProgress {
    self.title = _converting.count
                     ? [NSString stringWithFormat:@"Converting %@...", [_converting anyObject]]
                     : @"Documents";
}

/// Converts an .odt or .rtf in the background (D28, D30, D31): a big file takes seconds, and iOS
/// stops an app that keeps the main thread busy. `finished` runs on the main thread with the new
/// document's identifier, or nil once the refusal has been shown.
- (void)convert:(NSData *)data
           name:(NSString *)name
       finished:(void (^)(NSString *identifier))finished {
    [_converting addObject:name];
    [self showProgress];
    dispatch_async(_queue, ^{
        NSString *report = nil, *why = @"The file could not be read.";
        NSData *docx = data ? WEConvertToDocx(data, name, &report, &why) : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            [self->_converting removeObject:name];
            [self showProgress];
            NSString *identifier =
                docx ? [self->_store addConverted:docx
                                            title:[name stringByDeletingPathExtension]
                                           source:data
                                        extension:name.pathExtension]
                     : nil;
            NSString *problem =
                docx ? @"The document could not be stored. The iPad may be full." : why;
            [self reload];
            if (identifier)
                [self warnConverted:name identifier:identifier report:report];
            else
                [self say:[NSString stringWithFormat:@"%@: %@", name, problem]];
            if (finished)
                finished(identifier);
        });
    });
}

/// The warning after every conversion (D31).
- (void)warnConverted:(NSString *)name
           identifier:(NSString *)identifier
               report:(NSString *)report {
    NSString *copy = [[name stringByDeletingPathExtension] stringByAppendingPathExtension:@"docx"];
    NSMutableString *message = [NSMutableString
        stringWithFormat:@"You are editing a new copy, %@. The original %@ is kept with it, "
                         @"unchanged.",
                         copy, name];
    if (report.length)
        [message appendFormat:@"\n\n%@", report];
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:[NSString stringWithFormat:@"Converted from %@", name]
                         message:message
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Not now"
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Open"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
                                                [self openDocument:identifier];
                                            }]];
    [self show:alert];
}

- (void)openDocument:(NSString *)identifier {
    for (WEStoredDocument *document in _documents)
        if ([document.identifier isEqualToString:identifier]) {
            WEReaderViewController *reader =
                [[WEReaderViewController alloc] initWithStore:_store document:document];
            [self.navigationController pushViewController:reader animated:YES];
            return;
        }
}

/// The .odt and .rtf files that came over USB: each one converted, then removed from the Inbox,
/// or renamed "….refused" so it is reported once.
- (void)convertInbox {
    for (NSString *path in [_store convertiblesInFolder:kInbox]) {
        NSString *name = path.lastPathComponent;
        if ([_converting containsObject:name])
            continue;
        [self convert:[NSData dataWithContentsOfFile:path]
                 name:name
             finished:^(NSString *identifier) {
                 NSFileManager *files = [NSFileManager defaultManager];
                 if (identifier)
                     [files removeItemAtPath:path error:NULL];
                 else
                     [files moveItemAtPath:path
                                    toPath:[path stringByAppendingString:@".refused"]
                                     error:NULL];
             }];
    }
}

- (void)reload {
    _documents = [_store documents];
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return _documents.count;
}

- (NSString *)tableView:(UITableView *)table titleForFooterInSection:(NSInteger)section {
    return _documents.count ? nil
                            : @"No documents yet. Send a .docx, .odt or .rtf from the PC with push-doc.sh, or use "
                              @"\"Open in Word Editor\" in Mail or Files.";
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell =
        [table dequeueReusableCellWithIdentifier:@"document"]
            ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                      reuseIdentifier:@"document"];
    WEStoredDocument *document = _documents[path.row];
    cell.textLabel.font = WEListFont();
    cell.detailTextLabel.font = WEListDetailFont();
    cell.backgroundColor = [WETheme pageColor];
    cell.textLabel.textColor = [WETheme textColor];
    cell.detailTextLabel.textColor = [WETheme secondaryTextColor];
    cell.textLabel.text = document.title;
    cell.detailTextLabel.text = [NSDateFormatter localizedStringFromDate:document.date
                                                               dateStyle:NSDateFormatterMediumStyle
                                                               timeStyle:NSDateFormatterShortStyle];
    cell.accessoryType = UITableViewCellAccessoryDetailButton;
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    WEReaderViewController *reader =
        [[WEReaderViewController alloc] initWithStore:_store document:_documents[path.row]];
    [self.navigationController pushViewController:reader animated:YES];
}

/// The (i) button renames.
- (void)tableView:(UITableView *)table
    accessoryButtonTappedForRowWithIndexPath:(NSIndexPath *)path {
    WEStoredDocument *document = _documents[path.row];
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:@"Rename"
                                            message:nil
                                     preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = document.title;
        field.clearButtonMode = UITextFieldViewModeAlways;
    }];
    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel"
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    [alert addAction:[UIAlertAction
                         actionWithTitle:@"Rename"
                                   style:UIAlertActionStyleDefault
                                 handler:^(UIAlertAction *action) {
                                     NSString *title = weakAlert.textFields.firstObject.text;
                                     if (title.length)
                                         [self->_store renameDocument:document.identifier to:title];
                                     [self reload];
                                 }]];
    [self presentViewController:alert animated:YES completion:nil];
}

/// Swipe to delete, with a question first: the copy in the app is gone for good.
- (void)tableView:(UITableView *)table
    commitEditingStyle:(UITableViewCellEditingStyle)style
     forRowAtIndexPath:(NSIndexPath *)path {
    WEStoredDocument *document = _documents[path.row];
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:[NSString stringWithFormat:@"Delete \"%@\"?", document.title]
                         message:@"Word Editor's copy and its original will be removed."
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel"
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Delete"
                                              style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction *action) {
                                                [self->_store removeDocument:document.identifier];
                                                [self reload];
                                            }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
