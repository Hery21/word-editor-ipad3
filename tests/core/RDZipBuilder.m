#import "RDZipBuilder.h"
#import <zlib.h>

static void Put16(NSMutableData *d, uint16_t v) {
    uint8_t b[2] = {(uint8_t)v, (uint8_t)(v >> 8)};
    [d appendBytes:b length:2];
}

static void Put32(NSMutableData *d, uint32_t v) {
    uint8_t b[4] = {(uint8_t)v, (uint8_t)(v >> 8), (uint8_t)(v >> 16), (uint8_t)(v >> 24)};
    [d appendBytes:b length:4];
}

static NSData *RawDeflate(NSData *data) {
    z_stream s;
    memset(&s, 0, sizeof s);
    deflateInit2(&s, Z_DEFAULT_COMPRESSION, Z_DEFLATED, -15, 8, Z_DEFAULT_STRATEGY);
    NSMutableData *out = [NSMutableData dataWithLength:deflateBound(&s, (uLong)data.length) + 16];
    s.next_in = (Bytef *)data.bytes;
    s.avail_in = (uInt)data.length;
    s.next_out = out.mutableBytes;
    s.avail_out = (uInt)out.length;
    deflate(&s, Z_FINISH);
    out.length = s.total_out;
    deflateEnd(&s);
    return out;
}

@implementation RDZipBuilder

+ (NSData *)zipWithEntries:(NSArray *)entries comment:(NSString *)comment {
    NSMutableData *out = [NSMutableData data];
    NSMutableData *central = [NSMutableData data];
    for (NSDictionary *entry in entries) {
        NSData *data = [entry objectForKey:@"data"];
        BOOL deflate = [[entry objectForKey:@"deflate"] boolValue];
        NSData *stored = deflate ? RawDeflate(data) : data;
        uint16_t method = [entry objectForKey:@"method"]
                              ? [[entry objectForKey:@"method"] unsignedShortValue]
                              : (deflate ? 8 : 0);
        uint16_t flags = [[entry objectForKey:@"flags"] unsignedShortValue];
        uint32_t crc = (uint32_t)crc32(0, data.length ? data.bytes : NULL, (uInt)data.length);
        NSData *name = [[entry objectForKey:@"name"] dataUsingEncoding:NSUTF8StringEncoding];
        uint32_t offset = (uint32_t)out.length;

        Put32(out, 0x04034b50);
        Put16(out, 20);
        Put16(out, flags);
        Put16(out, method);
        Put16(out, 0);
        Put16(out, 0x21);
        Put32(out, crc);
        Put32(out, (uint32_t)stored.length);
        Put32(out, (uint32_t)data.length);
        Put16(out, (uint16_t)name.length);
        Put16(out, 0);
        [out appendData:name];
        [out appendData:stored];

        Put32(central, 0x02014b50);
        Put16(central, 20);
        Put16(central, 20);
        Put16(central, flags);
        Put16(central, method);
        Put16(central, 0);
        Put16(central, 0x21);
        Put32(central, crc);
        Put32(central, (uint32_t)stored.length);
        Put32(central, (uint32_t)data.length);
        Put16(central, (uint16_t)name.length);
        Put16(central, 0);
        Put16(central, 0);
        Put16(central, 0);
        Put16(central, 0);
        Put32(central, 0);
        Put32(central, offset);
        [central appendData:name];
    }
    uint32_t centralOffset = (uint32_t)out.length;
    [out appendData:central];
    NSData *commentBytes = [comment dataUsingEncoding:NSUTF8StringEncoding];
    Put32(out, 0x06054b50);
    Put16(out, 0);
    Put16(out, 0);
    Put16(out, (uint16_t)entries.count);
    Put16(out, (uint16_t)entries.count);
    Put32(out, (uint32_t)central.length);
    Put32(out, centralOffset);
    Put16(out, (uint16_t)commentBytes.length);
    [out appendData:commentBytes];
    return out;
}

@end
