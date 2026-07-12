/**
 * D-native gzip file API for zlib-ng.
 *
 * Wraps the `zng_gz*` file routines in a reusable, RAII `GzFile` handle whose
 * operations return `Result` values instead of raw error codes. The file is
 * closed automatically when the handle goes out of scope.
 *
 * License: $(LINK2 http://www.boost.org/LICENSE_1_0.txt, Boost License 1.0)
 */
module zlibng.gzfile;

import etc.c.zlibng.zlibng;
import zlibng.result;

/**
 * A reusable, RAII handle to an open gzip (.gz) file.
 *
 * Open one with `gzopen`. The handle owns the native file and is non-copyable;
 * move it or access it in place through the owning `Result`.
 */
struct GzFile
{
    private gzFile _file;

    @disable this(this);

    ~this() @trusted nothrow @nogc
    {
        if (_file !is null)
        {
            zng_gzclose(_file);
            _file = null;
        }
    }

    /// The underlying native handle (may be `null` after a move or close).
    gzFile handle() @nogc nothrow pure @trusted
    {
        return _file;
    }

    /// `true` while the file is open.
    bool isOpen() const @nogc nothrow pure @trusted
    {
        return _file !is null;
    }

    private Result!T fail(T)() @trusted
    {
        int errnum;
        const msg = zng_gzerror(_file, &errnum);
        return Result!T.err(errnum == Z_OK ? Z_ERRNO : errnum, msg);
    }

    /**
     * Reads up to `buf.length` uncompressed bytes into `buf`.
     *
     * Returns: a `Result` holding the number of bytes read (0 at end of file),
     *          or a decoded error.
     */
    Result!size_t read(ubyte[] buf) @trusted
    {
        const n = zng_gzread(_file, buf.ptr, cast(uint) buf.length);
        if (n < 0)
            return fail!size_t();
        return Result!size_t.ok(cast(size_t) n);
    }

    /**
     * Writes `buf` to the file as uncompressed input.
     *
     * Returns: a `Result` holding the number of bytes written, or a decoded
     *          error.
     */
    Result!size_t write(const(ubyte)[] buf) @trusted
    {
        if (buf.length == 0)
            return Result!size_t.ok(0);
        const n = zng_gzwrite(_file, buf.ptr, cast(uint) buf.length);
        if (n == 0)
            return fail!size_t();
        return Result!size_t.ok(cast(size_t) n);
    }

    /// Writes the text `s` to the file. Convenience wrapper over `write`.
    Result!size_t writeString(const(char)[] s) @trusted
    {
        return write(cast(const(ubyte)[]) s);
    }

    /**
     * Flushes pending output to the file.
     *
     * Params:
     *   mode = a flush mode such as `Z_SYNC_FLUSH` or `Z_FINISH`.
     */
    Result!void flush(int mode = Z_SYNC_FLUSH) @trusted
    {
        const rc = zng_gzflush(_file, mode);
        if (rc != Z_OK)
            return fail!void();
        return Result!void.ok();
    }

    /**
     * Sets the file position for the next read or write.
     *
     * Params:
     *   offset = the target offset.
     *   whence = `SEEK_SET` (0) or `SEEK_CUR` (1); `SEEK_END` is not supported.
     * Returns: a `Result` holding the resulting offset, or a decoded error.
     */
    Result!long seek(long offset, int whence) @trusted
    {
        const pos = zng_gzseek(_file, offset, whence);
        if (pos < 0)
            return fail!long();
        return Result!long.ok(pos);
    }

    /// Returns the current uncompressed position.
    Result!long tell() @trusted
    {
        const pos = zng_gztell(_file);
        if (pos < 0)
            return fail!long();
        return Result!long.ok(pos);
    }

    /// Rewinds the file to the beginning (read mode only).
    Result!void rewind() @trusted
    {
        if (zng_gzrewind(_file) < 0)
            return fail!void();
        return Result!void.ok();
    }

    /// `true` once end of file has been reached while reading.
    bool eof() @trusted
    {
        return zng_gzeof(_file) != 0;
    }

    /**
     * Explicitly closes the file, releasing the native handle.
     *
     * After this call the handle is no longer open; the destructor becomes a
     * no-op.
     */
    Result!void close() @trusted
    {
        if (_file is null)
            return Result!void.ok();
        const rc = zng_gzclose(_file);
        _file = null;
        if (rc != Z_OK)
            return Result!void.err(rc);
        return Result!void.ok();
    }
}

/**
 * Opens a gzip (.gz) file.
 *
 * Params:
 *   path = the file system path.
 *   mode = an fopen-style mode string, for example `"rb"`, `"wb"`, or `"wb9"`
 *          (write at level 9).
 * Returns: a `Result` holding an open `GzFile`, or an error if the file could
 *          not be opened.
 */
Result!GzFile gzopen(const(char)[] path, const(char)[] mode = "rb") @trusted
{
    import core.lifetime : move;
    import std.string : toStringz;

    auto file = zng_gzopen(path.toStringz, mode.toStringz);
    if (file is null)
        return Result!GzFile.err(Z_ERRNO, null);

    GzFile gz;
    gz._file = file;
    return Result!GzFile.ok(move(gz));
}

unittest
{
    import std.file : tempDir, remove, exists;
    import std.path : buildPath;
    import std.conv : to;

    const path = buildPath(tempDir, "d-zlib-ng-gztest-" ~ to!string(__LINE__) ~ ".gz");
    scope (exit)
        if (exists(path))
            remove(path);

    ubyte[] payload = cast(ubyte[]) "gzip round-trip via the D wrapper\n".dup;

    {
        auto w = gzopen(path, "wb9");
        assert(w.isOk);
        auto written = w.value.write(payload);
        assert(written.isOk);
        assert(written.value == payload.length);
        assert(w.value.close().isOk);
    }

    {
        auto r = gzopen(path, "rb");
        assert(r.isOk);
        auto buf = new ubyte[payload.length];
        auto read = r.value.read(buf);
        assert(read.isOk);
        assert(read.value == payload.length);
        assert(buf == payload);
    }
}
