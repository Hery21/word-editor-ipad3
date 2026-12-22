// Plain C in a .m file, so both Makefiles pick it up. See WEZipWriter.h.
#include "WEZipWriter.h"

#include <stdlib.h>
#include <string.h>
#include <zlib.h>

enum {
    CentralSize = 46, // fixed part of a central directory record
    LocalSize = 30,   // fixed part of a local header
    EndSize = 22,     // end of central directory record, without a comment
    MaxEntries = 0xFFFF,
};
static const uint64_t MaxOffset = 0xFFFFFFFEu; // 0xFFFFFFFF means "see ZIP64"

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

void WEZipWriterInit(WEZipWriter *writer) {
    memset(writer, 0, sizeof *writer);
}

void WEZipWriterFree(WEZipWriter *writer) {
    free(writer->bytes);
    free(writer->central);
    memset(writer, 0, sizeof *writer);
}

static WEZipWriteStatus Fail(WEZipWriter *writer, WEZipWriteStatus status) {
    writer->failure = status;
    return status;
}

/// Room for `more` bytes after `*length`. Returns 0 when memory runs out.
static int Reserve(uint8_t **buffer, size_t *length, size_t *capacity, size_t more) {
    if (more <= *capacity - *length)
        return 1;
    if (more > SIZE_MAX / 2 - *length)
        return 0;
    size_t wanted = *length + more;
    size_t grown = *capacity ? *capacity : 4096;
    while (grown < wanted)
        grown *= 2;
    uint8_t *bigger = realloc(*buffer, grown);
    if (!bigger)
        return 0;
    *buffer = bigger;
    *capacity = grown;
    return 1;
}

/// The parts of a central directory record this writer reads.
typedef struct {
    uint16_t versionNeeded, flags, method;
    uint32_t crc, compressedSize, uncompressedSize;
    size_t nameLength, extraLength;
} Record;

static WEZipWriteStatus ReadRecord(const WEZipWriter *writer, const uint8_t *b, size_t length,
                                   Record *r) {
    if (length < CentralSize || U32(b) != 0x02014b50)
        return WEZipWriteBadRecord;
    r->versionNeeded = U16(b + 6);
    r->flags = U16(b + 8);
    r->method = U16(b + 10);
    r->crc = U32(b + 16);
    r->compressedSize = U32(b + 20);
    r->uncompressedSize = U32(b + 24);
    r->nameLength = U16(b + 28);
    r->extraLength = U16(b + 30);
    if (length != CentralSize + r->nameLength + r->extraLength + U16(b + 32))
        return WEZipWriteBadRecord;
    if (r->compressedSize == 0xFFFFFFFFu || r->uncompressedSize == 0xFFFFFFFFu)
        return WEZipWriteTooLarge;
    if (r->nameLength == 0)
        return WEZipWriteBadName;
    // Already written? Names are compared as bytes, as the zip stores them.
    for (size_t at = 0; at < writer->centralLength;) {
        const uint8_t *other = writer->central + at;
        size_t n = U16(other + 28);
        if (n == r->nameLength && memcmp(other + CentralSize, b + CentralSize, n) == 0)
            return WEZipWriteBadName;
        at += CentralSize + n + U16(other + 30) + U16(other + 32);
    }
    return WEZipWriteOK;
}

/// Writes the local header, the data and the central record, the record patched with what changed.
static WEZipWriteStatus Append(WEZipWriter *w, const uint8_t *record, size_t recordLength,
                               const Record *r, uint16_t version, uint16_t flags, uint16_t method,
                               uint16_t modTime, uint16_t modDate, uint32_t crc,
                               uint32_t compressedSize, uint32_t uncompressedSize,
                               const uint8_t *data) {
    if (w->count == MaxEntries)
        return Fail(w, WEZipWriteTooLarge);
    size_t local = LocalSize + r->nameLength + r->extraLength;
    // Everything written so far plus this entry, the central directory and the end record must stay
    // addressable with 32-bit offsets.
    if ((uint64_t)w->length + local + compressedSize + w->centralLength + recordLength + EndSize >
        MaxOffset)
        return Fail(w, WEZipWriteTooLarge);
    if (!Reserve(&w->bytes, &w->length, &w->capacity, local + compressedSize) ||
        !Reserve(&w->central, &w->centralLength, &w->centralCapacity, recordLength))
        return Fail(w, WEZipWriteOutOfMemory);
    uint32_t offset = (uint32_t)w->length;

    uint8_t *h = w->bytes + w->length;
    Put32(h, 0x04034b50);
    Put16(h + 4, version);
    Put16(h + 6, flags);
    Put16(h + 8, method);
    Put16(h + 10, modTime);
    Put16(h + 12, modDate);
    Put32(h + 14, crc);
    Put32(h + 18, compressedSize);
    Put32(h + 22, uncompressedSize);
    Put16(h + 26, (uint16_t)r->nameLength);
    Put16(h + 28, (uint16_t)r->extraLength);
    memcpy(h + LocalSize, record + CentralSize, r->nameLength + r->extraLength);
    if (compressedSize)
        memcpy(h + local, data, compressedSize);
    w->length += local + compressedSize;

    uint8_t *c = w->central + w->centralLength;
    memcpy(c, record, recordLength);
    Put16(c + 6, version);
    Put16(c + 8, flags);
    Put16(c + 10, method);
    Put16(c + 12, modTime);
    Put16(c + 14, modDate);
    Put32(c + 16, crc);
    Put32(c + 20, compressedSize);
    Put32(c + 24, uncompressedSize);
    Put16(c + 34, 0); // disk number
    Put32(c + 42, offset);
    w->centralLength += recordLength;
    w->count++;
    return WEZipWriteOK;
}

WEZipWriteStatus WEZipWriterAddCopy(WEZipWriter *writer, const uint8_t *record, size_t recordLength,
                                    const uint8_t *stored, size_t storedLength) {
    if (writer->failure)
        return WEZipWriteFailedBefore;
    Record r;
    WEZipWriteStatus status = ReadRecord(writer, record, recordLength, &r);
    if (status)
        return Fail(writer, status);
    if ((r.flags & 1) || (r.method != 0 && r.method != 8))
        return Fail(writer, WEZipWriteUnsupported);
    if (storedLength != r.compressedSize ||
        (r.method == 0 && r.compressedSize != r.uncompressedSize))
        return Fail(writer, WEZipWriteSizeMismatch);
    return Append(writer, record, recordLength, &r, r.versionNeeded, (uint16_t)(r.flags & ~8u),
                  r.method, U16(record + 12), U16(record + 14), r.crc, r.compressedSize,
                  r.uncompressedSize, stored);
}

WEZipWriteStatus WEZipWriterAddDeflated(WEZipWriter *writer, const uint8_t *record,
                                        size_t recordLength, uint16_t modTime, uint16_t modDate,
                                        const uint8_t *data, size_t length) {
    if (writer->failure)
        return WEZipWriteFailedBefore;
    Record r;
    WEZipWriteStatus status = ReadRecord(writer, record, recordLength, &r);
    if (status)
        return Fail(writer, status);
    if (r.flags & 1)
        return Fail(writer, WEZipWriteUnsupported);
    if ((uint64_t)length > MaxOffset)
        return Fail(writer, WEZipWriteTooLarge);
    uLong bound = compressBound((uLong)length);
    uint8_t *compressed = malloc(bound ? bound : 1);
    if (!compressed)
        return Fail(writer, WEZipWriteOutOfMemory);
    z_stream s;
    memset(&s, 0, sizeof s);
    // Raw deflate (negative window bits): a zip entry has no zlib header or trailer.
    if (deflateInit2(&s, Z_DEFAULT_COMPRESSION, Z_DEFLATED, -15, 8, Z_DEFAULT_STRATEGY) != Z_OK) {
        free(compressed);
        return Fail(writer, WEZipWriteOutOfMemory);
    }
    s.next_in = (Bytef *)data;
    s.avail_in = (uInt)length;
    s.next_out = compressed;
    s.avail_out = (uInt)bound;
    int deflated = deflate(&s, Z_FINISH);
    uLong compressedSize = s.total_out;
    deflateEnd(&s);
    if (deflated != Z_STREAM_END) {
        free(compressed);
        return Fail(writer, WEZipWriteOutOfMemory);
    }
    uint32_t crc = (uint32_t)crc32(0, length ? data : Z_NULL, (uInt)length);
    // Keep only the UTF-8 name flag: no encryption, no data descriptor, default compression.
    // Deflate needs version 2.0 to extract.
    uint16_t version = r.versionNeeded < 20 ? 20 : r.versionNeeded;
    status = Append(writer, record, recordLength, &r, version, (uint16_t)(r.flags & 0x0800), 8,
                    modTime, modDate, crc, (uint32_t)compressedSize, (uint32_t)length, compressed);
    free(compressed);
    return status;
}

WEZipWriteStatus WEZipWriterFinish(WEZipWriter *writer, uint8_t **bytes, size_t *length) {
    if (writer->failure)
        return WEZipWriteFailedBefore;
    size_t centralOffset = writer->length;
    if (!Reserve(&writer->bytes, &writer->length, &writer->capacity,
                 writer->centralLength + EndSize))
        return Fail(writer, WEZipWriteOutOfMemory);
    if (writer->centralLength)
        memcpy(writer->bytes + writer->length, writer->central, writer->centralLength);
    writer->length += writer->centralLength;
    uint8_t *e = writer->bytes + writer->length;
    Put32(e, 0x06054b50);
    Put16(e + 4, 0); // this disk
    Put16(e + 6, 0); // disk with the central directory
    Put16(e + 8, (uint16_t)writer->count);
    Put16(e + 10, (uint16_t)writer->count);
    Put32(e + 12, (uint32_t)writer->centralLength);
    Put32(e + 16, (uint32_t)centralOffset);
    Put16(e + 20, 0); // no comment
    writer->length += EndSize;
    *bytes = writer->bytes;
    *length = writer->length;
    writer->bytes = NULL;
    WEZipWriterFree(writer);
    return WEZipWriteOK;
}

void WEZipDOSDateTime(int year, int month, int day, int hour, int minute, int second,
                      uint16_t *modTime, uint16_t *modDate) {
    if (year < 1980) {
        year = 1980;
        month = day = 1;
        hour = minute = second = 0;
    } else if (year > 2107) {
        year = 2107;
        month = 12;
        day = 31;
        hour = 23;
        minute = 59;
        second = 58;
    }
    *modTime = (uint16_t)((hour << 11) | (minute << 5) | (second / 2));
    *modDate = (uint16_t)(((year - 1980) << 9) | (month << 5) | day);
}
