# zlib-ng for D

`d-zlib-ng` provides D bindings and a lightweight, D-native wrapper for
[zlib-ng](https://github.com/zlib-ng/zlib-ng), a fast, modern fork of zlib with
architecture-specific optimizations. The upstream zlib-ng sources are vendored as
a git submodule and compiled into a static library at build time (or reused from
the system), so there is no external runtime dependency to install.

The package exposes two layers:

- `etc.c.zlibng` — a hand-translated 1:1 binding of the new zlib-ng C API
  (the `zng_*` interface from `zlib-ng.h`), for callers who want the C interface.
  The legacy zlib-compatible API is intentionally not included.
- `zlibng` — an idiomatic D wrapper that works with slices and returns a
  `Result` type carrying either a value or a decoded error, so you never have to
  marshal buffers or check raw status codes by hand.

## Features

- **D-native API** — compress and decompress `ubyte[]` slices directly.
- **`Result`-based error handling** — no exceptions; every operation returns a
  `Result!T` with `isOk` / `isErr`, the value, and a human-readable message.
- **One-shot and streaming** — simple `compress` / `uncompress` functions plus
  reusable `Deflator` / `Inflator` contexts for chunked data.
- **Container formats** — zlib, raw deflate, and gzip via a `Format` enum.
- **gzip files** — a RAII `GzFile` wrapper over the `zng_gz*` routines.
- **Checksums** — slice-based Adler-32 and CRC-32 helpers.
- **Self-contained builds** — zlib-ng is compiled locally with its own CMake
  build; the build detects when it is already up to date and only rebuilds when
  the submodule or the build script changes. A system zlib-ng is reused when
  available.
- **Cross-platform** — Windows, Linux, macOS, and FreeBSD.

## Requirements

- A D compiler (DMD or LDC) and DUB.
- The zlib-ng submodule. If you cloned without submodules, run:

  ```sh
  git submodule update --init
  ```

- To build zlib-ng from source (when no system library is found):
  - **CMake** and a **C toolchain** (MSVC on Windows; cc/gcc/clang on POSIX).
  - Cross-architecture targets require the matching cross toolchain to be
    installed; the build reports a clear error when one is missing.

## Installation

Add `d-zlib-ng` to your project using DUB:

```sh
dub add d-zlib-ng
```

Or add it to your `dub.sdl`:

```
dependency "d-zlib-ng" version="~>1.0.0"
```

The first build runs a pre-generate step that produces the native zlib-ng static
library into `lib/<os>-<arch>/`. Subsequent builds reuse the cached library and
skip recompilation until the zlib-ng submodule commit, the build script, or a
reused system library changes (this is tracked with a `.build-stamp` file next to
the library).

## Usage

### D-native API

One-shot compression and decompression:

```d
import zlibng;
import std.stdio;

void main()
{
    ubyte[] data = cast(ubyte[]) "some data to compress".dup;

    auto compressed = compress(data, CompressionLevel.best);
    if (compressed.isErr)
    {
        writeln("compress failed: ", compressed.message);
        return;
    }

    auto restored = uncompress(compressed.value);
    if (restored.isErr)
    {
        writeln("uncompress failed: ", restored.message);
        return;
    }

    assert(restored.value == data);
}
```

Streaming with the reusable contexts (here producing a gzip stream):

```d
import zlibng;

auto dr = createDeflator(CompressionLevel.default_, Format.gzip);
if (dr.isErr) { /* handle dr.message */ }

ubyte[] compressed;
compressed ~= dr.value.compress(firstChunk).value;
compressed ~= dr.value.compress(secondChunk).value;
compressed ~= dr.value.finish().value;

auto ir = createInflator(Format.gzip);
auto restored = ir.value.inflate(compressed);
```

gzip files via the RAII `GzFile` handle:

```d
import zlibng;

auto w = gzopen("data.gz", "wb9");
w.value.write(cast(ubyte[]) "hello gzip".dup);
w.value.close();

auto r = gzopen("data.gz", "rb");
auto buf = new ubyte[64];
auto n = r.value.read(buf);
// buf[0 .. n.value] holds the decompressed bytes
```

Checksums:

```d
import zlibng;

uint crc = crc32(cast(ubyte[]) "the quick brown fox".dup);
uint adler = adler32(cast(ubyte[]) "the quick brown fox".dup);
```

### Raw C API

The full new zlib-ng C API is available directly if you prefer it:

```d
import etc.c.zlibng;
import std.string : fromStringz;

ubyte[] src = cast(ubyte[]) "hello".dup;
auto dst = new ubyte[zng_compressBound(src.length)];
size_t dstLen = dst.length;
const rc = zng_compress2(dst.ptr, &dstLen, src.ptr, src.length, Z_BEST_COMPRESSION);
if (rc != Z_OK)
    writeln("error code ", rc);
```

### Examples

Runnable examples live in [examples/](examples) and are wired up as DUB
subpackages:

```sh
dub run :simple        # one-shot compress/uncompress (D API)
dub run :streaming     # streaming compression (D API)
dub run :gzfile        # gzip file read/write (D API)
dub run :raw-c         # the raw C API through etc.c.zlibng
```

## Supported platforms

| Platform | x86_64 | x86        | aarch64      |
|----------|:------:|:----------:|:------------:|
| Windows  | ✓      | ✓          | ✓ (cross)    |
| Linux    | ✓      | ✓          | ✓ (cross)    |
| macOS    | ✓      | —          | ✓            |
| FreeBSD  | ✓      | ✓          | ✓ (cross)    |

Architectures other than the host require the appropriate cross toolchain to be
installed; the build reports a clear error when one is missing.

## How the native build works

The build orchestrator is a single cross-platform D script,
[buildscripts/build_zlibng.d](buildscripts/build_zlibng.d), run by DUB as a
`preGenerateCommands` step. It:

1. Detects the target OS/architecture (honouring DUB's `$DUB_ARCH`).
2. Looks for a system zlib-ng static library that matches the target and, when
   found, reuses it instead of building.
3. Computes a stamp from the zlib-ng submodule commit, this build script, the
   toolchain, and any reused system library, and skips the build when the
   existing library is up to date.
4. Otherwise builds a static library with zlib-ng's own CMake build
   (`ZLIB_COMPAT=OFF`, `WITH_GZFILEOP=ON`), then verifies the result with a test
   link.

The library is written to `lib/<os>-<arch>/` and linked by DUB per platform.

## Contributing

Contributions are welcome via Pull Requests.

**LLM guideline:** If you use a Large Language Model (GitHub Copilot, ChatGPT,
Claude, etc.) to generate or substantially assist with your contribution, you
must include the exact prompt(s) you used in the [PROMPTS.txt](PROMPTS.txt) file
at the root of the repository.

## License

This project is licensed under the Boost Software License 1.0. See the
[LICENSE](LICENSE) file for details. Vendored zlib-ng is licensed under the zlib
license (see [zlib-ng/LICENSE.md](zlib-ng/LICENSE.md)).
