/**
 * D-native compression API for zlib-ng.
 *
 * Offers a one-shot `compress` function that allocates and returns a compressed
 * buffer, plus a reusable, RAII `Deflator` context for streaming compression
 * with control over the container format, level, and strategy.
 *
 * License: $(LINK2 http://www.boost.org/LICENSE_1_0.txt, Boost License 1.0)
 */
module zlibng.compress;

import etc.c.zlibng.zlibng;
import zlibng.core;
import zlibng.result;

private enum size_t chunkSize = 16 * 1024;

/**
 * Compresses `src` into a newly allocated buffer in a single step.
 *
 * Params:
 *   src   = the raw bytes to compress.
 *   level = the compression level (defaults to `Z_DEFAULT_COMPRESSION`).
 * Returns: a `Result` holding the compressed bytes, or a decoded error.
 */
Result!(ubyte[]) compress(const(ubyte)[] src, int level = Z_DEFAULT_COMPRESSION) @trusted
{
    const bound = zng_compressBound(src.length);
    auto dst = new ubyte[bound];
    size_t destLen = bound;
    const rc = zng_compress2(dst.ptr, &destLen, src.ptr, src.length, level);
    if (rc != Z_OK)
        return Result!(ubyte[]).err(rc);
    return Result!(ubyte[]).ok(dst[0 .. destLen]);
}

/**
 * A reusable, RAII streaming compression context (wraps `zng_stream`).
 *
 * Create one with `createDeflator`, feed input through `compress`, and complete
 * the stream with `finish`. The context owns its native state and is
 * non-copyable; move it or access it in place through the owning `Result`.
 */
struct Deflator
{
    private zng_stream* _stream;

    @disable this(this);

    ~this() @trusted nothrow @nogc
    {
        if (_stream !is null)
        {
            zng_deflateEnd(_stream);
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

    private Result!(ubyte[]) drive(const(ubyte)[] input, int flush) @trusted
    {
        import std.array : appender;

        if (_stream is null)
            return Result!(ubyte[]).err(Z_STREAM_ERROR, null);

        auto outBuf = appender!(ubyte[]);
        ubyte[chunkSize] temp = void;

        size_t inPos;
        for (;;)
        {
            if (_stream.avail_in == 0 && inPos < input.length)
            {
                const remaining = input.length - inPos;
                const take = remaining > uint.max ? uint.max : cast(uint) remaining;
                _stream.next_in = input.ptr + inPos;
                _stream.avail_in = take;
                inPos += take;
            }

            const allQueued = inPos >= input.length;
            _stream.next_out = temp.ptr;
            _stream.avail_out = cast(uint) temp.length;

            const rc = zng_deflate(_stream, allQueued ? flush : Z_NO_FLUSH);
            const produced = temp.length - _stream.avail_out;
            if (produced)
                outBuf.put(temp[0 .. produced]);

            if (rc == Z_STREAM_END)
                break;
            if (rc != Z_OK && rc != Z_BUF_ERROR)
                return Result!(ubyte[]).err(rc, _stream.msg);

            if (flush == Z_FINISH)
                continue; // loop until Z_STREAM_END

            // For non-finish flushes, we are done once all input has been
            // consumed and the last call left room in the output buffer.
            if (allQueued && _stream.avail_in == 0 && _stream.avail_out != 0)
                break;
        }
        return Result!(ubyte[]).ok(outBuf.data);
    }

    /**
     * Compresses `input`, returning any output produced so far.
     *
     * Data may be buffered internally, so the returned slice can be empty; call
     * `finish` to flush and terminate the stream.
     */
    Result!(ubyte[]) compress(const(ubyte)[] input) @trusted
    {
        return drive(input, Z_NO_FLUSH);
    }

    /**
     * Flushes pending output without ending the stream.
     *
     * Params:
     *   mode = the flush mode (defaults to `FlushMode.sync`).
     */
    Result!(ubyte[]) flush(FlushMode mode = FlushMode.sync) @trusted
    {
        return drive(null, cast(int) mode);
    }

    /**
     * Compresses any remaining `input` and finalises the stream.
     *
     * After a successful call the stream is complete; call `reset` before
     * reusing the context.
     */
    Result!(ubyte[]) finish(const(ubyte)[] input = null) @trusted
    {
        return drive(input, Z_FINISH);
    }

    /// Sets the compression dictionary. Call before the first `compress`.
    Result!void setDictionary(const(ubyte)[] dict) @trusted
    {
        const rc = zng_deflateSetDictionary(_stream, dict.ptr, cast(uint) dict.length);
        if (rc != Z_OK)
            return Result!void.err(rc, _stream.msg);
        return Result!void.ok();
    }

    /// Dynamically updates the compression `level` and `strategy`.
    Result!void setParams(int level, int strategy = Z_DEFAULT_STRATEGY) @trusted
    {
        const rc = zng_deflateParams(_stream, level, strategy);
        if (rc != Z_OK)
            return Result!void.err(rc, _stream.msg);
        return Result!void.ok();
    }

    /// Resets the stream so the context can compress a fresh input.
    Result!void reset() @trusted
    {
        const rc = zng_deflateReset(_stream);
        if (rc != Z_OK)
            return Result!void.err(rc, _stream.msg);
        return Result!void.ok();
    }
}

/**
 * Creates a new streaming compression context.
 *
 * Params:
 *   level      = the compression level (0 to 9, or `Z_DEFAULT_COMPRESSION`).
 *   format     = the output container format.
 *   windowBits = the base-two window-size logarithm (8 to 15).
 *   memLevel   = internal memory/speed trade-off (1 to 9).
 *   strategy   = the compression strategy.
 * Returns: a `Result` holding a ready-to-use `Deflator`, or a decoded error.
 */
Result!Deflator createDeflator(int level = Z_DEFAULT_COMPRESSION,
        Format format = Format.zlib, int windowBits = defaultWindowBits,
        int memLevel = 8, int strategy = Z_DEFAULT_STRATEGY) @trusted
{
    import core.lifetime : move;

    Deflator d;
    d._stream = new zng_stream;
    const wb = deflateWindowBits(format, windowBits);
    const rc = zng_deflateInit2(d._stream, level, Z_DEFLATED, wb, memLevel, strategy);
    if (rc != Z_OK)
    {
        const msg = d._stream.msg;
        d._stream = null;
        return Result!Deflator.err(rc, msg);
    }
    return Result!Deflator.ok(move(d));
}

@safe unittest
{
    // One-shot compression produces a non-empty, smaller buffer for compressible data.
    ubyte[] original = cast(ubyte[]) "The quick brown fox jumps over the lazy dog. ".dup;
    foreach (_; 0 .. 8)
        original ~= original;

    auto compressed = compress(original, 9);
    assert(compressed.isOk);
    assert(compressed.value.length > 0);
    assert(compressed.value.length < original.length);
}

@safe unittest
{
    // Streaming context lifecycle and a full compress/finish cycle.
    auto dr = createDeflator(6);
    assert(dr.isOk);
    assert(dr.value.isOpen);

    ubyte[] data;
    foreach (i; 0 .. 5000)
        data ~= cast(ubyte)('a' + (i % 26));

    ubyte[] output;
    auto step = dr.value.compress(data);
    assert(step.isOk);
    output ~= step.value;

    auto done = dr.value.finish();
    assert(done.isOk);
    output ~= done.value;
    assert(output.length > 0);
}
