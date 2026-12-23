// Light or dark (PLAN.md D23). Only what is shown changes: a document's own colours are made
// readable on a dark page, on screen only, and never written to the file (as with fonts, D11).
// Changed with the button on the Documents screen; a document opened before keeps its look until
// it is opened again. Safe to read from any thread.
#import <UIKit/UIKit.h>

@interface WETheme : NSObject

+ (BOOL)isDark;
+ (void)setDark:(BOOL)dark;

/// Bars and lists made later, and the navigation bar now. Call at launch and after a change.
+ (void)applyToApp;

+ (UIColor *)pageColor;           ///< behind the document and the lists
+ (UIColor *)textColor;           ///< text with no colour of its own
+ (UIColor *)secondaryTextColor;  ///< dates, the match count
+ (UIColor *)barColor;            ///< formatting and find bars
+ (UIColor *)noteTextColor;       ///< drawn words: notes, page breaks, text boxes
+ (UIColor *)noteBackgroundColor; ///< behind locked text and drawn words
+ (UIColor *)hiddenTextColor;     ///< hidden text, shown faintly
+ (UIColor *)gridColor;           ///< table lines

/// A colour from the document, made readable on the page. Light theme: unchanged.
+ (UIColor *)readable:(UIColor *)color;
/// A highlight from the document, softened so light text stays readable. Light theme: unchanged.
+ (UIColor *)highlight:(UIColor *)color;

+ (UIKeyboardAppearance)keyboard;

@end
