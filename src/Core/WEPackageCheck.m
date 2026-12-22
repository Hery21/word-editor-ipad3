// Plain C in a .m file, so both Makefiles pick it up. See WEPackageCheck.h.
#include "WEPackageCheck.h"

#include <stdlib.h>
#include <string.h>

static const char *const OfficeDocumentTypes[] = {
    "http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument",
    "http://purl.oclc.org/ooxml/officeDocument/relationships/officeDocument", // Strict
};
static const char *const SignatureType =
    "http://schemas.openxmlformats.org/package/2006/relationships/digital-signature/origin";
static const char *const SettingsTypes[] = {
    "http://schemas.openxmlformats.org/officeDocument/2006/relationships/settings",
    "http://purl.oclc.org/ooxml/officeDocument/relationships/settings",
};
static const char *const MacroProjectType =
    "http://schemas.microsoft.com/office/2006/relationships/vbaProject";
static const char *const DocumentType =
    "application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml";
static const char *const TemplateType =
    "application/vnd.openxmlformats-officedocument.wordprocessingml.template.main+xml";
static const char *const MacroDocumentType =
    "application/vnd.ms-word.document.macroEnabled.main+xml";
static const char *const MacroTemplateType =
    "application/vnd.ms-word.template.macroEnabledTemplate.main+xml";
static const char *const MacroProjectContentType = "application/vnd.ms-office.vbaProject";
static const char *const RelationshipNamespaces[] = {
    "http://schemas.openxmlformats.org/officeDocument/2006/relationships",
    "http://purl.oclc.org/ooxml/officeDocument/relationships", // Strict
};

/// What ReadPart, VisitChildren and the reference check return when malloc fails.
enum { WEOutOfMemory = -2 };

int WEPackageLooksLikeOldWord(const uint8_t *bytes, size_t length) {
    static const uint8_t magic[] = {0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1};
    return length >= sizeof magic && memcmp(bytes, magic, sizeof magic) == 0;
}

static int LowerByte(int c) {
    return c >= 'A' && c <= 'Z' ? c - 'A' + 'a' : c;
}

/// Case-insensitive for ASCII, as part names and content types are compared.
static int BytesEqualIgnoringCase(const uint8_t *bytes, size_t length, const char *text) {
    if (strlen(text) != length)
        return 0;
    for (size_t i = 0; i < length; i++)
        if (LowerByte(bytes[i]) != LowerByte((uint8_t)text[i]))
            return 0;
    return 1;
}

/// The name without its prefix: "Relationship" for both "Relationship" and "r:Relationship".
static int LocalNameIs(const uint8_t *b, const WEXMLToken *t, const char *local) {
    size_t start = t->nameStart;
    for (size_t i = t->nameStart; i < t->nameStart + t->nameLength; i++)
        if (b[i] == ':')
            start = i + 1;
    return WEXMLBytesEqual(b, start, t->nameStart + t->nameLength - start, local);
}

/// The raw value of the attribute `name` of a start tag, or 0 if it has none.
static int AttributeValue(const uint8_t *b, const WEXMLToken *tag, const char *name, size_t *start,
                          size_t *length) {
    size_t cursor = 0;
    WEXMLAttribute a;
    while (WEXMLNextAttribute(b, tag, &cursor, &a)) {
        if (WEXMLBytesEqual(b, a.nameStart, a.nameLength, name)) {
            *start = a.valueStart;
            *length = a.valueLength;
            return 1;
        }
    }
    return 0;
}

static int HexValue(uint8_t c) {
    if (c >= '0' && c <= '9')
        return c - '0';
    c = (uint8_t)LowerByte(c);
    return c >= 'a' && c <= 'f' ? c - 'a' + 10 : -1;
}

int WEResolvePartName(const char *sourcePart, const uint8_t *target, size_t length,
                      char out[WEPartNameMax + 1]) {
    // Entities first, then %XX. No malloc, so a resolve cannot fail for want of memory and be
    // mistaken for a bad target. Room for a name of WEPartNameMax bytes written all in %XX or
    // entities; anything longer than that cannot resolve to an acceptable name.
    uint8_t decoded[8 * (WEPartNameMax + 1)];
    size_t decodedLength = 0;
    if (length > sizeof decoded || !WEXMLDecode(target, 0, length, decoded, &decodedLength))
        return 0;
    char path[2 * (WEPartNameMax + 1)];
    size_t n = 0;
    int absolute = decodedLength > 0 && decoded[0] == '/';
    if (!absolute) { // start from the folder of the source part
        const char *slash = strrchr(sourcePart, '/');
        size_t folder = slash ? (size_t)(slash - sourcePart) + 1 : 0;
        if (folder > WEPartNameMax)
            return 0;
        memcpy(path, sourcePart, folder);
        n = folder;
    }
    for (size_t i = absolute ? 1 : 0; i < decodedLength; i++) {
        uint8_t c = decoded[i];
        if (c == '%') {
            int high = i + 1 < decodedLength ? HexValue(decoded[i + 1]) : -1;
            int low = i + 2 < decodedLength ? HexValue(decoded[i + 2]) : -1;
            if (high < 0 || low < 0)
                return 0;
            c = (uint8_t)(high * 16 + low);
            i += 2;
        }
        if (c == 0 || c == '\\' || n >= sizeof path - 1)
            return 0;
        path[n++] = (char)c;
    }
    path[n] = 0;
    if (n == 0)
        return 0;
    // Walk the segments, dropping "." and stepping back for "..".
    size_t o = 0;
    size_t i = 0;
    while (i <= n) {
        size_t end = i;
        while (end < n && path[end] != '/')
            end++;
        size_t segment = end - i;
        if (segment == 2 && path[i] == '.' && path[i + 1] == '.') {
            if (o == 0) // above the package root
                return 0;
            o--; // the slash after the previous segment
            while (o > 0 && out[o - 1] != '/')
                o--;
        } else if (segment > 0 && !(segment == 1 && path[i] == '.')) {
            if (o + segment + 1 > WEPartNameMax)
                return 0;
            memcpy(out + o, path + i, segment);
            o += segment;
            out[o++] = '/';
        }
        i = end + 1;
    }
    if (o == 0 || path[n - 1] == '/') // nothing left, or a folder
        return 0;
    out[o - 1] = 0; // drop the last slash
    return 1;
}

/// Reads a whole part and checks it is well formed. Returns 1, 0 if it is missing, -1 if damaged,
/// WEOutOfMemory.
static int ReadPart(const WEPackageSource *source, const char *name, const uint8_t **bytes,
                    size_t *length) {
    int found = source->read(source->context, name, bytes, length);
    if (found != 1)
        return found;
    WEXMLScanner *scanner = malloc(sizeof *scanner); // a few KB: keep it off the stack
    if (!scanner)
        return WEOutOfMemory;
    WEXMLScannerInit(scanner, *bytes, *length);
    WEXMLToken t;
    WEXMLTokenKind kind;
    while ((kind = WEXMLScannerNext(scanner, &t)) != WEXMLTokenEnd && kind != WEXMLTokenError) {
    }
    free(scanner);
    return kind == WEXMLTokenEnd ? 1 : -1;
}

/// Records the refusal and drops the block index. Returns 0, so callers can `return Refuse(...)`.
static int Refuse(WEPackageResult *result, WEPackageRefusal refusal, const char *part) {
    result->refusal = refusal;
    if (part)
        strncpy(result->damagedPart, part, WEPartNameMax);
    WEBlockIndexFree(&result->blocks);
    return 0;
}

/// Calls `visit` for every child of the root, or only those called `child` (any prefix). Returns 1,
/// 0 when the root is not called `root`, WEOutOfMemory. The part has already been read whole, so it
/// is well formed.
typedef void (*WETagVisitor)(const uint8_t *bytes, const WEXMLToken *tag, void *context);

static int VisitChildren(const uint8_t *bytes, size_t length, const char *root, const char *child,
                         WETagVisitor visit, void *context) {
    WEXMLScanner *scanner = malloc(sizeof *scanner);
    if (!scanner)
        return WEOutOfMemory;
    WEXMLScannerInit(scanner, bytes, length);
    WEXMLToken t;
    WEXMLTokenKind kind;
    int rootOK = 0;
    while ((kind = WEXMLScannerNext(scanner, &t)) != WEXMLTokenEnd && kind != WEXMLTokenError) {
        if (kind != WEXMLTokenStartTag)
            continue;
        if (t.depth == 0)
            rootOK = !root || LocalNameIs(bytes, &t, root);
        else if (rootOK && t.depth == 1 && (!child || LocalNameIs(bytes, &t, child)))
            visit(bytes, &t, context);
    }
    free(scanner);
    return rootOK;
}

/// What the relationships of one part say, for the types this check cares about.
typedef struct {
    const char *sourcePart;
    int officeDocuments;
    int strictOfficeDocument;
    char officeDocument[WEPartNameMax + 1];
    int badTarget;
    int signature;
    int macroProject;
    char settings[WEPartNameMax + 1];
    // Every Id, as byte ranges of the .rels part, to check the main part's references against.
    const uint8_t *bytes;
    size_t *idStarts;
    size_t *idLengths;
    size_t idCount;
    size_t idCapacity;
    int badId; ///< a relationship without an Id, or two with the same one
    int outOfMemory;
} WERelationshipFindings;

static int HasId(const WERelationshipFindings *f, const uint8_t *b, size_t start, size_t length) {
    for (size_t i = 0; i < f->idCount; i++)
        if (f->idLengths[i] == length && memcmp(f->bytes + f->idStarts[i], b + start, length) == 0)
            return 1;
    return 0;
}

static void AddId(WERelationshipFindings *f, size_t start, size_t length) {
    if (HasId(f, f->bytes, start, length)) {
        f->badId = 1;
        return;
    }
    if (f->idCount == f->idCapacity) {
        size_t capacity = f->idCapacity ? 2 * f->idCapacity : 16;
        size_t *starts = realloc(f->idStarts, capacity * sizeof *starts);
        if (starts)
            f->idStarts = starts;
        size_t *lengths = starts ? realloc(f->idLengths, capacity * sizeof *lengths) : NULL;
        if (!lengths) {
            f->outOfMemory = 1;
            return;
        }
        f->idLengths = lengths;
        f->idCapacity = capacity;
    }
    f->idStarts[f->idCount] = start;
    f->idLengths[f->idCount] = length;
    f->idCount++;
}

static void FreeFindings(WERelationshipFindings *f) {
    free(f->idStarts);
    free(f->idLengths);
    f->idStarts = f->idLengths = NULL;
}

static int TypeIs(const uint8_t *b, size_t start, size_t length, const char *type) {
    return WEXMLBytesEqual(b, start, length, type);
}

static void VisitRelationship(const uint8_t *b, const WEXMLToken *tag, void *context) {
    WERelationshipFindings *f = context;
    size_t typeStart, typeLength, targetStart, targetLength, modeStart, modeLength, idStart,
        idLength;
    if (!AttributeValue(b, tag, "Id", &idStart, &idLength) || idLength == 0)
        f->badId = 1;
    else
        AddId(f, idStart, idLength);
    if (!AttributeValue(b, tag, "Type", &typeStart, &typeLength) ||
        !AttributeValue(b, tag, "Target", &targetStart, &targetLength))
        return;
    if (AttributeValue(b, tag, "TargetMode", &modeStart, &modeLength) &&
        WEXMLBytesEqual(b, modeStart, modeLength, "External"))
        return; // a web link, not a part
    char *into = NULL;
    if (TypeIs(b, typeStart, typeLength, OfficeDocumentTypes[0]) ||
        TypeIs(b, typeStart, typeLength, OfficeDocumentTypes[1])) {
        f->officeDocuments++;
        f->strictOfficeDocument |= TypeIs(b, typeStart, typeLength, OfficeDocumentTypes[1]);
        into = f->officeDocument;
    } else if (TypeIs(b, typeStart, typeLength, SettingsTypes[0]) ||
               TypeIs(b, typeStart, typeLength, SettingsTypes[1])) {
        into = f->settings;
    } else if (TypeIs(b, typeStart, typeLength, SignatureType)) {
        f->signature = 1;
    } else if (TypeIs(b, typeStart, typeLength, MacroProjectType)) {
        f->macroProject = 1;
    }
    if (into && !WEResolvePartName(f->sourcePart, b + targetStart, targetLength, into))
        f->badTarget = 1;
}

/// The content type of `part`: its Override, or else the Default for its extension.
typedef struct {
    const char *part;
    const uint8_t *overrideType;
    size_t overrideLength;
    const uint8_t *defaultType;
    size_t defaultLength;
    int macroProject; ///< some part, wherever it is, has the content type of a VBA project
} WEContentTypeSearch;

static void VisitContentType(const uint8_t *b, const WEXMLToken *tag, void *context) {
    WEContentTypeSearch *s = context;
    size_t keyStart, keyLength, typeStart, typeLength;
    if (!AttributeValue(b, tag, "ContentType", &typeStart, &typeLength))
        return;
    if (BytesEqualIgnoringCase(b + typeStart, typeLength, MacroProjectContentType))
        s->macroProject = 1;
    if (LocalNameIs(b, tag, "Override") &&
        AttributeValue(b, tag, "PartName", &keyStart, &keyLength) && keyLength > 0 &&
        b[keyStart] == '/' && BytesEqualIgnoringCase(b + keyStart + 1, keyLength - 1, s->part)) {
        s->overrideType = b + typeStart;
        s->overrideLength = typeLength;
    }
    const char *dot = strrchr(s->part, '.');
    if (LocalNameIs(b, tag, "Default") && dot &&
        AttributeValue(b, tag, "Extension", &keyStart, &keyLength) &&
        BytesEqualIgnoringCase(b + keyStart, keyLength, dot + 1)) {
        s->defaultType = b + typeStart;
        s->defaultLength = typeLength;
    }
}

typedef struct {
    int enforced;
    int writeProtected;
} WEProtection;

static void VisitSetting(const uint8_t *b, const WEXMLToken *tag, void *context) {
    WEProtection *p = context;
    size_t start, length;
    if (LocalNameIs(b, tag, "writeProtection"))
        p->writeProtected = 1;
    if (LocalNameIs(b, tag, "documentProtection") &&
        AttributeValue(b, tag, "w:enforcement", &start, &length) &&
        (WEXMLBytesEqual(b, start, length, "1") || WEXMLBytesEqual(b, start, length, "true") ||
         WEXMLBytesEqual(b, start, length, "on")))
        p->enforced = 1;
}

/// "_rels/x.xml.rels" for "x.xml", "word/_rels/document.xml.rels" for "word/document.xml".
static int RelationshipsPartOf(const char *part, char out[WEPartNameMax + 1]) {
    const char *slash = strrchr(part, '/');
    size_t folder = slash ? (size_t)(slash - part) + 1 : 0;
    size_t total = folder + strlen("_rels/") + strlen(part + folder) + strlen(".rels");
    if (total > WEPartNameMax)
        return 0;
    memcpy(out, part, folder);
    strcpy(out + folder, "_rels/");
    strcat(out, part + folder);
    strcat(out, ".rels");
    return 1;
}

/// Every relationship id the main part uses (r:id, r:embed, r:link and so on, with whatever prefix
/// is bound to the relationships namespace) must be one of `f`'s. Returns 1, 0 for a dangling
/// reference, WEOutOfMemory.
static int ReferencesResolve(const uint8_t *b, size_t length, const WERelationshipFindings *f) {
    WEXMLScanner *scanner = malloc(sizeof *scanner);
    if (!scanner)
        return WEOutOfMemory;
    WEXMLScannerInit(scanner, b, length);
    // Prefixes bound to the relationships namespace anywhere in the part. Not scoped: a prefix
    // rebound to something else further in is rare enough to accept a false "damaged".
    size_t prefixStarts[4], prefixLengths[4];
    int prefixes = 0;
    int resolved = 1;
    WEXMLToken t;
    WEXMLTokenKind kind;
    while (resolved && (kind = WEXMLScannerNext(scanner, &t)) != WEXMLTokenEnd &&
           kind != WEXMLTokenError) {
        if (kind != WEXMLTokenStartTag)
            continue;
        size_t cursor = 0;
        WEXMLAttribute a;
        while (WEXMLNextAttribute(b, &t, &cursor, &a)) {
            if (a.nameLength > 6 && memcmp(b + a.nameStart, "xmlns:", 6) == 0 && prefixes < 4 &&
                (WEXMLBytesEqual(b, a.valueStart, a.valueLength, RelationshipNamespaces[0]) ||
                 WEXMLBytesEqual(b, a.valueStart, a.valueLength, RelationshipNamespaces[1]))) {
                prefixStarts[prefixes] = a.nameStart + 6;
                prefixLengths[prefixes] = a.nameLength - 6;
                prefixes++;
            }
        }
        cursor = 0; // again, now that this tag's own declarations are known
        while (resolved && WEXMLNextAttribute(b, &t, &cursor, &a)) {
            for (int i = 0; i < prefixes; i++) {
                size_t n = prefixLengths[i];
                if (a.nameLength > n + 1 && b[a.nameStart + n] == ':' &&
                    memcmp(b + a.nameStart, b + prefixStarts[i], n) == 0 &&
                    !HasId(f, b, a.valueStart, a.valueLength))
                    resolved = 0;
            }
        }
    }
    free(scanner);
    return resolved;
}

/// Reads the relationships part `name` into `f`. Returns 1, 0 if it is missing, -1 if damaged (not
/// well formed, not <Relationships>, a bad target, a missing or repeated Id), WEOutOfMemory.
static int ReadRelationships(const WEPackageSource *source, const char *name,
                             WERelationshipFindings *f) {
    const uint8_t *bytes;
    size_t length;
    int found = ReadPart(source, name, &bytes, &length);
    if (found != 1)
        return found;
    f->bytes = bytes;
    int visited =
        VisitChildren(bytes, length, "Relationships", "Relationship", VisitRelationship, f);
    if (visited == WEOutOfMemory || f->outOfMemory)
        return WEOutOfMemory;
    return visited == 1 && !f->badTarget && !f->badId ? 1 : -1;
}

/// Refuses for a ReadPart-style result that is not 1. `part` is named when it is damaged.
static int RefuseRead(WEPackageResult *result, int found, const char *part) {
    if (found == WEOutOfMemory)
        return Refuse(result, WEPackageRefusalOutOfMemory, NULL);
    return Refuse(result, WEPackageRefusalDamaged, part);
}

static int Check(const WEPackageSource *source, WEPackageResult *result,
                 WERelationshipFindings *package, WERelationshipFindings *main) {
    const uint8_t *bytes;
    size_t length;

    const uint8_t *types;
    size_t typesLength;
    int found = ReadPart(source, "[Content_Types].xml", &types, &typesLength);
    if (found != 1)
        return RefuseRead(result, found, "[Content_Types].xml");

    package->sourcePart = "";
    found = ReadRelationships(source, "_rels/.rels", package);
    if (found != 1)
        return RefuseRead(result, found, "_rels/.rels");
    if (package->officeDocuments == 0)
        return Refuse(result, WEPackageRefusalNoMainDocument, NULL);
    if (package->officeDocuments > 1)
        return Refuse(result, WEPackageRefusalSeveralMainDocuments, NULL);
    strcpy(result->mainPart, package->officeDocument);
    if (package->signature)
        result->readOnlyReasons |= WEReadOnlySigned;
    if (package->strictOfficeDocument)
        result->readOnlyReasons |= WEReadOnlyStrict;

    WEContentTypeSearch search;
    memset(&search, 0, sizeof search);
    search.part = result->mainPart;
    found = VisitChildren(types, typesLength, "Types", NULL, VisitContentType, &search);
    if (found != 1)
        return RefuseRead(result, found == 0 ? -1 : found, "[Content_Types].xml");
    if (search.macroProject)
        result->readOnlyReasons |= WEReadOnlyMacros;
    const uint8_t *type = search.overrideType ? search.overrideType : search.defaultType;
    size_t typeLength = search.overrideType ? search.overrideLength : search.defaultLength;
    if (type && BytesEqualIgnoringCase(type, typeLength, TemplateType))
        result->readOnlyReasons |= WEReadOnlyTemplate;
    else if (type && (BytesEqualIgnoringCase(type, typeLength, MacroDocumentType) ||
                      BytesEqualIgnoringCase(type, typeLength, MacroTemplateType)))
        result->readOnlyReasons |= WEReadOnlyMacros;
    else if (!type || !BytesEqualIgnoringCase(type, typeLength, DocumentType))
        return Refuse(result, WEPackageRefusalNotWordDocument, NULL);

    const uint8_t *document;
    size_t documentLength;
    found = source->read(source->context, result->mainPart, &document, &documentLength);
    if (found == 0)
        return Refuse(result, WEPackageRefusalNoMainDocument, NULL);
    if (found < 0)
        return Refuse(result, WEPackageRefusalDamaged, result->mainPart);
    switch (WEBlockIndexBuild(&result->blocks, document, documentLength)) {
    case WEBlockIndexOK:
        break;
    case WEBlockIndexStrict:
        result->readOnlyReasons |= WEReadOnlyStrict;
        break;
    case WEBlockIndexUnusualPrefix:
        result->readOnlyReasons |= WEReadOnlyUnusualPrefix;
        break;
    case WEBlockIndexOtherEncoding:
        result->readOnlyReasons |= WEReadOnlyEncoding;
        break;
    case WEBlockIndexNotADocument:
        return Refuse(result, WEPackageRefusalNotWordDocument, NULL);
    case WEBlockIndexOutOfMemory:
        return Refuse(result, WEPackageRefusalOutOfMemory, NULL);
    default: // not well formed
        return Refuse(result, WEPackageRefusalDamaged, result->mainPart);
    }

    // The main part's own relationships: optional, but if present they must be sound, and every
    // id the main part uses must be among them.
    char relationships[WEPartNameMax + 1];
    if (!RelationshipsPartOf(result->mainPart, relationships))
        return Refuse(result, WEPackageRefusalDamaged, result->mainPart);
    main->sourcePart = result->mainPart;
    found = ReadRelationships(source, relationships, main);
    if (found != 0 && found != 1)
        return RefuseRead(result, found, relationships);
    found = ReferencesResolve(document, documentLength, main);
    if (found != 1)
        return RefuseRead(result, found == 0 ? -1 : found, relationships);
    if (main->macroProject)
        result->readOnlyReasons |= WEReadOnlyMacros;

    if (main->settings[0]) {
        // A settings relationship whose part is missing is accepted: Word opens such files.
        found = ReadPart(source, main->settings, &bytes, &length);
        if (found != 0 && found != 1)
            return RefuseRead(result, found, main->settings);
        if (found == 1) {
            WEProtection protection = {0, 0};
            found = VisitChildren(bytes, length, "settings", NULL, VisitSetting, &protection);
            if (found != 1)
                return RefuseRead(result, found == 0 ? -1 : found, main->settings);
            if (protection.enforced)
                result->readOnlyReasons |= WEReadOnlyProtected;
            if (protection.writeProtected)
                result->readOnlyReasons |= WEReadOnlyWriteProtected;
        }
    }
    return 1;
}

void WEPackageCheck(const WEPackageSource *source, WEPackageResult *result) {
    memset(result, 0, sizeof *result);
    WERelationshipFindings package, main;
    memset(&package, 0, sizeof package);
    memset(&main, 0, sizeof main);
    Check(source, result, &package, &main);
    FreeFindings(&package);
    FreeFindings(&main);
}

void WEPackageResultFree(WEPackageResult *result) {
    WEBlockIndexFree(&result->blocks);
    memset(result, 0, sizeof *result);
}
