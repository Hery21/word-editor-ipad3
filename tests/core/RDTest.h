// Minimal test harness. XCTest is not available on Linux, and this is all Core needs.
#import <Foundation/Foundation.h>

void RDTestRegister(const char *name, void (*body)(void));
void RDTestFail(const char *file, int line, NSString *message);
/// Runs every registered test and returns a report: one "ok"/"FAIL" line per test, the failure
/// messages, and a summary line. `failed` receives the number of failing tests.
NSString *RDTestRunAll(int *failed);
/// A value's description, shortened so a failing comparison of big data stays readable.
NSString *RDTestDescribe(id value);

#define RDTest(name)                                                                               \
    static void name(void);                                                                        \
    __attribute__((constructor)) static void name##_register(void) {                               \
        RDTestRegister(#name, name);                                                               \
    }                                                                                              \
    static void name(void)

#define RDAssertTrue(expr)                                                                         \
    do {                                                                                           \
        if (!(expr))                                                                               \
            RDTestFail(__FILE__, __LINE__, @"expected true: " #expr);                              \
    } while (0)

#define RDAssertEqualInt(expected, actual)                                                         \
    do {                                                                                           \
        long long e_ = (expected), a_ = (actual);                                                  \
        if (e_ != a_)                                                                              \
            RDTestFail(__FILE__, __LINE__,                                                         \
                       [NSString stringWithFormat:@"expected %lld, got %lld", e_, a_]);            \
    } while (0)

#define RDAssertEqualObjects(expected, actual)                                                     \
    do {                                                                                           \
        id e_ = (expected), a_ = (actual);                                                         \
        if (e_ != a_ && ![e_ isEqual:a_])                                                          \
            RDTestFail(__FILE__, __LINE__,                                                         \
                       [NSString stringWithFormat:@"expected %@, got %@", RDTestDescribe(e_),      \
                                                  RDTestDescribe(a_)]);                            \
    } while (0)
