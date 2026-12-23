#import "WEHeaderFooter.h"
#import "WEElement.h"

@implementation WEHeaderFooterReference
@synthesize section = _section, type = _type, footer = _footer, relationship = _relationship;
@end

static void AddReferences(WEElement *settings, NSUInteger section, NSMutableArray *references,
                          NSMutableSet *seen) {
    for (WEElement *child in settings.children) {
        BOOL footer = [child.name isEqualToString:@"w:footerReference"];
        if (!footer && ![child.name isEqualToString:@"w:headerReference"])
            continue;
        NSString *relationship = [child.attributes objectForKey:@"r:id"];
        if (!relationship || [seen containsObject:relationship])
            continue;
        [seen addObject:relationship];
        WEHeaderFooterReference *reference = [[WEHeaderFooterReference alloc] init];
        reference.section = section;
        NSString *type = [child.attributes objectForKey:@"w:type"];
        reference.type = type ? type : @"default";
        reference.footer = footer;
        reference.relationship = relationship;
        [references addObject:reference];
    }
}

NSArray<WEHeaderFooterReference *> *WEHeaderFooterReferences(NSArray<WEParagraph *> *paragraphs) {
    NSMutableArray *references = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    NSData *mark = [@"w:sectPr" dataUsingEncoding:NSUTF8StringEncoding];
    NSUInteger section = 0;
    for (WEParagraph *p in paragraphs) {
        // A section ends in a paragraph's properties, or with the body's last block.
        NSData *bytes = p.lock == WELockNotParagraph ? p.original : p.properties;
        if (!bytes || [bytes rangeOfData:mark options:0 range:NSMakeRange(0, bytes.length)]
                              .location == NSNotFound)
            continue;
        WEElement *root = [WEElement rootOfData:bytes];
        WEElement *settings =
            [root.name isEqualToString:@"w:sectPr"] ? root : [root child:@"w:sectPr"];
        if (!settings)
            continue;
        section++;
        AddReferences(settings, section, references, seen);
    }
    return references;
}

@implementation WEHeaderFooter

@synthesize data = _data, footer = _footer, paragraphs = _paragraphs;

+ (instancetype)headerFooterWithData:(NSData *)data {
    WEElement *root = [WEElement rootOfData:data];
    BOOL footer = [root.name isEqualToString:@"w:ftr"];
    if (!root || (!footer && ![root.name isEqualToString:@"w:hdr"]))
        return nil;
    NSMutableArray *paragraphs = [NSMutableArray array];
    NSMutableArray *ranges = [NSMutableArray array];
    for (WEElement *block in root.children) {
        [paragraphs addObject:[WEParagraph paragraphWithData:[data subdataWithRange:block.range]]];
        [ranges addObject:[NSValue valueWithRange:block.range]];
    }
    WEHeaderFooter *part = [[WEHeaderFooter alloc] init];
    part->_data = data;
    part->_footer = footer;
    part->_paragraphs = paragraphs;
    part->_blockRanges = ranges;
    if (ranges.count) {
        NSRange first = [[ranges objectAtIndex:0] rangeValue];
        NSRange last = [[ranges lastObject] rangeValue];
        part->_content = NSMakeRange(first.location, NSMaxRange(last) - first.location);
    } else {
        part->_content = NSMakeRange(WEEndTagStart(data, root.range), 0);
    }
    return part;
}

- (NSString *)text {
    NSMutableArray *texts = [NSMutableArray arrayWithCapacity:_paragraphs.count];
    for (WEParagraph *p in _paragraphs)
        [texts addObject:p.text];
    return [texts componentsJoinedByString:@"\n"];
}

- (NSData *)dataWithParagraphs:(NSArray<WEParagraph *> *)paragraphs {
    if (!paragraphs.count || _content.location == NSNotFound)
        return nil;
    return WEBlocksReplaced(_data, _blockRanges, _content, paragraphs);
}

@end
