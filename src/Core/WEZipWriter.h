// Writes a new zip for the saver (PLAN.md 6.4, task 1.5). Every entry is described by its central
// directory record from the original zip, so its name, extra field, comment, attributes and version
// numbers are kept byte for byte. An unchanged entry is copied still compressed; a changed one is
// deflated afresh. Sizes always go in the local header, so flag bit 3 (a data descriptor after the
// data) is cleared. Plain C with zlib, like WEXMLScanner.
//
// Refused, never written: anything ZIP64 would need (more than 65,535 entries, an offset or size
// that does not fit in 32 bits), encrypted entries, methods other than stored and deflated, stored
// bytes that do not match the record's sizes, an empty or repeated name, a malformed record.
#ifndef WEZipWriter_h
#define WEZipWriter_h

#include <stddef.h>
#include <stdint.h>

typedef enum {
    WEZipWriteOK = 0,
    WEZipWriteBadRecord,    ///< not a well-formed central directory record
    WEZipWriteUnsupported,  ///< encrypted, or a method other than 0 (stored) and 8 (deflated)
    WEZipWriteSizeMismatch, ///< the stored bytes do not match the record's sizes
    WEZipWriteBadName,      ///< empty, or already in the archive
    WEZipWriteTooLarge,     ///< would need ZIP64: more than 65,535 entries or 4 GB
    WEZipWriteOutOfMemory,
    WEZipWriteFailedBefore, ///< an earlier call failed; the archive cannot be finished
} WEZipWriteStatus;

typedef struct {
    uint8_t *bytes; ///< local headers and data so far
    size_t length, capacity;
    uint8_t *central; ///< the central directory so far
    size_t centralLength, centralCapacity;
    uint32_t count;
    WEZipWriteStatus
        failure; ///< the first failure; every later call returns WEZipWriteFailedBefore
} WEZipWriter;

void WEZipWriterInit(WEZipWriter *writer);

/// Copies an entry unchanged: `record` is its central directory record (46 bytes, then the name,
/// extra field and comment), `stored` its bytes as stored in the original zip.
WEZipWriteStatus WEZipWriterAddCopy(WEZipWriter *writer, const uint8_t *record, size_t recordLength,
                                    const uint8_t *stored, size_t storedLength);

/// Adds new content under an existing entry's record (same name, extra field, comment and
/// attributes): deflated at zlib's default level, dated `modTime` and `modDate` (MS-DOS format).
WEZipWriteStatus WEZipWriterAddDeflated(WEZipWriter *writer, const uint8_t *record,
                                        size_t recordLength, uint16_t modTime, uint16_t modDate,
                                        const uint8_t *data, size_t length);

/// Appends the central directory and the end record, and hands over the zip: `*bytes` must be
/// released with free(). The writer is empty afterwards. On failure nothing is handed over.
WEZipWriteStatus WEZipWriterFinish(WEZipWriter *writer, uint8_t **bytes, size_t *length);

/// Releases everything. Safe after Finish and after a failure.
void WEZipWriterFree(WEZipWriter *writer);

/// MS-DOS time and date for a local calendar time (month 1-12). Clamped to 1980-01-01 00:00:00 and
/// 2107-12-31 23:59:58; seconds are rounded down to even, as the format stores two-second steps.
void WEZipDOSDateTime(int year, int month, int day, int hour, int minute, int second,
                      uint16_t *modTime, uint16_t *modDate);

#endif
