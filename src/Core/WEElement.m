#import "WEElement.h"

#import "WEXMLScanner.h"

static NSString *Text(const uint8_t *b, size_t start, size_t length) {
    NSString *text = [[NSString alloc] initWithBytes:b + start
                                              length:length
                                            encoding:NSUTF8StringEncoding];
    return text ? text : @"";
}

@implementation WEElement

@synthesize name = _name, attributes = _attributes, children = _children, range = _range;

static WEElement *Element(const uint8_t *b, const WEXMLToken *t) {
    WEElement *element = [[WEElement alloc] init];
    element.name = Text(b, t->nameStart, t->nameLength);
    element.children = [NSMutableArray array];
    element.range = NSMakeRange(t->start, t->end - t->start);
    NSMutableDictionary *attributes = [NSMutableDictionary dictionary];
    size_t cursor = 0;
    WEXMLAttribute a;
    while (WEXMLNextAttribute(b, t, &cursor, &a)) {
        NSMutableData *value = [NSMutableData dataWithLength:a.valueLength];
        size_t length = 0;
        if (WEXMLDecode(b, a.valueStart, a.valueLength, (uint8_t *)value.mutableBytes, &length))
            [attributes setObject:Text((const uint8_t *)value.bytes, 0, length)
                           forKey:Text(b, a.nameStart, a.nameLength)];
    }
    element.attributes = attributes;
    return element;
}

+ (instancetype)rootOfData:(NSData *)data {
    if (!data.length)
        return nil;
    const uint8_t *b = (const uint8_t *)data.bytes;
    WEXMLScanner *scanner =
        (WEXMLScanner *)[[NSMutableData dataWithLength:sizeof *scanner] mutableBytes];
    WEXMLScannerInit(scanner, b, data.length);
    NSMutableArray *open = [NSMutableArray array];
    WEElement *root = nil;
    WEXMLToken t;
    WEXMLTokenKind kind;
    while ((kind = WEXMLScannerNext(scanner, &t)) != WEXMLTokenEnd) {
        if (kind == WEXMLTokenError)
            return nil;
        if (kind == WEXMLTokenStartTag) {
            WEElement *element = Element(b, &t);
            if (open.count)
                [[(WEElement *)[open lastObject] children] addObject:element];
            else
                root = element;
            if (!t.selfClosing)
                [open addObject:element];
        } else if (kind == WEXMLTokenEndTag) {
            WEElement *element = [open lastObject];
            element.range = NSMakeRange(element.range.location, t.end - element.range.location);
            [open removeLastObject];
        }
    }
    return root;
}

- (WEElement *)child:(NSString *)name {
    for (WEElement *child in _children)
        if ([child.name isEqualToString:name])
            return child;
    return nil;
}

- (NSString *)valueOf:(NSString *)name {
    return [[self child:name].attributes objectForKey:@"w:val"];
}

@end
