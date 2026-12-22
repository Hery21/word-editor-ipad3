#import "RDTest.h"
#import "WEPackageCheck.h"

#include <stdio.h>
#include <string.h>

// Plain C, like the check itself: a package here is a list of named strings, no zip needed.

#define DAMAGED ((const char *)1)

typedef struct {
    const char *name;
    const char *content; ///< NULL: no such part; DAMAGED: the zip reports it damaged
} Part;

typedef struct {
    Part parts[12];
} Package;

static int ReadFromPackage(void *context, const char *name, const uint8_t **bytes, size_t *length) {
    const Package *package = context;
    for (int i = 0; i < 12 && package->parts[i].name; i++) {
        if (strcmp(package->parts[i].name, name) != 0)
            continue;
        if (package->parts[i].content == NULL)
            return 0;
        if (package->parts[i].content == DAMAGED)
            return -1;
        *bytes = (const uint8_t *)package->parts[i].content;
        *length = strlen(package->parts[i].content);
        return 1;
    }
    return 0;
}

#define WNS "\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\""
#define RELS "http://schemas.openxmlformats.org/officeDocument/2006/relationships/"
#define RELS_NS "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
#define PKG "http://schemas.openxmlformats.org/package/2006/"
#define MAIN_TYPE "application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"

static const char *Types =
    "<?xml version=\"1.0\"?><Types xmlns=\"" PKG "content-types\">"
    "<Default Extension=\"rels\" ContentType=\"application/"
    "vnd.openxmlformats-package.relationships+xml\"/>"
    "<Default Extension=\"xml\" ContentType=\"application/xml\"/>"
    "<Override PartName=\"/word/document.xml\" ContentType=\"" MAIN_TYPE "\"/></Types>";
static const char *Rels = "<Relationships xmlns=\"" PKG "relationships\">"
                          "<Relationship Id=\"rId1\" Type=\"" RELS "officeDocument\""
                          " Target=\"word/document.xml\"/></Relationships>";
static const char *Document = "<w:document xmlns:w=" WNS "><w:body><w:p/><w:sectPr/></w:body>"
                              "</w:document>";
static const char *DocumentRels = "<Relationships xmlns=\"" PKG "relationships\">"
                                  "<Relationship Id=\"rId1\" Type=\"" RELS "settings\""
                                  " Target=\"settings.xml\"/>"
                                  "<Relationship Id=\"rId2\" Type=\"" RELS "hyperlink\""
                                  " Target=\"https://example.com/a?b&amp;c\" "
                                  "TargetMode=\"External\"/></Relationships>";
static const char *Settings = "<w:settings xmlns:w=" WNS "><w:zoom w:percent=\"100\"/>"
                              "</w:settings>";

/// A plain, editable document. Tests change one part at a time.
static Package Plain(void) {
    Package p;
    memset(&p, 0, sizeof p);
    p.parts[0] = (Part){"[Content_Types].xml", Types};
    p.parts[1] = (Part){"_rels/.rels", Rels};
    p.parts[2] = (Part){"word/document.xml", Document};
    p.parts[3] = (Part){"word/_rels/document.xml.rels", DocumentRels};
    p.parts[4] = (Part){"word/settings.xml", Settings};
    return p;
}

static void Set(Package *p, const char *name, const char *content) {
    int i = 0;
    while (i < 11 && p->parts[i].name && strcmp(p->parts[i].name, name) != 0)
        i++;
    p->parts[i] = (Part){name, content};
}

static const char *TypesFor(const char *mainType) {
    static char types[512];
    snprintf(types, sizeof types,
             "<Types><Override PartName=\"/word/document.xml\" ContentType=\"%s\"/></Types>",
             mainType);
    return types;
}

static WEPackageResult Check(Package *p) {
    WEPackageSource source = {p, ReadFromPackage};
    WEPackageResult result;
    WEPackageCheck(&source, &result);
    return result;
}

RDTest(packageAcceptsAPlainDocumentForEditing) {
    Package p = Plain();
    WEPackageResult r = Check(&p);
    RDAssertEqualInt(WEPackageRefusalNone, r.refusal);
    RDAssertEqualInt(0, r.readOnlyReasons);
    RDAssertTrue(strcmp(r.mainPart, "word/document.xml") == 0);
    RDAssertEqualInt(2, r.blocks.count);
    WEPackageResultFree(&r);
}

RDTest(packageFindsTheMainPartThroughTheRelationshipNotItsUsualName) {
    Package p = Plain();
    Set(&p, "word/document.xml", NULL);
    Set(&p, "content/main.xml", Document);
    Set(&p, "_rels/.rels",
        "<Relationships xmlns=\"" PKG "relationships\"><Relationship Id=\"a\""
        " Type=\"" RELS "officeDocument\" Target=\"/content/main.xml\"/>"
        "</Relationships>");
    Set(&p, "[Content_Types].xml",
        "<Types xmlns=\"" PKG "content-types\"><Override PartName=\"/CONTENT/Main.xml\""
        " ContentType=\"" MAIN_TYPE "\"/></Types>");
    WEPackageResult r = Check(&p);
    RDAssertEqualInt(WEPackageRefusalNone, r.refusal);
    RDAssertTrue(strcmp(r.mainPart, "content/main.xml") == 0);
    WEPackageResultFree(&r);
}

RDTest(packageUsesTheDefaultContentTypeWhenThereIsNoOverride) {
    Package p = Plain();
    Set(&p, "[Content_Types].xml",
        "<Types xmlns=\"" PKG "content-types\"><Default Extension=\"XML\" ContentType=\"" MAIN_TYPE
        "\"/></Types>");
    WEPackageResult r = Check(&p);
    RDAssertEqualInt(WEPackageRefusalNone, r.refusal);
    WEPackageResultFree(&r);
}

static WEPackageRefusal RefusalWith(const char *name, const char *content, char *damaged) {
    Package p = Plain();
    Set(&p, name, content);
    WEPackageResult r = Check(&p);
    WEPackageRefusal refusal = r.refusal;
    if (damaged)
        strcpy(damaged, r.damagedPart);
    RDAssertTrue(refusal == WEPackageRefusalNone || r.blocks.blocks == NULL);
    WEPackageResultFree(&r);
    return refusal;
}

RDTest(packageRefusesAMissingOrDamagedPartAndNamesIt) {
    char part[WEPartNameMax + 1];
    RDAssertEqualInt(WEPackageRefusalDamaged, RefusalWith("[Content_Types].xml", NULL, part));
    RDAssertTrue(strcmp(part, "[Content_Types].xml") == 0);
    RDAssertEqualInt(WEPackageRefusalDamaged, RefusalWith("_rels/.rels", "<Relationships>", part));
    RDAssertTrue(strcmp(part, "_rels/.rels") == 0);
    RDAssertEqualInt(WEPackageRefusalDamaged, RefusalWith("word/document.xml", DAMAGED, part));
    RDAssertTrue(strcmp(part, "word/document.xml") == 0);
    RDAssertEqualInt(
        WEPackageRefusalDamaged,
        RefusalWith("word/document.xml", "<w:document xmlns:w=" WNS "><w:body>", part));
    RDAssertEqualInt(WEPackageRefusalDamaged,
                     RefusalWith("word/_rels/document.xml.rels", "<x", part));
    RDAssertTrue(strcmp(part, "word/_rels/document.xml.rels") == 0);
    RDAssertEqualInt(WEPackageRefusalDamaged,
                     RefusalWith("word/settings.xml", "<w:settings", part));
    RDAssertTrue(strcmp(part, "word/settings.xml") == 0);
    // Optional parts may be absent.
    RDAssertEqualInt(WEPackageRefusalNone, RefusalWith("word/_rels/document.xml.rels", NULL, NULL));
    RDAssertEqualInt(WEPackageRefusalNone, RefusalWith("word/settings.xml", NULL, NULL));
}

RDTest(packageRefusesNoneOrSeveralMainDocuments) {
    RDAssertEqualInt(WEPackageRefusalNoMainDocument,
                     RefusalWith("_rels/.rels", "<Relationships/>", NULL));
    RDAssertEqualInt(WEPackageRefusalNoMainDocument, RefusalWith("word/document.xml", NULL, NULL));
    const char *two = "<Relationships><Relationship Id=\"a\" Type=\"" RELS "officeDocument\""
                      " Target=\"word/document.xml\"/><Relationship Id=\"b\" Type=\"" RELS
                      "officeDocument\" Target=\"word/other.xml\"/></Relationships>";
    RDAssertEqualInt(WEPackageRefusalSeveralMainDocuments, RefusalWith("_rels/.rels", two, NULL));
    const char *outside = "<Relationships><Relationship Id=\"a\" Type=\"" RELS "officeDocument\""
                          " Target=\"../document.xml\"/></Relationships>";
    RDAssertEqualInt(WEPackageRefusalDamaged, RefusalWith("_rels/.rels", outside, NULL));
}

RDTest(packageRefusesWhatIsNotAWordDocument) {
    const char *sheet =
        "<Types><Override PartName=\"/word/document.xml\" ContentType=\"application/"
        "vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/></Types>";
    RDAssertEqualInt(WEPackageRefusalNotWordDocument,
                     RefusalWith("[Content_Types].xml", sheet, NULL));
    RDAssertEqualInt(WEPackageRefusalNotWordDocument,
                     RefusalWith("[Content_Types].xml", "<Types/>", NULL));
    RDAssertEqualInt(WEPackageRefusalNotWordDocument,
                     RefusalWith("[Content_Types].xml",
                                 TypesFor("application/vnd.openxmlformats-officedocument."
                                          "wordprocessingml.document"),
                                 NULL));
    RDAssertEqualInt(WEPackageRefusalNotWordDocument,
                     RefusalWith("word/document.xml", "<w:document xmlns:w=" WNS "/>", NULL));
}

static unsigned ReadOnlyWith(const char *name, const char *content) {
    Package p = Plain();
    Set(&p, name, content);
    WEPackageResult r = Check(&p);
    unsigned reasons = r.refusal == WEPackageRefusalNone ? r.readOnlyReasons : 0xFFFF;
    WEPackageResultFree(&r);
    return reasons;
}

RDTest(packageMakesTemplatesAndMacrosReadOnly) {
    RDAssertEqualInt(WEReadOnlyTemplate,
                     ReadOnlyWith("[Content_Types].xml",
                                  TypesFor("application/vnd.openxmlformats-officedocument."
                                           "wordprocessingml.template.main+xml")));
    RDAssertEqualInt(
        WEReadOnlyMacros,
        ReadOnlyWith("[Content_Types].xml",
                     TypesFor("application/vnd.ms-word.document.macroEnabled.main+xml")));
    RDAssertEqualInt(WEReadOnlyMacros,
                     ReadOnlyWith("[Content_Types].xml",
                                  TypesFor("application/"
                                           "vnd.ms-word.template.macroEnabledTemplate.main+xml")));
    RDAssertEqualInt(
        WEReadOnlyMacros,
        ReadOnlyWith("word/_rels/document.xml.rels",
                     "<Relationships><Relationship Id=\"m\" Type=\"http://schemas.microsoft.com/"
                     "office/2006/relationships/vbaProject\" Target=\"vbaProject.bin\"/>"
                     "</Relationships>"));
}

RDTest(packageMakesAVBAProjectReadOnlyWhereverItIsDeclared) {
    RDAssertEqualInt(WEReadOnlyMacros,
                     ReadOnlyWith("[Content_Types].xml",
                                  "<Types><Default Extension=\"bin\" ContentType=\"application/"
                                  "vnd.ms-office.vbaProject\"/><Override PartName=\"/word/"
                                  "document.xml\" ContentType=\"" MAIN_TYPE "\"/></Types>"));
}

RDTest(packageMakesSignedFilesReadOnly) {
    const char *signedRels =
        "<Relationships><Relationship Id=\"a\" Type=\"" RELS "officeDocument\""
        " Target=\"word/document.xml\"/><Relationship Id=\"s\" Type=\"" PKG
        "relationships/digital-signature/origin\" Target=\"_xmlsignatures/origin.sigs\"/>"
        "</Relationships>";
    RDAssertEqualInt(WEReadOnlySigned, ReadOnlyWith("_rels/.rels", signedRels));
}

RDTest(packageMakesProtectedDocumentsReadOnly) {
    RDAssertEqualInt(WEReadOnlyProtected,
                     ReadOnlyWith("word/settings.xml",
                                  "<w:settings xmlns:w=" WNS "><w:documentProtection w:edit="
                                  "\"readOnly\" w:enforcement=\"1\"/></w:settings>"));
    RDAssertEqualInt(WEReadOnlyProtected,
                     ReadOnlyWith("word/settings.xml",
                                  "<w:settings xmlns:w=" WNS "><w:documentProtection "
                                  "w:enforcement=\"true\"/></w:settings>"));
    RDAssertEqualInt(0, ReadOnlyWith("word/settings.xml",
                                     "<w:settings xmlns:w=" WNS "><w:documentProtection "
                                     "w:enforcement=\"0\"/></w:settings>"));
    RDAssertEqualInt(WEReadOnlyWriteProtected,
                     ReadOnlyWith("word/settings.xml", "<w:settings xmlns:w=" WNS
                                                       "><w:writeProtection w:recommended=\"1\"/>"
                                                       "</w:settings>"));
    // Settings are found through the relationship, wherever they are.
    Package p = Plain();
    Set(&p, "word/settings.xml", NULL);
    Set(&p, "word/other/s.xml",
        "<w:settings xmlns:w=" WNS "><w:documentProtection w:enforcement=\"on\"/></w:settings>");
    Set(&p, "word/_rels/document.xml.rels",
        "<Relationships><Relationship Id=\"a\" Type=\"" RELS "settings\""
        " Target=\"./other/../other/s.xml\"/></Relationships>");
    WEPackageResult r = Check(&p);
    RDAssertEqualInt(WEReadOnlyProtected, r.readOnlyReasons);
    WEPackageResultFree(&r);
}

RDTest(packageMakesStrictAndUnusualDocumentsReadOnly) {
    RDAssertEqualInt(WEReadOnlyStrict,
                     ReadOnlyWith("word/document.xml",
                                  "<w:document xmlns:w=\"http://purl.oclc.org/ooxml/"
                                  "wordprocessingml/main\"><w:body><w:p/></w:body></w:document>"));
    RDAssertEqualInt(WEReadOnlyStrict,
                     ReadOnlyWith("_rels/.rels",
                                  "<Relationships><Relationship Id=\"a\" Type=\"http://purl.oclc."
                                  "org/ooxml/officeDocument/relationships/officeDocument\""
                                  " Target=\"word/document.xml\"/></Relationships>"));
    RDAssertEqualInt(WEReadOnlyUnusualPrefix,
                     ReadOnlyWith("word/document.xml", "<x:document xmlns:x=" WNS
                                                       "><x:body><x:p/></x:body></x:document>"));
}

RDTest(packageCollectsEveryReadOnlyReason) {
    Package p = Plain();
    Set(&p, "[Content_Types].xml",
        TypesFor(
            "application/vnd.openxmlformats-officedocument.wordprocessingml.template.main+xml"));
    Set(&p, "word/settings.xml", "<w:settings xmlns:w=" WNS "><w:writeProtection/></w:settings>");
    WEPackageResult r = Check(&p);
    RDAssertEqualInt(WEReadOnlyTemplate | WEReadOnlyWriteProtected, r.readOnlyReasons);
    WEPackageResultFree(&r);
}

RDTest(packageRecognisesOldWordFiles) {
    const uint8_t ole[] = {0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1, 0};
    const uint8_t zip[] = {'P', 'K', 3, 4, 0, 0, 0, 0};
    RDAssertTrue(WEPackageLooksLikeOldWord(ole, sizeof ole));
    RDAssertTrue(!WEPackageLooksLikeOldWord(ole, 7));
    RDAssertTrue(!WEPackageLooksLikeOldWord(zip, sizeof zip));
}

static int Resolves(const char *source, const char *target, const char *expected) {
    char out[WEPartNameMax + 1];
    int ok = WEResolvePartName(source, (const uint8_t *)target, strlen(target), out);
    return expected ? ok && strcmp(out, expected) == 0 : !ok;
}

RDTest(partNamesResolveLikeURIsInsideThePackage) {
    RDAssertTrue(Resolves("", "word/document.xml", "word/document.xml"));
    RDAssertTrue(Resolves("", "/word/document.xml", "word/document.xml"));
    RDAssertTrue(Resolves("word/document.xml", "media/image1.png", "word/media/image1.png"));
    RDAssertTrue(Resolves("word/document.xml", "/customXml/item1.xml", "customXml/item1.xml"));
    RDAssertTrue(Resolves("word/document.xml", "../customXml/item1.xml", "customXml/item1.xml"));
    RDAssertTrue(Resolves("word/document.xml", "./a/./b/../c.xml", "word/a/c.xml"));
    RDAssertTrue(Resolves("word/document.xml", "my%20file.xml", "word/my file.xml"));
    RDAssertTrue(Resolves("word/document.xml", "a&amp;b.xml", "word/a&b.xml"));
    RDAssertTrue(Resolves("", "a//b.xml", "a/b.xml"));
}

RDTest(partNamesRefuseWhatLeavesThePackage) {
    RDAssertTrue(Resolves("", "../evil.xml", NULL));
    RDAssertTrue(Resolves("word/document.xml", "../../evil.xml", NULL));
    RDAssertTrue(Resolves("word/document.xml", "a/../../../evil.xml", NULL));
    RDAssertTrue(Resolves("", "", NULL));
    RDAssertTrue(Resolves("", "/", NULL));
    RDAssertTrue(Resolves("", "word/", NULL));
    RDAssertTrue(Resolves("", "a%2", NULL));
    RDAssertTrue(Resolves("", "a%zz", NULL));
    RDAssertTrue(Resolves("", "a%00b", NULL));
    RDAssertTrue(Resolves("", "a\\b", NULL));
    RDAssertTrue(Resolves("", "a&bad;", NULL));
    char longName[3000]; // longer than the decoding buffer, too
    memset(longName, 'a', sizeof longName - 1);
    longName[sizeof longName - 1] = 0;
    RDAssertTrue(Resolves("", longName, NULL));
    char longerName[400]; // decodes to more than WEPartNameMax
    memset(longerName, 'a', sizeof longerName - 1);
    longerName[sizeof longerName - 1] = 0;
    RDAssertTrue(Resolves("", longerName, NULL));
}

static const char *WithReference(const char *attribute) {
    static char document[512];
    snprintf(document, sizeof document,
             "<w:document xmlns:w=" WNS " xmlns:r=\"" RELS_NS "\"><w:body><w:p><w:hyperlink %s>"
             "<w:r><w:t>a</w:t></w:r></w:hyperlink></w:p></w:body></w:document>",
             attribute);
    return document;
}

RDTest(packageAcceptsReferencesToRelationshipsThatExist) {
    RDAssertEqualInt(0, ReadOnlyWith("word/document.xml", WithReference("r:id=\"rId2\"")));
    RDAssertEqualInt(0, ReadOnlyWith("word/document.xml", WithReference("w:anchor=\"rId9\"")));
    // Any prefix bound to the namespace counts, declared on any element.
    RDAssertEqualInt(0, ReadOnlyWith("word/document.xml",
                                     "<w:document xmlns:w=" WNS
                                     "><w:body><w:p><w:hyperlink xmlns:q=\"" RELS_NS
                                     "\" q:id=\"rId1\"/></w:p></w:body></w:document>"));
}

RDTest(packageRefusesAReferenceToAMissingRelationship) {
    char part[WEPartNameMax + 1];
    RDAssertEqualInt(WEPackageRefusalDamaged,
                     RefusalWith("word/document.xml", WithReference("r:id=\"rId9\""), part));
    RDAssertTrue(strcmp(part, "word/_rels/document.xml.rels") == 0);
    RDAssertEqualInt(WEPackageRefusalDamaged,
                     RefusalWith("word/document.xml",
                                 "<w:document xmlns:w=" WNS
                                 "><w:body><w:p><w:hyperlink xmlns:q=\"" RELS_NS
                                 "\" q:id=\"nope\"/></w:p></w:body></w:document>",
                                 NULL));
    // No relationships part at all, but a reference.
    Package p = Plain();
    Set(&p, "word/_rels/document.xml.rels", NULL);
    Set(&p, "word/document.xml", WithReference("r:id=\"rId1\""));
    WEPackageResult r = Check(&p);
    RDAssertEqualInt(WEPackageRefusalDamaged, r.refusal);
    WEPackageResultFree(&r);
}

RDTest(packageRefusesRelationshipsWithoutOrWithRepeatedIds) {
    RDAssertEqualInt(WEPackageRefusalDamaged,
                     RefusalWith("word/_rels/document.xml.rels",
                                 "<Relationships><Relationship Type=\"" RELS "settings\""
                                 " Target=\"settings.xml\"/></Relationships>",
                                 NULL));
    RDAssertEqualInt(WEPackageRefusalDamaged,
                     RefusalWith("_rels/.rels",
                                 "<Relationships><Relationship Id=\"a\" Type=\"" RELS
                                 "officeDocument\" Target=\"word/document.xml\"/><Relationship "
                                 "Id=\"a\" Type=\"x\" Target=\"y.xml\"/></Relationships>",
                                 NULL));
}

RDTest(packageRefusesPartsWithTheWrongRoot) {
    char part[WEPartNameMax + 1];
    RDAssertEqualInt(WEPackageRefusalDamaged,
                     RefusalWith("[Content_Types].xml",
                                 "<Relationships><Override PartName=\"/word/document.xml\" "
                                 "ContentType=\"" MAIN_TYPE "\"/></Relationships>",
                                 part));
    RDAssertTrue(strcmp(part, "[Content_Types].xml") == 0);
    RDAssertEqualInt(WEPackageRefusalDamaged,
                     RefusalWith("_rels/.rels",
                                 "<Types><Relationship Id=\"a\" Type=\"" RELS
                                 "officeDocument\" Target=\"word/document.xml\"/></Types>",
                                 part));
    RDAssertTrue(strcmp(part, "_rels/.rels") == 0);
    RDAssertEqualInt(WEPackageRefusalDamaged,
                     RefusalWith("word/settings.xml", "<w:document xmlns:w=" WNS "/>", part));
    RDAssertTrue(strcmp(part, "word/settings.xml") == 0);
}
