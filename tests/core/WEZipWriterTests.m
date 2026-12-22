#import "RDTest.h"
#import "WEZipWriter.h"

#include <stdlib.h>
#include <string.h>
#include <zlib.h>

// Plain C, like the writer. The zip it writes is read back here by hand, field by field; the
// round trip through RDZipArchive is in WEZipRewriteTests.m.

static uint16_t U16(const uint8_t *b) {
    return (uint16_t)(b[0] | (b[1] << 8));
}

static uint32_t U32(const uint8_t *b) {
    return (uint32_t)b[0] | ((uint32_t)b[1] << 8) | ((uint32_t)b[2] << 16) | ((uint32_t)b[3] << 24);
}

static void Put16(uint8_t *b, uint16_t v) {
    b[0] = (uint8_t)v;
    b[1] = (uint8_t)(v >> 8);
}

static void Put32(uint8_t *b, uint32_t v) {
    for (int i = 0; i < 4; i++)
        b[i] = (uint8_t)(v >> (8 * i));
}

/// A central directory record as an original zip would hold it.
typedef struct {
    uint8_t bytes[512];
    size_t length;
} Record;

static Record MakeRecord(const char *name, uint16_t flags, uint16_t method, uint32_t crc,
                         uint32_t compressedSize, uint32_t uncompressedSize, const char *extra,
                         const char *comment) {
    Record r;
    memset(&r, 0, sizeof r);
    uint8_t *b = r.bytes;
    size_t n = strlen(name), e = strlen(extra), c = strlen(comment);
    Put32(b, 0x02014b50);
    Put16(b + 4, 0x031E); // made by: Unix, 3.0
    Put16(b + 6, 10);     // needed: 1.0
    Put16(b + 8, flags);
    Put16(b + 10, method);
    Put16(b + 12, 0x6B5D); // 13:26:58
    Put16(b + 14, 0x5A96); // 2025-04-22
    Put32(b + 16, crc);
    Put32(b + 20, compressedSize);
    Put32(b + 24, uncompressedSize);
    Put16(b + 28, (uint16_t)n);
    Put16(b + 30, (uint16_t)e);
    Put16(b + 32, (uint16_t)c);
    Put16(b + 34, 7);          // disk number: the writer sets 0
    Put16(b + 36, 1);          // internal attributes: text
    Put32(b + 38, 0x81A40000); // external attributes: -rw-r--r--
    Put32(b + 42, 12345);      // the old offset: the writer sets the new one
    memcpy(b + 46, name, n);
    memcpy(b + 46 + n, extra, e);
    memcpy(b + 46 + n + e, comment, c);
    r.length = 46 + n + e + c;
    return r;
}

static uint32_t Crc(const char *text) {
    return (uint32_t)crc32(0, (const Bytef *)text, (uInt)strlen(text));
}

static Record StoredRecord(const char *name, const char *content) {
    uint32_t n = (uint32_t)strlen(content);
    return MakeRecord(name, 0, 0, Crc(content), n, n, "", "");
}

static WEZipWriteStatus AddStored(WEZipWriter *w, const char *name, const char *content) {
    Record r = StoredRecord(name, content);
    return WEZipWriterAddCopy(w, r.bytes, r.length, (const uint8_t *)content, strlen(content));
}

typedef struct {
    uint8_t *bytes;
    size_t length;
    const uint8_t *end;     ///< the end record
    const uint8_t *central; ///< the first central record
} Zip;

static Zip Finish(WEZipWriter *w) {
    Zip z;
    memset(&z, 0, sizeof z);
    if (WEZipWriterFinish(w, &z.bytes, &z.length) != WEZipWriteOK || z.length < 22)
        return z;
    z.end = z.bytes + z.length - 22;
    z.central = z.bytes + U32(z.end + 16);
    return z;
}

/// The `index`th central record of `z`.
static const uint8_t *CentralAt(const Zip *z, int index) {
    const uint8_t *c = z->central;
    while (index-- > 0)
        c += 46 + U16(c + 28) + U16(c + 30) + U16(c + 32);
    return c;
}

RDTest(zipWriterWritesAnEmptyArchive) {
    WEZipWriter w;
    WEZipWriterInit(&w);
    Zip z = Finish(&w);
    RDAssertEqualInt(22, z.length);
    RDAssertEqualInt(0x06054b50, U32(z.end));
    RDAssertEqualInt(0, U16(z.end + 10));
    RDAssertEqualInt(0, U32(z.end + 12));
    RDAssertEqualInt(0, U32(z.end + 16));
    free(z.bytes);
}

RDTest(zipWriterCopiesAStoredEntryWithItsHeaderFields) {
    WEZipWriter w;
    WEZipWriterInit(&w);
    Record r = MakeRecord("word/a.xml", 0x0800, 0, Crc("hello"), 5, 5, "XY\2\1ab", "note");
    RDAssertEqualInt(WEZipWriteOK,
                     WEZipWriterAddCopy(&w, r.bytes, r.length, (const uint8_t *)"hello", 5));
    Zip z = Finish(&w);
    const uint8_t *l = z.bytes;
    RDAssertEqualInt(0x04034b50, U32(l));
    RDAssertEqualInt(10, U16(l + 4));
    RDAssertEqualInt(0x0800, U16(l + 6));
    RDAssertEqualInt(0, U16(l + 8));
    RDAssertEqualInt(0x6B5D, U16(l + 10));
    RDAssertEqualInt(0x5A96, U16(l + 12));
    RDAssertEqualInt(Crc("hello"), U32(l + 14));
    RDAssertEqualInt(5, U32(l + 18));
    RDAssertEqualInt(5, U32(l + 22));
    RDAssertEqualInt(10, U16(l + 26));
    RDAssertEqualInt(6, U16(l + 28));
    RDAssertTrue(memcmp(l + 30, "word/a.xmlXY\2\1ab", 16) == 0);
    RDAssertTrue(memcmp(l + 46, "hello", 5) == 0);
    // The central record is the original one, with the offset and disk number corrected.
    const uint8_t *c = z.central;
    RDAssertEqualInt(51, U32(z.end + 16));
    RDAssertEqualInt(r.length, U32(z.end + 12));
    RDAssertTrue(memcmp(c, r.bytes, 34) == 0);
    RDAssertEqualInt(0, U16(c + 34));
    RDAssertTrue(memcmp(c + 36, r.bytes + 36, 6) == 0);
    RDAssertEqualInt(0, U32(c + 42));
    RDAssertTrue(memcmp(c + 46, r.bytes + 46, r.length - 46) == 0);
    RDAssertEqualInt(z.length, 51 + r.length + 22);
    free(z.bytes);
}

RDTest(zipWriterCopiesCompressedBytesWithoutTouchingThem) {
    // Not a valid deflate stream: the writer must not look inside.
    const char *stored = "\x01\x02\x03\x04\x05\x06\x07";
    Record r = MakeRecord("big.bin", 0x0002 | 0x0008, 8, 0xDEADBEEF, 7, 1000, "", "");
    WEZipWriter w;
    WEZipWriterInit(&w);
    RDAssertEqualInt(WEZipWriteOK,
                     WEZipWriterAddCopy(&w, r.bytes, r.length, (const uint8_t *)stored, 7));
    Zip z = Finish(&w);
    RDAssertEqualInt(0x0002, U16(z.bytes + 6)); // bit 3 cleared, bit 1 kept
    RDAssertEqualInt(0x0002, U16(z.central + 8));
    RDAssertEqualInt(8, U16(z.bytes + 8));
    RDAssertEqualInt(0xDEADBEEF, U32(z.bytes + 14));
    RDAssertEqualInt(7, U32(z.bytes + 18));
    RDAssertEqualInt(1000, U32(z.bytes + 22));
    RDAssertTrue(memcmp(z.bytes + 30 + 7, stored, 7) == 0);
    // No data descriptor after the data: the central directory follows at once.
    RDAssertEqualInt(30 + 7 + 7, U32(z.end + 16));
    free(z.bytes);
}

RDTest(zipWriterKeepsTheOrderAndTheOffsets) {
    WEZipWriter w;
    WEZipWriterInit(&w);
    RDAssertEqualInt(WEZipWriteOK, AddStored(&w, "b", "two"));
    RDAssertEqualInt(WEZipWriteOK, AddStored(&w, "a", "one!"));
    RDAssertEqualInt(WEZipWriteOK, AddStored(&w, "c", ""));
    Zip z = Finish(&w);
    RDAssertEqualInt(3, U16(z.end + 8));
    RDAssertEqualInt(3, U16(z.end + 10));
    const char *names = "bac";
    size_t expected = 0;
    const char *contents[] = {"two", "one!", ""};
    for (int i = 0; i < 3; i++) {
        const uint8_t *c = CentralAt(&z, i);
        RDAssertEqualInt(names[i], c[46]);
        RDAssertEqualInt(expected, U32(c + 42));
        const uint8_t *l = z.bytes + U32(c + 42);
        RDAssertEqualInt(0x04034b50, U32(l));
        RDAssertEqualInt(names[i], l[30]);
        RDAssertTrue(memcmp(l + 31, contents[i], strlen(contents[i])) == 0);
        expected += 31 + strlen(contents[i]);
    }
    RDAssertEqualInt(expected, U32(z.end + 16));
    free(z.bytes);
}

static int Inflates(const uint8_t *stored, size_t storedLength, const char *expected) {
    size_t n = strlen(expected);
    uint8_t *out = malloc(n + 1);
    z_stream s;
    memset(&s, 0, sizeof s);
    inflateInit2(&s, -15);
    s.next_in = (Bytef *)stored;
    s.avail_in = (uInt)storedLength;
    s.next_out = out;
    s.avail_out = (uInt)n + 1;
    int status = inflate(&s, Z_FINISH);
    int ok = status == Z_STREAM_END && s.total_out == n && memcmp(out, expected, n) == 0;
    inflateEnd(&s);
    free(out);
    return ok;
}

RDTest(zipWriterDeflatesNewContentUnderTheOldRecord) {
    const char *text =
        "<w:document>aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa</w:document>";
    Record r = MakeRecord("word/document.xml", 0x0800 | 0x0008 | 0x0004, 0, 1, 2, 2, "ex", "c");
    WEZipWriter w;
    WEZipWriterInit(&w);
    RDAssertEqualInt(WEZipWriteOK, AddStored(&w, "first", "1"));
    RDAssertEqualInt(WEZipWriteOK, WEZipWriterAddDeflated(&w, r.bytes, r.length, 0x1111, 0x2222,
                                                          (const uint8_t *)text, strlen(text)));
    Zip z = Finish(&w);
    const uint8_t *c = CentralAt(&z, 1);
    const uint8_t *l = z.bytes + U32(c + 42);
    RDAssertEqualInt(30 + 5 + 1, U32(c + 42));
    for (int i = 0; i < 2; i++) { // the local header, then the central record
        const uint8_t *h = i ? c + 2 : l;
        RDAssertEqualInt(20, U16(h + 4));     // deflate needs 2.0
        RDAssertEqualInt(0x0800, U16(h + 6)); // only the UTF-8 flag is kept
        RDAssertEqualInt(8, U16(h + 8));
        RDAssertEqualInt(0x1111, U16(h + 10));
        RDAssertEqualInt(0x2222, U16(h + 12));
        RDAssertEqualInt(Crc(text), U32(h + 14));
        RDAssertEqualInt(strlen(text), U32(h + 22));
    }
    uint32_t compressed = U32(l + 18);
    RDAssertTrue(compressed < strlen(text));
    RDAssertEqualInt(compressed, U32(c + 20));
    RDAssertTrue(memcmp(c + 46, "word/document.xmlexc", 20) == 0);
    RDAssertTrue(memcmp(l + 30, "word/document.xmlex", 19) == 0);
    RDAssertTrue(Inflates(l + 30 + 19, compressed, text));
    RDAssertEqualInt(36 + 30 + 19 + compressed, U32(z.end + 16));
    free(z.bytes);
}

RDTest(zipWriterDeflatesEmptyContent) {
    Record r = StoredRecord("empty", "");
    WEZipWriter w;
    WEZipWriterInit(&w);
    RDAssertEqualInt(WEZipWriteOK, WEZipWriterAddDeflated(&w, r.bytes, r.length, 0, 0x21, NULL, 0));
    Zip z = Finish(&w);
    RDAssertEqualInt(0, U32(z.bytes + 14));
    RDAssertEqualInt(0, U32(z.bytes + 22));
    RDAssertTrue(Inflates(z.bytes + 35, U32(z.bytes + 18), ""));
    free(z.bytes);
}

static WEZipWriteStatus CopyOnce(Record r, const char *stored, size_t storedLength) {
    WEZipWriter w;
    WEZipWriterInit(&w);
    WEZipWriteStatus status =
        WEZipWriterAddCopy(&w, r.bytes, r.length, (const uint8_t *)stored, storedLength);
    WEZipWriterFree(&w);
    return status;
}

RDTest(zipWriterRefusesWhatItCannotCopyFaithfully) {
    Record r = StoredRecord("a", "abc");
    RDAssertEqualInt(WEZipWriteOK, CopyOnce(r, "abc", 3));
    Record bad = r;
    bad.bytes[0] = 'X';
    RDAssertEqualInt(WEZipWriteBadRecord, CopyOnce(bad, "abc", 3));
    bad = r;
    bad.length--;
    RDAssertEqualInt(WEZipWriteBadRecord, CopyOnce(bad, "abc", 3));
    bad = r;
    bad.length = 45;
    RDAssertEqualInt(WEZipWriteBadRecord, CopyOnce(bad, "abc", 3));
    RDAssertEqualInt(WEZipWriteUnsupported,
                     CopyOnce(MakeRecord("a", 1, 0, 0, 3, 3, "", ""), "abc", 3));
    RDAssertEqualInt(WEZipWriteUnsupported,
                     CopyOnce(MakeRecord("a", 0, 12, 0, 3, 3, "", ""), "abc", 3));
    RDAssertEqualInt(WEZipWriteSizeMismatch, CopyOnce(r, "abcd", 4));
    RDAssertEqualInt(WEZipWriteSizeMismatch,
                     CopyOnce(MakeRecord("a", 0, 0, 0, 3, 4, "", ""), "abc", 3));
    RDAssertEqualInt(WEZipWriteBadName, CopyOnce(MakeRecord("", 0, 0, 0, 3, 3, "", ""), "abc", 3));
    RDAssertEqualInt(WEZipWriteTooLarge,
                     CopyOnce(MakeRecord("a", 0, 8, 0, 3, 0xFFFFFFFF, "", ""), "abc", 3));
    RDAssertEqualInt(WEZipWriteTooLarge,
                     CopyOnce(MakeRecord("a", 0, 8, 0, 0xFFFFFFFF, 3, "", ""), "abc", 3));
}

RDTest(zipWriterRefusesAnEncryptedRecordForNewContent) {
    Record r = MakeRecord("a", 1, 8, 0, 3, 3, "", "");
    WEZipWriter w;
    WEZipWriterInit(&w);
    RDAssertEqualInt(WEZipWriteUnsupported,
                     WEZipWriterAddDeflated(&w, r.bytes, r.length, 0, 0, (const uint8_t *)"x", 1));
    WEZipWriterFree(&w);
}

RDTest(zipWriterRefusesARepeatedName) {
    WEZipWriter w;
    WEZipWriterInit(&w);
    RDAssertEqualInt(WEZipWriteOK, AddStored(&w, "word/a.xml", "1"));
    RDAssertEqualInt(WEZipWriteOK, AddStored(&w, "word/a.xm", "2"));
    RDAssertEqualInt(WEZipWriteOK, AddStored(&w, "word/a.xmll", "3"));
    RDAssertEqualInt(WEZipWriteBadName, AddStored(&w, "word/a.xml", "4"));
    WEZipWriterFree(&w);
}

RDTest(zipWriterStopsForGoodAfterAFailure) {
    WEZipWriter w;
    WEZipWriterInit(&w);
    RDAssertEqualInt(WEZipWriteOK, AddStored(&w, "a", "1"));
    RDAssertEqualInt(WEZipWriteBadName, AddStored(&w, "a", "1"));
    RDAssertEqualInt(WEZipWriteFailedBefore, AddStored(&w, "b", "2"));
    Record r = StoredRecord("c", "");
    RDAssertEqualInt(WEZipWriteFailedBefore,
                     WEZipWriterAddDeflated(&w, r.bytes, r.length, 0, 0, NULL, 0));
    uint8_t *bytes = NULL;
    size_t length = 0;
    RDAssertEqualInt(WEZipWriteFailedBefore, WEZipWriterFinish(&w, &bytes, &length));
    RDAssertTrue(bytes == NULL);
    WEZipWriterFree(&w);
}

RDTest(zipWriterRefusesWhatWouldNeedZip64) {
    // 65,535 entries already written: pretend, as writing them takes long (each name is compared
    // with every earlier one). The limit is checked before the buffers are touched.
    WEZipWriter w;
    WEZipWriterInit(&w);
    RDAssertEqualInt(WEZipWriteOK, AddStored(&w, "real", ""));
    w.count = 65534;
    RDAssertEqualInt(WEZipWriteOK, AddStored(&w, "last", ""));
    RDAssertEqualInt(65535, w.count);
    RDAssertEqualInt(WEZipWriteTooLarge, AddStored(&w, "one more", ""));
    WEZipWriterFree(&w);

    // An archive already near 4 GB: pretend, without the memory. Refused before anything is
    // written, so the missing buffer is never touched.
    WEZipWriterInit(&w);
    w.length = 0xFFFFFFF0u;
    RDAssertEqualInt(WEZipWriteTooLarge, AddStored(&w, "a", "0123456789"));
    w.length = 0;
    WEZipWriterFree(&w);
}

RDTest(zipDOSDateTimeEncodesAndClamps) {
    uint16_t t, d;
    WEZipDOSDateTime(2026, 12, 22, 13, 57, 29, &t, &d);
    RDAssertEqualInt((13 << 11) | (57 << 5) | 14, t);
    RDAssertEqualInt((46 << 9) | (12 << 5) | 22, d);
    WEZipDOSDateTime(1979, 6, 6, 6, 6, 6, &t, &d);
    RDAssertEqualInt(0, t);
    RDAssertEqualInt((1 << 5) | 1, d);
    WEZipDOSDateTime(2108, 1, 1, 0, 0, 0, &t, &d);
    RDAssertEqualInt((23 << 11) | (59 << 5) | 29, t);
    RDAssertEqualInt((127 << 9) | (12 << 5) | 31, d);
}
