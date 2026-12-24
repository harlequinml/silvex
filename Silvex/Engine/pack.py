#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Pack a finished WinMac build for the Silvex disk image:
pack.py <engine folder> <output folder> <Wine build folder> <dependency sources>

Writes Engine.tar.xz and Engine.txt. Apple's Game Porting Toolkit files are never included: every file
under Wine's lib folder must be one the open-source build makes, and none may equal a file of Apple's,
or packing stops. <Wine build folder> is target/crossover of any checkout that built the same Wine.
"""
import hashlib, os, shutil, subprocess, sys

src, out, crossover, sources = map(os.path.abspath, sys.argv[1:5])
here = os.path.dirname(os.path.abspath(__file__))
target = src + "/target"
stage = out + "/engine-stage"
HOME = os.path.expanduser("~").encode()
NEUTRAL = b"/Users/" + b"_" * (len(HOME) - 7)
APPLE = {"d3d10", "d3d11", "d3d12", "d3d12core", "dxgi", "nvapi64", "nvngx-on-metalfx"}
LIBRARIES = {"libSDL2-2.0.0", "libfreetype.6", "libgmp.10", "libgnutls.30", "libhogweed.6", "libnettle.8"}

def run(*command, **options):
    return subprocess.run(command, check=True, stdout=subprocess.PIPE, **options).stdout

assert HOME.startswith(b"/Users/"), "Pack from a normal user account."
os.makedirs(out, exist_ok=True)
assert not os.path.exists(stage), "Remove " + stage + " first."
os.makedirs(stage)

# 1. The patched source, so the licence and the exact code travel with the programs.
for name in run("git", "-C", src, "ls-files", "-co", "--exclude-standard", "-z").decode().split("\0"):
    if not name or not os.path.isfile(src + "/" + name) or name in ("winmac.toml",) or name.startswith(".silvex"): continue
    os.makedirs(os.path.dirname(stage + "/" + name), exist_ok=True)
    shutil.copy2(src + "/" + name, stage + "/" + name)
shutil.copy2(src + "/winmac.example.toml", stage + "/winmac.toml")
open(stage + "/.silvex-next", "w").close()

# 2. Wine, without headers, import libraries or anything from Apple.
built = {}
for folder, _, files in os.walk(crossover + "/build"):
    for name in files: built.setdefault(name, []).append(folder + "/" + name)
assert len(built) > 700, "No Wine build in " + crossover
wine = target + "/wine-cx"
def digest_of(path):
    with open(path, "rb") as file: return hashlib.sha256(file.read()).digest()
apple = {digest_of(folder + "/" + name) for folder, _, files in os.walk(wine + "/lib/external") for name in files}
for folder in (wine + "/lib/wine/x86_64-unix", wine + "/lib/wine/x86_64-windows"):
    apple |= {digest_of(folder + "/" + name) for name in os.listdir(folder) if name.rsplit(".", 1)[0] in APPLE}
for folder, folders, files in os.walk(wine):
    relative = os.path.relpath(folder, wine)
    if relative in ("include", "lib/external"):
        folders[:] = []
        continue
    for name in files:
        path, stem = folder + "/" + name, name.rsplit(".", 1)[0]
        if name.endswith(".a"): continue
        if relative.startswith("lib/wine/") and stem in APPLE: continue
        if relative.startswith("lib"):
            assert not os.path.islink(path), "Unexpected link: " + path
            assert name in built or (relative == "lib" and stem in LIBRARIES), "Not from the Wine build: " + path
            assert digest_of(path) not in apple, "One of Apple's files: " + path
        copy = stage + "/target/wine-cx/" + relative + "/" + name
        os.makedirs(os.path.dirname(copy), exist_ok=True)
        shutil.copy2(path, copy, follow_symlinks=False)

# 3. WinMac and its Metal bridge.
for name in ("metal/x86_64-unix/winmac_metal.so", "metal/x86_64-windows/winmac_metal.dll",
             "metal/x86_64-unix/winmac-msc-worker", "metal/x86_64-unix/dualsense-volume",
             "metal/arm64-unix/winmac_metal.dylib", "metal/gpu-family", "metal/winmac-family.h",
             "x86_64-pc-windows-gnullvm/release/winmac.exe", "release/winmac", "dxc-d3dmetal", "prewarm-window"):
    os.makedirs(os.path.dirname(stage + "/target/" + name), exist_ok=True)
    shutil.copy2(target + "/" + name, stage + "/target/" + name)

# The licences of Wine and of the libraries it links.
def licence(name, data):
    os.makedirs(stage + "/licenses", exist_ok=True)
    with open(stage + "/licenses/" + name, "wb") as file: file.write(data)
for name in ("LICENSE", "COPYING.LIB", "AUTHORS"):
    with open(crossover + "/sources/wine/" + name, "rb") as file: licence("Wine-" + name, file.read())
for archive, names in {"SDL2-2.32.10.tar.gz": ["LICENSE.txt"], "freetype-2.14.3.tar.xz": ["LICENSE.TXT", "docs/FTL.TXT"],
                       "gmp-6.3.0.tar.xz": ["COPYING.LESSERv3", "COPYINGv3"], "nettle-3.10.tar.gz": ["COPYING.LESSERv3", "COPYINGv3"],
                       "gnutls-3.8.13.tar.xz": ["COPYING.LESSERv2"]}.items():
    folder = archive.rsplit(".tar", 1)[0]
    for name in names:
        licence(folder + "-" + os.path.basename(name), run("tar", "-xOf", sources + "/" + archive, folder + "/" + name))

# 4. Drop debug data, and paths of the Mac it was built on.
strip = "/opt/homebrew/bin/x86_64-w64-mingw32-strip"
mach = []
count = size = 0
for folder, _, files in os.walk(stage):
    for name in files:
        path = folder + "/" + name
        if os.path.islink(path): continue
        with open(path, "rb") as file: data = file.read()
        kind = data[:4]
        offset = int.from_bytes(data[0x3C:0x40], "little") if data[:2] == b"MZ" else 0
        if offset and data[offset:offset + 4] == b"PE\0\0" and "/target/" in path:
            builtin = data[0x40:0x60]
            subprocess.run([strip, "--strip-debug", path], check=True, stderr=subprocess.DEVNULL)
            with open(path, "rb") as file: data = file.read()
            if builtin.startswith(b"Wine "): assert data[0x40:0x60] == builtin, "Lost Wine's mark: " + path
        elif kind == b"\xcf\xfa\xed\xfe":
            mach.append(path)
        if HOME in data:
            data = data.replace(HOME, NEUTRAL)
            with open(path, "r+b") as file: file.write(data)
minimum = (0, 0)
neutral = NEUTRAL.decode()
for path in mach:
    lines = run("otool", "-l", path).decode().split("\n")
    minimum = max([minimum] + [tuple(int(n) for n in line.split()[1].split(".")[:2]) for line in lines if line.strip().startswith("minos ")])
    changes = []
    for line in run("otool", "-L", path).decode().split("\n")[1:]:
        library = line.strip().split(" (")[0]
        if library.startswith(neutral): changes += ["-change", library, "@loader_path/" + os.path.basename(library)]
    if path.endswith(".dylib"): changes += ["-id", "@rpath/" + os.path.basename(path)]
    if changes: subprocess.run(["install_name_tool", *changes, path], check=True, stderr=subprocess.DEVNULL)
    subprocess.run(["codesign", "--force", "--sign", "-", path], check=True, stderr=subprocess.DEVNULL)
for folder, _, files in os.walk(stage):
    for name in files:
        path = folder + "/" + name
        if not os.path.islink(path):
            size += os.path.getsize(path)
            with open(path, "rb") as file: assert HOME not in file.read(), "Private path left in " + path
        count += 1

# The scripts rebuild a program that is older than its source. There is nothing to rebuild it with here.
for folder, _, files in os.walk(stage):
    for name in files:
        when = 1767225600 if folder.startswith(stage + "/target") else 1767139200
        os.utime(folder + "/" + name, (when, when), follow_symlinks=False)

# 5. One archive, and the facts Silvex needs before unpacking it.
archive = out + "/Engine.tar.xz"
run("/usr/bin/tar", "--no-xattrs", "--no-mac-metadata", "--uid", "0", "--gid", "0", "--uname", "", "--gname", "",
    "--options", "xz:compression-level=9,xz:threads=0", "-cJf", archive, "-C", stage, ".")
digest = hashlib.sha256()
with open(archive, "rb") as file:
    for block in iter(lambda: file.read(1 << 20), b""): digest.update(block)
with open(out + "/Engine.txt", "w") as file:
    file.write("version=1.3-6\nmacos=%d.%d\nfiles=%d\nsize=%d\nsha256=%s\n" % (*minimum, count, size, digest.hexdigest()))
print(open(out + "/Engine.txt").read(), "archive", os.path.getsize(archive))
