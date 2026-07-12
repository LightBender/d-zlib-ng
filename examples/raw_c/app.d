/**
 * Raw C API example: call the zlib-ng `zng_*` functions directly through the
 * `etc.c.zlibng` bindings, without the D-native wrapper.
 *
 * Run with: dub run :raw-c
 */
module examples.raw_c.app;

import std.stdio;
import std.string : fromStringz;
import etc.c.zlibng;

void main()
{
    writeln("zlib-ng version: ", fromStringz(zlibng_version()));

    ubyte[] src = cast(ubyte[]) "hello hello hello hello zlib-ng".dup;

    // Compress with the one-shot utility function.
    size_t bound = zng_compressBound(src.length);
    auto dst = new ubyte[bound];
    size_t dstLen = bound;
    int rc = zng_compress2(dst.ptr, &dstLen, src.ptr, src.length, Z_BEST_COMPRESSION);
    if (rc != Z_OK)
    {
        writeln("zng_compress2 failed with code ", rc);
        return;
    }
    writeln("compressed ", src.length, " -> ", dstLen, " bytes");

    // Decompress it again.
    auto restored = new ubyte[src.length];
    size_t restoredLen = restored.length;
    rc = zng_uncompress(restored.ptr, &restoredLen, dst.ptr, dstLen);
    if (rc != Z_OK)
    {
        writeln("zng_uncompress failed with code ", rc);
        return;
    }

    assert(restored[0 .. restoredLen] == src);

    // Also demonstrate the CRC-32 checksum routine.
    uint crc = zng_crc32(0, src.ptr, cast(uint) src.length);
    writefln("crc32 = 0x%08x", crc);

    writeln("raw C round-trip succeeded");
}
