#import "WEType.h"

static UIFont *AtMost(UIFont *font, CGFloat size) {
    return font.pointSize > size ? [font fontWithSize:size] : font;
}

UIFont *WEListFont(void) {
    return [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
}

UIFont *WEListDetailFont(void) {
    return [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
}

UIFont *WEBarFont(void) {
    return AtMost(WEListFont(), 24);
}

UIFont *WEBarSmallFont(void) {
    return AtMost([UIFont preferredFontForTextStyle:UIFontTextStyleFootnote], 20);
}
