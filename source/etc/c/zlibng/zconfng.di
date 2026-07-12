/**
 * Configuration types and limits for the zlib-ng "next generation" C API.
 *
 * This is a hand-written D translation of the relevant parts of
 * `zconf-ng.h.in` from the vendored zlib-ng sources. Only the declarations
 * needed by the new (`zng_*`) API are provided; the legacy zlib-compatible
 * configuration is intentionally omitted.
 *
 * License: $(LINK2 http://www.boost.org/LICENSE_1_0.txt, Boost License 1.0)
 */
module etc.c.zlibng.zconfng;

import core.stdc.config : c_long, c_ulong;

extern (C):
@nogc:
nothrow:

/// Maximum value for `memLevel` in `zng_deflateInit2`.
enum int MAX_MEM_LEVEL = 9;

/// Minimum value for `windowBits` (256-byte LZ77 window).
enum int MIN_WBITS = 8;

/// Maximum value for `windowBits` (32 KiB LZ77 window).
enum int MAX_WBITS = 15;

/*
 * Legacy zlib scalar typedefs, retained for callers that expect the historical
 * spellings. The new API generally prefers the fixed-width `stdint` types.
 */

/// Single byte, as used by zlib's historical interface.
alias Byte = ubyte;
/// `Byte` in "far" form (an artefact of 16-bit platforms).
alias Bytef = ubyte;
/// Unsigned int, at least 16 bits wide.
alias uInt = uint;
/// Unsigned long, matching the platform C `unsigned long`.
alias uLong = c_ulong;

/// `char` in "far" form.
alias charf = char;
/// `int` in "far" form.
alias intf = int;
/// `uInt` in "far" form.
alias uIntf = uint;
/// `uLong` in "far" form.
alias uLongf = c_ulong;

/// Pointer to `const void`.
alias voidpc = const(void)*;
/// Pointer to `void` in "far" form.
alias voidpf = void*;
/// Pointer to `void`.
alias voidp = void*;

/**
 * File-offset type used by the gzip helpers and the checksum-combine helpers.
 *
 * Mirrors the C `z_off_t`, which follows the platform `long`/`off_t` width.
 */
alias z_off_t = c_long;

/**
 * 64-bit file-offset type used by the `zng_gz*` seeking helpers and the
 * checksum-combine helpers.
 *
 * zlib-ng exposes 64-bit offsets to the new API on every platform we build
 * for (`__int64` on Windows, 64-bit `off_t` on 64-bit POSIX), so this is always
 * a 64-bit signed integer in D.
 */
alias z_off64_t = long;
