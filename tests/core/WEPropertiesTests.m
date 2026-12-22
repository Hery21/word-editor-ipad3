#import "RDTest.h"
#import "WEElement.h"
#import "WEProperties.h"

#include <string.h>

static NSData *Bytes(const char *text) {
    return [NSData dataWithBytes:text length:strlen(text)];
}

static NSString *Set(const char *properties, NSString *container, NSString *name,
                     NSString *element) {
    NSData *out = WEPropertySet(properties ? Bytes(properties) : nil, container, name, element);
    if (!out)
        return nil;
    return [[[NSString alloc] initWithData:out encoding:NSUTF8StringEncoding] autorelease];
}

RDTest(elementTreeReadsNamesAttributesAndRanges) {
    const char *xml = "<?xml version=\"1.0\"?><a x=\"1&amp;2\"><b w:val=\"v\"/><c><d/></c></a>";
    WEElement *root = [WEElement rootOfData:Bytes(xml)];
    RDAssertEqualObjects(@"a", root.name);
    RDAssertEqualObjects(@"1&2", [root.attributes objectForKey:@"x"]);
    RDAssertEqualInt(2, root.children.count);
    RDAssertEqualObjects(@"v", [root valueOf:@"b"]);
    RDAssertTrue([root valueOf:@"zz"] == nil);
    RDAssertEqualInt(1, [[[root child:@"c"] children] count]);
    RDAssertEqualInt(strlen("<c><d/></c>"), [[root child:@"c"] range].length);
    RDAssertTrue([WEElement rootOfData:Bytes("<a><b></a>")] == nil);
    RDAssertTrue([WEElement rootOfData:nil] == nil);
}

RDTest(propertiesAreInsertedInSchemaOrder) {
    RDAssertEqualObjects(@"<w:rPr><w:b/></w:rPr>", Set(NULL, @"w:rPr", @"w:b", @"<w:b/>"));
    RDAssertEqualObjects(@"<w:rPr><w:rFonts w:ascii=\"A\"/><w:b/><w:sz w:val=\"20\"/></w:rPr>",
                         Set("<w:rPr><w:rFonts w:ascii=\"A\"/><w:sz w:val=\"20\"/></w:rPr>",
                             @"w:rPr", @"w:b", @"<w:b/>"));
    RDAssertEqualObjects(
        @"<w:rPr><w:b/><w:u w:val=\"single\"/><w14:x/></w:rPr>",
        Set("<w:rPr><w:b/><w14:x/></w:rPr>", @"w:rPr", @"w:u", @"<w:u w:val=\"single\"/>"));
    RDAssertEqualObjects(
        @"<w:pPr><w:pStyle w:val=\"a\"/><w:jc w:val=\"center\"/><w:rPr/><w:sectPr/></w:pPr>",
        Set("<w:pPr><w:pStyle w:val=\"a\"/><w:rPr/><w:sectPr/></w:pPr>", @"w:pPr", @"w:jc",
            @"<w:jc w:val=\"center\"/>"));
    RDAssertEqualObjects(@"<w:numPr><w:ilvl w:val=\"1\"/><w:numId w:val=\"2\"/></w:numPr>",
                         Set("<w:numPr><w:numId w:val=\"2\"/></w:numPr>", @"w:numPr", @"w:ilvl",
                             @"<w:ilvl w:val=\"1\"/>"));
}

RDTest(propertiesAreReplacedAndRemovedAlone) {
    const char *p = "<w:rPr><w:b w:val=\"0\"/> <w:i/></w:rPr>";
    RDAssertEqualObjects(@"<w:rPr><w:b/> <w:i/></w:rPr>", Set(p, @"w:rPr", @"w:b", @"<w:b/>"));
    RDAssertEqualObjects(@"<w:rPr> <w:i/></w:rPr>", Set(p, @"w:rPr", @"w:b", nil));
    RDAssertEqualObjects(@"<w:rPr><w:b w:val=\"0\"/> <w:i/></w:rPr>",
                         Set(p, @"w:rPr", @"w:u", nil));
    RDAssertTrue(Set("<w:rPr><w:b/></w:rPr>", @"w:rPr", @"w:b", nil) == nil);
    RDAssertTrue(Set("<w:rPr/>", @"w:rPr", @"w:b", nil) == nil);
    RDAssertTrue(Set(NULL, @"w:rPr", @"w:b", nil) == nil);
    RDAssertEqualObjects(@"<w:rPr><w:i/></w:rPr>", Set("<w:rPr/>", @"w:rPr", @"w:i", @"<w:i/>"));
    RDAssertEqualObjects(Bytes("<w:b w:val=\"0\"/>"), WEPropertyElement(Bytes(p), @"w:b"));
    RDAssertTrue(WEPropertyElement(Bytes(p), @"w:u") == nil);
    RDAssertTrue(WEPropertyElement(nil, @"w:u") == nil);
}
