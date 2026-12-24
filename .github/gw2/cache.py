#!/usr/bin/env python3
# gw2 (jdrly/gw2-on-mac#568): what a CI cache entry holds, and whether a restored one can be used.
# ADR 0002 has the trust rules. It runs nothing it reads.
#
#   cache.py bundle <dir> <prefix> <binary>...
#   cache.py install <dir> <prefix> <list>
#   cache.py uninstall <prefix> <list>
#   cache.py seal <dir> <identity file>
#   cache.py check <dir> <identity file>
#   cache.py selftest
#
# bundle: the stage 1 tools load Homebrew's LLVM, and mesa_clc reads clang's own headers beside
#   it. This copies every library under <prefix> the binaries load, directly or through another
#   one, those headers, and each symlink on the way into <dir>/homebrew, under the same paths.
# install: puts <dir>/homebrew back under <prefix>. It replaces nothing that is there, and writes
#   each path it makes to <list>.
# uninstall: removes what <list> names, so Homebrew finds no half of a formula.
# seal: writes <dir>/identity.txt (what the entry was built from and with) and <dir>/manifest.json
#   (the sha256 of every file and the target of every symlink).
# check: fails unless the entry's identity is <identity file>'s, line for line, and its files are
#   exactly the manifest's.
import glob
import json
import os
import shutil
import struct
import sys
import tempfile

sys.dont_write_bytecode = True
# (python3 -I leaves the script's own directory out)
sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
import compare  # noqa: E402

SYSTEM = ("/usr/lib/", "/System/")
SEAL = ("identity.txt", "manifest.json")


def under(path, directory):
    return path.startswith(directory.rstrip("/") + "/")


def way(prefix, path):
    """every symlink on the way to path and the file it ends at, relative to prefix"""
    out, cur = [], prefix
    todo = os.path.relpath(path, prefix).split("/")[::-1]
    while todo:
        part = todo.pop()
        if part in ("", "."):
            continue
        if part == "..":
            cur = os.path.dirname(cur)
            continue
        here = os.path.join(cur, part)
        if not under(here, prefix):
            raise SystemExit(f"{path}: leads out of {prefix}")
        if os.path.islink(here):
            out.append(os.path.relpath(here, prefix))
            target = os.readlink(here)
            if os.path.isabs(target):
                target = os.path.relpath(target, prefix)
                cur = prefix
            todo += target.split("/")[::-1]
        else:
            cur = here
    if not os.path.isfile(cur):
        raise SystemExit(f"{path}: no file")
    return out + [os.path.relpath(cur, prefix)]


def expand(name, loader, exe):
    """name with @loader_path and @executable_path filled in"""
    for token, path in (("@loader_path", loader), ("@executable_path", exe)):
        if name == token or name.startswith(token + "/"):
            return os.path.normpath(os.path.dirname(path) + name[len(token):])
    return name


def closure(prefix, binaries):
    """the paths under prefix the binaries need at run time, relative to it"""
    need, seen, images = set(), set(), {}
    # each library with the executable that loads it and the rpaths of everything on the way there,
    # which dyld tries after the library's own
    todo = [(p, p, ()) for p in map(os.path.realpath, binaries)]
    while todo:
        path, exe, inherited = todo.pop()
        if (path, exe, inherited) in seen:
            continue
        seen.add((path, exe, inherited))
        if path not in images:
            images[path] = compare.MachO(path)
        m = images[path]
        rpaths = tuple(dict.fromkeys([expand(r, path, exe) for r in m.rpaths] + list(inherited)))
        for entry in m.dylibs:
            name, _, kind = entry.partition(" (")
            if name.startswith(SYSTEM):
                continue
            if name.startswith("@rpath/"):
                names = [os.path.normpath(os.path.join(r, name[len("@rpath/"):])) for r in rpaths]
            else:
                names = [expand(name, path, exe)]
            found = next((p for p in names if os.path.exists(p)), None)
            if found is None and kind.startswith("weak"):
                continue
            if found is None:
                raise SystemExit(f"{path}: loads {name}, which I can't find")
            if not under(found, prefix):
                raise SystemExit(f"{path}: loads {found}, which is neither the system's nor under {prefix}")
            need.update(way(prefix, found))
            todo.append((os.path.realpath(found), exe, rpaths))
    clang = [p for p in images if os.path.basename(p).startswith("libclang-cpp.")]
    if not clang:
        raise SystemExit("none of the tools loads libclang-cpp, so I don't know where mesa_clc's headers are")
    for lib in clang:
        headers = [h for h in glob.glob(os.path.join(os.path.dirname(lib), "clang", "*", "include", "**"), recursive=True)
                   if os.path.isfile(h)]
        if not any(os.path.basename(h) == "opencl-c-base.h" for h in headers):
            raise SystemExit(f"{lib}: no opencl-c-base.h beside it")
        for h in headers:
            need.update(way(prefix, h))
    return sorted(need)


def bundle(directory, prefix, binaries):
    prefix = os.path.realpath(prefix)
    paths, size = closure(prefix, binaries), 0
    for rel in paths:
        src, dst = os.path.join(prefix, rel), os.path.join(directory, "homebrew", rel)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copy2(src, dst, follow_symlinks=False)
        size += 0 if os.path.islink(src) else os.path.getsize(src)
    print(f"bundled {len(paths)} paths of {prefix}, {size / 1e6:.0f} MB")


def tree(root):
    """every file and symlink under root, relative to it"""
    out = []
    for d, dirs, files in os.walk(root):
        out += [os.path.relpath(os.path.join(d, n), root) for n in files]
        out += [os.path.relpath(os.path.join(d, n), root) for n in dirs if os.path.islink(os.path.join(d, n))]
    return sorted(out)


def install(directory, prefix, made):
    root = os.path.join(directory, "homebrew")
    count = 0
    # each path is on the list before it exists, so a copy that stops halfway can be undone
    with open(made, "w") as log:
        def note(path):
            log.write(path + "\n")
            log.flush()
        for rel in tree(root):
            dst = os.path.join(prefix, rel)
            parents, d = [], os.path.dirname(dst)
            while not os.path.lexists(d):
                parents.append(d)
                d = os.path.dirname(d)
            for p in reversed(parents):
                note(p)
                os.mkdir(p)
            if not os.path.lexists(dst):
                note(dst)
                shutil.copy2(os.path.join(root, rel), dst, follow_symlinks=False)
                count += 1
    print(f"put {count} paths under {prefix}")


def uninstall(prefix, made):
    with open(made) as f:
        paths = f.read().splitlines()
    for p in reversed(paths):
        if not under(p, prefix):
            raise SystemExit(f"{p}: not under {prefix}")
        if os.path.isdir(p) and not os.path.islink(p):
            os.rmdir(p)
        elif os.path.lexists(p):
            os.remove(p)
    print(f"removed the {len(paths)} paths I had put under {prefix}")


def manifest(directory):
    out = {}
    for rel in tree(directory):
        path = os.path.join(directory, rel)
        if rel not in SEAL:
            out[rel] = "-> " + os.readlink(path) if os.path.islink(path) else compare.sha256(path)
    return out


def seal(directory, identity):
    shutil.copyfile(identity, os.path.join(directory, "identity.txt"))
    files = manifest(directory)
    if not files:
        raise SystemExit(f"{directory}: nothing to seal")
    with open(os.path.join(directory, "manifest.json"), "w") as f:
        json.dump(files, f, indent=1, sort_keys=True)
    print(f"sealed {len(files)} files")


def check(directory, identity):
    try:
        with open(os.path.join(directory, "identity.txt")) as f:
            theirs = f.read()
        with open(os.path.join(directory, "manifest.json")) as f:
            want = json.load(f)
        if not isinstance(want, dict):
            raise ValueError("the manifest isn't a list of files by name")
    except (OSError, ValueError) as e:
        print(f"the cached entry has no readable seal: {e}")
        return 1
    with open(identity) as f:
        mine = f.read()
    if not mine.strip() or theirs != mine:
        print("the cached entry was made from or with something else")
        return 1
    have = manifest(directory)
    bad = sorted(p for p in set(have) | set(want) if have.get(p) != want.get(p))
    if bad or not have:
        print(f"the cached entry isn't what was saved: {compare.listing(bad, 10) or 'it is empty'}")
        return 1
    print(f"the cached entry is what was saved, {len(have)} files, and its identity is this run's")
    return 0


# selftest

def dylib(loads=(), rpaths=()):
    """a made-up arm64 Mach-O file with these load commands and no symbols"""
    cmds = []
    for cmd, head, names in ((compare.LC_LOAD_DYLIB, 24, loads), (compare.LC_RPATH, 12, rpaths)):
        for n in names:
            raw = n.encode() + b"\0"
            size = (head + len(raw) + 7) & ~7
            cmds.append((struct.pack("<III", cmd, size, head) + b"\0" * (head - 12) + raw).ljust(size, b"\0"))
    cmds.append(struct.pack("<IIIIII", compare.LC_SYMTAB, 24, 0, 0, 0, 0))
    body = b"".join(cmds)
    return struct.pack("<IiiIIIII", 0xfeedfacf, 0x0100000c, 0, 6, len(cmds), len(body), 0, 0) + body


def selftest():
    import contextlib
    import io
    status = []

    def expect(label, good):
        print(f"{'ok' if good else 'WRONG'}: {label}")
        status.append(bool(good))

    def quiet(f, *a):
        """(what f returned or the text it exited with, what it printed)"""
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            try:
                r = f(*a)
            except SystemExit as e:
                r = str(e)
        return r, buf.getvalue()

    with tempfile.TemporaryDirectory() as t:
        t = os.path.realpath(t)
        prefix = os.path.join(t, "brew")

        def put(rel, data, root=prefix):
            path = os.path.join(root, rel)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "wb") as f:
                f.write(data)
            return path

        def link(rel, target):
            path = os.path.join(prefix, rel)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            os.symlink(target, path)

        # a Homebrew with LLVM (a library behind a symlink, one that loads the other through its
        # rpath), z3, and things no tool loads
        llvm = "Cellar/llvm/23.1.7_1/lib"
        put(f"{llvm}/libLLVM.23.1.dylib", dylib([f"{prefix}/opt/z3/lib/libz3.dylib", "/usr/lib/libSystem.B.dylib"]))
        link(f"{llvm}/libLLVM.dylib", "libLLVM.23.1.dylib")
        put(f"{llvm}/libclang-cpp.23.1.dylib", dylib(["@rpath/libLLVM.dylib"], ["@loader_path/../lib"]))
        put(f"{llvm}/clang/23/include/opencl-c-base.h", b"base")
        put(f"{llvm}/clang/23/include/sub/x.h", b"x")
        put(f"{llvm}/libunused.dylib", dylib())
        put("Cellar/z3/5.5.0/lib/libz3.dylib", dylib())
        link("opt/llvm", "../Cellar/llvm/23.1.7_1")
        link("opt/z3", "../Cellar/z3/5.5.0")
        tool = put("mesa_clc", dylib([f"{prefix}/opt/llvm/lib/libclang-cpp.23.1.dylib"]), t)
        plain = put("kk_clc", dylib(["/usr/lib/libSystem.B.dylib"]), t)
        want = sorted([f"{llvm}/libLLVM.23.1.dylib", f"{llvm}/libLLVM.dylib", f"{llvm}/libclang-cpp.23.1.dylib",
                       f"{llvm}/clang/23/include/opencl-c-base.h", f"{llvm}/clang/23/include/sub/x.h",
                       "Cellar/z3/5.5.0/lib/libz3.dylib", "opt/llvm", "opt/z3"])
        expect("the tools' libraries, headers and symlinks, and nothing else", closure(prefix, [tool, plain]) == want)
        gone = put("gone", dylib([f"{prefix}/opt/llvm/lib/libgone.dylib"]), t)
        expect("a library that isn't there is refused", "can't find" in str(quiet(closure, prefix, [tool, gone])[0]))
        # a tool in <t>/bin whose rpath finds the library that a library without one loads, and one
        # that names a library from its own place
        put("Cellar/inner/1/lib/libinner.dylib", dylib())
        put("Cellar/outer/1/lib/libouter.dylib", dylib(["@rpath/libinner.dylib", "@executable_path/../brew/Cellar/exe/1/libexe.dylib"]))
        put("Cellar/exe/1/libexe.dylib", dylib())
        deep = put("bin/deep", dylib([f"{prefix}/opt/llvm/lib/libclang-cpp.23.1.dylib", f"{prefix}/Cellar/outer/1/lib/libouter.dylib"],
                                     ["@executable_path/../brew/Cellar/inner/1/lib"]), t)
        expect("a library found through its loader's rpath and one through @executable_path",
               closure(prefix, [deep]) == sorted(want + ["Cellar/inner/1/lib/libinner.dylib", "Cellar/outer/1/lib/libouter.dylib",
                                                         "Cellar/exe/1/libexe.dylib"]))
        bare = put("bin/bare", dylib([f"{prefix}/Cellar/outer/1/lib/libouter.dylib"]), t)
        expect("another tool's rpath doesn't count", "can't find" in str(quiet(closure, prefix, [deep, bare])[0]))
        expect("tools without libclang-cpp are refused", "libclang-cpp" in str(quiet(closure, prefix, [plain])[0]))

        entry, ident, made = os.path.join(t, "entry"), put("id", b"os 27\nllvm 23\n", t), os.path.join(t, "made")
        quiet(bundle, entry, prefix, [tool, plain])
        quiet(seal, entry, ident)
        expect("a sealed entry passes", quiet(check, entry, ident)[0] == 0)

        # onto a Homebrew that has its own z3
        other = os.path.join(t, "other")
        put("Cellar/z3/5.6.0/lib/libz3.dylib", b"its own", other)
        os.makedirs(os.path.join(other, "opt"))
        os.symlink("../Cellar/z3/5.6.0", os.path.join(other, "opt/z3"))
        before = tree(other)
        quiet(install, entry, other, made)
        with open(os.path.join(other, "opt/z3/lib/libz3.dylib"), "rb") as f:
            kept = f.read() == b"its own"
        expect("the bundle goes back under its paths and replaces nothing",
               kept and set(tree(other)) == set(before) | set(want))
        quiet(uninstall, other, made)
        expect("and comes out again without a trace",
               tree(other) == before and not os.path.exists(os.path.join(other, "Cellar/llvm")))

        def broken(label, needle, edit, identity=ident):
            copy = os.path.join(t, "copy")
            shutil.copytree(entry, copy, symlinks=True)
            edit(copy)
            r, out = quiet(check, copy, identity)
            expect(label, r == 1 and needle in out)
            shutil.rmtree(copy)

        lib = f"homebrew/{llvm}/libLLVM.23.1.dylib"

        def flip(d):
            with open(os.path.join(d, lib), "r+b") as f:
                f.write(b"\0")

        def relink(d):
            os.remove(os.path.join(d, "homebrew/opt/llvm"))
            os.symlink("../Cellar/llvm/1", os.path.join(d, "homebrew/opt/llvm"))

        broken("a changed file is refused", "libLLVM.23.1.dylib", flip)
        broken("a missing file is refused", "libLLVM.23.1.dylib", lambda d: os.remove(os.path.join(d, lib)))
        broken("an extra file is refused", "`extra`", lambda d: put("extra", b"", d))
        broken("a symlink to elsewhere is refused", "opt/llvm", relink)
        broken("an entry without a seal is refused", "no readable seal", lambda d: os.remove(os.path.join(d, "manifest.json")))
        broken("a manifest that isn't one is refused", "no readable seal", lambda d: put("manifest.json", b"[]", d))
        broken("another identity is refused", "something else", lambda d: None, put("id2", b"os 27\nllvm 24\n", t))
        broken("an empty identity is refused", "something else",
               lambda d: put("identity.txt", b"", d), put("id3", b"", t))
    print("\n" + ("all checks passed" if all(status) else "failed: the self-test"))
    return 0 if all(status) else 1


def main():
    a = sys.argv[1:]
    if a[:1] == ["bundle"] and len(a) >= 4:
        return bundle(a[1], a[2], a[3:])
    if a[:1] == ["install"] and len(a) == 4:
        return install(a[1], a[2], a[3])
    if a[:1] == ["uninstall"] and len(a) == 3:
        return uninstall(a[1], a[2])
    if a[:1] == ["seal"] and len(a) == 3:
        return seal(a[1], a[2])
    if a[:1] == ["check"] and len(a) == 3:
        return check(a[1], a[2])
    if a == ["selftest"]:
        return selftest()
    print("usage: cache.py bundle <dir> <prefix> <binary>...\n"
          "       cache.py install <dir> <prefix> <list>\n"
          "       cache.py uninstall <prefix> <list>\n"
          "       cache.py seal <dir> <identity file>\n"
          "       cache.py check <dir> <identity file>\n"
          "       cache.py selftest", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
