/**
 * Bindings for the zlib-ng "next generation" C API (the `zng_*` interface).
 *
 * This is a hand-written D translation of `zlib-ng.h.in` from the vendored
 * zlib-ng sources. It exposes only the new native API; the legacy
 * zlib-compatible API (`zlib.h`) is intentionally not translated.
 *
 * The declarations assume a zlib-ng built with its default options: no symbol
 * prefix (`ZLIB_SYMBOL_PREFIX` empty), `WITH_GZFILEOP=ON`, and `ZLIB_COMPAT=OFF`.
 *
 * For an idiomatic, slice-based D interface see the `zlibng` package.
 *
 * License: $(LINK2 http://www.boost.org/LICENSE_1_0.txt, Boost License 1.0)
 */
module etc.c.zlibng.zlibng;

import core.stdc.config : c_long, c_ulong;
import core.stdc.stdarg : va_list;

public import etc.c.zlibng.zconfng;

extern (C):
nothrow:
@nogc:

/// Library version string matching `ZLIBNG_VERSION` at translation time.
enum string ZLIBNG_VERSION = "2.3.3";
/// Numeric library version (`MMNNRRSM`: major minor revision status modified).
enum ZLIBNG_VERNUM = 0x020303F0L;
/// Major version component.
enum ZLIBNG_VER_MAJOR = 2;
/// Minor version component.
enum ZLIBNG_VER_MINOR = 3;
/// Revision version component.
enum ZLIBNG_VER_REVISION = 3;

/// Allocator callback used to allocate the internal stream state.
alias alloc_func = void* function(void* opaque, uint items, uint size);
/// Deallocator callback used to release the internal stream state.
alias free_func = void function(void* opaque, void* address);

/// Opaque internal compression/decompression state.
struct internal_state;

/**
 * The zlib-ng stream object shared by the deflate and inflate routines.
 *
 * The application updates `next_in`/`avail_in` and `next_out`/`avail_out`
 * around each call; all other fields are managed by the library.
 */
struct zng_stream_s
{
    const(ubyte)* next_in;      /// Next input byte.
    uint avail_in;              /// Number of bytes available at `next_in`.
    size_t total_in;            /// Total number of input bytes read so far.

    ubyte* next_out;            /// Where the next output byte will go.
    uint avail_out;             /// Remaining free space at `next_out`.
    size_t total_out;           /// Total number of bytes output so far.

    const(char)* msg;           /// Last error message, `null` if none.
    internal_state* state;      /// Not visible to applications.

    alloc_func zalloc;          /// Used to allocate the internal state.
    free_func zfree;            /// Used to free the internal state.
    void* opaque;               /// Private data passed to `zalloc`/`zfree`.

    int data_type;              /// Best guess about the data type (binary/text).
    uint adler;                 /// Adler-32 or CRC-32 of the uncompressed data.
    c_ulong reserved;           /// Reserved for future use.
}

/// The stream type used throughout the API.
alias zng_stream = zng_stream_s;
/// Obsolete pointer alias, retained for compatibility only.
alias zng_streamp = zng_stream_s*;

/**
 * gzip header information passed to and from the zlib-ng routines. See RFC 1952
 * for the meaning of the individual fields.
 */
struct zng_gz_header_s
{
    int text;                   /// True if compressed data believed to be text.
    c_ulong time;               /// Modification time.
    int xflags;                 /// Extra flags (not used when writing).
    int os;                     /// Operating system.
    ubyte* extra;               /// Extra field or `null`.
    uint extra_len;             /// Extra field length (valid if `extra != null`).
    uint extra_max;             /// Space at `extra` (only when reading header).
    ubyte* name;                /// Zero-terminated file name or `null`.
    uint name_max;              /// Space at `name` (only when reading header).
    ubyte* comment;             /// Zero-terminated comment or `null`.
    uint comm_max;              /// Space at `comment` (only when reading header).
    int hcrc;                   /// True if there was or will be a header CRC.
    int done;                   /// True when done reading the gzip header.
}

/// The gzip header type.
alias zng_gz_header = zng_gz_header_s;
/// Pointer to a gzip header.
alias zng_gz_headerp = zng_gz_header_s*;

/* Allowed flush values; see deflate() and inflate() for details. */
enum Z_NO_FLUSH = 0;        /// Allow the codec to decide how much to buffer.
enum Z_PARTIAL_FLUSH = 1;   /// Flush pending output without byte alignment.
enum Z_SYNC_FLUSH = 2;      /// Flush pending output and align to a byte boundary.
enum Z_FULL_FLUSH = 3;      /// Flush and reset the compression state.
enum Z_FINISH = 4;          /// Process all input and finish the stream.
enum Z_BLOCK = 5;           /// Complete and emit the current block only.
enum Z_TREES = 6;           /// Like `Z_BLOCK`, stopping at the deflate block header.

/* Return codes. Negative values are errors, positive values are normal events. */
enum Z_OK = 0;              /// Success.
enum Z_STREAM_END = 1;      /// End of the stream reached.
enum Z_NEED_DICT = 2;       /// A preset dictionary is required to continue.
enum Z_ERRNO = -1;          /// File operation error (see `errno`).
enum Z_STREAM_ERROR = -2;   /// Inconsistent stream state or invalid parameters.
enum Z_DATA_ERROR = -3;     /// Input data was corrupted or incomplete.
enum Z_MEM_ERROR = -4;      /// Not enough memory.
enum Z_BUF_ERROR = -5;      /// No progress possible (buffers exhausted).
enum Z_VERSION_ERROR = -6;  /// Incompatible library version.

/* Compression levels. */
enum Z_NO_COMPRESSION = 0;       /// Store only, no compression.
enum Z_BEST_SPEED = 1;           /// Fastest compression.
enum Z_BEST_COMPRESSION = 9;     /// Best (slowest) compression.
enum Z_DEFAULT_COMPRESSION = -1; /// Default speed/ratio compromise (level 6).

/* Compression strategies; see deflateInit2(). */
enum Z_FILTERED = 1;         /// For data produced by a filter/predictor.
enum Z_HUFFMAN_ONLY = 2;     /// Force Huffman encoding only.
enum Z_RLE = 3;              /// Limit match distances to one (run-length).
enum Z_FIXED = 4;            /// Prevent the use of dynamic Huffman codes.
enum Z_DEFAULT_STRATEGY = 0; /// The default strategy.

/* Possible values of the `data_type` field for deflate(). */
enum Z_BINARY = 0;           /// Binary data.
enum Z_TEXT = 1;             /// Text data.
enum Z_ASCII = Z_TEXT;       /// Deprecated alias for `Z_TEXT`.
enum Z_UNKNOWN = 2;          /// Data type not determined.

/// The deflate compression method (the only one supported).
enum Z_DEFLATED = 8;

/* basic functions */

/// Returns the run-time library version string.
const(char)* zlibng_version();

/// Initializes the stream state for compression at the given `level`.
int zng_deflateInit(zng_stream* strm, int level);

/// Compresses as much input as possible into the output buffer.
int zng_deflate(zng_stream* strm, int flush);

/// Frees all state allocated for compression.
int zng_deflateEnd(zng_stream* strm);

/// Initializes the stream state for decompression.
int zng_inflateInit(zng_stream* strm);

/// Decompresses as much input as possible into the output buffer.
int zng_inflate(zng_stream* strm, int flush);

/// Frees all state allocated for decompression.
int zng_inflateEnd(zng_stream* strm);

/* advanced functions */

/// Initializes compression with full control over method and window/memory.
int zng_deflateInit2(zng_stream* strm, int level, int method, int windowBits,
        int memLevel, int strategy);

/// Sets the compression dictionary from the given byte sequence.
int zng_deflateSetDictionary(zng_stream* strm, const(ubyte)* dictionary, uint dictLength);

/// Retrieves the sliding dictionary maintained by deflate.
int zng_deflateGetDictionary(zng_stream* strm, ubyte* dictionary, uint* dictLength);

/// Copies the complete compression state from `source` to `dest`.
int zng_deflateCopy(zng_stream* dest, zng_stream* source);

/// Resets the compression state, keeping the allocated internal state.
int zng_deflateReset(zng_stream* strm);

/// Dynamically updates the compression level and strategy.
int zng_deflateParams(zng_stream* strm, int level, int strategy);

/// Fine-tunes internal compression parameters.
int zng_deflateTune(zng_stream* strm, int good_length, int max_lazy,
        int nice_length, int max_chain);

/// Returns an upper bound on the compressed size for `sourceLen` input bytes.
c_ulong zng_deflateBound(zng_stream* strm, c_ulong sourceLen);

/// Reports the number of bytes and bits of pending output.
int zng_deflatePending(zng_stream* strm, uint* pending, int* bits);

/// Inserts bits into the compressed output stream.
int zng_deflatePrime(zng_stream* strm, int bits, int value);

/// Provides gzip header information for a gzip-wrapped stream.
int zng_deflateSetHeader(zng_stream* strm, zng_gz_headerp head);

/// Initializes decompression with control over the window size and wrapping.
int zng_inflateInit2(zng_stream* strm, int windowBits);

/// Sets the decompression dictionary after `Z_NEED_DICT`.
int zng_inflateSetDictionary(zng_stream* strm, const(ubyte)* dictionary, uint dictLength);

/// Retrieves the sliding dictionary maintained by inflate.
int zng_inflateGetDictionary(zng_stream* strm, ubyte* dictionary, uint* dictLength);

/// Skips invalid data to the next possible full-flush point.
int zng_inflateSync(zng_stream* strm);

/// Copies the complete decompression state from `source` to `dest`.
int zng_inflateCopy(zng_stream* dest, zng_stream* source);

/// Resets the decompression state, keeping the allocated internal state.
int zng_inflateReset(zng_stream* strm);

/// Resets decompression and permits changing the window size and wrapping.
int zng_inflateReset2(zng_stream* strm, int windowBits);

/// Inserts bits into the input stream ahead of the compressed data.
int zng_inflatePrime(zng_stream* strm, int bits, int value);

/// Returns a decoding location marker for random access.
c_long zng_inflateMark(zng_stream* strm);

/// Requests that gzip header information be recorded into `head`.
int zng_inflateGetHeader(zng_stream* strm, zng_gz_headerp head);

/// Callback that supplies input to `zng_inflateBack`.
alias in_func = uint function(void* desc, const(ubyte)** buf);
/// Callback that consumes output from `zng_inflateBack`.
alias out_func = int function(void* desc, ubyte* buf, uint len);

/// Initializes state for the callback-based `zng_inflateBack` interface.
int zng_inflateBackInit(zng_stream* strm, int windowBits, ubyte* window);

/// Performs a raw inflate using caller-supplied input/output callbacks.
int zng_inflateBack(zng_stream* strm, in_func inFn, void* in_desc,
        out_func outFn, void* out_desc);

/// Frees the state allocated by `zng_inflateBackInit`.
int zng_inflateBackEnd(zng_stream* strm);

/// Returns flags describing the compile-time options of the library.
c_ulong zng_zlibCompileFlags();

/* utility functions */

/// Compresses `source` into `dest` in a single step (default level).
int zng_compress(ubyte* dest, size_t* destLen, const(ubyte)* source, size_t sourceLen);

/// Compresses `source` into `dest` in a single step at the given `level`.
int zng_compress2(ubyte* dest, size_t* destLen, const(ubyte)* source,
        size_t sourceLen, int level);

/// Returns an upper bound on the compressed size for `sourceLen` bytes.
size_t zng_compressBound(size_t sourceLen);

/// Decompresses `source` into `dest` in a single step.
int zng_uncompress(ubyte* dest, size_t* destLen, const(ubyte)* source, size_t sourceLen);

/// Decompresses `source` into `dest`, also reporting bytes consumed.
int zng_uncompress2(ubyte* dest, size_t* destLen, const(ubyte)* source, size_t* sourceLen);

/* gzip file access functions */

/// Opaque exposed portion of the gzip file state (for the `gzgetc` macro).
struct gzFile_s
{
    uint have;      /// Bytes available in `next`.
    ubyte* next;    /// Next byte to read.
    z_off64_t pos;  /// Current position.
}

/// Handle to an open gzip file.
alias gzFile = gzFile_s*;

/// Opens a gzip (.gz) file for reading or writing.
gzFile zng_gzopen(const(char)* path, const(char)* mode);

/// Associates a gzip stream with an existing file descriptor.
gzFile zng_gzdopen(int fd, const(char)* mode);

/// Sets the internal buffer size used by the gzip routines.
int zng_gzbuffer(gzFile file, uint size);

/// Dynamically updates the compression level and strategy for writing.
int zng_gzsetparams(gzFile file, int level, int strategy);

/// Reads up to `len` uncompressed bytes into `buf`.
int zng_gzread(gzFile file, void* buf, uint len);

/// Reads `nitems` items of `size` bytes each into `buf`.
size_t zng_gzfread(void* buf, size_t size, size_t nitems, gzFile file);

/// Writes `len` uncompressed bytes from `buf`.
int zng_gzwrite(gzFile file, const(void)* buf, uint len);

/// Writes `nitems` items of `size` bytes each from `buf`.
size_t zng_gzfwrite(const(void)* buf, size_t size, size_t nitems, gzFile file);

/// Formats and writes data to the gzip file (variadic).
int zng_gzprintf(gzFile file, const(char)* format, ...);

/// Formats and writes data using a `va_list` argument list.
int zng_gzvprintf(gzFile file, const(char)* format, va_list va);

/// Writes the null-terminated string `s`.
int zng_gzputs(gzFile file, const(char)* s);

/// Writes a single character.
int zng_gzputc(gzFile file, int c);

/// Reads a single character (function form of the `gzgetc` macro).
int zng_gzgetc(gzFile file);

/// Pushes one character back onto the read stream.
int zng_gzungetc(int c, gzFile file);

/// Flushes pending output to the gzip file.
int zng_gzflush(gzFile file, int flush);

/// Sets the file position for the next read or write.
z_off64_t zng_gzseek(gzFile file, z_off64_t offset, int whence);

/// Rewinds the gzip file (equivalent to seeking to the start).
int zng_gzrewind(gzFile file);

/// Returns the current uncompressed position.
z_off64_t zng_gztell(gzFile file);

/// Returns the current compressed (raw) offset.
z_off64_t zng_gzoffset(gzFile file);

/// Returns non-zero once end-of-file has been reached while reading.
int zng_gzeof(gzFile file);

/// Returns non-zero if the file is being read directly (not decompressed).
int zng_gzdirect(gzFile file);

/// Flushes and closes the gzip file.
int zng_gzclose(gzFile file);

/// Closes a gzip file opened for reading.
int zng_gzclose_r(gzFile file);

/// Closes a gzip file opened for writing.
int zng_gzclose_w(gzFile file);

/// Returns the last error message for the gzip file and its error number.
const(char)* zng_gzerror(gzFile file, int* errnum);

/// Clears the error and end-of-file state for the gzip file.
void zng_gzclearerr(gzFile file);

/* checksum functions */

/// Updates a running Adler-32 checksum with `len` bytes from `buf`.
uint zng_adler32(uint adler, const(ubyte)* buf, uint len);

/// Updates a running Adler-32 checksum with a `size_t`-sized buffer.
uint zng_adler32_z(uint adler, const(ubyte)* buf, size_t len);

/// Combines two Adler-32 checksums as if their inputs were concatenated.
uint zng_adler32_combine(uint adler1, uint adler2, z_off64_t len2);

/// Updates a running CRC-32 checksum with `len` bytes from `buf`.
uint zng_crc32(uint crc, const(ubyte)* buf, uint len);

/// Updates a running CRC-32 checksum with a `size_t`-sized buffer.
uint zng_crc32_z(uint crc, const(ubyte)* buf, size_t len);

/// Combines two CRC-32 checksums as if their inputs were concatenated.
uint zng_crc32_combine(uint crc1, uint crc2, z_off64_t len2);

/// Precomputes an operator for repeated `zng_crc32_combine_op` calls.
uint zng_crc32_combine_gen(z_off64_t len2);

/// Combines two CRC-32 checksums using a precomputed operator.
uint zng_crc32_combine_op(uint crc1, uint crc2, const uint op);

/* deflate parameter interface */

/// Identifiers for the parameters settable via `zng_deflateSetParams`.
enum zng_deflate_param
{
    Z_DEFLATE_LEVEL = 0,        /// Compression level (`int`).
    Z_DEFLATE_STRATEGY = 1,     /// Compression strategy (`int`).
    Z_DEFLATE_REPRODUCIBLE = 2, /// Require reproducible output (`int`, 0/1).
}

/// A single deflate parameter value, with its buffer and per-call status.
struct zng_deflate_param_value
{
    zng_deflate_param param;    /// Parameter identifier.
    void* buf;                  /// Pointer to the parameter value.
    size_t size;                /// Size of the value buffer.
    int status;                 /// Result of the last set/get for this value.
}

/// Sets the values of the given deflate stream parameters.
int zng_deflateSetParams(zng_stream* strm, zng_deflate_param_value* params, size_t count);

/// Copies the values of the given deflate stream parameters into the buffers.
int zng_deflateGetParams(zng_stream* strm, zng_deflate_param_value* params, size_t count);
