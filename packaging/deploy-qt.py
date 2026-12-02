#!/usr/bin/env python3
"""Copy the Qt QML modules and plugins Lumaplay imports into an AppDir.

Runs qmlimportscanner over the source QML and copies the modules it reports,
collapsing nested modules (copying QtQuick also brings QtQuick.Controls and the
control styles). The QML files themselves are compiled into the executable;
only the Qt-provided modules need to be present on disk.

Qt is located through qtpaths6 so the same script works for a distribution Qt
(Fedora) and an aqt-installed Qt (Ubuntu CI). Modules and plugins are copied to
a distro-independent usr/lib/qt6 prefix inside the AppDir.
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

PLUGIN_DIRS = [
    "platforms",
    "platforminputcontexts",
    "imageformats",
    "iconengines",
    "xcbglintegrations",
    "wayland-decoration-client",
    "wayland-graphics-integration-client",
    "wayland-shell-integration",
    "egldeviceintegrations",
    "generic",
    "styles",
    "tls",
    "networkinformation",
]

# Used when qmlimportscanner is unavailable. Keep in sync with the imports in
# qml/*.qml.
FALLBACK_MODULES = [
    "QML",
    "QtCore",
    "QtQml",
    "QtQuick",
    "QtQuick/Controls",
    "QtQuick/Dialogs",
    "Qt/labs/folderlistmodel",
    "Qt/labs/platform",
]


def qtpaths_query(key: str) -> Path | None:
    for exe in ("qtpaths6", "qtpaths"):
        path = shutil.which(exe)
        if not path:
            continue
        try:
            out = subprocess.run(
                [path, "--query", key],
                check=True,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
            ).stdout.strip()
        except (OSError, subprocess.CalledProcessError):
            continue
        if out:
            return Path(out)
    return None


def find_scanner() -> Path | None:
    explicit = os.environ.get("QMLIMPORTSCANNER")
    if explicit:
        return Path(explicit)

    libexec = (
        qtpaths_query("QT_HOST_LIBEXECS")
        or qtpaths_query("QT_INSTALL_LIBEXECS")
    )
    candidates = []
    if libexec:
        candidates.append(libexec / "qmlimportscanner")
    found = shutil.which("qmlimportscanner")
    if found:
        candidates.append(Path(found))
    for candidate in candidates:
        if candidate.is_file():
            return candidate
    return None


def scan_modules(scanner: Path | None, qml_root: Path, import_path: Path) -> list[str]:
    if scanner is None or not scanner.is_file():
        return FALLBACK_MODULES
    try:
        out = subprocess.run(
            [
                str(scanner),
                "-rootPath",
                str(qml_root),
                "-importPath",
                str(import_path),
            ],
            check=True,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
        ).stdout
    except (OSError, subprocess.CalledProcessError):
        return FALLBACK_MODULES

    modules = {
        entry["relativePath"]
        for entry in json.loads(out)
        if entry.get("type") == "module" and entry.get("relativePath")
    }
    return sorted(modules, key=lambda p: p.count("/"))


def collapse(modules: list[str]) -> list[str]:
    selected: list[str] = []
    for module in modules:
        if any(module == parent or module.startswith(parent + "/") for parent in selected):
            continue
        selected.append(module)
    return selected


def main() -> int:
    if len(sys.argv) != 3:
        print(f"usage: {sys.argv[0]} <appdir> <qml-source-dir>", file=sys.stderr)
        return 2

    appdir = Path(sys.argv[1]).resolve()
    qml_root = Path(sys.argv[2]).resolve()

    qt_qml = Path(
        os.environ.get("QT_QML_DIR")
        or qtpaths_query("QT_INSTALL_QML")
        or "/usr/lib64/qt6/qml"
    )
    qt_plugins = Path(
        os.environ.get("QT_PLUGIN_DIR")
        or qtpaths_query("QT_INSTALL_PLUGINS")
        or "/usr/lib64/qt6/plugins"
    )
    scanner = find_scanner()

    # Normalise the destination so AppRun can use one path on every distro.
    out_qml = appdir / "usr/lib/qt6/qml"
    out_plugins = appdir / "usr/lib/qt6/plugins"

    modules = collapse(scan_modules(scanner, qml_root, qt_qml))
    for module in modules:
        src = qt_qml / module
        if not src.is_dir():
            print(f"warning: QML module {module} not found in {qt_qml}", file=sys.stderr)
            continue
        dst = out_qml / module
        shutil.copytree(src, dst, symlinks=True, dirs_exist_ok=True)
        print(f"qml: {module}")

    for name in PLUGIN_DIRS:
        src = qt_plugins / name
        if not src.is_dir():
            continue
        dst = out_plugins / name
        shutil.copytree(src, dst, symlinks=True, dirs_exist_ok=True)
        print(f"plugin: {name}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
