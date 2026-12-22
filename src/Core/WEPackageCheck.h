// Decides whether a .docx can be edited, only read, or must be refused (PLAN.md 6.5, task 1.3), and
// finds its main document through _rels/.rels instead of assuming word/document.xml. Plain C: the
// zip is reached through a function pointer, so the PC tests run it without a zip at all.
//
// Decisions marked provisional in progress/phase-1.md: a template (.dotx) and a document with
// w:writeProtection are read-only; there is no size limit until Phase 0 measures one.
#ifndef WEPackageCheck_h
#define WEPackageCheck_h

#include "WEBlockIndex.h"

/// The longest part name accepted, in bytes.
enum { WEPartNameMax = 255 };

typedef struct {
    void *context;
    /// Gives the bytes of the zip entry `name`, which must stay valid until WEPackageCheck returns.
    /// Returns 1, 0 when there is no such entry, or -1 when the entry is damaged.
    int (*read)(void *context, const char *name, const uint8_t **bytes, size_t *length);
} WEPackageSource;

typedef enum {
    WEPackageRefusalNone = 0,
    WEPackageRefusalOldOrEncrypted, ///< an old .doc, or a password-protected file
    WEPackageRefusalNotAZip,        ///< for the caller that opens the zip; never set here
    WEPackageRefusalDamaged,        ///< a part is missing, damaged or not well formed, or the
                                    ///< main part uses a relationship id that does not exist
    WEPackageRefusalNoMainDocument, ///< no main document relationship, or its part is missing
    WEPackageRefusalSeveralMainDocuments,
    WEPackageRefusalNotWordDocument, ///< the main part is something else, such as a spreadsheet
    WEPackageRefusalOutOfMemory,
} WEPackageRefusal;

/// Why an accepted file may only be read. Several can apply at once.
enum {
    WEReadOnlySigned = 1 << 0,
    WEReadOnlyMacros = 1 << 1,
    WEReadOnlyTemplate = 1 << 2,
    WEReadOnlyProtected = 1 << 3,      ///< w:documentProtection with enforcement on
    WEReadOnlyWriteProtected = 1 << 4, ///< w:writeProtection, a password to modify
    WEReadOnlyStrict = 1 << 5,
    WEReadOnlyUnusualPrefix = 1 << 6,
    WEReadOnlyEncoding = 1 << 7, ///< the main part declares an encoding other than UTF-8
};

typedef struct {
    WEPackageRefusal refusal;
    unsigned readOnlyReasons;
    char mainPart[WEPartNameMax + 1];    ///< zip entry name, such as "word/document.xml"
    char damagedPart[WEPartNameMax + 1]; ///< with WEPackageRefusalDamaged: which part
    WEBlockIndex blocks;                 ///< of the main part, when it was not refused
} WEPackageResult;

/// True when the file starts like an old .doc or an encrypted Office file (an OLE container).
int WEPackageLooksLikeOldWord(const uint8_t *bytes, size_t length);

/// Fills `result`. Always call WEPackageResultFree afterwards.
void WEPackageCheck(const WEPackageSource *source, WEPackageResult *result);

void WEPackageResultFree(WEPackageResult *result);

/// Turns a relationship target into a zip entry name, relative to the part that holds the
/// relationship (`sourcePart`, or "" for _rels/.rels). Decodes XML entities and %XX. Returns 0 for
/// a target that leaves the package, is empty, or is too long.
int WEResolvePartName(const char *sourcePart, const uint8_t *target, size_t length,
                      char out[WEPartNameMax + 1]);

#endif
