/**
 * The D-native zlib-ng wrapper package.
 *
 * Importing `zlibng` brings in the high-level, slice-based API together with
 * its `Result` type and helpers:
 * $(UL
 *   $(LI `zlibng.result` — the `Result` type and `ZlibError` record,)
 *   $(LI `zlibng.core` — version, compile flags, and shared enumerations,)
 *   $(LI `zlibng.compress` — one-shot `compress` and the `Deflator` context,)
 *   $(LI `zlibng.decompress` — one-shot `uncompress` and the `Inflator` context,)
 *   $(LI `zlibng.checksum` — Adler-32 and CRC-32 helpers, and)
 *   $(LI `zlibng.gzfile` — the RAII `GzFile` gzip file API.)
 * )
 *
 * The raw C API remains available separately through `etc.c.zlibng`.
 *
 * License: $(LINK2 http://www.boost.org/LICENSE_1_0.txt, Boost License 1.0)
 */
module zlibng;

public import zlibng.result;
public import zlibng.core;
public import zlibng.compress;
public import zlibng.decompress;
public import zlibng.checksum;
public import zlibng.gzfile;

@safe unittest
{
    // Round-trip: one-shot compress then uncompress returns the original data.
    ubyte[] original = cast(ubyte[]) "The quick brown fox jumps over the lazy dog. ".dup;
    foreach (_; 0 .. 8)
        original ~= original;

    auto compressed = compress(original, 9);
    assert(compressed.isOk);
    assert(compressed.value.length < original.length);

    auto restored = uncompress(compressed.value);
    assert(restored.isOk);
    assert(restored.value == original);
}
