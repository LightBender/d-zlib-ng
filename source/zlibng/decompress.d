/**
 * D-native decompression API for zlib-ng.
 *
 * Offers a one-shot `uncompress` function that grows its output buffer as
 * needed, plus a reusable, RAII `Inflator` context for streaming
 * decompression with control over the expected container format.
 *
 * License: $(LINK2 http://www.boost.org/LICENSE_1_0.txt, Boost License 1.0)
 */
module zlibng.decompress;

import etc.c.zlibng.zlibng;
import zlibng.core;
import zlibng.result;

private enum size_t chunkSize = 16 * 1024;

/**
 * Decompresses a complete `src` stream into a newly allocated buffer.
 *
 * The output size is discovered as decompression proceeds, so no size hint is
 * required.
 *
 * Params:
 *   src        = the compressed bytes.
 *   format     = the expected container format. `Format.zlib` also auto-detects
 *                gzip streams.
 *   windowBits = the base-two window-size logarithm (8 to 15).
 * Returns: a `Result` holding the decompressed bytes, or a decoded error.
 */
Result!(ubyte[]) uncompress(const(ubyte)[] src, Format format = Format.zlib,
        int windowBits = defaultWindowBits) @trusted
{
    auto ir = createInflator(format, windowBits);
    if (ir.isErr)
        return Result!(ubyte[]).err(ir.error);
    return ir.value.inflate(src);
}

/**
 * A reusable, RAII streaming decompression context (wraps `zng_stream`).
 *
 * Create one with `createInflator`, then feed compressed input through
 * `inflate`. The context owns its native state and is non-copyable; move it or
 * access it in place through the owning `Result`.
 */
struct Inflator
{
    private zng_stream* _stream;

    @disable this(this);

    ~this() @trusted nothrow @nogc
    {
        if (_stream !is null)
        {
            zng_inflateEnd(_stream);
            _stream = null;
        }
    }

    /// The underlying native stream (for advanced, direct use).
    inout(zng_stream)* handle() inout @nogc nothrow pure @trusted
    {
        return _stream;
    }

    /// `true` while the context holds an initialised native stream.
    bool isOpen() const @nogc nothrow pure @safe
    {
        return _stream !is null;
    }

    /**
     * Decompresses `input`, returning every byte produced.
     *
     * A complete stream returns all of its data; a truncated stream returns the
     * bytes decoded so far. Corrupt input yields an error result.
     */
    Result!(ubyte[]) inflate(const(ubyte)[] input) @trusted
    {
        import std.array : appender;

        if (_stream is null)
            return Result!(ubyte[]).err(Z_STREAM_ERROR, null);

        auto outBuf = appender!(ubyte[]);
        ubyte[chunkSize] temp = void;

        size_t inPos;
        int rc = Z_OK;
        for (;;)
        {
            if (_stream.avail_in == 0)
            {
                if (inPos >= input.length)
                    break;
                const remaining = input.length - inPos;
                const take = remaining > uint.max ? uint.max : cast(uint) remaining;
                _stream.next_in = input.ptr + inPos;
                _stream.avail_in = take;
                inPos += take;
            }

            do
            {
                _stream.next_out = temp.ptr;
                _stream.avail_out = cast(uint) temp.length;
                rc = zng_inflate(_stream, Z_NO_FLUSH);
                if (rc == Z_NEED_DICT || rc == Z_DATA_ERROR
                        || rc == Z_MEM_ERROR || rc == Z_STREAM_ERROR)
                    return Result!(ubyte[]).err(rc, _stream.msg);
                const produced = temp.length - _stream.avail_out;
                if (produced)
                    outBuf.put(temp[0 .. produced]);
            }
            while (_stream.avail_out == 0);

            if (rc == Z_STREAM_END)
                break;
        }
        return Result!(ubyte[]).ok(outBuf.data);
    }

    /// Sets the decompression dictionary (typically after `Z_NEED_DICT`).
    Result!void setDictionary(const(ubyte)[] dict) @trusted
    {
        const rc = zng_inflateSetDictionary(_stream, dict.ptr, cast(uint) dict.length);
        if (rc != Z_OK)
            return Result!void.err(rc, _stream.msg);
        return Result!void.ok();
    }

    /// Resets the stream so the context can decompress a fresh input.
    Result!void reset() @trusted
    {
        const rc = zng_inflateReset(_stream);
        if (rc != Z_OK)
            return Result!void.err(rc, _stream.msg);
        return Result!void.ok();
    }
}

/**
 * Creates a new streaming decompression context.
 *
 * Params:
 *   format     = the expected container format. `Format.zlib` also auto-detects
 *                gzip streams.
 *   windowBits = the base-two window-size logarithm (8 to 15).
 * Returns: a `Result` holding a ready-to-use `Inflator`, or a decoded error.
 */
Result!Inflator createInflator(Format format = Format.zlib,
        int windowBits = defaultWindowBits) @trusted
{
    import core.lifetime : move;

    Inflator inf;
    inf._stream = new zng_stream;
    const wb = inflateWindowBits(format, windowBits);
    const rc = zng_inflateInit2(inf._stream, wb);
    if (rc != Z_OK)
    {
        const msg = inf._stream.msg;
        inf._stream = null;
        return Result!Inflator.err(rc, msg);
    }
    return Result!Inflator.ok(move(inf));
}

@safe unittest
{
    import zlibng.compress : compress;

    ubyte[] original = cast(ubyte[]) "Round-trip through the one-shot API. ".dup;
    foreach (_; 0 .. 6)
        original ~= original;

    auto compressed = compress(original, 9);
    assert(compressed.isOk);

    auto restored = uncompress(compressed.value);
    assert(restored.isOk);
    assert(restored.value == original);
}

@safe unittest
{
    // Decompressing garbage yields an error, not a crash.
    ubyte[] garbage = [0, 1, 2, 3, 4, 5, 6, 7];
    auto result = uncompress(garbage);
    assert(result.isErr);
    assert(result.message.length > 0);
}

@safe unittest
{
    import zlibng.compress : createDeflator;

    // Streaming round-trip via the reusable contexts.
    ubyte[] data;
    foreach (i; 0 .. 4000)
        data ~= cast(ubyte)('0' + (i % 10));

    auto dr = createDeflator(6);
    assert(dr.isOk);
    ubyte[] compressed;
    compressed ~= dr.value.compress(data).value;
    compressed ~= dr.value.finish().value;

    auto ir = createInflator();
    assert(ir.isOk);
    auto restored = ir.value.inflate(compressed);
    assert(restored.isOk);
    assert(restored.value == data);
}
