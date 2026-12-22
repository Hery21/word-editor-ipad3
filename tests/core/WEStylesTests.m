#import "RDTest.h"
#import "WENumbering.h"
#import "WEStyles.h"

#include <string.h>

// The XML fixtures read better laid out by hand.
// clang-format off

static NSData *Bytes(const char *text) {
    return [NSData dataWithBytes:text length:strlen(text)];
}

#define STYLE(type, id, extra) "<w:style w:type=\"" type "\" w:styleId=\"" id "\">" extra "</w:style>"
#define VAL(name, v) "<w:" name " w:val=\"" v "\"/>"

static const char *Styles =
    "<w:styles xmlns:w=\"urn:w\">"
    "<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:asciiTheme=\"minorHAnsi\"/>" VAL("sz", "22")
    "</w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after=\"160\" w:line=\"259\" "
    "w:lineRule=\"auto\"/></w:pPr></w:pPrDefault></w:docDefaults>"
    "<w:style w:type=\"paragraph\" w:default=\"1\" w:styleId=\"Normal\">" VAL("name", "Normal")
    "</w:style>"
    STYLE("paragraph", "Heading1", VAL("name", "heading 1") VAL("basedOn", "Normal")
          "<w:pPr>" VAL("outlineLvl", "0") "<w:spacing w:before=\"240\"/></w:pPr>"
          "<w:rPr><w:rFonts w:asciiTheme=\"majorHAnsi\"/><w:b/>" VAL("sz", "32")
          VAL("color", "2F5496") "</w:rPr>")
    STYLE("paragraph", "Sub", VAL("basedOn", "Heading1") "<w:rPr>" VAL("sz", "26") "</w:rPr>")
    STYLE("character", "Strong", VAL("name", "Strong") "<w:rPr><w:b/><w:i/></w:rPr>")
    STYLE("paragraph", "Loop", VAL("basedOn", "Loop2") "<w:rPr><w:i/></w:rPr>")
    STYLE("paragraph", "Loop2", VAL("basedOn", "Loop"))
    STYLE("paragraph", "List", "<w:pPr><w:numPr>" VAL("numId", "5")
          "</w:numPr><w:ind w:left=\"100\"/></w:pPr>")
    "</w:styles>";

static const char *Theme =
    "<a:theme xmlns:a=\"urn:a\"><a:themeElements><a:fontScheme><a:majorFont>"
    "<a:latin typeface=\"Calibri Light\"/></a:majorFont><a:minorFont><a:latin "
    "typeface=\"Calibri\"/></a:minorFont></a:fontScheme></a:themeElements></a:theme>";

static WEStyles *Sample(void) {
    return [WEStyles stylesWithData:Bytes(Styles) theme:Bytes(Theme)];
}

RDTest(stylesApplyDefaultsThenTheStyleChainThenDirectFormatting) {
    WEStyles *styles = Sample();
    WELook *plain = [styles lookForRun:nil paragraph:nil];
    RDAssertEqualObjects(@"Calibri", plain.font);
    RDAssertEqualInt(22, plain.halfPoints);
    RDAssertTrue(!plain.bold && !plain.color);
    NSData *sub = Bytes("<w:pPr><w:pStyle w:val=\"Sub\"/></w:pPr>");
    WELook *heading = [styles lookForRun:nil paragraph:sub];
    RDAssertEqualObjects(@"Calibri Light", heading.font);
    RDAssertEqualInt(26, heading.halfPoints);
    RDAssertTrue(heading.bold);
    RDAssertEqualObjects(@"2F5496", heading.color);
    WELook *direct = [styles lookForRun:Bytes("<w:rPr><w:rFonts w:ascii=\"Georgia\"/>"
                                              "<w:b w:val=\"0\"/><w:u w:val=\"single\"/>"
                                              "<w:color w:val=\"auto\"/><w:vertAlign "
                                              "w:val=\"superscript\"/><w:highlight w:val=\"yellow\"/>"
                                              "<w:strike/><w:caps w:val=\"true\"/></w:rPr>")
                              paragraph:sub];
    RDAssertEqualObjects(@"Georgia", direct.font);
    RDAssertTrue(!direct.bold && direct.underline && direct.strike && direct.caps);
    RDAssertTrue(direct.color == nil);
    RDAssertEqualInt(1, direct.verticalAlign);
    RDAssertEqualObjects(@"yellow", direct.highlight);
}

RDTest(stylesToggleACharacterStyleAgainstTheParagraphStyle) {
    // Bold on bold turns bold off, as Word does; italic from one side stays.
    NSData *strong = Bytes("<w:rPr><w:rStyle w:val=\"Strong\"/></w:rPr>");
    WELook *inHeading = [Sample() lookForRun:strong
                                   paragraph:Bytes("<w:pPr><w:pStyle w:val=\"Heading1\"/></w:pPr>")];
    RDAssertTrue(!inHeading.bold);
    RDAssertTrue(inHeading.italic);
    RDAssertTrue([Sample() lookForRun:strong paragraph:nil].bold);
}

RDTest(stylesSurviveLoopsUnknownNamesAndMissingParts) {
    RDAssertTrue([Sample() lookForRun:nil
                            paragraph:Bytes("<w:pPr><w:pStyle w:val=\"Loop\"/></w:pPr>")].italic);
    RDAssertEqualInt(22, [Sample() lookForRun:nil
                                    paragraph:Bytes("<w:pPr><w:pStyle w:val=\"Nope\"/></w:pPr>")]
                             .halfPoints);
    WEStyles *empty = [WEStyles stylesWithData:Bytes("<broken") theme:nil];
    RDAssertEqualInt(0, [empty lookForRun:nil paragraph:nil].halfPoints);
    RDAssertEqualObjects(@"left", [empty layoutForParagraph:nil listLevel:nil].alignment);
}

RDTest(stylesGiveParagraphLayout) {
    WEStyles *styles = Sample();
    WEParagraphLook *look = [styles
        layoutForParagraph:Bytes("<w:pPr><w:pStyle w:val=\"Sub\"/><w:pageBreakBefore/>"
                                 "<w:spacing w:after=\"0\"/><w:ind w:left=\"720\" w:right=\"10\" "
                                 "w:hanging=\"360\"/><w:jc w:val=\"both\"/></w:pPr>")
                 listLevel:nil];
    RDAssertEqualInt(240, look.spaceBefore);
    RDAssertEqualInt(0, look.spaceAfter);
    RDAssertEqualInt(259, look.line);
    RDAssertTrue(!look.lineIsExact && look.pageBreakBefore);
    RDAssertEqualInt(720, look.indentLeft);
    RDAssertEqualInt(10, look.indentRight);
    RDAssertEqualInt(-360, look.indentFirst);
    RDAssertEqualObjects(@"both", look.alignment);
    RDAssertEqualInt(0, look.outlineLevel);
    WEParagraphLook *normal = [styles layoutForParagraph:nil listLevel:nil];
    RDAssertEqualInt(160, normal.spaceAfter);
    RDAssertEqualInt(-1, normal.outlineLevel);
    RDAssertEqualInt(0, normal.numberingId);
}

RDTest(stylesPutListIndentsBetweenTheStyleAndTheParagraph) {
    WEStyles *styles = Sample();
    WEElement *level = [WEElement rootOfData:Bytes("<w:pPr><w:ind w:left=\"500\" "
                                                   "w:hanging=\"250\"/></w:pPr>")];
    NSData *list = Bytes("<w:pPr><w:pStyle w:val=\"List\"/></w:pPr>");
    WEParagraphLook *look = [styles layoutForParagraph:list listLevel:level];
    RDAssertEqualInt(5, look.numberingId);
    RDAssertEqualInt(500, look.indentLeft);
    RDAssertEqualInt(-250, look.indentFirst);
    look = [styles layoutForParagraph:Bytes("<w:pPr><w:pStyle w:val=\"List\"/><w:numPr>"
                                            "<w:ilvl w:val=\"2\"/></w:numPr>"
                                            "<w:ind w:left=\"900\"/></w:pPr>")
                            listLevel:level];
    RDAssertEqualInt(5, look.numberingId);
    RDAssertEqualInt(2, look.numberingLevel);
    RDAssertEqualInt(900, look.indentLeft);
}

RDTest(stylesListTheParagraphStylesByName) {
    NSArray *ids = [Sample() paragraphStyleIds];
    RDAssertTrue([ids containsObject:@"Heading1"] && ![ids containsObject:@"Strong"]);
    RDAssertEqualObjects(@"heading 1", [Sample() nameOfStyle:@"Heading1"]);
    RDAssertEqualObjects(@"Sub", [Sample() nameOfStyle:@"Sub"]);
}

#define LVL(i, start, fmt, text, extra) \
    "<w:lvl w:ilvl=\"" i "\">" VAL("start", start) VAL("numFmt", fmt) VAL("lvlText", text) extra "</w:lvl>"

static const char *Numbering =
    "<w:numbering xmlns:w=\"urn:w\">"
    "<w:abstractNum w:abstractNumId=\"0\">"
    LVL("0", "1", "decimal", "%1.", "<w:pPr><w:ind w:left=\"720\"/></w:pPr>")
    LVL("1", "1", "lowerLetter", "%1.%2)", "")
    LVL("2", "4", "upperRoman", "%3", "")
    "</w:abstractNum>"
    "<w:abstractNum w:abstractNumId=\"1\">"
    LVL("0", "1", "bullet", "\xE2\x80\xA2", "<w:rPr><w:rFonts w:ascii=\"Symbol\"/></w:rPr>")
    LVL("1", "27", "upperLetter", "%2", "")
    LVL("2", "14", "lowerRoman", "%3", "")
    LVL("3", "7", "decimalZero", "%4", "")
    LVL("4", "1", "upperLetter", "%5.%2", "<w:isLgl/>")
    LVL("5", "1", "none", "-", "")
    "</w:abstractNum>"
    "<w:num w:numId=\"1\">" VAL("abstractNumId", "0") "</w:num>"
    "<w:num w:numId=\"2\">" VAL("abstractNumId", "1") "</w:num>"
    "<w:num w:numId=\"3\">" VAL("abstractNumId", "0")
    "<w:lvlOverride w:ilvl=\"0\">" VAL("startOverride", "10") "</w:lvlOverride></w:num>"
    "</w:numbering>";

static NSString *Next(WENumbering *n, int list, int level) {
    return [n nextLabelForList:list level:level];
}

RDTest(numberingCountsLevelsAndRestartsDeeperOnes) {
    WENumbering *n = [WENumbering numberingWithData:Bytes(Numbering)];
    RDAssertEqualObjects(@"1.", Next(n, 1, 0));
    RDAssertEqualObjects(@"1.a)", Next(n, 1, 1));
    RDAssertEqualObjects(@"1.b)", Next(n, 1, 1));
    RDAssertEqualObjects(@"IV", Next(n, 1, 2));
    RDAssertEqualObjects(@"2.", Next(n, 1, 0));
    RDAssertEqualObjects(@"2.a)", Next(n, 1, 1)); // started again under the new item
    RDAssertEqualObjects(@"10.", Next(n, 3, 0)); // this list restarts the shared count
    RDAssertEqualObjects(@"11.", Next(n, 3, 0));
    RDAssertEqualObjects(@"12.", Next(n, 1, 0)); // and the other goes on from there
    [n restart];
    RDAssertEqualObjects(@"1.", Next(n, 1, 0));
}

RDTest(numberingWritesTheCommonFormats) {
    WENumbering *n = [WENumbering numberingWithData:Bytes(Numbering)];
    RDAssertEqualObjects([NSString stringWithUTF8String:"\xE2\x80\xA2"], Next(n, 2, 0));
    RDAssertEqualObjects(@"AA", Next(n, 2, 1));
    RDAssertEqualObjects(@"xiv", Next(n, 2, 2));
    RDAssertEqualObjects(@"07", Next(n, 2, 3));
    RDAssertEqualObjects(@"1.27", Next(n, 2, 4)); // "legal" style shows every level in figures
    RDAssertEqualObjects(@"-", Next(n, 2, 5));
    RDAssertEqualObjects(@"", Next(n, 9, 0));
    RDAssertEqualObjects(@"", Next(n, 2, 8));
    RDAssertEqualObjects(@"", Next(n, 2, -1));
    RDAssertEqualObjects(@"", [[WENumbering numberingWithData:nil] nextLabelForList:1 level:0]);
    RDAssertEqualObjects(@"720", [[[n paragraphPropertiesOfList:1 level:0] child:@"w:ind"].attributes
                                     objectForKey:@"w:left"]);
    RDAssertTrue([[n runPropertiesOfList:2 level:0] child:@"w:rFonts"] != nil);
    RDAssertTrue([n paragraphPropertiesOfList:9 level:0] == nil);
}

RDTest(stylesWorkOutEachFormattingOnce) {
    // A long document repeats a few hundred formats thousands of times.
    WEStyles *styles = Sample();
    const char *run = "<w:rPr><w:i/></w:rPr>", *paragraph = "<w:pPr><w:pStyle w:val=\"Sub\"/></w:pPr>";
    WELook *first = [styles lookForRun:Bytes(run) paragraph:Bytes(paragraph)];
    RDAssertTrue(first == [styles lookForRun:Bytes(run) paragraph:Bytes(paragraph)]);
    RDAssertTrue(first != [styles lookForRun:Bytes(run) paragraph:nil]);
    RDAssertTrue(first != [styles lookForRun:nil paragraph:Bytes(paragraph)]);
    RDAssertTrue([styles lookForRun:nil paragraph:nil] == [styles lookForRun:nil paragraph:nil]);
}
