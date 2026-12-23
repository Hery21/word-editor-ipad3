#import "WEComments.h"
#import "WEElement.h"

static NSData *Data(NSString *text) {
    return [text dataUsingEncoding:NSUTF8StringEncoding];
}

static NSString *Escaped(NSString *value) {
    NSString *out = [value stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"];
    out = [out stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"];
    out = [out stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"];
    return [out stringByReplacingOccurrencesOfString:@"\"" withString:@"&quot;"];
}

static NSData *Replaced(NSData *data, NSRange range, NSData *bytes) {
    NSMutableData *out =
        [NSMutableData dataWithData:[data subdataWithRange:NSMakeRange(0, range.location)]];
    [out appendData:bytes];
    NSUInteger after = NSMaxRange(range);
    [out appendData:[data subdataWithRange:NSMakeRange(after, data.length - after)]];
    return out;
}

@implementation WEComment

@synthesize identifier = _identifier, author = _author, initials = _initials, date = _date,
            paragraphs = _paragraphs, blockRanges = _blockRanges, range = _range,
            content = _content;

- (NSString *)text {
    NSMutableArray *texts = [NSMutableArray arrayWithCapacity:_paragraphs.count];
    for (WEParagraph *p in _paragraphs)
        [texts addObject:p.text];
    return [texts componentsJoinedByString:@"\n"];
}

@end

@implementation WEComments

@synthesize data = _data, comments = _comments;

+ (instancetype)commentsWithData:(NSData *)data {
    WEElement *root = [WEElement rootOfData:data];
    if (!root || ![root.name isEqualToString:@"w:comments"])
        return nil;
    NSMutableArray *comments = [NSMutableArray array];
    for (WEElement *element in root.children) {
        NSString *identifier = [element.attributes objectForKey:@"w:id"];
        if (![element.name isEqualToString:@"w:comment"] || !identifier)
            continue;
        WEComment *comment = [[WEComment alloc] init];
        comment.identifier = identifier;
        NSString *author = [element.attributes objectForKey:@"w:author"];
        comment.author = author ? author : @"";
        comment.initials = [element.attributes objectForKey:@"w:initials"];
        comment.date = [element.attributes objectForKey:@"w:date"];
        comment.range = element.range;
        NSMutableArray *paragraphs = [NSMutableArray array];
        NSMutableArray *ranges = [NSMutableArray array];
        for (WEElement *block in element.children) {
            [paragraphs addObject:[WEParagraph paragraphWithData:[data subdataWithRange:block.range]]];
            [ranges addObject:[NSValue valueWithRange:block.range]];
        }
        comment.paragraphs = paragraphs;
        comment.blockRanges = ranges;
        if (ranges.count) {
            NSRange first = [[ranges objectAtIndex:0] rangeValue];
            NSRange last = [[ranges lastObject] rangeValue];
            comment.content = NSMakeRange(first.location, NSMaxRange(last) - first.location);
        } else {
            comment.content = NSMakeRange(WEEndTagStart(data, element.range), 0);
        }
        [comments addObject:comment];
    }
    WEComments *all = [[WEComments alloc] init];
    all->_data = data;
    all->_comments = comments;
    all->_root = root.range;
    return all;
}

- (WEComment *)commentWithIdentifier:(NSString *)identifier {
    for (WEComment *comment in _comments)
        if ([comment.identifier isEqualToString:identifier])
            return comment;
    return nil;
}

- (NSData *)dataWithComment:(NSString *)identifier paragraphs:(NSArray<WEParagraph *> *)paragraphs {
    WEComment *comment = [self commentWithIdentifier:identifier];
    if (!comment || comment.content.location == NSNotFound || !paragraphs.count)
        return nil;
    return WEBlocksReplaced(_data, comment.blockRanges, comment.content, paragraphs);
}

- (NSData *)dataWithNewComment:(NSString *)text
                        author:(NSString *)author
                      initials:(NSString *)initials
                          date:(NSDate *)date
                    identifier:(NSString **)identifier {
    NSUInteger end = WEEndTagStart(_data, _root);
    if (end == NSNotFound)
        return nil;
    NSInteger next = 0;
    for (WEComment *comment in _comments)
        next = MAX(next, [comment.identifier integerValue] + 1);
    NSDateFormatter *format = [[NSDateFormatter alloc] init];
    format.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
    format.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    format.dateFormat = @"yyyy-MM-dd'T'HH:mm:ss'Z'";
    NSString *number = [NSString stringWithFormat:@"%ld", (long)next];
    NSMutableString *xml = [NSMutableString
        stringWithFormat:@"<w:comment w:id=\"%@\" w:author=\"%@\" w:date=\"%@\" w:initials=\"%@\">",
                         number, Escaped(author), [format stringFromDate:date], Escaped(initials)];
    NSArray *lines = [text componentsSeparatedByString:@"\n"];
    for (NSUInteger i = 0; i < lines.count; i++) {
        [xml appendString:@"<w:p><w:pPr><w:pStyle w:val=\"CommentText\"/></w:pPr>"];
        if (i == 0) // Word's mark for the comment begins its first paragraph
            [xml appendString:@"<w:r><w:rPr><w:rStyle w:val=\"CommentReference\"/></w:rPr>"
                              @"<w:annotationRef/></w:r>"];
        NSString *line = [lines objectAtIndex:i];
        if (line.length)
            [xml appendFormat:@"<w:r><w:t xml:space=\"preserve\">%@</w:t></w:r>", Escaped(line)];
        [xml appendString:@"</w:p>"];
    }
    [xml appendString:@"</w:comment>"];
    if (identifier)
        *identifier = number;
    return Replaced(_data, NSMakeRange(end, 0), Data(xml));
}

- (NSData *)dataWithoutComments:(NSSet<NSString *> *)identifiers {
    NSMutableData *out = [NSMutableData dataWithData:_data];
    for (NSUInteger i = _comments.count; i > 0; i--) { // from the end, so earlier ranges hold
        WEComment *comment = [_comments objectAtIndex:i - 1];
        if ([identifiers containsObject:comment.identifier])
            [out replaceBytesInRange:comment.range withBytes:NULL length:0];
    }
    return [out isEqualToData:_data] ? _data : out;
}

- (NSData *)dataWithoutComment:(NSString *)identifier {
    WEComment *comment = [self commentWithIdentifier:identifier];
    return comment ? Replaced(_data, comment.range, [NSData data]) : nil;
}

@end

NSString *WECommentIdOf(NSData *bytes) {
    NSData *mark = Data(@"w:comment");
    if ([bytes rangeOfData:mark options:0 range:NSMakeRange(0, bytes.length)].location == NSNotFound)
        return nil; // most markers and atoms are not comments: no need to read them
    WEElement *element = [WEElement rootOfData:bytes];
    NSString *name = element.name;
    if (![name isEqualToString:@"w:commentRangeStart"] &&
        ![name isEqualToString:@"w:commentRangeEnd"] &&
        ![name isEqualToString:@"w:commentReference"])
        return nil;
    return [element.attributes objectForKey:@"w:id"];
}

NSDictionary<NSString *, NSNumber *> *WECommentStarts(NSArray<WEParagraph *> *paragraphs) {
    NSMutableDictionary *starts = [NSMutableDictionary dictionary];
    NSData *mark = Data(@"commentRangeStart");
    for (NSUInteger i = 0; i < paragraphs.count; i++) {
        for (WEObject *marker in [[paragraphs objectAtIndex:i] markers]) {
            NSData *bytes = marker.bytes;
            if ([bytes rangeOfData:mark options:0 range:NSMakeRange(0, bytes.length)].location ==
                NSNotFound)
                continue;
            NSString *identifier = WECommentIdOf(bytes);
            if (identifier && ![starts objectForKey:identifier])
                [starts setObject:[NSNumber numberWithUnsignedInteger:i] forKey:identifier];
        }
    }
    return starts;
}

NSData *WECommentReferenceAtom(NSString *identifier) {
    return Data([NSString stringWithFormat:@"<w:commentReference w:id=\"%@\"/>", identifier]);
}
NSSet<NSString *> *WECommentIdsIn(NSArray<WEParagraph *> *paragraphs) {
    NSMutableSet *identifiers = [NSMutableSet set];
    for (WEParagraph *p in paragraphs) {
        for (WEObject *marker in p.markers) {
            NSString *identifier = WECommentIdOf(marker.bytes);
            if (identifier)
                [identifiers addObject:identifier];
        }
        for (WEObject *atom in p.atoms) {
            NSString *identifier = WECommentIdOf(atom.bytes);
            if (identifier)
                [identifiers addObject:identifier];
        }
    }
    return identifiers;
}
