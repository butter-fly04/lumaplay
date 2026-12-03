# Lumaplay

Lumaplay is a compact media player for Linux, built with Qt 6/QML on top of
libmpv. It uses a frameless dark interface with a gold accent, a docked
playlist, and a configurable rendering pipeline.

The interface takes cues from PotPlayer's dense dark skin, but Lumaplay is a
native Qt Quick application and shares no code with it.

![Lumaplay playing a video with the playlist dock open](docs/screenshot.png)

## Features

- Video and audio playback through libmpv, including hardware decoding.
- Frameless window with auto-hiding title bar and control bar.
- Seek bar with hover preview, volume control and A-B repeat.
- Playlist dock with persistent tabs, folder loading and `.m3u`/`.m3u8`/`.pls`
  support.
- Audio track selection for multi-language files.
- Optional seek-bar thumbnail preview, disabled by default.
- Subtitle track selection, external subtitle loading, timing offset and
  persistent styling.
- Per-file resume positions.
- Native desktop file picker through the freedesktop.org portal.
- Bounded read-ahead cache and selectable rendering presets.
- Keyboard shortcuts with an in-app hotkey reference.

## Download

Prebuilt AppImages are attached to every tagged release:

| Build | Baseline |
| --- | --- |
| `Lumaplay-<version>-x86_64-fedora44.AppImage` | Fedora 44, distribution Qt |
| `Lumaplay-<version>-x86_64-ubuntu24.04.AppImage` | Ubuntu 24.04 with Qt 6.8 LTS, for older distributions |

Download an AppImage, make it executable, and run it:

```sh
chmod +x Lumaplay-*-x86_64-*.AppImage
./Lumaplay-*-x86_64-*.AppImage
```

The AppImage bundles Qt, libmpv and their library closure. It uses the host
glibc, OpenGL stack and GPU drivers, so no development packages are needed to
run it.

## Building from source

Lumaplay needs Qt 6.6 or newer, libmpv, CMake 3.21+, Ninja and pkg-config.

Fedora:

```sh
sudo dnf install cmake gcc-c++ ninja-build pkgconf-pkg-config \
    qt6-qtbase-devel qt6-qtdeclarative-devel mpv-devel
```

Ubuntu 24.04 and Debian:

```sh
sudo apt install build-essential cmake ninja-build pkg-config \
    qt6-base-dev qt6-declarative-dev libmpv-dev
```

Ubuntu 24.04 ships Qt 6.4, which is older than the minimum. Use a newer Qt
(for example the official Qt 6.8 binaries) and point `CMAKE_PREFIX_PATH` at it.

Then configure and build:

```sh
cmake -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build
./build/lumaplay
```

To install into a prefix:

```sh
cmake --install build --prefix /usr/local
```

## Building AppImages

The AppImage build runs in a container so it does not depend on the host's Qt
or libmpv versions. Podman and Docker are both supported.

```sh
packaging/build-appimage.sh all
```

This builds both variants and writes the finished files to `dist/`:

- `fedora44` uses the Fedora 44 packages, matching the primary development
  environment.
- `ubuntu24.04` uses Ubuntu 24.04 plus Qt 6.8 LTS installed with `aqtinstall`,
  which gives the AppImage a wider compatibility baseline.

A single variant can be built by naming it:

```sh
packaging/build-appimage.sh fedora44
packaging/build-appimage.sh ubuntu24.04
```

The same scripts run in GitHub Actions. Pushing a `v*` tag builds both
AppImages and attaches them to the GitHub release.

## Configuration

Preferences are stored in `~/.config/lumaplay/lumaplay.ini`. The player also
keeps per-file resume positions there. Set `LUMAPLAY_STATE_FILE` to use a
different file.

The bundled mpv configuration lives in `mpv/mpv.conf` and is installed with the
application. Set `LUMAPLAY_MPV_CONFIG_DIR` to point libmpv at another directory
while developing.

## Project layout

```
CMakeLists.txt              build configuration
src/main.cpp                application entry point
src/mpvobject.*             QML item wrapping the libmpv render API
src/portalfiledialog.*      freedesktop.org portal file chooser
src/playlisttools.*         folder listing and playlist parsing
qml/                        Qt Quick interface
resources/                  desktop entry, AppStream metadata and icons
mpv/mpv.conf                bundled libmpv configuration
packaging/                  AppDir assembly, Qt deployment and AppImage scripts
containers/                 Fedora 44 and Ubuntu 24.04 build environments
```

## License

Lumaplay is free software licensed under the GNU General Public License,
version 3 or later. See [LICENSE](LICENSE).
