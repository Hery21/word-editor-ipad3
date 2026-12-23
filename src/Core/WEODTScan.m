// Plain C in a .m file, so both Makefiles pick it up. See WEODTScan.h.
#include "WEODTScan.h"

#include "WEXMLScanner.h"

#include <stdlib.h>
#include <string.h>

enum { kName = 96, kLevels = 10, kMaxColumns = 64, kMaxSaved = 8, kMaxLists = 16, kText = 256 };

/// Text properties as a style gives them: -1 (or -2 for colours) when the style does not say.
typedef struct {
    int bold, italic, underline, strike, vertAlign, halfPoints;
    long color, highlight;
    char font[kName]; ///< a font face's name, or a family when `fontIsFamily`
    int fontIsFamily;
} TextProps;

typedef struct {
    int alignment, breakBefore, outline; ///< -1 when not said
    int left, first, hasLeft, hasFirst;  ///< twips
} ParaProps;

typedef enum { FamilyOther = 0, FamilyParagraph, FamilyText, FamilyColumn } Family;
typedef enum { FromCommon = 0, FromStylesAutomatic, FromContentAutomatic, FromDefault } Source;

typedef struct {
    char name[kName], parent[kName];
    Family family;
    Source source;
    TextProps t;
    ParaProps p;
    int columnWidth;
} Style;

typedef struct {
    char name[kName];
    Source source;
    char kinds[kLevels]; ///< for each level: 1 bullets, 2 numbers, 0 not said
} ListStyle;

typedef struct {
    char name[kName], family[kName];
} Face;

/// The look of text as it is now; `font` points into the faces or a style, which stay put while
/// the text is read.
typedef struct {
    int bold, italic, underline, strike, vertAlign, halfPoints;
    long color, highlight;
    const char *font;
} Look;

typedef enum {
    FNone = 0, FParagraph, FSpan, FLink, FList, FListItem, FNote, FAnnotation, FCapture, FTable,
    FFlatTable, FRow, FCell, FFrame, FPart
} FrameKind;

typedef struct {
    FrameKind kind;
    Look look;
    int repeat;
} Frame;

typedef struct {
    int inParagraph, lastSpace;
    WEODTParagraph para;
    Look look;
} Saved;

typedef struct {
    int style;   ///< index into the list styles, or -1
    int restart; ///< the next numbered paragraph counts from 1
    int itemParagraphs, header;
} List;

typedef struct {
    const WEODTHandler *h;
    Style *styles;
    int styleCount, styleCapacity;
    ListStyle *lists;
    int listStyleCount, listStyleCapacity;
    Face *faces;
    int faceCount, faceCapacity;
    int fromStyles; ///< reading styles.xml: its automatic styles apply
    int failed;
    uint8_t *decoded;
    size_t decodedCapacity;
    // the walk
    Frame frames[WEXMLMaxDepth + 1];
    int skipDepth;
    Look base, look;
    int inParagraph, lastSpace;
    WEODTParagraph para;
    Saved saved[kMaxSaved];
    int savedCount;
    int flat; ///< inside a note, comment, header or flattened table: no lists and no tables
    int notes, annotations;
    List listStack[kMaxLists];
    int listCount;
    int table, cellOpen, merged, widths[kMaxColumns], widthCount;
    int link;
    char annotationName[kName], author[kText], date[kText];
    int capture, annotationStarted;
    int frameWidth, frameHeight, frameHasObject;
    int saidTrackedChange;
    uint16_t *units;
    size_t count, capacity;
    Look bufferLook;
} Scanner;

// ---- small helpers ----

static void Lost(Scanner *s, WEODTLoss loss) {
    if (s->h->lost)
        s->h->lost(s->h->context, loss);
}

static int Is(const uint8_t *bytes, const WEXMLToken *t, const char *name) {
    return WEXMLBytesEqual(bytes, t->nameStart, t->nameLength, name);
}

static int StartsWith(const char *text, const char *prefix) {
    return strncmp(text, prefix, strlen(prefix)) == 0;
}

static int EndsWith(const char *text, const char *suffix) {
    size_t a = strlen(text), b = strlen(suffix);
    return a >= b && strcmp(text + a - b, suffix) == 0;
}

static uint8_t *Decoded(Scanner *s, size_t length) {
    if (length + 1 > s->decodedCapacity) {
        size_t capacity = length + 1 > 1024 ? length + 1 : 1024;
        uint8_t *bytes = realloc(s->decoded, capacity);
        if (!bytes) {
            s->failed = 1;
            return NULL;
        }
        s->decoded = bytes;
        s->decodedCapacity = capacity;
    }
    return s->decoded;
}

/// The decoded value of attribute `name`, cut to `size` - 1 bytes; 0 when the tag has none.
static int Attr(Scanner *s, const uint8_t *bytes, const WEXMLToken *t, const char *name, char *out,
                size_t size) {
    size_t cursor = 0;
    WEXMLAttribute a;
    while (WEXMLNextAttribute(bytes, t, &cursor, &a)) {
        if (!WEXMLBytesEqual(bytes, a.nameStart, a.nameLength, name))
            continue;
        uint8_t *buffer = Decoded(s, a.valueLength);
        size_t length = 0;
        if (!buffer || !WEXMLDecode(bytes, a.valueStart, a.valueLength, buffer, &length))
            length = 0;
        if (length >= size)
            length = size - 1;
        if (buffer)
            memcpy(out, buffer, length);
        out[length] = 0;
        return 1;
    }
    out[0] = 0;
    return 0;
}

static int AttrInt(Scanner *s, const uint8_t *bytes, const WEXMLToken *t, const char *name,
                   int otherwise) {
    char value[32];
    return Attr(s, bytes, t, name, value, sizeof value) && value[0] ? atoi(value) : otherwise;
}

int WEODTTwips(const char *length) {
    const char *p = length;
    int negative = 0;
    if (*p == '-' || *p == '+')
        negative = *p++ == '-';
    double value = 0, scale = 1;
    int digits = 0, point = 0;
    for (; *p; p++) {
        if (*p >= '0' && *p <= '9') {
            if (point)
                value += (*p - '0') * (scale /= 10);
            else
                value = value * 10 + (*p - '0');
            digits++;
        } else if (*p == '.' && !point) {
            point = 1;
        } else {
            break;
        }
    }
    if (!digits)
        return 0;
    double perUnit = 0;
    if (!strcmp(p, "in") || !strcmp(p, "inch"))
        perUnit = 1440;
    else if (!strcmp(p, "cm"))
        perUnit = 1440 / 2.54;
    else if (!strcmp(p, "mm"))
        perUnit = 1440 / 25.4;
    else if (!strcmp(p, "pt"))
        perUnit = 20;
    else if (!strcmp(p, "pc"))
        perUnit = 240;
    else if (!strcmp(p, "px"))
        perUnit = 15;
    double twips = value * perUnit;
    if (twips > 1000000)
        twips = 1000000;
    return (int)(negative ? -twips - 0.5 : twips + 0.5);
}

static long Colour(const char *value) {
    if (value[0] != '#' || strlen(value) != 7)
        return -1;
    return strtol(value + 1, NULL, 16);
}

/// "'Liberation Serif'" without its quotes.
static void Unquoted(const char *in, char *out, size_t size) {
    size_t n = strlen(in);
    if (n >= 2 && (in[0] == '\'' || in[0] == '"') && in[n - 1] == in[0]) {
        in++;
        n -= 2;
    }
    if (n >= size)
        n = size - 1;
    memcpy(out, in, n);
    out[n] = 0;
}

// ---- styles ----

static void NoProps(Style *style) {
    TextProps *t = &style->t;
    t->bold = t->italic = t->underline = t->strike = t->vertAlign = t->halfPoints = -1;
    t->color = t->highlight = -2;
    t->font[0] = 0;
    style->p.alignment = style->p.breakBefore = style->p.outline = -1;
}

static int NewStyle(Scanner *s) {
    if (s->styleCount == s->styleCapacity) {
        int capacity = s->styleCapacity ? s->styleCapacity * 2 : 64;
        Style *styles = realloc(s->styles, (size_t)capacity * sizeof *styles);
        if (!styles) {
            s->failed = 1;
            return -1;
        }
        s->styles = styles;
        s->styleCapacity = capacity;
    }
    Style *style = &s->styles[s->styleCount];
    memset(style, 0, sizeof *style);
    NoProps(style);
    return s->styleCount++;
}

static int NewListStyle(Scanner *s) {
    if (s->listStyleCount == s->listStyleCapacity) {
        int capacity = s->listStyleCapacity ? s->listStyleCapacity * 2 : 16;
        ListStyle *lists = realloc(s->lists, (size_t)capacity * sizeof *lists);
        if (!lists) {
            s->failed = 1;
            return -1;
        }
        s->lists = lists;
        s->listStyleCapacity = capacity;
    }
    memset(&s->lists[s->listStyleCount], 0, sizeof s->lists[0]);
    return s->listStyleCount++;
}

static void AddFace(Scanner *s, const char *name, const char *family) {
    if (s->faceCount == s->faceCapacity) {
        int capacity = s->faceCapacity ? s->faceCapacity * 2 : 16;
        Face *faces = realloc(s->faces, (size_t)capacity * sizeof *faces);
        if (!faces) {
            s->failed = 1;
            return;
        }
        s->faces = faces;
        s->faceCapacity = capacity;
    }
    Face *face = &s->faces[s->faceCount++];
    strncpy(face->name, name, kName - 1);
    face->name[kName - 1] = 0;
    Unquoted(family, face->family, kName);
}

static const char *FaceFamily(Scanner *s, const char *name) {
    for (int i = 0; i < s->faceCount; i++)
        if (!strcmp(s->faces[i].name, name))
            return s->faces[i].family[0] ? s->faces[i].family : s->faces[i].name;
    return NULL;
}

/// A named style of a family: the automatic styles of the file being read first, then the common
/// ones.
static Style *FindStyle(Scanner *s, const char *name, Family family) {
    if (!name[0])
        return NULL;
    Source automatic = s->fromStyles ? FromStylesAutomatic : FromContentAutomatic;
    for (int pass = 0; pass < 2; pass++)
        for (int i = 0; i < s->styleCount; i++) {
            Style *style = &s->styles[i];
            if (style->source == (pass ? FromCommon : automatic) && style->family == family &&
                !strcmp(style->name, name))
                return style;
        }
    return NULL;
}

static int FindListStyle(Scanner *s, const char *name) {
    if (!name[0])
        return -1;
    Source automatic = s->fromStyles ? FromStylesAutomatic : FromContentAutomatic;
    for (int pass = 0; pass < 2; pass++)
        for (int i = 0; i < s->listStyleCount; i++)
            if (s->lists[i].source == (pass ? FromCommon : automatic) &&
                !strcmp(s->lists[i].name, name))
                return i;
    return -1;
}

static void MergeText(Scanner *s, Look *look, const TextProps *t) {
    if (t->bold >= 0) look->bold = t->bold;
    if (t->italic >= 0) look->italic = t->italic;
    if (t->underline >= 0) look->underline = t->underline;
    if (t->strike >= 0) look->strike = t->strike;
    if (t->vertAlign >= 0) look->vertAlign = t->vertAlign;
    if (t->halfPoints > 0) look->halfPoints = t->halfPoints;
    if (t->color >= -1) look->color = t->color;
    if (t->highlight >= -1) look->highlight = t->highlight;
    if (t->font[0])
        look->font = t->fontIsFamily ? t->font : FaceFamily(s, t->font);
}

/// A style's look and paragraph settings, over its parents'.
static void Resolve(Scanner *s, Style *style, Look *look, ParaProps *para, int depth) {
    if (!style || depth > 16)
        return;
    if (style->parent[0])
        Resolve(s, FindStyle(s, style->parent, style->family), look, para, depth + 1);
    MergeText(s, look, &style->t);
    if (!para)
        return;
    const ParaProps *p = &style->p;
    if (p->alignment >= 0) para->alignment = p->alignment;
    if (p->breakBefore >= 0) para->breakBefore = p->breakBefore;
    if (p->outline >= 0) para->outline = p->outline;
    if (p->hasLeft) { para->left = p->left; para->hasLeft = 1; }
    if (p->hasFirst) { para->first = p->first; para->hasFirst = 1; }
}

static void ReadTextProps(Scanner *s, const uint8_t *bytes, const WEXMLToken *t, TextProps *p) {
    char v[kName];
    if (Attr(s, bytes, t, "fo:font-weight", v, sizeof v))
        p->bold = !strcmp(v, "bold") || atoi(v) >= 600;
    if (Attr(s, bytes, t, "fo:font-style", v, sizeof v))
        p->italic = !strcmp(v, "italic") || !strcmp(v, "oblique");
    if (Attr(s, bytes, t, "style:text-underline-style", v, sizeof v))
        p->underline = strcmp(v, "none") != 0;
    if (Attr(s, bytes, t, "style:text-line-through-style", v, sizeof v))
        p->strike = strcmp(v, "none") != 0;
    if (Attr(s, bytes, t, "style:text-position", v, sizeof v)) {
        if (StartsWith(v, "super"))
            p->vertAlign = 1;
        else if (StartsWith(v, "sub"))
            p->vertAlign = 2;
        else
            p->vertAlign = atoi(v) > 0 ? 1 : atoi(v) < 0 ? 2 : 0;
    }
    if (Attr(s, bytes, t, "fo:font-size", v, sizeof v) && EndsWith(v, "pt")) {
        int halfPoints = (WEODTTwips(v) + 5) / 10;
        if (halfPoints > 0 && halfPoints < 3200)
            p->halfPoints = halfPoints;
    }
    if (Attr(s, bytes, t, "fo:color", v, sizeof v))
        p->color = Colour(v);
    if (Attr(s, bytes, t, "fo:background-color", v, sizeof v))
        p->highlight = Colour(v);
    if (Attr(s, bytes, t, "style:font-name", v, sizeof v)) {
        strncpy(p->font, v, kName - 1);
        p->fontIsFamily = 0;
    } else if (Attr(s, bytes, t, "fo:font-family", v, sizeof v)) {
        Unquoted(v, p->font, kName);
        p->fontIsFamily = 1;
    }
}

static void ReadParaProps(Scanner *s, const uint8_t *bytes, const WEXMLToken *t, ParaProps *p) {
    char v[kName];
    if (Attr(s, bytes, t, "fo:text-align", v, sizeof v)) {
        if (!strcmp(v, "center"))
            p->alignment = 1;
        else if (!strcmp(v, "end") || !strcmp(v, "right"))
            p->alignment = 2;
        else if (!strcmp(v, "justify"))
            p->alignment = 3;
        else
            p->alignment = 0;
    }
    if (Attr(s, bytes, t, "fo:margin-left", v, sizeof v)) {
        p->left = WEODTTwips(v);
        p->hasLeft = 1;
    }
    if (Attr(s, bytes, t, "fo:text-indent", v, sizeof v)) {
        p->first = WEODTTwips(v);
        p->hasFirst = 1;
    }
    if (Attr(s, bytes, t, "fo:break-before", v, sizeof v))
        p->breakBefore = !strcmp(v, "page");
}

/// Reads the font faces, styles and list styles of content.xml or styles.xml.
static int ReadStyles(Scanner *s, const uint8_t *bytes, size_t length, int stylesXml) {
    WEXMLScanner x;
    WEXMLToken t;
    WEXMLScannerInit(&x, bytes, length);
    int section = -1, sectionDepth = -1; // -1 none, else a Source
    int style = -1, styleDepth = -1, list = -1, listDepth = -1;
    char v[kName];
    while (!s->failed) {
        WEXMLTokenKind kind = WEXMLScannerNext(&x, &t);
        if (kind == WEXMLTokenEnd)
            return 1;
        if (kind == WEXMLTokenError)
            return 0;
        if (kind == WEXMLTokenEndTag) {
            if (t.depth == styleDepth)
                style = styleDepth = -1;
            if (t.depth == listDepth)
                list = listDepth = -1;
            if (t.depth == sectionDepth)
                section = sectionDepth = -1;
            continue;
        }
        if (kind != WEXMLTokenStartTag)
            continue;
        if (t.depth == 1) {
            if (Is(bytes, &t, "office:styles"))
                section = FromCommon;
            else if (Is(bytes, &t, "office:automatic-styles"))
                section = stylesXml ? FromStylesAutomatic : FromContentAutomatic;
            else if (Is(bytes, &t, "office:font-face-decls"))
                section = 100;
            else
                section = -1;
            sectionDepth = t.selfClosing ? -1 : 1;
            if (t.selfClosing)
                section = -1;
            continue;
        }
        if (section < 0)
            continue;
        if (section == 100) {
            char family[kName];
            if (Is(bytes, &t, "style:font-face") && Attr(s, bytes, &t, "style:name", v, sizeof v)) {
                Attr(s, bytes, &t, "svg:font-family", family, sizeof family);
                AddFace(s, v, family);
            }
            continue;
        }
        if (Is(bytes, &t, "style:style") || Is(bytes, &t, "style:default-style")) {
            int i = NewStyle(s);
            if (i < 0)
                return 1;
            Style *st = &s->styles[i];
            int isDefault = Is(bytes, &t, "style:default-style");
            st->source = isDefault ? FromDefault : (Source)section;
            Attr(s, bytes, &t, "style:name", st->name, kName);
            Attr(s, bytes, &t, "style:parent-style-name", st->parent, kName);
            Attr(s, bytes, &t, "style:family", v, sizeof v);
            st->family = !strcmp(v, "paragraph")      ? FamilyParagraph
                         : !strcmp(v, "text")         ? FamilyText
                         : !strcmp(v, "table-column") ? FamilyColumn
                                                      : FamilyOther;
            int outline = AttrInt(s, bytes, &t, "style:default-outline-level", -1);
            if (outline >= 1)
                st->p.outline = outline;
            style = t.selfClosing ? -1 : i;
            styleDepth = t.selfClosing ? -1 : t.depth;
            continue;
        }
        if (Is(bytes, &t, "text:list-style")) {
            int i = NewListStyle(s);
            if (i < 0)
                return 1;
            s->lists[i].source = (Source)section;
            Attr(s, bytes, &t, "style:name", s->lists[i].name, kName);
            list = t.selfClosing ? -1 : i;
            listDepth = t.selfClosing ? -1 : t.depth;
            continue;
        }
        if (list >= 0) {
            int level = AttrInt(s, bytes, &t, "text:level", 0);
            if (level >= 1 && level <= kLevels) {
                if (Is(bytes, &t, "text:list-level-style-number"))
                    s->lists[list].kinds[level - 1] = 2;
                else if (Is(bytes, &t, "text:list-level-style-bullet") ||
                         Is(bytes, &t, "text:list-level-style-image"))
                    s->lists[list].kinds[level - 1] = 1;
            }
            continue;
        }
        if (style < 0)
            continue;
        Style *st = &s->styles[style];
        if (Is(bytes, &t, "style:text-properties"))
            ReadTextProps(s, bytes, &t, &st->t);
        else if (Is(bytes, &t, "style:paragraph-properties"))
            ReadParaProps(s, bytes, &t, &st->p);
        else if (Is(bytes, &t, "style:table-column-properties") &&
                 Attr(s, bytes, &t, "style:column-width", v, sizeof v))
            st->columnWidth = WEODTTwips(v);
    }
    return 1;
}

// ---- text ----

static void ToLook(const Look *in, WERTFLook *out) {
    memset(out, 0, sizeof *out);
    out->bold = in->bold != 0;
    out->italic = in->italic != 0;
    out->underline = in->underline != 0;
    out->strike = in->strike != 0;
    out->vertAlign = in->vertAlign;
    out->halfPoints = in->halfPoints;
    out->color = in->color;
    out->highlight = in->highlight;
    out->font = in->font;
}

static void Flush(Scanner *s) {
    if (!s->count)
        return;
    size_t n = 0;
    for (size_t i = 0; i < s->count; i++) {
        uint16_t u = s->units[i];
        if (u < 0x20 || u == 0xFFFE || u == 0xFFFF)
            continue;
        s->units[n++] = u;
    }
    s->count = 0;
    if (n && s->h->text) {
        WERTFLook look;
        ToLook(&s->bufferLook, &look);
        s->h->text(s->h->context, s->units, n, &look);
    }
}

static void Append(Scanner *s, uint16_t unit) {
    if (s->count && memcmp(&s->bufferLook, &s->look, sizeof s->look) != 0)
        Flush(s);
    if (s->count == s->capacity) {
        size_t capacity = s->capacity ? s->capacity * 2 : 256;
        uint16_t *units = realloc(s->units, capacity * sizeof *units);
        if (!units) {
            s->failed = 1;
            return;
        }
        s->units = units;
        s->capacity = capacity;
    }
    if (!s->count)
        s->bufferLook = s->look;
    s->units[s->count++] = unit;
}

static void Mark(Scanner *s, WERTFMark mark) {
    Flush(s);
    if (s->h->mark) {
        WERTFLook look;
        ToLook(&s->look, &look);
        s->h->mark(s->h->context, mark, &look);
    }
}

/// Decoded UTF-8 (WEXMLScanner already checked it) as paragraph text: runs of white space become
/// one space, and none starts a paragraph.
static void AddText(Scanner *s, const uint8_t *text, size_t length) {
    size_t i = 0;
    while (i < length && !s->failed) {
        uint8_t c = text[i];
        if (c == ' ' || c == '\t' || c == '\n' || c == '\r') {
            if (!s->lastSpace)
                Append(s, ' ');
            s->lastSpace = 1;
            i++;
            continue;
        }
        uint32_t code;
        if (c < 0x80) {
            code = c;
            i += 1;
        } else if (c < 0xE0 && i + 1 < length) {
            code = (uint32_t)(c & 0x1F) << 6 | (text[i + 1] & 0x3F);
            i += 2;
        } else if (c < 0xF0 && i + 2 < length) {
            code = (uint32_t)(c & 0x0F) << 12 | (uint32_t)(text[i + 1] & 0x3F) << 6 |
                   (text[i + 2] & 0x3F);
            i += 3;
        } else if (i + 3 < length) {
            code = (uint32_t)(c & 0x07) << 18 | (uint32_t)(text[i + 1] & 0x3F) << 12 |
                   (uint32_t)(text[i + 2] & 0x3F) << 6 | (text[i + 3] & 0x3F);
            i += 4;
        } else {
            break;
        }
        if (code >= 0x10000) {
            code -= 0x10000;
            Append(s, (uint16_t)(0xD800 + (code >> 10)));
            Append(s, (uint16_t)(0xDC00 + (code & 0x3FF)));
        } else {
            Append(s, (uint16_t)code);
        }
        s->lastSpace = 0;
    }
}

static void Capture(char *into, const uint8_t *text, size_t length) {
    size_t n = strlen(into);
    if (n + length >= kText)
        length = kText - 1 - n;
    memcpy(into + n, text, length);
    into[n + length] = 0;
}

// ---- paragraphs ----

static void StartComment(Scanner *s) {
    if (s->annotations <= 0 || s->annotationStarted)
        return;
    s->annotationStarted = 1;
    if (s->h->commentStart)
        s->h->commentStart(s->h->context, s->annotationName, s->author, s->date);
}

static void EndParagraph(Scanner *s) {
    if (!s->inParagraph)
        return;
    Flush(s);
    if (s->h->paragraph)
        s->h->paragraph(s->h->context, &s->para);
    s->inParagraph = 0;
}

static void StartParagraph(Scanner *s, const uint8_t *bytes, const WEXMLToken *t, int heading) {
    EndParagraph(s);
    StartComment(s);
    char name[kName];
    Attr(s, bytes, t, "text:style-name", name, sizeof name);
    s->look = s->base;
    ParaProps p;
    memset(&p, 0, sizeof p);
    p.alignment = p.breakBefore = p.outline = -1;
    Resolve(s, FindStyle(s, name, FamilyParagraph), &s->look, &p, 0);
    memset(&s->para, 0, sizeof s->para);
    s->para.alignment = p.alignment > 0 ? p.alignment : 0;
    s->para.leftIndent = p.hasLeft ? p.left : 0;
    s->para.firstIndent = p.hasFirst ? p.first : 0;
    s->para.pageBreakBefore = p.breakBefore == 1;
    if (heading) {
        int level = AttrInt(s, bytes, t, "text:outline-level", p.outline > 0 ? p.outline : 1);
        s->para.heading = level < 1 ? 1 : level > 10 ? 10 : level;
    }
    if (!heading && s->listCount && !s->flat) {
        int depth = s->listCount < kMaxLists ? s->listCount : kMaxLists;
        List *item = &s->listStack[depth - 1];
        int level = depth - 1;
        if (item->header || item->itemParagraphs) {
            s->para.leftIndent = 720 * depth; // a later paragraph of the item: no number
            s->para.firstIndent = 0;
        } else {
            int kind = 0;
            for (int i = depth - 1; i >= 0 && !kind; i--)
                if (s->listStack[i].style >= 0)
                    kind = s->lists[s->listStack[i].style].kinds[level < kLevels ? level : kLevels - 1];
            s->para.list = kind ? kind : 1;
            s->para.listLevel = level > 8 ? 8 : level;
            if (s->listStack[0].restart || item->restart) {
                if (s->para.list == 2) {
                    s->para.listRestart = 1;
                    s->listStack[0].restart = 0;
                    item->restart = 0;
                }
            }
        }
        item->itemParagraphs++;
    }
    s->para.inTable = s->cellOpen && !s->notes && !s->annotations;
    s->inParagraph = 1;
    s->lastSpace = 1;
}

static void SaveParagraph(Scanner *s) {
    Flush(s);
    if (s->savedCount < kMaxSaved) {
        Saved *saved = &s->saved[s->savedCount];
        saved->inParagraph = s->inParagraph;
        saved->lastSpace = s->lastSpace;
        saved->para = s->para;
        saved->look = s->look;
    }
    s->savedCount++;
    s->inParagraph = 0;
}

static void RestoreParagraph(Scanner *s) {
    EndParagraph(s);
    s->savedCount--;
    if (s->savedCount >= 0 && s->savedCount < kMaxSaved) {
        Saved *saved = &s->saved[s->savedCount];
        s->inParagraph = saved->inParagraph;
        s->lastSpace = saved->lastSpace;
        s->para = saved->para;
        s->look = saved->look;
    }
}

static void Picture(Scanner *s, const char *name) {
    int implicit = !s->inParagraph;
    if (implicit) {
        memset(&s->para, 0, sizeof s->para);
        s->para.inTable = s->cellOpen && !s->notes && !s->annotations;
        s->inParagraph = 1;
        s->look = s->base;
    }
    Flush(s);
    if (s->h->picture)
        s->h->picture(s->h->context, name, strlen(name), s->frameWidth, s->frameHeight);
    s->lastSpace = 0;
    if (implicit)
        EndParagraph(s);
}

// ---- the body, a header or a footer ----

static int IsField(const char *name) {
    static const char *const fields[] = {
        "text:page-number", "text:page-count", "text:date", "text:time", "text:author-name",
        "text:author-initials", "text:title", "text:subject", "text:file-name", "text:chapter",
        "text:sequence", "text:sequence-ref", "text:reference-ref", "text:bookmark-ref",
        "text:note-ref", "text:user-defined", "text:variable-get", "text:variable-set",
        "text:variable-input", "text:user-field-get", "text:user-field-input", "text:expression",
        "text:text-input", "text:creation-date", "text:creation-time", "text:creator",
        "text:description", "text:keywords", "text:initial-creator", "text:word-count",
        "text:character-count", "text:paragraph-count", "text:page-variable-get",
        "text:database-display", "text:template-name", "text:sheet-name", "text:modification-date",
        "text:print-date", "text:editing-duration", "text:editing-cycles"};
    for (size_t i = 0; i < sizeof fields / sizeof fields[0]; i++)
        if (!strcmp(name, fields[i]))
            return 1;
    return StartsWith(name, "text:sender-");
}

static int IsIndex(const char *name) {
    return !strcmp(name, "text:table-of-content") || !strcmp(name, "text:illustration-index") ||
           !strcmp(name, "text:table-index") || !strcmp(name, "text:object-index") ||
           !strcmp(name, "text:user-index") || !strcmp(name, "text:alphabetical-index") ||
           !strcmp(name, "text:bibliography");
}

static int IsShape(const char *name) {
    static const char *const shapes[] = {
        "draw:custom-shape", "draw:rect", "draw:line", "draw:ellipse", "draw:circle", "draw:g",
        "draw:connector", "draw:polygon", "draw:polyline", "draw:path", "draw:control",
        "draw:caption", "draw:measure", "draw:regular-polygon"};
    for (size_t i = 0; i < sizeof shapes / sizeof shapes[0]; i++)
        if (!strcmp(name, shapes[i]))
            return 1;
    return 0;
}

static void Skip(Scanner *s, const WEXMLToken *t) {
    if (!t->selfClosing)
        s->skipDepth = t->depth;
}

/// A start tag inside the body, a header or a footer.
static void BodyStart(Scanner *s, const uint8_t *bytes, const WEXMLToken *t) {
    char name[64];
    size_t n = t->nameLength < sizeof name - 1 ? t->nameLength : sizeof name - 1;
    memcpy(name, bytes + t->nameStart, n);
    name[n] = 0;
    Frame *f = &s->frames[t->depth];
    f->kind = FNone;
    f->look = s->look;
    f->repeat = 0;
    char v[2048];

    if (!strcmp(name, "text:p") || !strcmp(name, "text:h")) {
        StartParagraph(s, bytes, t, name[5] == 'h');
        f->kind = FParagraph;
    } else if (!strcmp(name, "text:span")) {
        Attr(s, bytes, t, "text:style-name", v, kName);
        Resolve(s, FindStyle(s, v, FamilyText), &s->look, NULL, 0);
        f->kind = FSpan;
    } else if (!strcmp(name, "text:a")) {
        if (s->inParagraph && !s->link && Attr(s, bytes, t, "xlink:href", v, sizeof v) && v[0] &&
            v[0] != '#') {
            Flush(s);
            s->link = 1;
            f->kind = FLink;
            if (s->h->linkStart)
                s->h->linkStart(s->h->context, v, strlen(v));
        }
    } else if (!strcmp(name, "text:s")) {
        int count = AttrInt(s, bytes, t, "text:c", 1);
        for (int i = 0; i < count && i < 1000 && s->inParagraph; i++)
            Append(s, ' ');
        s->lastSpace = 1;
    } else if (!strcmp(name, "text:tab")) {
        if (s->inParagraph)
            Mark(s, WERTFTab);
        s->lastSpace = 1;
    } else if (!strcmp(name, "text:line-break")) {
        if (s->inParagraph)
            Mark(s, WERTFLineBreak);
        s->lastSpace = 1;
    } else if (!strcmp(name, "text:list")) {
        if (s->listCount < kMaxLists) {
            List *list = &s->listStack[s->listCount];
            memset(list, 0, sizeof *list);
            Attr(s, bytes, t, "text:style-name", v, kName);
            list->style = FindListStyle(s, v);
            Attr(s, bytes, t, "text:continue-numbering", v, kName);
            list->restart = s->listCount == 0 && strcmp(v, "true") != 0 &&
                            !Attr(s, bytes, t, "text:continue-list", v, kName);
        }
        s->listCount++;
        f->kind = FList;
    } else if (!strcmp(name, "text:list-item") || !strcmp(name, "text:list-header")) {
        if (s->listCount > 0 && s->listCount <= kMaxLists) {
            List *list = &s->listStack[s->listCount - 1];
            list->itemParagraphs = 0;
            list->header = name[10] == 'h';
            if (Attr(s, bytes, t, "text:start-value", v, kName))
                list->restart = 1;
        }
    } else if (!strcmp(name, "text:note")) {
        if (s->flat || !s->inParagraph) {
            Skip(s, t);
            return;
        }
        Attr(s, bytes, t, "text:note-class", v, kName);
        SaveParagraph(s);
        s->notes++;
        s->flat++;
        f->kind = FNote;
        if (s->h->noteStart)
            s->h->noteStart(s->h->context, !strcmp(v, "endnote"));
    } else if (!strcmp(name, "text:note-citation")) {
        Skip(s, t);
    } else if (!strcmp(name, "office:annotation")) {
        if (s->flat || !s->inParagraph) {
            Lost(s, WEODTLostComment);
            Skip(s, t);
            return;
        }
        SaveParagraph(s);
        Attr(s, bytes, t, "office:name", s->annotationName, kName);
        s->author[0] = s->date[0] = 0;
        s->annotationStarted = 0;
        s->annotations++;
        s->flat++;
        f->kind = FAnnotation;
    } else if (!strcmp(name, "dc:creator") || !strcmp(name, "dc:date")) {
        if (s->annotations && !s->annotationStarted) {
            s->capture = name[3] == 'c' ? 1 : 2;
            f->kind = FCapture;
        } else {
            Skip(s, t);
        }
    } else if (!strcmp(name, "office:annotation-end")) {
        if (!s->flat && Attr(s, bytes, t, "office:name", v, kName) && v[0]) {
            Flush(s);
            if (s->h->commentRangeEnd)
                s->h->commentRangeEnd(s->h->context, v);
        }
    } else if (!strcmp(name, "table:table")) {
        EndParagraph(s);
        if (s->flat || s->table) {
            if (s->table && !s->flat)
                Lost(s, WEODTLostNestedTable);
            s->flat++;
            f->kind = FFlatTable;
        } else {
            s->table = 1;
            s->widthCount = 0;
            s->merged = 0;
            f->kind = FTable;
            if (s->h->tableStart)
                s->h->tableStart(s->h->context);
        }
    } else if (!strcmp(name, "table:table-column")) {
        if (s->table && !s->flat) {
            Attr(s, bytes, t, "table:style-name", v, kName);
            Style *column = FindStyle(s, v, FamilyColumn);
            int repeat = AttrInt(s, bytes, t, "table:number-columns-repeated", 1);
            for (int i = 0; i < repeat && s->widthCount < kMaxColumns; i++)
                s->widths[s->widthCount++] = column ? column->columnWidth : 0;
        }
    } else if (!strcmp(name, "table:table-row")) {
        if (s->table && !s->flat)
            f->kind = FRow;
    } else if (!strcmp(name, "table:table-cell") || !strcmp(name, "table:covered-table-cell")) {
        if (s->table && !s->flat) {
            if (AttrInt(s, bytes, t, "table:number-columns-spanned", 1) > 1 ||
                AttrInt(s, bytes, t, "table:number-rows-spanned", 1) > 1 || name[6] == 'c')
                s->merged = 1;
            int repeat = AttrInt(s, bytes, t, "table:number-columns-repeated", 1);
            f->repeat = repeat < 1 ? 1 : repeat > kMaxColumns ? kMaxColumns : repeat;
            f->kind = FCell;
            s->cellOpen = 1;
        }
    } else if (!strcmp(name, "draw:frame")) {
        s->frameWidth = Attr(s, bytes, t, "svg:width", v, kName) ? WEODTTwips(v) : 0;
        s->frameHeight = Attr(s, bytes, t, "svg:height", v, kName) ? WEODTTwips(v) : 0;
        s->frameHasObject = 0;
        f->kind = FFrame;
    } else if (!strcmp(name, "draw:image")) {
        if (!s->frameHasObject) {
            if (Attr(s, bytes, t, "xlink:href", v, sizeof v) && v[0])
                Picture(s, v);
            else
                Lost(s, WEODTLostObject);
        }
        Skip(s, t);
    } else if (!strcmp(name, "draw:text-box")) {
        Lost(s, WEODTLostTextBox);
        Skip(s, t);
    } else if (!strcmp(name, "draw:object") || !strcmp(name, "draw:object-ole")) {
        Lost(s, WEODTLostObject);
        s->frameHasObject = 1;
        Skip(s, t);
    } else if (IsShape(name)) {
        Lost(s, WEODTLostShape);
        Skip(s, t);
    } else if (IsIndex(name)) {
        EndParagraph(s);
        Lost(s, WEODTLostIndex);
    } else if (EndsWith(name, "-source") && StartsWith(name, "text:")) {
        Skip(s, t); // the settings of an index
    } else if (!strcmp(name, "text:tracked-changes")) {
        if (!t->selfClosing)
            Lost(s, WEODTLostTrackedChange);
        Skip(s, t);
    } else if (!strcmp(name, "text:change") || !strcmp(name, "text:change-start")) {
        if (!s->saidTrackedChange)
            Lost(s, WEODTLostTrackedChange);
        s->saidTrackedChange = 1;
    } else if (!strcmp(name, "text:hidden-text") || !strcmp(name, "text:hidden-paragraph")) {
        Lost(s, WEODTLostHiddenText);
        Skip(s, t);
    } else if (!strcmp(name, "text:sequence-decls") || !strcmp(name, "text:variable-decls") ||
               !strcmp(name, "text:user-field-decls") ||
               !strcmp(name, "text:dde-connection-decls") || !strcmp(name, "office:forms") ||
               !strcmp(name, "text:ruby-text") || StartsWith(name, "table:calculation") ||
               !strcmp(name, "table:content-validations") || !strcmp(name, "meta:date-string")) {
        Skip(s, t);
    } else if (s->inParagraph && IsField(name)) {
        Lost(s, WEODTLostField);
    } else if (s->inParagraph && !StartsWith(name, "text:") && !StartsWith(name, "draw:a")) {
        Skip(s, t); // something we do not know inside a paragraph
    }
    // anything else (sections, index bodies, ruby, bookmarks and other marks) is looked through
}

static void BodyEnd(Scanner *s, int depth) {
    Frame *f = &s->frames[depth];
    switch (f->kind) {
    case FParagraph:
        EndParagraph(s);
        break;
    case FSpan:
        s->look = f->look;
        break;
    case FLink:
        Flush(s);
        s->link = 0;
        if (s->h->linkEnd)
            s->h->linkEnd(s->h->context);
        break;
    case FList:
        s->listCount--;
        break;
    case FNote:
        RestoreParagraph(s);
        s->notes--;
        s->flat--;
        if (s->h->noteEnd)
            s->h->noteEnd(s->h->context);
        s->lastSpace = 0;
        break;
    case FAnnotation:
        StartComment(s);
        EndParagraph(s);
        if (s->h->commentEnd)
            s->h->commentEnd(s->h->context);
        RestoreParagraph(s);
        s->annotations--;
        s->flat--;
        break;
    case FCapture:
        s->capture = 0;
        break;
    case FTable:
        EndParagraph(s);
        s->table = 0;
        s->cellOpen = 0;
        if (s->h->tableEnd)
            s->h->tableEnd(s->h->context, s->widths, s->widthCount, s->merged);
        break;
    case FFlatTable:
        EndParagraph(s);
        s->flat--;
        break;
    case FRow:
        if (s->h->rowEnd)
            s->h->rowEnd(s->h->context);
        break;
    case FCell:
        EndParagraph(s);
        s->cellOpen = 0;
        for (int i = 0; i < f->repeat; i++)
            if (s->h->cellEnd)
                s->h->cellEnd(s->h->context);
        break;
    case FFrame:
        s->frameWidth = s->frameHeight = s->frameHasObject = 0;
        break;
    default:
        break;
    }
    f->kind = FNone;
}

static void BodyText(Scanner *s, const uint8_t *bytes, const WEXMLToken *t) {
    if (!s->capture && !s->inParagraph)
        return;
    uint8_t *buffer = Decoded(s, t->contentLength);
    size_t length = 0;
    if (!buffer || !WEXMLDecode(bytes, t->contentStart, t->contentLength, buffer, &length))
        return;
    if (s->capture)
        Capture(s->capture == 1 ? s->author : s->date, buffer, length);
    else
        AddText(s, buffer, length);
}

/// Walks content.xml's office:text, or styles.xml's first master page for its header and footer.
/// Returns 0 when the XML is not well formed, 2 when content.xml has no office:text.
static int Walk(Scanner *s, const uint8_t *bytes, size_t length, int master) {
    WEXMLScanner x;
    WEXMLToken t;
    WEXMLScannerInit(&x, bytes, length);
    int region = -1, masterDepth = -1, sawText = 0, doneMaster = 0;
    s->skipDepth = -1;
    while (!s->failed) {
        WEXMLTokenKind kind = WEXMLScannerNext(&x, &t);
        if (kind == WEXMLTokenEnd)
            return master || sawText ? 1 : 2;
        if (kind == WEXMLTokenError)
            return 0;
        if (s->skipDepth >= 0) {
            if (kind == WEXMLTokenEndTag && t.depth == s->skipDepth)
                s->skipDepth = -1;
            continue;
        }
        if (region < 0) {
            if (kind != WEXMLTokenStartTag)
                continue;
            if (!master && Is(bytes, &t, "office:text")) {
                sawText = 1;
                if (!t.selfClosing)
                    region = t.depth;
            } else if (master && !doneMaster && Is(bytes, &t, "style:master-page")) {
                doneMaster = 1;
                masterDepth = t.selfClosing ? -1 : t.depth;
            } else if (master && masterDepth >= 0 && t.depth == masterDepth + 1) {
                char v[kName];
                int hidden = Attr(s, bytes, &t, "style:display", v, sizeof v) &&
                             !strcmp(v, "false");
                int header = Is(bytes, &t, "style:header"), footer = Is(bytes, &t, "style:footer");
                if ((header || footer) && !hidden && !t.selfClosing) {
                    region = t.depth;
                    s->frames[t.depth].kind = FPart;
                    s->flat++;
                    if (s->h->partStart)
                        s->h->partStart(s->h->context, footer ? WERTFFooter : WERTFHeader);
                } else {
                    int variant = Is(bytes, &t, "style:header-left") ||
                                  Is(bytes, &t, "style:header-first") ||
                                  Is(bytes, &t, "style:footer-left") ||
                                  Is(bytes, &t, "style:footer-first");
                    if (variant && !hidden && !t.selfClosing)
                        Lost(s, WEODTLostHeaderVariant);
                    Skip(s, &t);
                }
            }
            continue;
        }
        if (kind == WEXMLTokenEndTag && t.depth == region) {
            EndParagraph(s);
            if (master) {
                s->flat--;
                if (s->h->partEnd)
                    s->h->partEnd(s->h->context);
            }
            region = -1;
            continue;
        }
        if (kind == WEXMLTokenStartTag) {
            BodyStart(s, bytes, &t);
            if (t.selfClosing)
                BodyEnd(s, t.depth);
        } else if (kind == WEXMLTokenEndTag) {
            BodyEnd(s, t.depth);
        } else if (kind == WEXMLTokenText || kind == WEXMLTokenCDATA) {
            BodyText(s, bytes, &t);
        }
    }
    return 1;
}

WEODTStatus WEODTScan(const uint8_t *content, size_t contentLength, const uint8_t *styles,
                      size_t stylesLength, const WEODTHandler *handler) {
    Scanner *s = calloc(1, sizeof *s);
    if (!s)
        return WEODTOutOfMemory;
    s->h = handler;
    WEODTStatus status = WEODTOK;
    if (styles && !ReadStyles(s, styles, stylesLength, 1))
        status = WEODTBadXML;
    if (status == WEODTOK && !ReadStyles(s, content, contentLength, 0))
        status = WEODTBadXML;
    // The default paragraph style, over RTF's defaults, is the start of every look.
    s->base.halfPoints = 24;
    s->base.color = s->base.highlight = -1;
    for (int i = 0; i < s->styleCount; i++)
        if (s->styles[i].source == FromDefault && s->styles[i].family == FamilyParagraph)
            MergeText(s, &s->base, &s->styles[i].t);
    s->look = s->base;
    if (status == WEODTOK && styles) {
        s->fromStyles = 1;
        if (!Walk(s, styles, stylesLength, 1))
            status = WEODTBadXML;
        s->fromStyles = 0;
        s->flat = 0;
    }
    if (status == WEODTOK) {
        int walked = Walk(s, content, contentLength, 0);
        status = walked == 0 ? WEODTBadXML : walked == 2 ? WEODTNotText : WEODTOK;
    }
    if (s->failed)
        status = WEODTOutOfMemory;
    free(s->styles);
    free(s->lists);
    free(s->faces);
    free(s->decoded);
    free(s->units);
    free(s);
    return status;
}
