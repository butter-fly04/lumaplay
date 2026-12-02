#!/usr/bin/env bash
# Build a Lumaplay AppImage inside a build container.
#
# This is the entry point used by .github/workflows/build-appimages.yml. The
# host-side driver packaging/build-appimage.sh sets the same variables for
# local builds.
#
#   SRC        repository root inside the container
#   WORK       scratch directory (build tree, AppDir, downloaded tools)
#   OUT        directory for the finished AppImage
#   PACKAGING  directory containing AppRun, inner-build.sh and the helpers
#   SUFFIX     distro tag appended to the AppImage name (fedora44, ubuntu24.04)
set -euo pipefail

: "${SRC:=/work}"
: "${WORK:=$SRC/.ci-build}"
: "${OUT:=$SRC/dist}"
: "${PACKAGING:=$SRC/packaging}"
: "${SUFFIX:=local}"

export LC_ALL=C.UTF-8
export APPIMAGE_EXTRACT_AND_RUN=1

log() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

mkdir -p "$WORK" "$OUT"

# ---------------------------------------------------------------------------
# Build the AppDir
# ---------------------------------------------------------------------------
SRC="$SRC" WORK="$WORK" OUT="$OUT" PACKAGING="$PACKAGING" \
    bash "$PACKAGING/inner-build.sh"

APPDIR="$WORK/AppDir"
VERSION="$(cat "$WORK/version")"

# ---------------------------------------------------------------------------
# Smoke test the assembled AppDir
# ---------------------------------------------------------------------------
log "Smoke-testing the AppDir"
export QT_QPA_PLATFORM=offscreen
export LIBGL_ALWAYS_SOFTWARE=1
export QT_PLUGIN_PATH="$APPDIR/usr/lib/qt6/plugins"
export QML_IMPORT_PATH="$APPDIR/usr/lib/qt6/qml"
export LD_LIBRARY_PATH="$APPDIR/usr/lib"
export LUMAPLAY_MPV_CONFIG_DIR="$APPDIR/usr/share/lumaplay/mpv"
export LUMAPLAY_STATE_FILE="$WORK/smoke-state.ini"

set +e
timeout 5 "$APPDIR/usr/bin/lumaplay" >"$WORK/smoke.log" 2>&1
rc=$?
set -e

if [ "$rc" -ne 124 ]; then
    cat "$WORK/smoke.log" >&2
    die "AppDir exited early (rc=$rc); expected the timeout to stop it"
fi
if grep -qE "objectCreationFailed|Failed to load|is not a type" "$WORK/smoke.log"; then
    cat "$WORK/smoke.log" >&2
    die "QML errors while starting the AppDir"
fi
log "Smoke test passed"

# ---------------------------------------------------------------------------
# appimagetool
# ---------------------------------------------------------------------------
# appimagetool is itself an AppImage with its own bundled libraries. Clear the
# AppDir environment first so its libraries are not shadowed by the ones we
# just bundled.
unset LD_LIBRARY_PATH QT_PLUGIN_PATH QML_IMPORT_PATH QML2_IMPORT_PATH
unset QT_QPA_PLATFORM LUMAPLAY_MPV_CONFIG_DIR LUMAPLAY_STATE_FILE

TOOLS="$WORK/tools"
APPIMAGETOOL="$TOOLS/appimagetool-x86_64.AppImage"
mkdir -p "$TOOLS"

if [ ! -x "$APPIMAGETOOL" ]; then
    log "Downloading appimagetool"
    curl -fL --retry 3 --retry-delay 2 \
        -o "$APPIMAGETOOL" \
        "https://github.com/AppImage/AppImageKit/releases/download/continuous/appimagetool-x86_64.AppImage"
    chmod +x "$APPIMAGETOOL"
fi

# ---------------------------------------------------------------------------
# Package
# ---------------------------------------------------------------------------
name="Lumaplay-${VERSION}-x86_64-${SUFFIX}.AppImage"
log "Packaging $name"

ARCH=x86_64 "$APPIMAGETOOL" \
    --no-appstream \
    "$APPDIR" "$OUT/$name"

chmod +x "$OUT/$name"
log "Built $OUT/$name"
ls -lh "$OUT/$name"
