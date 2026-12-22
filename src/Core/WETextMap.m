#import "WETextMap.h"

typedef struct {
    NSUInteger length, decoration;
} Block;

/// The characters of the paragraph itself: what is left after the decoration and the newline.
static NSUInteger Content(const Block *b) {
    return b->length > b->decoration ? b->length - b->decoration - 1 : 0;
}

@implementation WETextMap

- (instancetype)init {
    self = [super init];
    if (self)
        _blocks = [[NSMutableData alloc] init];
    return self;
}

- (NSUInteger)count {
    return _blocks.length / sizeof(Block);
}

- (NSUInteger)length {
    return [self startOf:self.count];
}

// shortcut: a sum from the top on every call; keep running totals if typing lags in long documents
- (NSUInteger)startOf:(NSUInteger)block {
    const Block *blocks = (const Block *)_blocks.bytes;
    NSUInteger start = 0;
    for (NSUInteger i = 0; i < block && i < self.count; i++)
        start += blocks[i].length;
    return start;
}

- (void)replaceBlocks:(NSRange)range
              lengths:(const NSUInteger *)lengths
          decorations:(const NSUInteger *)decorations
                count:(NSUInteger)count {
    NSMutableData *added = [NSMutableData dataWithLength:count * sizeof(Block)];
    Block *blocks = (Block *)added.mutableBytes;
    for (NSUInteger i = 0; i < count; i++) {
        blocks[i].length = lengths[i];
        blocks[i].decoration = decorations[i];
    }
    [_blocks replaceBytesInRange:NSMakeRange(range.location * sizeof(Block),
                                             range.length * sizeof(Block))
                       withBytes:added.bytes
                          length:added.length];
}

- (NSRange)rangeOfBlock:(NSUInteger)block {
    NSUInteger length = block < self.count ? ((const Block *)_blocks.bytes)[block].length : 0;
    return NSMakeRange([self startOf:block], length);
}

- (WEPosition)positionAt:(NSUInteger)index {
    const Block *blocks = (const Block *)_blocks.bytes;
    NSUInteger start = 0, last = NSNotFound;
    for (NSUInteger i = 0; i < self.count; i++) {
        if (!blocks[i].length)
            continue;
        last = i;
        if (index < start + blocks[i].length) {
            NSUInteger in = index - start;
            in = in > blocks[i].decoration ? in - blocks[i].decoration : 0;
            return WEAt(i, MIN(in, Content(blocks + i)));
        }
        start += blocks[i].length;
    }
    return last == NSNotFound ? WEAt(0, 0) : WEAt(last, Content(blocks + last));
}

- (NSUInteger)indexAt:(WEPosition)position {
    if (position.block >= self.count)
        return self.length;
    const Block *b = (const Block *)_blocks.bytes + position.block;
    return [self startOf:position.block] + b->decoration + MIN(position.offset, Content(b));
}

- (BOOL)rangeIsDecoration:(NSRange)range {
    const Block *blocks = (const Block *)_blocks.bytes;
    NSUInteger start = 0;
    for (NSUInteger i = 0; i < self.count; i++) {
        if (range.location < start + blocks[i].length)
            return NSMaxRange(range) <= start + blocks[i].decoration;
        start += blocks[i].length;
    }
    return NO;
}

@end
