/**
 * A lightweight result type for the D-native zlib-ng wrapper.
 *
 * zlib-ng reports outcomes through `int` status codes (`Z_OK`, `Z_STREAM_END`,
 * and the negative `Z_*_ERROR` values), optionally accompanied by a
 * human-readable message on the stream. This module mirrors that model with a
 * `Result` value type so wrapper functions can return either a value or rich
 * error information without throwing.
 *
 * License: $(LINK2 http://www.boost.org/LICENSE_1_0.txt, Boost License 1.0)
 */
module zlibng.result;

import etc.c.zlibng.zlibng;

/**
 * A decoded zlib-ng error: the status code plus a human-readable message.
 *
 * `code` is one of the `Z_*` status values (for example `Z_DATA_ERROR`).
 * `message` is either the message reported on the stream (`zng_stream.msg`) or,
 * when the library provides none, a short description derived from `code`.
 */
struct ZlibError
{
    /// The zlib-ng status code (see the `Z_*` return codes).
    int code;

    /// The human-readable message describing the error.
    string message;
}

/**
 * Returns a short, human-readable description of a zlib-ng status `code`.
 *
 * Params:
 *   code = a `Z_*` status value.
 * Returns: a static description string.
 */
string zlibStatusMessage(int code) @safe nothrow pure
{
    switch (code)
    {
        case Z_OK:            return "ok";
        case Z_STREAM_END:    return "end of stream";
        case Z_NEED_DICT:     return "a preset dictionary is required";
        case Z_ERRNO:         return "file operation error";
        case Z_STREAM_ERROR:  return "inconsistent stream state or invalid parameters";
        case Z_DATA_ERROR:    return "input data was corrupted or incomplete";
        case Z_MEM_ERROR:     return "insufficient memory";
        case Z_BUF_ERROR:     return "no progress is possible (buffers exhausted)";
        case Z_VERSION_ERROR: return "incompatible library version";
        default:              return "unknown zlib-ng error";
    }
}

/**
 * Builds a `ZlibError` from a status `code` and an optional stream message.
 *
 * Params:
 *   code = a `Z_*` status value.
 *   msg  = the `zng_stream.msg` pointer, or `null` when unavailable.
 * Returns: a `ZlibError` whose message prefers `msg` and otherwise falls back
 *          to `zlibStatusMessage(code)`.
 */
ZlibError toZlibError(int code, const(char)* msg = null) @trusted
{
    import std.string : fromStringz;

    string message = msg is null ? zlibStatusMessage(code) : fromStringz(msg).idup;
    if (message.length == 0)
        message = zlibStatusMessage(code);
    return ZlibError(code, message);
}

/**
 * The outcome of a zlib-ng operation.
 *
 * Carries either a success value of type `T`, or a decoded `ZlibError`. Use
 * `Result!void` for operations that produce no value.
 */
struct Result(T)
{
    private bool _ok = true;
    private ZlibError _error;

    static if (!is(T == void))
        private T _value;

    static if (!is(T == void))
    {
        /**
         * Constructs a successful result wrapping `value`.
         *
         * The value is moved into the result, so non-copyable values (such as
         * the RAII context handles) can be passed with `core.lifetime.move`.
         */
        static Result ok(T value)
        {
            import core.lifetime : move;

            Result r;
            r._ok = true;
            r._value = move(value);
            return r;
        }
    }
    else
    {
        /// Constructs a successful result carrying no value.
        static Result ok() @safe
        {
            Result r;
            r._ok = true;
            return r;
        }
    }

    /// Constructs a failed result from a decoded error.
    static Result err(ZlibError error) @safe
    {
        Result r;
        r._ok = false;
        r._error = error;
        return r;
    }

    /// Constructs a failed result from a status code and optional stream message.
    static Result err(int code, const(char)* msg = null) @trusted
    {
        return err(toZlibError(code, msg));
    }

    /// `true` if the operation succeeded.
    bool isOk() const @nogc nothrow pure @safe
    {
        return _ok;
    }

    /// `true` if the operation failed.
    bool isErr() const @nogc nothrow pure @safe
    {
        return !_ok;
    }

    /// Allows `if (result)` to test for success.
    bool opCast(B : bool)() const @nogc nothrow pure @safe
    {
        return _ok;
    }

    static if (!is(T == void))
    {
        /// The success value. Only meaningful when `isOk` is `true`.
        ref inout(T) value() inout @nogc nothrow pure @safe
        {
            return _value;
        }
    }

    /// The decoded error (default-initialised on success).
    ZlibError error() const @nogc nothrow pure @safe
    {
        return _error;
    }

    /// The zlib-ng status code (`Z_OK` on success).
    int code() const @nogc nothrow pure @safe
    {
        return _error.code;
    }

    /// The human-readable error message (`null` on success).
    string message() const @nogc nothrow pure @safe
    {
        return _error.message;
    }
}

@safe unittest
{
    auto ok = Result!int.ok(42);
    assert(ok.isOk);
    assert(!ok.isErr);
    assert(ok.value == 42);
    assert(cast(bool) ok);
    assert(ok.message is null);
    assert(ok.code == Z_OK);
}

@safe unittest
{
    auto err = Result!int.err(ZlibError(Z_DATA_ERROR, "corrupt input"));
    assert(err.isErr);
    assert(!err.isOk);
    assert(!cast(bool) err);
    assert(err.code == Z_DATA_ERROR);
    assert(err.message == "corrupt input");
}

@safe unittest
{
    // Result!void for operations that produce no value.
    auto ok = Result!void.ok();
    assert(ok.isOk);

    auto err = Result!void.err(ZlibError(Z_STREAM_ERROR, "bad state"));
    assert(err.isErr);
    assert(err.code == Z_STREAM_ERROR);
}
