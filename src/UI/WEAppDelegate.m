#import "WEAppDelegate.h"
#import "WEDocumentsViewController.h"
#import "WEMemoryLog.h"
#import "WETheme.h"
#ifdef DEVICE_TESTS
#import "RDTest.h"
#endif

@implementation WEAppDelegate {
    WEDocumentsViewController *_documents;
}

- (BOOL)application:(UIApplication *)application
    didFinishLaunchingWithOptions:(NSDictionary *)options {
[WETheme applyToApp];
self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
#ifdef DEVICE_TESTS
    self.window.rootViewController = [self testReport];
#else
    NSString *documents =
        NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    _documents =
        [[WEDocumentsViewController alloc] initWithStore:[WEDocumentStore storeAtPath:documents]];
    self.window.rootViewController =
        [[UINavigationController alloc] initWithRootViewController:_documents];
    [WEMemoryLog start];
#endif
    [self.window makeKeyAndVisible];
    return YES;
}

/// "Open in Word Editor" from another app: iOS leaves a copy that is ours to remove.
- (BOOL)application:(UIApplication *)application
            openURL:(NSURL *)url
            options:(NSDictionary<NSString *, id> *)options {
    if (!url.isFileURL || !_documents)
        return NO;
    [(UINavigationController *)self.window.rootViewController popToRootViewControllerAnimated:NO];
    [_documents importFile:url.path];
    [[NSFileManager defaultManager] removeItemAtURL:url error:NULL];
    return YES;
}

#ifdef DEVICE_TESTS
/// Runs the Core tests, shows the report and leaves it where the PC can fetch it.
- (UIViewController *)testReport {
    UIViewController *screen = [[UIViewController alloc] init];
    UITextView *text = [[UITextView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    text.editable = NO;
    text.text = @"Running the Core tests...";
    screen.view = text;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        int failed = 0;
        NSString *report = RDTestRunAll(&failed);
        NSString *folder = @"/var/mobile/Media/WordEditor";
        [[NSFileManager defaultManager] createDirectoryAtPath:folder
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:NULL];
        [report writeToFile:[folder stringByAppendingPathComponent:@"core-tests.txt"]
                 atomically:YES
                   encoding:NSUTF8StringEncoding
                      error:NULL];
        NSLog(@"WE core tests finished, %d failed", failed);
        dispatch_async(dispatch_get_main_queue(), ^{
            text.text = report;
        });
    });
    return screen;
}
#endif

@end
