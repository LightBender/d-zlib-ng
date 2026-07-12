/**
 * D-native checksum helpers for zlib-ng.
 *
 * Thin, slice-based wrappers over the Adler-32 and CRC-32 routines. Each
 * function takes an optional running seed so checksums can be computed
 * incrementally across multiple buffers.
 *
 * License: $(LINK2 http://www.boost.org/LICENSE_1_0.txt, Boost License 1.0)
 */
module zlibng.checksum;

import etc.c.zlibng.zlibng;

/// The initial seed value for an Adler-32 checksum.
enum uint adler32Seed = 1;

/// The initial seed value for a CRC-32 checksum.
enum uint crc32Seed = 0;

/**
 * Computes (or continues) an Adler-32 checksum over `data`.
 *
 * Params:
 *   data = the bytes to fold into the checksum.
 *   seed = the running checksum value (defaults to `adler32Seed`).
 * Returns: the updated Adler-32 checksum.
 */
uint adler32(const(ubyte)[] data, uint seed = adler32Seed) @trusted nothrow @nogc
{
    return zng_adler32_z(seed, data.ptr, data.length);
}

/**
 * Computes (or continues) a CRC-32 checksum over `data`.
 *
 * Params:
 *   data = the bytes to fold into the checksum.
 *   seed = the running checksum value (defaults to `crc32Seed`).
 * Returns: the updated CRC-32 checksum.
 */
uint crc32(const(ubyte)[] data, uint seed = crc32Seed) @trusted nothrow @nogc
{
    return zng_crc32_z(seed, data.ptr, data.length);
}

/**
 * Combines two Adler-32 checksums as if their inputs were concatenated.
 *
 * Params:
 *   adler1 = the checksum of the first block.
 *   adler2 = the checksum of the second block.
 *   len2   = the byte length of the second block.
 * Returns: the combined Adler-32 checksum.
 */
uint adler32Combine(uint adler1, uint adler2, long len2) @trusted nothrow @nogc
{
    return zng_adler32_combine(adler1, adler2, len2);
}

/**
 * Combines two CRC-32 checksums as if their inputs were concatenated.
 *
 * Params:
 *   crc1 = the checksum of the first block.
 *   crc2 = the checksum of the second block.
 *   len2 = the byte length of the second block.
 * Returns: the combined CRC-32 checksum.
 */
uint crc32Combine(uint crc1, uint crc2, long len2) @trusted nothrow @nogc
{
    return zng_crc32_combine(crc1, crc2, len2);
}

@safe unittest
{
    ubyte[] data = cast(ubyte[]) "The quick brown fox".dup;

    // A one-shot checksum equals the incremental computation.
    const whole = crc32(data);
    const part = crc32(data[4 .. $], crc32(data[0 .. 4]));
    assert(whole == part);

    // Adler-32 of the empty input is the seed.
    assert(adler32(null) == adler32Seed);
    assert(crc32(data) != 0);
}
