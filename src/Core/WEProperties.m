#import "WEProperties.h"

#import "WEElement.h"

/// The order the schema gives (PLAN.md Appendix A). Elements not listed, extensions mostly, come
/// after all of these.
static NSArray *OrderOf(NSString *container) {
    NSString *names = nil;
    if ([container isEqualToString:@"w:rPr"])
        names = @"rStyle rFonts b bCs i iCs caps smallCaps strike dstrike outline shadow emboss "
                @"imprint noProof snapToGrid vanish webHidden color spacing w kern position sz "
                @"szCs highlight u effect bdr shd fitText vertAlign rtl cs em lang "
                @"eastAsianLayout specVanish oMath rPrChange";
    else if ([container isEqualToString:@"w:pPr"])
        names = @"pStyle keepNext keepLines pageBreakBefore framePr widowControl numPr "
                @"suppressLineNumbers pBdr shd tabs suppressAutoHyphens kinsoku wordWrap "
                @"overflowPunct topLinePunct autoSpaceDE autoSpaceDN bidi adjustRightInd "
                @"snapToGrid spacing ind contextualSpacing mirrorIndents suppressOverlap jc "
                @"textDirection textAlignment textboxTightWrap outlineLvl divId cnfStyle rPr "
                @"sectPr pPrChange";
    else
        names = @"ilvl numId numberingChange ins";
    return [names componentsSeparatedByString:@" "];
}

static NSUInteger Rank(NSArray *order, NSString *name) {
    if (![name hasPrefix:@"w:"])
        return order.count;
    return MIN([order indexOfObject:[name substringFromIndex:2]], order.count);
}

NSData *WEPropertyElement(NSData *properties, NSString *name) {
    WEElement *child = [[WEElement rootOfData:properties] child:name];
    return child ? [properties subdataWithRange:child.range] : nil;
}

NSData *WEPropertySet(NSData *properties, NSString *container, NSString *name, NSString *element) {
    NSData *new = element ? [ element dataUsingEncoding : NSUTF8StringEncoding ] : [ NSData data ];
    WEElement *root = [WEElement rootOfData:properties];
    if (properties.length && !root)
        return properties;
    if (!root.children.count) {
        if (!element)
            return nil;
        NSMutableData *out =
            [NSMutableData dataWithData:[[NSString stringWithFormat:@"<%@>", container]
                                            dataUsingEncoding:NSUTF8StringEncoding]];
        [out appendData:new];
        [out appendData:[[NSString stringWithFormat:@"</%@>", container]
                            dataUsingEncoding:NSUTF8StringEncoding]];
        return out;
    }
    NSMutableData *out = [NSMutableData dataWithData:properties];
    WEElement *old = [root child:name];
    if (old) {
        if (!element && root.children.count == 1)
            return nil;
        [out replaceBytesInRange:old.range withBytes:new.bytes length:new.length];
        return out;
    }
    if (!element)
        return properties;
    NSArray *order = OrderOf(container);
    NSUInteger rank = Rank(order, name);
    // Before the first child that belongs later, or else before the container's end tag.
    NSUInteger at = 0;
    for (WEElement *child in root.children) {
        if (Rank(order, child.name) > rank) {
            at = child.range.location;
            break;
        }
    }
    if (!at) {
        NSRange last = [(WEElement *)[root.children lastObject] range];
        at = NSMaxRange(last);
    }
    [out replaceBytesInRange:NSMakeRange(at, 0) withBytes:new.bytes length:new.length];
    return out;
}
