#import "PlugArchive.h"
#import <zlib.h>
#import <string.h>

static uint16_t plug_rd16(const uint8_t *p) { return (uint16_t)(p[0] | (p[1] << 8)); }
static uint32_t plug_rd32(const uint8_t *p) {
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static void plug_wr16(NSMutableData *d, uint16_t v) {
    uint8_t b[2] = { (uint8_t)(v & 0xff), (uint8_t)((v >> 8) & 0xff) };
    [d appendBytes:b length:2];
}
static void plug_wr32(NSMutableData *d, uint32_t v) {
    uint8_t b[4] = { (uint8_t)(v & 0xff), (uint8_t)((v >> 8) & 0xff), (uint8_t)((v >> 16) & 0xff), (uint8_t)((v >> 24) & 0xff) };
    [d appendBytes:b length:4];
}

static NSData *plug_inflate_raw(const uint8_t *src, NSUInteger srcLen, NSUInteger dstLen) {
    if (!src || srcLen == 0) return nil;
    z_stream zs;
    memset(&zs, 0, sizeof(zs));
    if (inflateInit2(&zs, -MAX_WBITS) != Z_OK) return nil;
    NSUInteger cap = dstLen ? dstLen : (srcLen * 4 + 4096);
    NSMutableData *out = [NSMutableData dataWithLength:cap];
    if (!out) { inflateEnd(&zs); return nil; }
    zs.next_in = (Bytef *)src;
    zs.avail_in = (uInt)srcLen;
    zs.next_out = (Bytef *)out.mutableBytes;
    zs.avail_out = (uInt)cap;
    int r = inflate(&zs, Z_FINISH);
    NSUInteger produced = cap - zs.avail_out;
    inflateEnd(&zs);
    if (r != Z_STREAM_END) return nil;
    out.length = produced;
    return out;
}

static const NSUInteger kPlugMaxArchiveBytes = 128U * 1024U * 1024U;
static const uint32_t kPlugMaxEntryBytes = 64U * 1024U * 1024U;
static const uint64_t kPlugMaxExpandedBytes = 512ULL * 1024ULL * 1024ULL;
static const uint16_t kPlugMaxEntries = 4096;

static BOOL plug_zip_path_ok(NSString *name, NSString **cleanOut) {
    if (!name.length) return NO;
    NSString *clean = [name stringByReplacingOccurrencesOfString:@"\\" withString:@"/"];
    if ([clean hasPrefix:@"/"] || [clean hasPrefix:@"~"]) return NO;
    for (NSString *c in [clean componentsSeparatedByString:@"/"]) {
        if ([c isEqualToString:@".."] || [c isEqualToString:@"."]) return NO;
        if ([c isEqualToString:@"__MACOSX"] || [c isEqualToString:@".DS_Store"] ||
            [c isEqualToString:@".AppleDouble"] || [c hasPrefix:@"._"]) return NO;
    }
    if (cleanOut) *cleanOut = clean;
    return YES;
}

BOOL plug_unzip_data(NSData *data, NSString *dest, NSString **err) {
    const uint8_t *b = data.bytes;
    NSUInteger n = data.length;
    if (n < 22) { if (err) *err = @"short zip"; return NO; }
    NSInteger eocd = -1;
    for (NSInteger i = (NSInteger)n - 22; i >= 0; i--) {
        if (plug_rd32(b + i) == 0x06054b50) { eocd = i; break; }
    }
    if (eocd < 0) { if (err) *err = @"EOCD not found"; return NO; }
    uint16_t entries = plug_rd16(b + eocd + 10);
    uint32_t cdSize = plug_rd32(b + eocd + 12);
    uint32_t cdOff = plug_rd32(b + eocd + 16);
    if ((NSUInteger)cdOff + cdSize > n) { if (err) *err = @"bad central directory"; return NO; }
    if (entries > kPlugMaxEntries) { if (err) *err = @"archive contains too many entries"; return NO; }

    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtPath:dest withIntermediateDirectories:YES attributes:nil error:nil];
    NSUInteger p = cdOff;
    int files = 0;
    uint64_t expandedBytes = 0;
    for (uint16_t i = 0; i < entries; i++) {
        if (p + 46 > n || plug_rd32(b + p) != 0x02014b50) break;
        uint16_t method = plug_rd16(b + p + 10);
        uint32_t csize = plug_rd32(b + p + 20);
        uint32_t usize = plug_rd32(b + p + 24);
        uint16_t nameLen = plug_rd16(b + p + 28);
        uint16_t extraLen = plug_rd16(b + p + 30);
        uint16_t commentLen = plug_rd16(b + p + 32);
        uint32_t localOff = plug_rd32(b + p + 42);
        if (p + 46 + nameLen > n) break;
        NSString *rawName = [[NSString alloc] initWithBytes:b + p + 46 length:nameLen encoding:NSUTF8StringEncoding];
        if (!rawName) rawName = [[NSString alloc] initWithBytes:b + p + 46 length:nameLen encoding:NSISOLatin1StringEncoding];
        p += 46 + nameLen + extraLen + commentLen;
        if (usize > kPlugMaxEntryBytes || csize > kPlugMaxArchiveBytes ||
            expandedBytes > kPlugMaxExpandedBytes - (uint64_t)usize) {
            if (err) *err = [NSString stringWithFormat:@"archive entry exceeds safe size limits: %@", rawName ?: @"(invalid name)"];
            return NO;
        }
        expandedBytes += usize;
        if (csize == 0xFFFFFFFF || usize == 0xFFFFFFFF || localOff == 0xFFFFFFFF) continue;
        NSString *name = nil;
        if (!plug_zip_path_ok(rawName, &name)) continue;
        if ([name hasSuffix:@"/"]) {
            [fm createDirectoryAtPath:[dest stringByAppendingPathComponent:name]
          withIntermediateDirectories:YES attributes:nil error:nil];
            continue;
        }
        if ((NSUInteger)localOff + 30 > n || plug_rd32(b + localOff) != 0x04034b50) continue;
        uint16_t lnameLen = plug_rd16(b + localOff + 26);
        uint16_t lextraLen = plug_rd16(b + localOff + 28);
        NSUInteger dataOff = localOff + 30 + lnameLen + lextraLen;
        if (dataOff + csize > n) continue;
        NSData *out = nil;
        if (method == 0) {
            out = [NSData dataWithBytes:b + dataOff length:csize];
        } else if (method == 8) {
            out = plug_inflate_raw(b + dataOff, csize, usize);
        } else {
            continue;
        }
        if (!out) continue;
        NSString *full = [dest stringByAppendingPathComponent:name];
        [fm createDirectoryAtPath:[full stringByDeletingLastPathComponent]
      withIntermediateDirectories:YES attributes:nil error:nil];
        if (![out writeToFile:full atomically:YES]) continue;
        files++;
    }
    if (files == 0) { if (err) *err = @"archive contained no files"; return NO; }
    return YES;
}

NSData *plug_zip_store(NSDictionary<NSString *, NSData *> *files, NSString **err) {
    if (!files.count) { if (err) *err = @"no files to archive"; return nil; }
    NSArray<NSString *> *names = [files.allKeys sortedArrayUsingSelector:@selector(compare:)];
    NSMutableData *out = [NSMutableData data];
    NSMutableData *central = [NSMutableData data];
    NSMutableArray<NSNumber *> *offsets = [NSMutableArray array];
    for (NSString *name in names) {
        NSData *payload = files[name] ?: [NSData data];
        NSData *nameData = [name dataUsingEncoding:NSUTF8StringEncoding] ?: [NSData data];
        if (nameData.length > 0xFFFF) continue;
        uLong crc = crc32(0L, Z_NULL, 0);
        if (payload.length) crc = crc32(crc, payload.bytes, (uInt)payload.length);
        uint32_t offset = (uint32_t)out.length;
        [offsets addObject:@(offset)];
        plug_wr32(out, 0x04034b50);
        plug_wr16(out, 20);
        plug_wr16(out, 0);
        plug_wr16(out, 0);
        plug_wr16(out, 0);
        plug_wr16(out, 0);
        plug_wr32(out, (uint32_t)crc);
        plug_wr32(out, (uint32_t)payload.length);
        plug_wr32(out, (uint32_t)payload.length);
        plug_wr16(out, (uint16_t)nameData.length);
        plug_wr16(out, 0);
        [out appendData:nameData];
        [out appendData:payload];
    }
    uint32_t cdOffset = (uint32_t)out.length;
    for (NSUInteger i = 0; i < names.count && i < offsets.count; i++) {
        NSString *name = names[i];
        NSData *payload = files[name] ?: [NSData data];
        NSData *nameData = [name dataUsingEncoding:NSUTF8StringEncoding] ?: [NSData data];
        if (nameData.length > 0xFFFF) continue;
        uLong crc = crc32(0L, Z_NULL, 0);
        if (payload.length) crc = crc32(crc, payload.bytes, (uInt)payload.length);
        plug_wr32(central, 0x02014b50);
        plug_wr16(central, 20);
        plug_wr16(central, 20);
        plug_wr16(central, 0);
        plug_wr16(central, 0);
        plug_wr16(central, 0);
        plug_wr16(central, 0);
        plug_wr32(central, (uint32_t)crc);
        plug_wr32(central, (uint32_t)payload.length);
        plug_wr32(central, (uint32_t)payload.length);
        plug_wr16(central, (uint16_t)nameData.length);
        plug_wr16(central, 0);
        plug_wr16(central, 0);
        plug_wr16(central, 0);
        plug_wr16(central, 0);
        plug_wr32(central, 0);
        plug_wr32(central, [offsets[i] unsignedIntValue]);
        [central appendData:nameData];
    }
    [out appendData:central];
    plug_wr32(out, 0x06054b50);
    plug_wr16(out, 0);
    plug_wr16(out, 0);
    plug_wr16(out, (uint16_t)MIN(offsets.count, (NSUInteger)0xFFFF));
    plug_wr16(out, (uint16_t)MIN(offsets.count, (NSUInteger)0xFFFF));
    plug_wr32(out, (uint32_t)central.length);
    plug_wr32(out, cdOffset);
    plug_wr16(out, 0);
    return out;
}
