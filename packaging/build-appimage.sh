#!/usr/bin/env bash
# Build Lumaplay AppImages locally with Podman or Docker.
#
#   packaging/build-appimage.sh fedora44
#   packaging/build-appimage.sh ubuntu24.04
#   packaging/build-appimage.sh all
#
# The finished files are written to dist/. The same containers and scripts are
# used by .github/workflows/build-appimages.yml, so a local run and a CI run
# differ only in the machine doing the work.
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
OUT="$ROOT/dist"

usage() {
    echo "usage: $0 {fedora44|ubuntu24.04|all}" >&2
    exit 2
}

flavor="${1:-}"
case "$flavor" in
    fedora44|ubuntu24.04) flavors=("$flavor") ;;
    all) flavors=(fedora44 ubuntu24.04) ;;
    *) usage ;;
esac

# Prefer Podman; fall back to Docker. Set CONTAINER_ENGINE to override.
ENGINE="${CONTAINER_ENGINE:-}"
if [ -z "$ENGINE" ]; then
    for candidate in podman docker; do
        if command -v "$candidate" >/dev/null 2>&1; then
            ENGINE="$candidate"
            break
        fi
    done
fi
[ -n "$ENGINE" ] || { echo "error: install podman or docker" >&2; exit 1; }

run_args=(--rm --security-opt label=disable -e HOME=/tmp)
if [ "$ENGINE" = "podman" ] && \
   [ "$(podman info --format '{{.Host.Security.Rootless}}' 2>/dev/null)" = "true" ]; then
    # Keep the output files owned by the invoking user.
    run_args+=(--userns=keep-id)
fi

mkdir -p "$OUT"

for flavor in "${flavors[@]}"; do
    image="localhost/lumaplay-build:$flavor"
    containerfile="$ROOT/containers/Containerfile.$flavor"

    if [ ! -f "$containerfile" ]; then
        echo "error: missing $containerfile" >&2
        exit 1
    fi

    # Rebuild every time; the container engine caches unchanged layers, so this
    # is cheap and keeps the image in sync with its Containerfile.
    echo "==> Building $image"
    "$ENGINE" build -t "$image" -f "$containerfile" "$ROOT"

    echo "==> Building the $flavor AppImage"
    "$ENGINE" run "${run_args[@]}" \
        -v "$ROOT:/work" \
        -w /work \
        -e SRC=/work \
        -e WORK="/work/.ci-build/$flavor" \
        -e OUT=/work/dist \
        -e PACKAGING=/work/packaging \
        -e SUFFIX="$flavor" \
        "$image" \
        bash /work/packaging/ci-build.sh
done

echo
echo "AppImages in $OUT:"
ls -lh "$OUT"/*.AppImage 2>/dev/null || true
