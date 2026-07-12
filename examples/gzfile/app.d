/**
 * gzip file example using the D-native GzFile wrapper.
 *
 * Run with: dub run :gzfile
 */
module examples.gzfile.app;

import std.file : tempDir, remove, exists;
import std.path : buildPath;
import std.stdio;
import zlibng;

void main()
{
    const path = buildPath(tempDir, "d-zlib-ng-example.gz");
    scope (exit)
        if (exists(path))
            remove(path);

    ubyte[] payload = cast(ubyte[]) "Hello from the zlib-ng gzip file API!\n".dup;

    // Write a gzip file at maximum compression.
    {
        auto w = gzopen(path, "wb9");
        if (w.isErr)
        {
            writeln("gzopen (write) failed: ", w.message);
            return;
        }
        auto written = w.value.write(payload);
        if (written.isErr)
        {
            writeln("write failed: ", written.message);
            return;
        }
        writeln("wrote ", written.value, " bytes to ", path);
        w.value.close();
    }

    // Read it back.
    {
        auto r = gzopen(path, "rb");
        if (r.isErr)
        {
            writeln("gzopen (read) failed: ", r.message);
            return;
        }
        auto buf = new ubyte[payload.length];
        auto read = r.value.read(buf);
        if (read.isErr)
        {
            writeln("read failed: ", read.message);
            return;
        }
        write("read back: ", cast(string) buf[0 .. read.value]);
        assert(buf == payload);
    }

    writeln("gzip file round-trip succeeded");
}
