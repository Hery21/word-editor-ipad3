// Walks the bytes of an XML document and reports each piece with its exact byte range, so the
// caller can copy, cut or splice the original bytes (PLAN.md D2, D3). Plain C on purpose: no
// Foundation, no blocks, the same code on the PC and on the iPad.
//
// The pieces always join up: the first starts at 0, each starts where the previous one ended, and
// the last ends at the length. Nothing is skipped, decoded or changed.
//
// Refused, as an error: a document type declaration (<!DOCTYPE), nesting deeper than
// WEXMLMaxDepth, an unknown entity or invalid character reference, a tag, comment, CDATA section,
// instruction or quote that never ends, a malformed tag, an end tag that does not match, text or a
// second element outside the root, a document without a root or that ends inside an element,
// bytes that are not UTF-8 or are characters XML forbids, and "--" inside a comment.
// Not checked: duplicate attributes, namespaces, and what the <?xml ...?> declaration says.
#ifndef WEXMLScanner_h
#define WEXMLScanner_h

#include <stddef.h>
#include <stdint.h>

/// Deepest nesting accepted: the root is depth 0, so depths 0 to WEXMLMaxDepth - 1.
enum { WEXMLMaxDepth = 256 };

typedef enum {
    WEXMLTokenEnd = 0,     ///< nothing left: the whole document was well formed
    WEXMLTokenStartTag,    ///< <name a="v"> or <name/>
    WEXMLTokenEndTag,      ///< </name>
    WEXMLTokenText,        ///< characters between tags, entities not decoded
    WEXMLTokenCDATA,       ///< <![CDATA[ ... ]]>
    WEXMLTokenComment,     ///< <!-- ... -->
    WEXMLTokenInstruction, ///< <? ... ?>, including the <?xml ...?> declaration
    WEXMLTokenError,       ///< see WEXMLScanner.error; every later call returns this again
} WEXMLTokenKind;

typedef enum {
    WEXMLErrorNone = 0,
    WEXMLErrorDoctype,          ///< <!DOCTYPE: refused, so no entity can expand
    WEXMLErrorTooDeep,          ///< nesting deeper than WEXMLMaxDepth
    WEXMLErrorUnterminated,     ///< a tag, comment, CDATA, instruction or quote runs to the end
    WEXMLErrorBadTag,           ///< a tag that is not well formed
    WEXMLErrorBadEntity,        ///< & not starting a known entity or a valid character reference
    WEXMLErrorMismatchedEndTag, ///< </b> closing <a>
    WEXMLErrorOutsideRoot,      ///< text, CDATA, a second element or an end tag outside the root
    WEXMLErrorNoRoot,           ///< the document has no element at all
    WEXMLErrorUnclosed,         ///< the document ends inside an element
    WEXMLErrorBadCharacter,     ///< not UTF-8, or a character XML forbids, such as U+0001
} WEXMLError;

typedef struct {
    WEXMLTokenKind kind;
    size_t start; ///< first byte
    size_t end;   ///< one past the last byte
    /// Tags: the qualified name, such as "w:p".
    size_t nameStart, nameLength;
    /// Text, CDATA, comment, instruction: what is inside the markers. Start tag: the attributes
    /// part, between the name and the closing > or />.
    size_t contentStart, contentLength;
    int selfClosing; ///< start tag written as <name/>
    int depth;       ///< tags: 0 for the root, 1 for its children, ...
} WEXMLToken;

typedef struct {
    size_t nameStart, nameLength;
    size_t valueStart, valueLength; ///< without the quotes, entities not decoded
} WEXMLAttribute;

typedef struct {
    const uint8_t *bytes;
    size_t length;
    size_t position;
    int depth;
    int rootState; ///< 0 before the root, 1 inside it, 2 after it
    size_t openNameStart[WEXMLMaxDepth];
    size_t openNameLength[WEXMLMaxDepth];
    WEXMLError error;
    size_t errorOffset; ///< where the problem was found
} WEXMLScanner;

/// The bytes are not copied: keep them alive while scanning.
void WEXMLScannerInit(WEXMLScanner *scanner, const uint8_t *bytes, size_t length);

/// Fills `token` with the next piece and returns its kind.
WEXMLTokenKind WEXMLScannerNext(WEXMLScanner *scanner, WEXMLToken *token);

/// The next attribute of a start tag from WEXMLScannerNext. Start with *cursor = 0. Returns 0
/// when there are no more. The scanner already checked the tag, so this cannot fail.
int WEXMLNextAttribute(const uint8_t *bytes, const WEXMLToken *tag, size_t *cursor,
                       WEXMLAttribute *attribute);

/// Decodes the five predefined entities and character references, and turns CR LF and a lone CR
/// into LF, as XML readers must. `out` needs `length` bytes: the result is never longer. Returns 0
/// for a bad reference, otherwise 1 with the decoded length in *outLength.
int WEXMLDecode(const uint8_t *bytes, size_t start, size_t length, uint8_t *out, size_t *outLength);

/// True when the bytes at [start, start + length) are exactly `text`, such as a tag name.
int WEXMLBytesEqual(const uint8_t *bytes, size_t start, size_t length, const char *text);

#endif
