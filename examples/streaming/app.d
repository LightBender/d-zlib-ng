/**
 * Streaming compression example using the reusable Deflator/Inflator contexts.
 *
 * Run with: dub run :streaming
 */
module examples.streaming.app;

import std.stdio;
import zlibng;

void main()
{
    // Produce some data in chunks to simulate a stream.
    ubyte[][] chunks;
    foreach (i; 0 .. 8)
    {
        ubyte[] chunk;
        foreach (j; 0 .. 2000)
            chunk ~= cast(ubyte)('a' + ((i + j) % 26));
        chunks ~= chunk;
    }

    auto dr = createDeflator(CompressionLevel.default_, Format.gzip);
    if (dr.isErr)
    {
        writeln("createDeflator failed: ", dr.message);
        return;
    }

    ubyte[] compressed;
    foreach (chunk; chunks)
    {
        auto step = dr.value.compress(chunk);
        if (step.isErr)
        {
            writeln("compress failed: ", step.message);
            return;
        }
        compressed ~= step.value;
    }
    auto tail = dr.value.finish();
    if (tail.isErr)
    {
        writeln("finish failed: ", tail.message);
        return;
    }
    compressed ~= tail.value;

    size_t originalLength;
    foreach (chunk; chunks)
        originalLength += chunk.length;
    writeln("original bytes:   ", originalLength);
    writeln("compressed bytes: ", compressed.length);

    auto ir = createInflator(Format.gzip);
    if (ir.isErr)
    {
        writeln("createInflator failed: ", ir.message);
        return;
    }
    auto restored = ir.value.inflate(compressed);
    if (restored.isErr)
    {
        writeln("inflate failed: ", restored.message);
        return;
    }

    writeln("restored bytes:   ", restored.value.length);
    assert(restored.value.length == originalLength);
    writeln("streaming round-trip succeeded");
}
