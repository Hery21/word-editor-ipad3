#import "WEAppDelegate.h"
#import "WESpeedTestViewController.h"
#ifdef DEVICE_TESTS
#import "RDTest.h"
#endif

@implementation WEAppDelegate

- (BOOL)application:(UIApplication *)application
    didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
#ifdef DEVICE_TESTS
    self.window.rootViewController = [self testReport];
#else
    self.window.rootViewController = [[UINavigationController alloc]
        initWithRootViewController:[[WESpeedTestViewController alloc] init]];
#endif
    [self.window makeKeyAndVisible];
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
