/**
 * Native build orchestrator for the vendored zlib-ng sources.
 *
 * Run by dub as a pre-generate step (see dub.sdl). Responsibilities:
 * $(UL
 *   $(LI Ensure the vendored zlib-ng git submodule is initialized and checked out.)
 *   $(LI Detect the target OS/architecture (honouring dub's `$DUB_ARCH`).)
 *   $(LI Reuse a system zlib-ng static library when one is available for the
 *        target, instead of rebuilding.)
 *   $(LI Compute a build stamp from the zlib-ng submodule commit, this script,
 *        the toolchain, and any reused system library, and skip work when the
 *        stamp is unchanged.)
 *   $(LI Otherwise build a static library from the submodule with zlib-ng's own
 *        CMake build.)
 * )
 *
 * The resulting library is written to `lib/<os>-<arch>/` and consumed by dub.
 *
 * Usage: rdmd buildscripts/build_zlibng.d
 *
 * License: $(LINK2 http://www.boost.org/LICENSE_1_0.txt, Boost License 1.0)
 */
module buildscripts.build_zlibng;

import std.algorithm : canFind, startsWith;
import std.array : join, split;
import std.digest.md : MD5, toHexString;
import std.file;
import std.path;
import std.process;
import std.stdio;
import std.string : strip, splitLines, toLower;

enum logPrefix = "[build_zlibng] ";

void log(Args...)(Args args)
{
    stderr.writeln(logPrefix, args);
}

/// A system-provided zlib-ng static library discovered on the machine.
struct SystemLib
{
    bool found;
    string path;
    string versionText;
}

int main()
{
    const root = getcwd();
    // DUB may rewrite dub.sdl to dub.json when the package is used as a dependency.
    if (!exists(buildPath(root, "dub.sdl")) && !exists(buildPath(root, "dub.json")))
    {
        log("error: must be run from the package root (neither dub.sdl nor dub.json found in ", root, ")");
        return 1;
    }

    const zngDir = buildPath(root, "zlib-ng");
    if (!ensureSubmodule(root, zngDir))
        return 1;

    const os = detectOS();
    const arch = detectArch();
    const osArch = os ~ "-" ~ arch;
    const isWindows = os == "windows";
    const libDir = buildPath(root, "lib", osArch);
    const objName = isWindows ? "z-ng.lib" : "libz-ng.a";
    const objPath = buildPath(libDir, objName);
    const stampPath = buildPath(libDir, ".build-stamp");

    log("target: ", osArch);

    // Resolve the CMake executable (PATH first, then the Visual Studio bundle).
    const cmake = findCMake();

    // Prefer an already-installed system library for the target architecture.
    const sys = detectSystemLibrary(os, arch);

    const stamp = computeStamp(root, zngDir, os, arch, sys, cmake);
    if (exists(objPath) && exists(stampPath) && readText(stampPath).strip == stamp)
    {
        log("library is up to date: ", objPath.relativePath(root));
        return 0;
    }

    mkdirRecurse(libDir);

    // 1. Reuse a discovered system static library when possible.
    if (sys.found)
    {
        log("reusing system zlib-ng: ", sys.path, " (", sys.versionText, ")");
        copy(sys.path, objPath);
        if (!verifyObject(objPath, arch, isWindows))
            log("warning: could not verify the reused system library via a test link; continuing.");
        std.file.write(stampPath, stamp);
        return 0;
    }

    // 2. Build from source with zlib-ng's CMake build.
    if (buildWithCMake(root, zngDir, os, arch, isWindows, objPath, cmake))
    {
        if (!verifyObject(objPath, arch, isWindows))
            log("warning: could not verify the built library via a test link; continuing.");
        std.file.write(stampPath, stamp);
        log("built from source: ", objPath.relativePath(root));
        return 0;
    }

    log("error: failed to produce the zlib-ng static library for ", osArch, ".");
    log("       ensure CMake and a C toolchain are installed and, for cross builds,");
    log("       that the appropriate cross-compiler is available.");
    return 1;
}

/**
 * Ensures the vendored zlib-ng git submodule is present and checked out.
 *
 * If `zlib-ng/CMakeLists.txt` is already available, this is a no-op. Otherwise
 * it runs `git submodule update --init --recursive` for the submodule path.
 * Returns `true` when the sources are ready, `false` on failure.
 */
bool ensureSubmodule(string root, string zngDir)
{
    const marker = buildPath(zngDir, "CMakeLists.txt");
    if (exists(marker))
        return true;

    log("zlib-ng submodule is not initialized; running git submodule update --init");

    if (findInPath("git") is null)
    {
        log("error: git was not found on PATH; cannot initialize the zlib-ng submodule.");
        log("       Install git, then re-run, or initialize manually:");
        log("         git submodule update --init --recursive zlib-ng");
        return false;
    }

    // Prefer a scoped update of just this submodule; fall back to a full init
    // if the path is not yet registered (e.g. shallow clones / partial checkouts).
    auto scoped = tryRun([
        "git", "-C", root, "submodule", "update", "--init", "--recursive", "zlib-ng",
    ]);
    if ((!scoped.ran || scoped.status != 0) && !exists(marker))
    {
        log("scoped submodule update failed; retrying full submodule init");
        if (scoped.output.length)
            log(scoped.output.strip);
        scoped = tryRun([
            "git", "-C", root, "submodule", "update", "--init", "--recursive",
        ]);
    }

    if (!scoped.ran || scoped.status != 0)
    {
        log("error: failed to initialize the zlib-ng git submodule.");
        if (scoped.output.length)
            log(scoped.output.strip);
        log("       Run manually from the package root:");
        log("         git submodule update --init --recursive zlib-ng");
        return false;
    }

    if (!exists(marker))
    {
        log("error: zlib-ng submodule is still missing after git submodule update.");
        log("       Ensure .gitmodules points at zlib-ng and that the repository");
        log("       was cloned with submodule support, then re-run:");
        log("         git submodule update --init --recursive zlib-ng");
        return false;
    }

    log("zlib-ng submodule initialized: ", zngDir.relativePath(root));
    return true;
}

string detectOS()
{
    version (Windows)
        return "windows";
    else version (OSX)
        return "osx";
    else version (linux)
        return "linux";
    else version (FreeBSD)
        return "freebsd";
    else
        return "posix";
}

string detectArch()
{
    auto dubArch = environment.get("DUB_ARCH", "");
    if (dubArch.length)
        return normalizeArch(dubArch);
    return hostArch();
}

string hostArch()
{
    version (X86_64)
        return "x86_64";
    else version (X86)
        return "x86";
    else version (AArch64)
        return "aarch64";
    else version (ARM)
        return "arm";
    else
        return "unknown";
}

string normalizeArch(string a)
{
    const l = a.toLower;
    if (l.canFind("aarch64") || l.canFind("arm64"))
        return "aarch64";
    if (l.canFind("x86_64") || l.canFind("amd64"))
        return "x86_64";
    if (l.startsWith("x86") || l.startsWith("i386") || l.startsWith("i686"))
        return "x86";
    return l;
}

/// Flag selecting the target model width for the D compiler test link.
string archModelFlag(string arch)
{
    return arch == "x86" ? "-m32" : "-m64";
}

/**
 * Searches for an already-installed zlib-ng static library that matches the
 * target architecture. A system library is only reused for a native target
 * (never for a cross build), so an upgrade on the host triggers a fresh stamp.
 */
SystemLib detectSystemLibrary(string os, string arch)
{
    SystemLib r;
    if (arch != hostArch())
        return r; // never reuse a host library for a cross target

    if (os != "windows")
    {
        string ver = "unknown";
        string[] dirs;
        if (findInPath("pkg-config") !is null)
        {
            auto exists_ = execute(["pkg-config", "--exists", "zlib-ng"]);
            if (exists_.status == 0)
            {
                ver = runCapture(["pkg-config", "--modversion", "zlib-ng"]).strip;
                if (ver.length == 0)
                    ver = "unknown";
                const libdir = runCapture(["pkg-config", "--variable=libdir", "zlib-ng"]).strip;
                if (libdir.length)
                    dirs ~= libdir;
            }
        }
        dirs ~= ["/usr/lib", "/usr/local/lib", "/usr/lib64", "/usr/local/lib64"];

        foreach (d; dirs)
        {
            const cand = buildPath(d, "libz-ng.a");
            if (exists(cand) && isFile(cand))
            {
                r.found = true;
                r.path = cand;
                r.versionText = ver;
                return r;
            }
        }
    }
    else
    {
        const vcpkg = environment.get("VCPKG_ROOT", "");
        if (vcpkg.length)
        {
            const triplet = arch == "x86" ? "x86-windows-static"
                : (arch == "aarch64" ? "arm64-windows-static" : "x64-windows-static");
            foreach (name; ["zlibstatic-ng.lib", "z-ng.lib", "zlib-ng.lib"])
            {
                const cand = buildPath(vcpkg, "installed", triplet, "lib", name);
                if (exists(cand) && isFile(cand))
                {
                    r.found = true;
                    r.path = cand;
                    r.versionText = "vcpkg:" ~ triplet;
                    return r;
                }
            }
        }
    }
    return r;
}

string computeStamp(string root, string zngDir, string os, string arch, SystemLib sys, string cmake)
{
    const zngSha = gitHead(zngDir);
    const scriptHash = hashFiles([buildPath(root, "buildscripts", "build_zlibng.d")]);
    const compilerId = firstLine(runCapture(["dmd", "--version"]));
    const cmakeId = cmake.length ? firstLine(runCapture([cmake, "--version"])) : "none";
    const system = sys.found ? (sys.path ~ "@" ~ sys.versionText) : "none";
    return join([
        "zlibng=" ~ zngSha,
        "scripts=" ~ scriptHash,
        "compiler=" ~ compilerId,
        "cmake=" ~ cmakeId,
        "target=" ~ os ~ "-" ~ arch,
        "system=" ~ system,
    ], "\n");
}

string gitHead(string dir)
{
    auto r = execute(["git", "-C", dir, "rev-parse", "HEAD"]);
    return r.status == 0 ? r.output.strip : "unknown";
}

string hashFiles(string[] paths)
{
    MD5 md5;
    md5.start();
    foreach (p; paths)
        if (exists(p))
            md5.put(cast(const(ubyte)[]) read(p));
    return md5.finish().toHexString().idup;
}

string runCapture(string[] cmd)
{
    try
    {
        auto r = execute(cmd);
        return r.status == 0 ? r.output : "";
    }
    catch (Exception)
        return "";
}

string firstLine(string s)
{
    auto lines = s.splitLines;
    return lines.length ? lines[0].strip : "";
}

/// Result of a cross-toolchain availability check.
struct Cross
{
    bool ok = true;
    string message;
}

/**
 * Verifies that the toolchain needed for a cross build is present. Native
 * targets always pass.
 */
Cross crossToolchainCheck(string os, string arch)
{
    Cross r;
    if (arch == hostArch())
        return r;

    if (os == "windows")
        return r; // MSVC supplies Win32/ARM64 via CMake -A when installed

    if (arch == "aarch64")
    {
        if (findInPath("aarch64-linux-gnu-gcc") is null
                && findInPath("aarch64-linux-gnu-cc") is null
                && findInPath("clang") is null)
        {
            r.ok = false;
            r.message = "error: cross-compiling to aarch64 needs 'aarch64-linux-gnu-gcc'"
                ~ " (or a suitable clang) in PATH.";
        }
    }
    // 32-bit (x86) builds rely on the compiler's -m32 multilib support; the
    // compiler reports a clear error if the 32-bit runtime is missing.
    return r;
}

/// Builds the zlib-ng static library from source using its CMake build.
bool buildWithCMake(string root, string zngDir, string os, string arch,
        bool isWindows, string objPath, string cmake)
{
    if (cmake.length == 0)
    {
        log("error: CMake was not found on PATH or in a Visual Studio installation.");
        log("       Install CMake (or the Visual Studio 'C++ CMake tools' component)");
        log("       to build zlib-ng from source.");
        return false;
    }

    const cross = crossToolchainCheck(os, arch);
    if (!cross.ok)
    {
        log(cross.message);
        return false;
    }

    const buildDir = buildPath(root, "build", "cmake", os ~ "-" ~ arch);
    mkdirRecurse(buildDir);

    string[] cfg = [
        cmake, "-S", zngDir, "-B", buildDir,
        "-DCMAKE_BUILD_TYPE=Release",
        "-DBUILD_SHARED_LIBS=OFF",
        "-DZLIB_COMPAT=OFF",
        "-DWITH_GZFILEOP=ON",
        "-DBUILD_TESTING=OFF",
        "-DWITH_GTEST=OFF",
        "-DCMAKE_POSITION_INDEPENDENT_CODE=ON",
    ];

    if (isWindows)
    {
        const platform = arch == "x86" ? "Win32" : (arch == "aarch64" ? "ARM64" : "x64");
        cfg ~= ["-A", platform];
    }
    else if (arch == "x86" && hostArch() == "x86_64")
    {
        cfg ~= "-DCMAKE_C_FLAGS=-m32";
    }
    else if (arch == "aarch64" && hostArch() != "aarch64")
    {
        const toolchain = buildPath(zngDir, "cmake", "toolchain-aarch64.cmake");
        if (exists(toolchain))
            cfg ~= "-DCMAKE_TOOLCHAIN_FILE=" ~ toolchain;
    }

    log("configuring: ", cfg.join(" "));
    auto c = tryRun(cfg);
    if (!c.ran || c.status != 0)
    {
        log(c.output);
        return false;
    }

    string[] bld = [
        cmake, "--build", buildDir, "--config", "Release", "--target", "zlib-ng",
    ];
    log("building: ", bld.join(" "));
    auto b = tryRun(bld);
    if (!b.ran || b.status != 0)
    {
        log(b.output);
        return false;
    }

    const built = findBuiltLibrary(buildDir, isWindows);
    if (built is null)
    {
        log("error: could not locate the built static library under ", buildDir.relativePath(root));
        return false;
    }

    copy(built, objPath);
    return exists(objPath);
}

/// Locates the static library produced by the CMake build.
string findBuiltLibrary(string buildDir, bool isWindows)
{
    string[] names = isWindows
        ? ["zlibstatic-ng.lib", "z-ng.lib", "zlib-ng-static.lib", "libz-ng.a"]
        : ["libz-ng.a"];
    foreach (de; dirEntries(buildDir, SpanMode.depth))
    {
        if (!de.isFile)
            continue;
        if (names.canFind(baseName(de.name)))
            return de.name;
    }
    return null;
}

/**
 * Verifies a produced library by linking a tiny D program against it. Skipped
 * for cross-compiled targets, which cannot be linked by the host D compiler.
 */
bool verifyObject(string objPath, string arch, bool isWindows)
{
    if (arch != hostArch())
    {
        log("skipping link verification for cross-compiled target (", arch, ").");
        return true;
    }

    const dir = dirName(objPath);
    const dc = environment.get("DMD", "dmd");
    const testSrc = buildPath(dir, "zlibng_linktest.d");
    const testExe = buildPath(dir, isWindows ? "zlibng_linktest.exe" : "zlibng_linktest");
    std.file.write(testSrc,
            "extern(C) const(char)* zlibng_version() @nogc nothrow;\n"
            ~ "void main() { assert(zlibng_version() !is null); }\n");

    auto cmd = [dc, archModelFlag(arch), "-od=" ~ dir, "-of=" ~ testExe, testSrc, objPath];
    if (!isWindows)
        cmd ~= "-L-lpthread";
    log("verifying library via test link");
    auto r = tryRun(cmd);

    foreach (de; dirEntries(dir, "zlibng_linktest*", SpanMode.shallow))
        silentRemove(de.name);

    if (!r.ran || r.status != 0)
    {
        if (r.output.length)
            log(r.output);
        return false;
    }
    return true;
}

/**
 * Locates the CMake executable.
 *
 * Prefers a `cmake` already on PATH (for example inside a Developer Command
 * Prompt). Otherwise, on Windows, falls back to the copy that ships with Visual
 * Studio's "C++ CMake tools" component, located via vswhere. Returns `null`
 * when no CMake can be found.
 */
string findCMake()
{
    const onPath = findInPath("cmake");
    if (onPath !is null)
        return onPath;

    version (Windows)
    {
        const vs = findVsInstallPath();
        if (vs.length)
        {
            const cand = buildPath(vs, "Common7", "IDE", "CommonExtensions",
                    "Microsoft", "CMake", "CMake", "bin", "cmake.exe");
            if (exists(cand) && isFile(cand))
                return cand;
        }
    }
    return null;
}

/**
 * Returns the installation path of the latest Visual Studio instance, located
 * via vswhere, or `null` when it cannot be determined.
 */
string findVsInstallPath()
{
    const pf86 = environment.get("ProgramFiles(x86)", environment.get("ProgramFiles", ""));
    if (pf86.length == 0)
        return null;
    const vswhere = buildPath(pf86, "Microsoft Visual Studio", "Installer", "vswhere.exe");
    if (!exists(vswhere))
        return null;

    auto r = execute([
        vswhere, "-latest", "-products", "*",
        "-requires", "Microsoft.VisualStudio.Component.VC.Tools.x86.x64",
        "-property", "installationPath",
    ]);
    if (r.status != 0)
        return null;
    const path = r.output.strip;
    return path.length ? path : null;
}

struct ProcessResult
{
    bool ran;
    int status;
    string output;
}

ProcessResult tryRun(const(string)[] cmd)
{
    try
    {
        auto r = execute(cmd);
        return ProcessResult(true, r.status, r.output);
    }
    catch (ProcessException e)
        return ProcessResult(false, -1, e.msg);
    catch (Exception e)
        return ProcessResult(false, -1, e.msg);
}

/// Removes a file if present, ignoring any error.
void silentRemove(string path) nothrow
{
    try
    {
        if (exists(path))
            remove(path);
    }
    catch (Exception)
    {
    }
}

/// Returns the resolved path of `exe` if found on PATH, else `null`.
string findInPath(string exe)
{
    const pathVar = environment.get("PATH", "");
    version (Windows)
        const exts = [".exe", ".cmd", ".bat", ""];
    else
        const exts = [""];
    foreach (dir; pathVar.split(pathSeparator))
    {
        if (dir.length == 0)
            continue;
        foreach (ext; exts)
        {
            const candidate = buildPath(dir, exe ~ ext);
            if (exists(candidate) && isFile(candidate))
                return candidate;
        }
    }
    return null;
}
