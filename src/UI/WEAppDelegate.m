#import "WEAppDelegate.h"
#import "WESpeedTestViewController.h"

@implementation WEAppDelegate

- (BOOL)application:(UIApplication *)application
    didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.rootViewController = [[UINavigationController alloc]
        initWithRootViewController:[[WESpeedTestViewController alloc] init]];
    [self.window makeKeyAndVisible];
    return YES;
}

@end
