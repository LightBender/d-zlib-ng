/**
 * Simple one-shot compression example using the D-native zlib-ng API.
 *
 * Run with: dub run :simple
 */
module examples.simple.app;

import std.stdio;
import zlibng;

void main()
{
    ubyte[] data = cast(ubyte[]) "The quick brown fox jumps over the lazy dog. ".dup;
    foreach (_; 0 .. 6)
        data ~= data;

    writeln("zlib-ng version: ", zlibngVersion());
    writeln("original bytes:  ", data.length);

    auto compressed = compress(data, CompressionLevel.best);
    if (compressed.isErr)
    {
        writeln("compress failed: ", compressed.message);
        return;
    }
    writeln("compressed bytes: ", compressed.value.length);

    auto restored = uncompress(compressed.value);
    if (restored.isErr)
    {
        writeln("uncompress failed: ", restored.message);
        return;
    }

    assert(restored.value == data);
    writeln("round-trip succeeded");
}
