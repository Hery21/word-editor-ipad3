#import "WEMemoryLog.h"

#import <UIKit/UIKit.h>
#include <mach/mach.h>

static NSString *const kPath = @"/var/mobile/Media/WordEditor/memory.txt";
static const NSTimeInterval kEvery = 30;
static const unsigned long long kMaxBytes = 512 * 1024; // about 30 hours of lines, then start over

@implementation WEMemoryLog {
    NSDateFormatter *_time;
}

+ (void)start {
    static WEMemoryLog *running;
    if (!running)
        running = [[WEMemoryLog alloc] init];
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _time = [[NSDateFormatter alloc] init];
        _time.dateFormat = @"yyyy-MM-dd HH:mm:ss";
        NSFileManager *files = [NSFileManager defaultManager];
        [files createDirectoryAtPath:[kPath stringByDeletingLastPathComponent]
            withIntermediateDirectories:YES
                             attributes:nil
                                  error:NULL];
        if ([[files attributesOfItemAtPath:kPath error:NULL] fileSize] > kMaxBytes)
            [files removeItemAtPath:kPath error:NULL];
        [self write:@"start"];
        // The timer keeps this object alive, which is what we want: it lives as long as the app.
        [NSTimer scheduledTimerWithTimeInterval:kEvery
                                         target:self
                                       selector:@selector(tick)
                                       userInfo:nil
                                        repeats:YES];
        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        [center addObserver:self
                   selector:@selector(warning)
                       name:UIApplicationDidReceiveMemoryWarningNotification
                     object:nil];
        [center addObserver:self
                   selector:@selector(background)
                       name:UIApplicationDidEnterBackgroundNotification
                     object:nil];
        [center addObserver:self
                   selector:@selector(foreground)
                       name:UIApplicationWillEnterForegroundNotification
                     object:nil];
    }
    return self;
}

- (void)tick {
    [self write:@"every 30 s"];
}

- (void)warning {
    [self write:@"MEMORY WARNING"];
}

- (void)background {
    [self write:@"to background"];
}

- (void)foreground {
    [self write:@"to front"];
}

/// One line: the time, what happened, memory in use now and the most it has been since launch.
- (void)write:(NSString *)event {
    struct mach_task_basic_info info;
    mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
    double now = 0, peak = 0;
    if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO, (task_info_t)&info, &count) ==
        KERN_SUCCESS) {
        now = info.resident_size / 1048576.0;
        peak = info.resident_size_max / 1048576.0;
    }
    NSString *line = [NSString stringWithFormat:@"%@  resident %.1f MB  peak %.1f MB  %@",
                                                [_time stringFromDate:[NSDate date]], now, peak,
                                                event];
    NSLog(@"WE mem %@", line);
    NSData *bytes = [[line stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
    NSFileHandle *file = [NSFileHandle fileHandleForWritingAtPath:kPath];
    if (!file) {
        [bytes writeToFile:kPath atomically:NO];
        return;
    }
    [file seekToEndOfFile];
    [file writeData:bytes];
    [file closeFile];
}

@end
