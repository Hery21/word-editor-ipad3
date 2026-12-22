// The host test program. (On the iPad the app runs the same tests itself; see src/UI/main.m.)
#import "RDTest.h"

int main(void) {
    int failed = 0;
    @autoreleasepool {
        fputs(RDTestRunAll(&failed).UTF8String, stdout);
    }
    return failed ? 1 : 0;
}
