// Builds the new main document part for the saver (PLAN.md 6.4 steps 2 and 3, task 1.6). The result
// is the original bytes with blocks kept, replaced, removed or added. Everything outside the
// blocks, gaps between them included, is copied unchanged. Plain C, like WEBlockIndex.
#ifndef WEBodyWriter_h
#define WEBodyWriter_h

#include "WEBlockIndex.h"

enum { WEBodyNew = -1 };

/// One block of the new body, in order.
typedef struct {
    long source;          ///< index of the original block, or WEBodyNew
    const uint8_t *bytes; ///< the new bytes; NULL keeps the original ones
    size_t length;
} WEBodyPiece;

typedef enum {
    WEBodyWriteOK = 0,
    WEBodyWriteBadPieces,   ///< sources out of order or out of range, or a new block without bytes
    WEBodyWriteSectionLost, ///< the last section's settings were dropped, or something follows them
    WEBodyWriteNotOneBlock, ///< a piece is not exactly one well-formed block
    WEBodyWriteOutOfMemory,
} WEBodyWriteStatus;

/// `index` must be the OK index of `original`. On success `*out` must be released with free().
WEBodyWriteStatus WEBodyWrite(const uint8_t *original, size_t length, const WEBlockIndex *index,
                              const WEBodyPiece *pieces, size_t count, uint8_t **out,
                              size_t *outLength);

#endif
