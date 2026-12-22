#import "RDTest.h"

#define RD_MAX_TESTS 1024

static struct {
    const char *name;
    void (*body)(void);
} tests[RD_MAX_TESTS];
static int testCount = 0;
static int currentFailures = 0;
static NSMutableString *currentReport = nil;

void RDTestRegister(const char *name, void (*body)(void)) {
    if (testCount == RD_MAX_TESTS) {
        fprintf(stderr, "too many tests (max %d)\n", RD_MAX_TESTS);
        exit(2);
    }
    tests[testCount].name = name;
    tests[testCount].body = body;
    testCount++;
}

void RDTestFail(const char *file, int line, NSString *message) {
    currentFailures++;
    [currentReport appendFormat:@"  %s:%d: %@\n", file, line, message];
}

NSString *RDTestDescribe(id value) {
    NSString *text = [value description];
    return text.length > 120
               ? [NSString stringWithFormat:@"%@... (%lu chars)", [text substringToIndex:120],
                                            (unsigned long)text.length]
               : text;
}

NSString *RDTestRunAll(int *failed) {
    NSMutableString *report = [NSMutableString string];
    *failed = 0;
    for (int i = 0; i < testCount; i++) {
        currentFailures = 0;
        NSMutableString *failures = [NSMutableString string];
        currentReport = failures;
        @autoreleasepool {
            tests[i].body();
        }
        currentReport = nil;
        [report
            appendFormat:@"%s %s\n%@", currentFailures ? "FAIL" : "ok  ", tests[i].name, failures];
        if (currentFailures)
            (*failed)++;
    }
    [report appendFormat:@"%d tests, %d failed\n", testCount, *failed];
    return report;
}
