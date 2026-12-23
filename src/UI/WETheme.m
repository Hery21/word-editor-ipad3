#import "WETheme.h"

static NSString *const kKey = @"WEDarkTheme";

static UIColor *Gray(CGFloat white) {
    return [UIColor colorWithWhite:white alpha:1];
}

@implementation WETheme

+ (BOOL)isDark {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kKey];
}

+ (void)setDark:(BOOL)dark {
    [[NSUserDefaults standardUserDefaults] setBool:dark forKey:kKey];
    [self applyToApp];
}

+ (void)applyToApp {
    UIBarStyle style = [self isDark] ? UIBarStyleBlack : UIBarStyleDefault;
    [UINavigationBar appearance].barStyle = style;
    [UITableView appearance].backgroundColor = [self pageColor];
    [UITableViewCell appearance].backgroundColor = [self pageColor];
    for (UIWindow *window in [UIApplication sharedApplication].windows) {
        UIViewController *root = window.rootViewController;
        if ([root isKindOfClass:[UINavigationController class]])
            ((UINavigationController *)root).navigationBar.barStyle = style;
    }
}

+ (UIColor *)pageColor {
    return [self isDark] ? Gray(0.11) : [UIColor whiteColor];
}

+ (UIColor *)textColor {
    return [self isDark] ? Gray(0.88) : [UIColor blackColor];
}

+ (UIColor *)secondaryTextColor {
    return [self isDark] ? Gray(0.65) : [UIColor darkGrayColor];
}

+ (UIColor *)barColor {
    return [self isDark] ? Gray(0.18) : Gray(0.94);
}

+ (UIColor *)noteTextColor {
    return [self isDark] ? Gray(0.62) : [UIColor grayColor];
}

+ (UIColor *)noteBackgroundColor {
    return [self isDark] ? Gray(0.2) : Gray(0.93);
}

+ (UIColor *)hiddenTextColor {
    return [self isDark] ? Gray(0.4) : [UIColor lightGrayColor];
}

+ (UIColor *)gridColor {
    return [self isDark] ? Gray(0.4) : [UIColor lightGrayColor];
}

+ (UIColor *)readable:(UIColor *)color {
    if (!color || ![self isDark])
        return color;
    CGFloat r, g, b, a;
    if (![color getRed:&r green:&g blue:&b alpha:&a])
        return color;
    if (0.2126 * r + 0.7152 * g + 0.0722 * b >= 0.5)
        return color; // already light enough
    // Same hue, lighter: black becomes the usual text colour, dark blue a soft blue.
    CGFloat hue, saturation, brightness;
    [color getHue:&hue saturation:&saturation brightness:&brightness alpha:&a];
    return [UIColor colorWithHue:hue
                      saturation:saturation * 0.7
                      brightness:MAX(0.8, 0.9 - brightness * 0.2)
                           alpha:a];
}

+ (UIColor *)highlight:(UIColor *)color {
    return [self isDark] ? [color colorWithAlphaComponent:0.45] : color;
}

+ (UIKeyboardAppearance)keyboard {
    return [self isDark] ? UIKeyboardAppearanceDark : UIKeyboardAppearanceDefault;
}

@end
