#!/usr/bin/env bash
# Build Lumaplay and assemble a relocatable AppDir.
#
# Runs inside the Fedora or Ubuntu build container. The host-side driver
# (packaging/ci-build.sh or packaging/build-appimage.sh) supplies SRC, WORK,
# OUT and PACKAGING, then runs appimagetool on the finished AppDir.
set -euo pipefail

: "${SRC:?}"
: "${WORK:?}"
: "${OUT:?}"
: "${PACKAGING:?}"

export LC_ALL=C.UTF-8
export APPIMAGE_EXTRACT_AND_RUN=1

log() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33mwarning: %s\033[0m\n' "$*" >&2; }

APPDIR="$WORK/AppDir"
BUILD="$WORK/build"

command -v patchelf >/dev/null 2>&1 || {
    echo "error: patchelf is required to build the AppImage" >&2
    exit 1
}

# ---------------------------------------------------------------------------
# Build and install Lumaplay
# ---------------------------------------------------------------------------
log "Configuring Lumaplay"
rm -rf "$APPDIR" "$BUILD"
mkdir -p "$APPDIR"

cmake -S "$SRC" -B "$BUILD" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=/usr

log "Compiling Lumaplay"
cmake --build "$BUILD" --parallel "$(nproc)"

log "Installing Lumaplay into AppDir"
DESTDIR="$APPDIR" cmake --install "$BUILD"

# ---------------------------------------------------------------------------
# Qt QML modules and plugins
# ---------------------------------------------------------------------------
log "Deploying Qt QML modules and plugins"
python3 "$PACKAGING/deploy-qt.py" "$APPDIR" "$SRC/qml"

# ---------------------------------------------------------------------------
# ELF closure and RPATHs
# ---------------------------------------------------------------------------
# A distribution Qt lives in the default loader path, but an aqt-installed Qt
# (the Ubuntu build) lives under /opt and would not be found by ldd while the
# installed binary only has its $ORIGIN RPATH. Add Qt's library directory to
# the loader path for the closure scan so those libraries get bundled too.
qt_libs="$(qtpaths6 --query QT_INSTALL_LIBS 2>/dev/null || true)"
if [ -n "$qt_libs" ]; then
    # Only extend the loader path when Qt lives outside the default search
    # paths (for example an aqt-installed Qt under /opt). Prepending a default
    # path such as /usr/lib64 would shadow ld.so.conf entries like RPM Fusion's
    # /usr/lib64/ffmpeg and make ldd bundle ffmpeg-free's libavcodec instead of
    # libavcodec-freeworld.
    if ! ldconfig -p 2>/dev/null | grep -qF -- "$qt_libs/"; then
        export LD_LIBRARY_PATH="$qt_libs${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    fi
fi

log "Bundling ELF dependency closure"
python3 "$PACKAGING/bundle-libs.py" "$APPDIR"

log "Setting relocatable RPATHs"
while IFS= read -r -d '' f; do
    if ! readelf -d "$f" 2>/dev/null | grep -q 'NEEDED'; then
        continue
    fi
    dir="$(dirname "$f")"
    rel="$(realpath --relative-to="$dir" "$APPDIR/usr/lib")"
    patchelf --set-rpath "\$ORIGIN/$rel" "$f" \
        || warn "could not set RPATH on $f"
done < <(find "$APPDIR/usr" -type f \
              \( -perm -u+x -o -name '*.so' -o -name '*.so.*' \) \
              -print0 2>/dev/null)

# ---------------------------------------------------------------------------
# AppImage metadata
# ---------------------------------------------------------------------------
log "Preparing AppImage metadata"
desktop="$APPDIR/usr/share/applications/org.lumaplay.Lumaplay.desktop"
icon="$APPDIR/usr/share/icons/hicolor/scalable/apps/org.lumaplay.Lumaplay.svg"
metainfo="$APPDIR/usr/share/metainfo/org.lumaplay.Lumaplay.metainfo.xml"

[ -f "$desktop" ] || { echo "error: desktop file was not installed" >&2; exit 1; }
[ -f "$icon" ] || { echo "error: application icon was not installed" >&2; exit 1; }

if command -v desktop-file-validate >/dev/null 2>&1; then
    desktop-file-validate "$desktop" || warn "desktop-file-validate reported issues"
fi
if [ -f "$metainfo" ] && command -v appstreamcli >/dev/null 2>&1; then
    appstreamcli validate --no-net "$metainfo" || warn "AppStream validation reported issues"
fi

cp "$desktop" "$APPDIR/"
cp "$icon" "$APPDIR/"
ln -sfn "org.lumaplay.Lumaplay.svg" "$APPDIR/.DirIcon"
install -Dm755 "$PACKAGING/AppRun" "$APPDIR/AppRun"

# ---------------------------------------------------------------------------
# Hand the AppDir back to the driver, which runs appimagetool.
# ---------------------------------------------------------------------------
version="$(sed -n 's/^project(lumaplay VERSION \([^ ]*\).*/\1/p' "$SRC/CMakeLists.txt" | head -n1)"
[ -n "$version" ] || version="unknown"
printf '%s\n' "$version" > "$WORK/version"

log "AppDir ready: $APPDIR (version $version)"
