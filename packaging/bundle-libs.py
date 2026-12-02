#!/usr/bin/env python3
"""Copy the recursive ELF dependency closure into an AppDir.

The AppImage links against the host glibc, the host OpenGL/EGL stack and the
host GPU drivers.  Everything else that Lumaplay, libmpv, Qt and the bundled
QML plugins need is copied into usr/lib.
"""
from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

# glibc, the dynamic loader and NSS modules must match the host.
BLACKLIST = re.compile(
    r"^(libc\.|libm\.|libpthread\.|libdl\.|librt\.|libresolv\.|libnss_|"
    r"libutil\.|libanl\.|libBrokenLocale\.|libmvec\.|ld-linux|linux-vdso|"
    r"libc_malloc_debug)"
)

# Graphics and GPU-driver libraries are host-specific.  Bundling the Fedora
# Mesa build would override the user's driver and break hardware acceleration
# (or the display entirely) on another distribution.
HOST_GRAPHICS = re.compile(
    r"^(libGL\.|libGLX\.|libGLdispatch\.|libOpenGL\.|libGLU\.|libGLESv|"
    r"libEGL\.|libdrm\.|libgbm\.|libvulkan\.|libva\.|libvdpau\.|"
    r"libwayland-egl\.|libnvidia|libcuda)"
)


def run(cmd: list[str]) -> str:
    return subprocess.run(
        cmd, check=True, text=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL
    ).stdout


def ldd_deps(path: Path) -> list[Path]:
    try:
        out = subprocess.run(
            ["ldd", str(path)],
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
        ).stdout
    except OSError:
        return []

    deps: list[Path] = []
    for line in out.splitlines():
        m = re.search(r"=>\s+(/\S+)\s+\(", line)
        if not m:
            m = re.search(r"^\s*(/\S+)\s+\(", line)
        if m:
            deps.append(Path(m.group(1)))
    return deps


def soname_of(path: Path) -> str | None:
    try:
        return run(["patchelf", "--print-soname", str(path)]).strip() or None
    except (subprocess.CalledProcessError, FileNotFoundError):
        return None


def is_elf(path: Path) -> bool:
    try:
        with path.open("rb") as f:
            return f.read(4) == b"\x7fELF"
    except OSError:
        return False


def looks_like_library(path: Path) -> bool:
    return ".so" in path.name


def copy_lib(src: Path, libdir: Path, copied: set[Path], queue: list[Path]) -> None:
    src = src.resolve()
    if not src.is_file():
        return
    if BLACKLIST.match(src.name) or HOST_GRAPHICS.match(src.name):
        return
    if src in copied:
        return

    copied.add(src)
    dst = libdir / src.name
    if not dst.exists():
        shutil.copy2(src, dst)
        os.chmod(dst, 0o755 if os.access(src, os.X_OK) else 0o644)

    soname = soname_of(dst)
    if soname and soname != dst.name:
        link = libdir / soname
        if not link.exists():
            link.symlink_to(dst.name)

    queue.append(dst)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("appdir", type=Path)
    args = ap.parse_args()

    appdir = args.appdir.resolve()
    libdir = appdir / "usr" / "lib"
    libdir.mkdir(parents=True, exist_ok=True)

    copied: set[Path] = set()
    queue: list[Path] = []

    for path in appdir.rglob("*"):
        if not path.is_file() or path.is_symlink():
            continue
        if not looks_like_library(path) and not (path.stat().st_mode & 0o111):
            continue
        if is_elf(path):
            for dep in ldd_deps(path):
                copy_lib(dep, libdir, copied, queue)

    seen_queue: set[Path] = set()
    while queue:
        lib = queue.pop(0)
        if lib in seen_queue:
            continue
        seen_queue.add(lib)
        for dep in ldd_deps(lib):
            copy_lib(dep, libdir, copied, queue)

    print(f"bundled {len(copied)} ELF libraries into {libdir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
