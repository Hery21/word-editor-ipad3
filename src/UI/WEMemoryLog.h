// How much memory the app uses, for the one-hour test (PLAN.md task 6.2). Every 30 seconds, and
// on memory warnings and trips to the background, one line goes to
// /var/mobile/Media/WordEditor/memory.txt and to the log as "WE mem ...".
#import <Foundation/Foundation.h>

@interface WEMemoryLog : NSObject

/// Starts the log; once at launch is enough, later calls do nothing.
+ (void)start;

@end
