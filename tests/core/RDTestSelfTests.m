#import "RDTest.h"

RDTest(assertionsPassOnEqualValues) {
    RDAssertTrue(1 + 1 == 2);
    RDAssertEqualInt(4, 2 + 2);
    RDAssertEqualObjects(@"abc", [@"ab" stringByAppendingString:@"c"]);
}
