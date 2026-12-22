// Plain C in a .m file, so both Makefiles pick it up. See WEXMLScanner.h.
#include "WEXMLScanner.h"

#include <string.h>

static int IsSpace(uint8_t c) {
    return c == ' ' || c == '\t' || c == '\r' || c == '\n';
}

/// Loose on purpose: anything that cannot end a name is part of it, UTF-8 included.
static int IsNameByte(uint8_t c) {
    if (c < 0x21)
        return 0;
    return strchr("<>/=?!\"'&", c) == NULL;
}

static int StartsWith(const WEXMLScanner *s, size_t at, const char *text) {
    size_t n = strlen(text);
    return at + n <= s->length && memcmp(s->bytes + at, text, n) == 0;
}

/// Characters XML allows: #x9, #xA, #xD, #x20-#xD7FF, #xE000-#xFFFD, #x10000-#x10FFFF.
static int IsXMLChar(uint32_t c) {
    return c == 0x9 || c == 0xA || c == 0xD || (c >= 0x20 && c <= 0xD7FF) ||
           (c >= 0xE000 && c <= 0xFFFD) || (c >= 0x10000 && c <= 0x10FFFF);
}

static int DigitValue(uint8_t c, int hex) {
    if (c >= '0' && c <= '9')
        return c - '0';
    if (hex && c >= 'a' && c <= 'f')
        return c - 'a' + 10;
    if (hex && c >= 'A' && c <= 'F')
        return c - 'A' + 10;
    return -1;
}

/// Length of the reference starting with the & at `at`, ; included, or 0 if it is not valid.
static size_t ReferenceLength(const uint8_t *b, size_t at, size_t end, uint32_t *character) {
    static const char *const names[] = {"lt;", "gt;", "amp;", "quot;", "apos;"};
    static const uint32_t values[] = {'<', '>', '&', '"', '\''};
    size_t q = at + 1;
    if (q >= end)
        return 0;
    if (b[q] != '#') {
        for (int i = 0; i < 5; i++) {
            size_t n = strlen(names[i]);
            if (q + n <= end && memcmp(b + q, names[i], n) == 0) {
                *character = values[i];
                return 1 + n;
            }
        }
        return 0;
    }
    q++;
    int hex = q < end && b[q] == 'x';
    if (hex)
        q++;
    uint32_t value = 0;
    size_t digits = 0;
    while (q < end && b[q] != ';') {
        int d = DigitValue(b[q], hex);
        if (d < 0)
            return 0;
        if (value <= 0x10FFFF) // stop growing once too big: it stays invalid
            value = value * (hex ? 16 : 10) + (uint32_t)d;
        digits++;
        q++;
    }
    if (q >= end || digits == 0 || !IsXMLChar(value))
        return 0;
    *character = value;
    return q + 1 - at;
}

static size_t PutUTF8(uint32_t c, uint8_t *out) {
    if (c < 0x80) {
        out[0] = (uint8_t)c;
        return 1;
    }
    if (c < 0x800) {
        out[0] = (uint8_t)(0xC0 | (c >> 6));
        out[1] = (uint8_t)(0x80 | (c & 0x3F));
        return 2;
    }
    if (c < 0x10000) {
        out[0] = (uint8_t)(0xE0 | (c >> 12));
        out[1] = (uint8_t)(0x80 | ((c >> 6) & 0x3F));
        out[2] = (uint8_t)(0x80 | (c & 0x3F));
        return 3;
    }
    out[0] = (uint8_t)(0xF0 | (c >> 18));
    out[1] = (uint8_t)(0x80 | ((c >> 12) & 0x3F));
    out[2] = (uint8_t)(0x80 | ((c >> 6) & 0x3F));
    out[3] = (uint8_t)(0x80 | (c & 0x3F));
    return 4;
}

static WEXMLTokenKind Fail(WEXMLScanner *s, WEXMLToken *t, WEXMLError error, size_t offset) {
    s->error = error;
    s->errorOffset = offset;
    t->kind = WEXMLTokenError;
    t->start = offset;
    t->end = offset;
    return WEXMLTokenError;
}

/// Offset of the first byte in [from, to) that is not UTF-8 or is a character XML forbids, or `to`.
static size_t FirstBadCharacter(const uint8_t *b, size_t from, size_t to) {
    size_t q = from;
    while (q < to) {
        uint8_t c = b[q];
        size_t n;
        uint32_t value;
        uint32_t smallest;
        if (c < 0x80) {
            n = 1;
            value = c;
            smallest = 0;
        } else if (c >= 0xC2 && c <= 0xDF) {
            n = 2;
            value = c & 0x1F;
            smallest = 0x80;
        } else if (c >= 0xE0 && c <= 0xEF) {
            n = 3;
            value = c & 0x0F;
            smallest = 0x800;
        } else if (c >= 0xF0 && c <= 0xF4) {
            n = 4;
            value = c & 0x07;
            smallest = 0x10000;
        } else {
            return q;
        }
        if (q + n > to)
            return q;
        for (size_t i = 1; i < n; i++) {
            if ((b[q + i] & 0xC0) != 0x80)
                return q;
            value = (value << 6) | (b[q + i] & 0x3F);
        }
        if (value < smallest || !IsXMLChar(value))
            return q;
        q += n;
    }
    return to;
}

static WEXMLTokenKind Finish(WEXMLScanner *s, WEXMLToken *t, WEXMLTokenKind kind, size_t end) {
    size_t bad = FirstBadCharacter(s->bytes, t->start, end);
    if (bad < end)
        return Fail(s, t, WEXMLErrorBadCharacter, bad);
    t->kind = kind;
    t->end = end;
    s->position = end;
    return kind;
}

static WEXMLTokenKind ScanText(WEXMLScanner *s, WEXMLToken *t) {
    const uint8_t *b = s->bytes;
    size_t p = t->start;
    size_t end = p;
    while (end < s->length && b[end] != '<')
        end++;
    for (size_t q = p; q < end; q++) {
        uint32_t c;
        if (b[q] == '&' && ReferenceLength(b, q, end, &c) == 0)
            return Fail(s, t, WEXMLErrorBadEntity, q);
        if (b[q] == ']' && q + 2 < end && b[q + 1] == ']' && b[q + 2] == '>')
            return Fail(s, t, WEXMLErrorBadTag, q); // XML forbids "]]>" in text
    }
    if (s->depth == 0) {
        size_t q = p;
        if (q == 0 && StartsWith(s, 0, "\xEF\xBB\xBF")) // a UTF-8 byte order mark
            q = 3;
        for (; q < end; q++)
            if (!IsSpace(b[q]))
                return Fail(s, t, WEXMLErrorOutsideRoot, q);
    }
    t->contentStart = p;
    t->contentLength = end - p;
    return Finish(s, t, WEXMLTokenText, end);
}

/// Comments, CDATA and instructions: `open` marker bytes, then anything up to `close`.
static WEXMLTokenKind ScanDelimited(WEXMLScanner *s, WEXMLToken *t, size_t open, const char *close,
                                    WEXMLTokenKind kind) {
    size_t from = t->start + open;
    size_t n = strlen(close);
    for (size_t q = from; q + n <= s->length; q++) {
        // A comment may not contain "--" except in its closing "-->".
        if (kind == WEXMLTokenComment && s->bytes[q] == '-' && s->bytes[q + 1] == '-' &&
            s->bytes[q + 2] != '>')
            return Fail(s, t, WEXMLErrorBadTag, q);
        if (memcmp(s->bytes + q, close, n) == 0) {
            t->contentStart = from;
            t->contentLength = q - from;
            return Finish(s, t, kind, q + n);
        }
    }
    return Fail(s, t, WEXMLErrorUnterminated, t->start);
}

static size_t SkipSpace(const WEXMLScanner *s, size_t q) {
    while (q < s->length && IsSpace(s->bytes[q]))
        q++;
    return q;
}

static size_t SkipName(const WEXMLScanner *s, size_t q) {
    while (q < s->length && IsNameByte(s->bytes[q]))
        q++;
    return q;
}

static WEXMLTokenKind ScanStartTag(WEXMLScanner *s, WEXMLToken *t) {
    const uint8_t *b = s->bytes;
    size_t q = t->start + 1;
    size_t nameEnd = SkipName(s, q);
    if (nameEnd == q)
        return Fail(s, t, q < s->length ? WEXMLErrorBadTag : WEXMLErrorUnterminated, q);
    t->nameStart = q;
    t->nameLength = nameEnd - q;
    q = nameEnd;
    size_t attributesEnd;
    for (;;) {
        size_t before = q;
        q = SkipSpace(s, q);
        if (q >= s->length)
            return Fail(s, t, WEXMLErrorUnterminated, t->start);
        if (b[q] == '>') {
            attributesEnd = q;
            q++;
            break;
        }
        if (b[q] == '/') {
            if (q + 1 >= s->length)
                return Fail(s, t, WEXMLErrorUnterminated, t->start);
            if (b[q + 1] != '>')
                return Fail(s, t, WEXMLErrorBadTag, q);
            t->selfClosing = 1;
            attributesEnd = q;
            q += 2;
            break;
        }
        if (q == before) // an attribute must follow a space
            return Fail(s, t, WEXMLErrorBadTag, q);
        size_t attributeName = q;
        q = SkipName(s, q);
        if (q == attributeName)
            return Fail(s, t, WEXMLErrorBadTag, q);
        q = SkipSpace(s, q);
        if (q >= s->length)
            return Fail(s, t, WEXMLErrorUnterminated, t->start);
        if (b[q] != '=')
            return Fail(s, t, WEXMLErrorBadTag, q);
        q = SkipSpace(s, q + 1);
        if (q >= s->length)
            return Fail(s, t, WEXMLErrorUnterminated, t->start);
        uint8_t quote = b[q];
        if (quote != '"' && quote != '\'')
            return Fail(s, t, WEXMLErrorBadTag, q);
        q++;
        while (q < s->length && b[q] != quote) {
            if (b[q] == '<')
                return Fail(s, t, WEXMLErrorBadTag, q);
            if (b[q] == '&') {
                uint32_t c;
                size_t n = ReferenceLength(b, q, s->length, &c);
                if (n == 0)
                    return Fail(s, t, WEXMLErrorBadEntity, q);
                q += n;
                continue;
            }
            q++;
        }
        if (q >= s->length)
            return Fail(s, t, WEXMLErrorUnterminated, t->start);
        q++; // the closing quote
    }
    if (s->depth == 0 && s->rootState == 2)
        return Fail(s, t, WEXMLErrorOutsideRoot, t->start);
    if (s->depth >= WEXMLMaxDepth)
        return Fail(s, t, WEXMLErrorTooDeep, t->start);
    t->contentStart = nameEnd;
    t->contentLength = attributesEnd - nameEnd;
    t->depth = s->depth;
    if (t->selfClosing) {
        if (s->depth == 0)
            s->rootState = 2;
    } else {
        s->openNameStart[s->depth] = t->nameStart;
        s->openNameLength[s->depth] = t->nameLength;
        s->depth++;
        s->rootState = 1;
    }
    return Finish(s, t, WEXMLTokenStartTag, q);
}

static WEXMLTokenKind ScanEndTag(WEXMLScanner *s, WEXMLToken *t) {
    size_t q = t->start + 2;
    size_t nameEnd = SkipName(s, q);
    if (nameEnd == q)
        return Fail(s, t, q < s->length ? WEXMLErrorBadTag : WEXMLErrorUnterminated, q);
    t->nameStart = q;
    t->nameLength = nameEnd - q;
    q = SkipSpace(s, nameEnd);
    if (q >= s->length)
        return Fail(s, t, WEXMLErrorUnterminated, t->start);
    if (s->bytes[q] != '>')
        return Fail(s, t, WEXMLErrorBadTag, q);
    if (s->depth == 0)
        return Fail(s, t, WEXMLErrorOutsideRoot, t->start);
    int top = s->depth - 1;
    if (s->openNameLength[top] != t->nameLength ||
        memcmp(s->bytes + s->openNameStart[top], s->bytes + t->nameStart, t->nameLength) != 0)
        return Fail(s, t, WEXMLErrorMismatchedEndTag, t->start);
    s->depth = top;
    t->depth = top;
    if (top == 0)
        s->rootState = 2;
    return Finish(s, t, WEXMLTokenEndTag, q + 1);
}

void WEXMLScannerInit(WEXMLScanner *scanner, const uint8_t *bytes, size_t length) {
    memset(scanner, 0, sizeof *scanner);
    scanner->bytes = bytes;
    scanner->length = length;
}

WEXMLTokenKind WEXMLScannerNext(WEXMLScanner *s, WEXMLToken *t) {
    memset(t, 0, sizeof *t);
    if (s->error != WEXMLErrorNone)
        return Fail(s, t, s->error, s->errorOffset);
    size_t p = s->position;
    t->start = p;
    if (p >= s->length) {
        if (s->rootState == 0)
            return Fail(s, t, WEXMLErrorNoRoot, p);
        if (s->depth > 0)
            return Fail(s, t, WEXMLErrorUnclosed, p);
        return Finish(s, t, WEXMLTokenEnd, p);
    }
    if (s->bytes[p] != '<')
        return ScanText(s, t);
    if (StartsWith(s, p, "<!--"))
        return ScanDelimited(s, t, 4, "-->", WEXMLTokenComment);
    if (StartsWith(s, p, "<![CDATA[")) {
        if (s->depth == 0)
            return Fail(s, t, WEXMLErrorOutsideRoot, p);
        return ScanDelimited(s, t, 9, "]]>", WEXMLTokenCDATA);
    }
    if (StartsWith(s, p, "<!DOCTYPE"))
        return Fail(s, t, WEXMLErrorDoctype, p);
    if (StartsWith(s, p, "<!"))
        return Fail(s, t, WEXMLErrorBadTag, p);
    if (StartsWith(s, p, "<?"))
        return ScanDelimited(s, t, 2, "?>", WEXMLTokenInstruction);
    if (StartsWith(s, p, "</"))
        return ScanEndTag(s, t);
    return ScanStartTag(s, t);
}

int WEXMLNextAttribute(const uint8_t *bytes, const WEXMLToken *tag, size_t *cursor,
                       WEXMLAttribute *attribute) {
    if (tag->kind != WEXMLTokenStartTag)
        return 0;
    size_t end = tag->contentStart + tag->contentLength;
    size_t q = *cursor < tag->contentStart ? tag->contentStart : *cursor;
    while (q < end && IsSpace(bytes[q]))
        q++;
    if (q >= end) {
        *cursor = end;
        return 0;
    }
    attribute->nameStart = q;
    while (q < end && IsNameByte(bytes[q]))
        q++;
    attribute->nameLength = q - attribute->nameStart;
    while (q < end && bytes[q] != '"' && bytes[q] != '\'') // spaces and the =
        q++;
    uint8_t quote = q < end ? bytes[q] : '"';
    q++;
    attribute->valueStart = q;
    while (q < end && bytes[q] != quote)
        q++;
    attribute->valueLength = q - attribute->valueStart;
    *cursor = q + 1;
    return 1;
}

int WEXMLDecode(const uint8_t *bytes, size_t start, size_t length, uint8_t *out,
                size_t *outLength) {
    size_t end = start + length;
    size_t o = 0;
    size_t p = start;
    while (p < end) {
        uint8_t c = bytes[p];
        if (c == '&') {
            uint32_t character;
            size_t n = ReferenceLength(bytes, p, end, &character);
            if (n == 0)
                return 0;
            o += PutUTF8(character, out + o);
            p += n;
        } else if (c == '\r') {
            out[o++] = '\n';
            p += (p + 1 < end && bytes[p + 1] == '\n') ? 2 : 1;
        } else {
            out[o++] = c;
            p++;
        }
    }
    *outLength = o;
    return 1;
}

int WEXMLBytesEqual(const uint8_t *bytes, size_t start, size_t length, const char *text) {
    return strlen(text) == length && memcmp(bytes + start, text, length) == 0;
}
