// Plain C in a .m file, so both Makefiles pick it up. See WEBodyWriter.h.
#include "WEBodyWriter.h"

#include <stdlib.h>
#include <string.h>

static WEBodyWriteStatus CheckPieces(const WEBlockIndex *index, const WEBodyPiece *pieces,
                                     size_t count) {
    long section = -1;
    for (size_t i = 0; i < index->count; i++)
        if (index->blocks[i].kind == WEBlockSection)
            section = (long)i;
    long last = -1;
    for (size_t i = 0; i < count; i++) {
        long source = pieces[i].source;
        if (source == WEBodyNew) {
            if (!pieces[i].bytes)
                return WEBodyWriteBadPieces;
            continue;
        }
        if (source <= last || source >= (long)index->count)
            return WEBodyWriteBadPieces;
        last = source;
    }
    // The section's settings must be kept, and stay the last thing in the body.
    if (section >= 0 && (count == 0 || pieces[count - 1].source != section))
        return WEBodyWriteSectionLost;
    return WEBodyWriteOK;
}

/// How many section settings the bytes hold: one inside a paragraph ends a section there.
static size_t Sections(const uint8_t *bytes, size_t length) {
    static const char tag[] = "<w:sectPr";
    size_t n = sizeof tag - 1, count = 0;
    for (size_t i = 0; i + n < length; i++)
        if (bytes[i] == '<' && memcmp(bytes + i, tag, n) == 0 &&
            (bytes[i + n] == '>' || bytes[i + n] == '/' || bytes[i + n] <= ' '))
            count++;
    return count;
}

static size_t Put(uint8_t *out, size_t at, const uint8_t *bytes, size_t length) {
    if (length)
        memcpy(out + at, bytes, length);
    return at + length;
}

static const uint8_t *BytesOf(const uint8_t *original, const WEBlockIndex *index,
                              const WEBodyPiece *piece, size_t *length) {
    if (piece->bytes) {
        *length = piece->length;
        return piece->bytes;
    }
    const WEBlock *block = index->blocks + piece->source;
    *length = block->end - block->start;
    return original + block->start;
}

/// Each piece must read back as exactly one block: a new one could hold half a tag, or two blocks.
static WEBodyWriteStatus Verify(const uint8_t *written, size_t writtenLength,
                                const uint8_t *original, const WEBlockIndex *index,
                                const WEBodyPiece *pieces, size_t count) {
    WEBlockIndex again;
    WEBlockIndexStatus status = WEBlockIndexBuild(&again, written, writtenLength);
    int same = status == WEBlockIndexOK && again.count == count;
    for (size_t i = 0; same && i < count; i++) {
        size_t length;
        const uint8_t *bytes = BytesOf(original, index, pieces + i, &length);
        const WEBlock *block = again.blocks + i;
        same = block->end - block->start == length &&
               memcmp(written + block->start, bytes, length) == 0;
    }
    WEBlockIndexFree(&again);
    if (status == WEBlockIndexOutOfMemory)
        return WEBodyWriteOutOfMemory;
    return same ? WEBodyWriteOK : WEBodyWriteNotOneBlock;
}

WEBodyWriteStatus WEBodyWrite(const uint8_t *original, size_t length, const WEBlockIndex *index,
                              const WEBodyPiece *pieces, size_t count, uint8_t **out,
                              size_t *outLength) {
    WEBodyWriteStatus status = CheckPieces(index, pieces, count);
    if (status)
        return status;
    size_t room = length;
    for (size_t i = 0; i < count; i++) {
        if (!pieces[i].bytes)
            continue;
        if (pieces[i].length > SIZE_MAX - room)
            return WEBodyWriteOutOfMemory;
        room += pieces[i].length;
    }
    uint8_t *bytes = malloc(room ? room : 1);
    if (!bytes)
        return WEBodyWriteOutOfMemory;

    const WEBlock *blocks = index->blocks;
    size_t n = index->count;
    size_t at = Put(bytes, 0, original, n ? blocks[0].start : index->bodyContentEnd);
    size_t gap = 0; // the next gap to copy: gap k follows block k
    for (size_t i = 0; i < count; i++) {
        for (; (long)gap < pieces[i].source; gap++)
            at =
                Put(bytes, at, original + blocks[gap].end, blocks[gap + 1].start - blocks[gap].end);
        size_t pieceLength;
        const uint8_t *piece = BytesOf(original, index, pieces + i, &pieceLength);
        at = Put(bytes, at, piece, pieceLength);
    }
    for (; gap + 1 < n; gap++)
        at = Put(bytes, at, original + blocks[gap].end, blocks[gap + 1].start - blocks[gap].end);
    size_t tail = n ? blocks[n - 1].end : index->bodyContentEnd;
    at = Put(bytes, at, original + tail, length - tail);

    // Removing or emptying a paragraph that ends a section would merge the sections' page settings.
    if (Sections(bytes, at) < Sections(original, length))
        status = WEBodyWriteSectionLost;
    else
        status = Verify(bytes, at, original, index, pieces, count);
    if (status) {
        free(bytes);
        return status;
    }
    *out = bytes;
    *outLength = at;
    return WEBodyWriteOK;
}
