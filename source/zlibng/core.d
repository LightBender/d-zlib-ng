/**
 * Core helpers and shared enumerations for the D-native zlib-ng wrapper.
 *
 * Provides access to the library version and compile-time flags, plus the
 * strongly-typed enumerations (`CompressionLevel`, `Strategy`, `Format`) used
 * by the compression and decompression APIs.
 *
 * License: $(LINK2 http://www.boost.org/LICENSE_1_0.txt, Boost License 1.0)
 */
module zlibng.core;

import etc.c.zlibng.zlibng;

/**
 * Returns the run-time version string of the linked zlib-ng library.
 *
 * Compare against `ZLIBNG_VERSION` (the value at translation time) to detect a
 * header/library mismatch.
 */
string zlibngVersion() @trusted
{
    import std.string : fromStringz;

    return fromStringz(zlibng_version()).idup;
}

/// Returns the compile-time option flags reported by the linked library.
uint compileFlags() @trusted nothrow @nogc
{
    return cast(uint) zng_zlibCompileFlags();
}

/// Compression level presets. Any integer from 0 to 9 is also valid.
enum CompressionLevel : int
{
    none = Z_NO_COMPRESSION,             /// Store only (level 0).
    fastest = Z_BEST_SPEED,              /// Fastest compression (level 1).
    best = Z_BEST_COMPRESSION,           /// Best ratio (level 9).
    default_ = Z_DEFAULT_COMPRESSION,    /// Library default (level 6).
}

/// Compression strategy tuning; see `zng_deflateInit2`.
enum Strategy : int
{
    default_ = Z_DEFAULT_STRATEGY,   /// The default strategy.
    filtered = Z_FILTERED,           /// For filter/predictor output.
    huffmanOnly = Z_HUFFMAN_ONLY,    /// Huffman encoding only.
    rle = Z_RLE,                     /// Run-length (distance-one) matching.
    fixed = Z_FIXED,                 /// Fixed Huffman codes only.
}

/// Stream container format selected via `windowBits`.
enum Format
{
    zlib,   /// zlib wrapper (RFC 1950).
    raw,    /// Raw deflate with no wrapper (RFC 1951).
    gzip,   /// gzip wrapper (RFC 1952).
}

/// Flush behaviour for a streaming `zng_deflate`/`zng_inflate` step.
enum FlushMode : int
{
    none = Z_NO_FLUSH,               /// Buffer as much as possible (default).
    partial = Z_PARTIAL_FLUSH,       /// Flush without byte alignment.
    sync = Z_SYNC_FLUSH,             /// Flush and align to a byte boundary.
    full = Z_FULL_FLUSH,             /// Flush and reset the compression state.
    finish = Z_FINISH,               /// Consume all input and end the stream.
    block = Z_BLOCK,                 /// Complete the current block only.
    trees = Z_TREES,                 /// Stop at the deflate block header.
}

/// Default base-two logarithm of the LZ77 window size (32 KiB).
enum int defaultWindowBits = MAX_WBITS;

/**
 * Translates a `Format` and window size into the `windowBits` value expected by
 * `zng_deflateInit2`.
 *
 * Params:
 *   format     = the desired container format.
 *   windowBits = the base-two window-size logarithm (8 to 15).
 * Returns: the encoded `windowBits` argument.
 */
int deflateWindowBits(Format format, int windowBits = defaultWindowBits) @safe nothrow @nogc
{
    final switch (format)
    {
        case Format.zlib: return windowBits;
        case Format.raw:  return -windowBits;
        case Format.gzip: return windowBits + 16;
    }
}

/**
 * Translates a `Format` and window size into the `windowBits` value expected by
 * `zng_inflateInit2`.
 *
 * Params:
 *   format     = the expected container format. `Format.zlib` also enables
 *                automatic gzip detection.
 *   windowBits = the base-two window-size logarithm (8 to 15).
 * Returns: the encoded `windowBits` argument.
 */
int inflateWindowBits(Format format, int windowBits = defaultWindowBits) @safe nothrow @nogc
{
    final switch (format)
    {
        case Format.zlib: return windowBits + 32; // auto-detect zlib or gzip
        case Format.raw:  return -windowBits;
        case Format.gzip: return windowBits + 16;
    }
}

@safe unittest
{
    assert(zlibngVersion().length > 0);
    assert(deflateWindowBits(Format.zlib) == MAX_WBITS);
    assert(deflateWindowBits(Format.raw) == -MAX_WBITS);
    assert(deflateWindowBits(Format.gzip) == MAX_WBITS + 16);
    assert(inflateWindowBits(Format.gzip) == MAX_WBITS + 16);
}
