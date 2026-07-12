/**
 * Raw C bindings for the zlib-ng "next generation" API.
 *
 * Importing `etc.c.zlibng` brings in the complete 1:1 binding of the new
 * (`zng_*`) zlib-ng interface:
 * $(UL
 *   $(LI `etc.c.zlibng.zconfng` — configuration types and limits, and)
 *   $(LI `etc.c.zlibng.zlibng` — the stream, gzip, checksum, and utility API.)
 * )
 *
 * For an idiomatic, slice-based D interface with `Result`-style error handling
 * see the `zlibng` package instead.
 *
 * License: $(LINK2 http://www.boost.org/LICENSE_1_0.txt, Boost License 1.0)
 */
module etc.c.zlibng;

public import etc.c.zlibng.zconfng;
public import etc.c.zlibng.zlibng;
