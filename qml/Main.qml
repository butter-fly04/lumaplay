import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtCore
import Lumaplay
import "Util.js" as Util

ApplicationWindow {
    id: root

    width: 1100
    height: 680
    minimumWidth: 760
    minimumHeight: 420
    visible: true
    color: Theme.bg
    font.pixelSize: Theme.fontSize
    title: mpv.hasMedia && mpv.mediaTitle.length > 0 ? mpv.mediaTitle : "Lumaplay"
    flags: Qt.Window | Qt.FramelessWindowHint

    readonly property bool fullscreen: visibility === Window.FullScreen
    readonly property bool maximized: visibility === Window.Maximized
    property bool controlsVisible: true
    property bool panelVisible: false
    // Persistent panels reopen on the next start; session panels do not.
    property bool panelPersistent: false
    property bool pinned: false
    // Volume above 100 % is optional; the preference clamps it when disabled.
    property bool allowOveramp: true
    readonly property real volumeMaximum: allowOveramp ? 200 : 100
    // App-level playlist repeat (advance on EOF, wrap after the last entry).
    property bool repeatPlaylist: false
    // What the native portal dialog is being opened for:
    // play / add / folder / subtitle / tabFolder / tabPlaylist / capture.
    property string portalPurpose: "play"
    // Subtitles dropped together with media wait for the new file to load.
    property var pendingSubtitles: []

    // Preferences live in the same ini file as the resume positions and are
    // exposed to QML as APP_STATE_FILE.
    Settings {
        id: appSettings
        location: APP_STATE_URL
        category: "settings"

        property bool reducedMotion: false
        property bool seekPreview: false
        property bool previewCacheEnabled: false
        property string profile: "potlike"
        property bool allowOveramp: true
        property real volume: 100
        property bool muted: false
        property bool rememberPosition: true
        property bool loadFolderSiblings: true
        // Subtitle style preferences, applied on startup and remembered.
        property int subtitleFontSize: 50
        property int subtitlePosition: 100
        property bool subtitleBold: true
        property real subtitleSpacingX: 0
        property int subtitleSpacingY: 0
        property bool subtitleVisible: true
        property string captureDirectory: ""
        property bool localCacheEnabled: true
        property int localCacheMiB: 32
        property bool networkCacheEnabled: true
        property int networkCacheMiB: 32
        // Serialized playlist tabs, and whether the dock reopens on startup.
        property string playlistsJson: ""
        property bool playlistOpen: false
        property bool repeatPlaylist: false
    }
    // Global shortcuts are disabled while a menu/dialog is open or while the
    // playlist search field has focus, so typing does not trigger playback.
    readonly property bool typing: panel.searchHasFocus
    readonly property bool modalOpen: mainMenu.opened || subtitleMenu.opened
                                      || settingsDialog.visible
                                      || urlDialog.visible || aboutDialog.visible
                                      || hotkeysDialog.visible || jumpDialog.visible
                                      || playlistTabDialog.visible || controlPanel.visible

    function showControls() {
        controlsVisible = true
        if (fullscreen && !mpv.paused)
            hideTimer.restart()
        else
            hideTimer.stop()
    }

    function toggleFullscreen() {
        if (fullscreen) {
            visibility = Window.Windowed
            controlsVisible = true
            hideTimer.stop()
        } else {
            visibility = Window.FullScreen
            controlsVisible = true
            hideTimer.restart()
        }
    }

    function toggleMaximize() {
        if (fullscreen)
            return
        visibility = maximized ? Window.Windowed : Window.Maximized
    }

    function togglePin() {
        pinned = !pinned
        flags = Qt.Window | Qt.FramelessWindowHint
                | (pinned ? Qt.WindowStaysOnTopHint : 0)
        visible = true
    }

    // The two bottom-bar buttons select the mode while opening the dock, and
    // close it when the same mode is already active. Only the clicked button
    // is highlighted, never both.
    function togglePlaylist(persistent) {
        if (panelVisible && panelPersistent === persistent) {
            closePlaylist()
            return
        }
        panelVisible = true
        panelPersistent = persistent
        appSettings.playlistOpen = persistent
        showControls()
    }

    function closePlaylist() {
        panelVisible = false
        panelPersistent = false
        appSettings.playlistOpen = false
        showControls()
    }

    // F6 and the menu open a session-only playlist.
    function togglePlaylistDefault() {
        togglePlaylist(false)
    }

    // Folder/browser actions only ensure the dock is visible; they do not
    // change how it will be restored on the next start.
    function showPlaylist() {
        if (!panelVisible) {
            panelVisible = true
            panelPersistent = false
            appSettings.playlistOpen = false
        }
        showControls()
    }

    function seekRelative(seconds) {
        mpv.seekRelative(seconds)
        osd.show((seconds > 0 ? "+" : "") + seconds + " s")
    }

    function volumeStep(delta) {
        var v = Util.clamp(mpv.volume + delta, 0, root.volumeMaximum)
        mpv.volume = v
        osd.show("Volume " + Math.round(v) + "%")
    }

    function toggleMute() {
        osd.show(mpv.muted ? "Unmute" : "Mute")
        mpv.toggleMute()
    }

    // With no media loaded, Play brings back the last file (or restarts the
    // stopped one) at its saved position; otherwise it toggles playback.
    function play() {
        if (!mpv.hasMedia) {
            var target = String(mpv.currentFile).length > 0
                    ? mpv.currentFile : mpv.lastFile
            if (String(target).length > 0 && String(target) !== "undefined") {
                mpv.loadFile(target)
                return
            }
        }
        mpv.togglePause()
    }

    Component.onCompleted: {
        // Restore the preferences before the first frame is drawn.
        Theme.reducedMotion = appSettings.reducedMotion
        root.allowOveramp = appSettings.allowOveramp
        root.repeatPlaylist = appSettings.repeatPlaylist
        mpv.resumePlayback = appSettings.rememberPosition
        mpv.localCacheEnabled = appSettings.localCacheEnabled
        mpv.localCacheMiB = appSettings.localCacheMiB
        mpv.networkCacheEnabled = appSettings.networkCacheEnabled
        mpv.networkCacheMiB = appSettings.networkCacheMiB
        settingsDialog.currentProfile = appSettings.profile
        if (settingsDialog.currentProfile.length > 0)
            mpv.applyProfile(settingsDialog.currentProfile)
        // Apply remembered subtitle style after the profile so it wins.
        // mpv's own defaults (a smaller font and sub-bold=no) are overridden
        // with Lumaplay's defaults of 50 px and bold text.
        mpv.setOption("sub-font-size", String(appSettings.subtitleFontSize))
        mpv.setOption("sub-pos", String(appSettings.subtitlePosition))
        mpv.setOption("sub-bold", appSettings.subtitleBold ? "yes" : "no")
        mpv.setOption("sub-spacing", String(appSettings.subtitleSpacingX))
        mpv.setOption("sub-line-spacing", String(appSettings.subtitleSpacingY))
        mpv.setOption("sub-visibility", appSettings.subtitleVisible ? "yes" : "no")
        mpv.volume = Math.min(appSettings.volume, root.volumeMaximum)
        if (appSettings.muted)
            mpv.setOption("mute", "yes")

        // Restore the playlist tabs before the dock is shown, then seed the
        // default tab from the last played file's folder.
        panel.loadState(appSettings.playlistsJson)
        root.panelVisible = appSettings.playlistOpen
        root.panelPersistent = appSettings.playlistOpen
        if (String(mpv.lastFile).length > 0)
            panel.loadDirectory(mpv.lastFile)
    }

    onAllowOverampChanged: {
        appSettings.allowOveramp = allowOveramp
        if (!allowOveramp && mpv.volume > 100)
            mpv.volume = 100
    }

    onRepeatPlaylistChanged: appSettings.repeatPlaylist = repeatPlaylist

    onClosing: {
        // Flush the debounced volume, the playlist tabs and preferences.
        appSettings.volume = mpv.volume
        appSettings.muted = mpv.muted
        appSettings.playlistsJson = panel.serialize()
        appSettings.playlistOpen = panelPersistent
        appSettings.sync()
    }

    function openJumpDialog() {
        jumpDialog.open()
    }

    function openFiles(purpose) {
        portalPurpose = purpose
        PortalFileDialog.openFiles(root,
            purpose === "add" ? "Add files to playlist" : "Open media")
    }

    function openFolders() {
        portalPurpose = "folder"
        PortalFileDialog.openFolder(root, "Open folder in browser")
    }

    function chooseCaptureFolder() {
        portalPurpose = "capture"
        PortalFileDialog.openFolder(root, "Choose capture folder")
    }

    function handleSelectedFiles(urls) {
        if (!urls || urls.length === 0)
            return
        if (portalPurpose === "tabPlaylist") {
            playlistTabDialog.playlistPath = Util.urlToPath(urls[0])
            return
        }
        if (portalPurpose === "subtitle") {
            root.loadSubtitleUrls(urls)
            return
        }
        if (portalPurpose === "add") {
            panel.addUrls(urls)
        } else {
            panel.addAndPlay(urls[0])
            for (var i = 1; i < urls.length; ++i)
                panel.addFile(urls[i])
        }
    }

    // ---- hotkey actions ---------------------------------------------------

    function parseTime(text) {
        var s = String(text).trim()
        if (s.length === 0)
            return -1
        var parts = s.split(":")
        if (parts.length > 3)
            return -1
        var total = 0
        for (var i = 0; i < parts.length; ++i) {
            var p = parts[i].trim()
            if (p.length === 0 || isNaN(Number(p)))
                return -1
            total = total * 60 + Number(p)
        }
        return total
    }

    function seekToStart() {
        if (!mpv.hasMedia)
            return
        mpv.seek(0)
        osd.show("Start")
    }

    function seekNearEnd() {
        if (!mpv.hasMedia || mpv.duration <= 0)
            return
        mpv.seek(Math.max(0, mpv.duration - 30))
        osd.show("-30 s from end")
    }

    function seekMiddle() {
        if (!mpv.hasMedia || mpv.duration <= 0)
            return
        mpv.seek(mpv.duration / 2)
        osd.show("Middle")
    }

    function seekKeyframe(direction) {
        if (!mpv.hasMedia)
            return
        mpv.command(["seek", direction < 0 ? "-1" : "1", "relative+keyframes"])
        osd.show(direction < 0 ? "Previous keyframe" : "Next keyframe")
    }

    function stepFrame(direction) {
        if (!mpv.hasMedia)
            return
        mpv.command([direction < 0 ? "frame-back-step" : "frame-step"])
        osd.show(direction < 0 ? "Previous frame" : "Next frame")
    }

    function speedStep(delta) {
        var s = Util.clamp(mpv.speed + delta, 0.1, 4.0)
        mpv.speed = s
        osd.show("Speed " + s.toFixed(2) + "x")
    }

    function resetSpeed() {
        mpv.speed = 1.0
        osd.show("Speed 1.00x")
    }

    function selectAudioTrack(id, label) {
        mpv.selectAudioTrack(id)
        osd.show("Audio: " + label)
    }

    function disableAudio() {
        mpv.selectAudioTrack(-1)
        osd.show("Audio off")
    }

    function cycleAudioTrack() {
        if (!mpv.hasMedia)
            return
        mpv.command(["cycle", "audio"])
        osd.show("Audio track")
    }

    function cycleVideoTrack() {
        if (!mpv.hasMedia)
            return
        mpv.command(["cycle", "video"])
        osd.show("Video track")
    }

    function audioDelayStep(delta) {
        var current = Number(mpv.getPropertyString("audio-delay"))
        if (isNaN(current))
            current = 0
        var v = current + delta
        mpv.setOption("audio-delay", v.toFixed(2))
        osd.show("Audio delay " + (v >= 0 ? "+" : "") + v.toFixed(2) + " s")
    }

    function resetAudioDelay() {
        mpv.setOption("audio-delay", "0")
        osd.show("Audio delay 0.00 s")
    }

    // ---- subtitles --------------------------------------------------------
    // Everything here maps to a libmpv property or command; there is no
    // separate subtitle engine in Lumaplay.
    function subtitleVisible() {
        return mpv.getPropertyString("sub-visibility") !== "no"
    }

    function setSubtitlesVisible(visible) {
        mpv.setOption("sub-visibility", visible ? "yes" : "no")
        appSettings.subtitleVisible = visible
        osd.show(visible ? "Subtitles shown" : "Subtitles hidden")
    }

    function toggleSubtitles() {
        if (!mpv.hasMedia)
            return
        root.setSubtitlesVisible(!root.subtitleVisible())
    }

    function subtitleDelayStep(delta) {
        var current = Number(mpv.getPropertyString("sub-delay"))
        if (isNaN(current))
            current = 0
        var v = current + delta
        mpv.setOption("sub-delay", v.toFixed(2))
        osd.show("Subtitle delay " + (v >= 0 ? "+" : "") + v.toFixed(2) + " s")
    }

    function resetSubtitleDelay() {
        mpv.setOption("sub-delay", "0")
        osd.show("Subtitle delay 0.00 s")
    }

    function subtitleNumberProperty(name, fallback) {
        var value = Number(mpv.getPropertyString(name))
        return isNaN(value) ? fallback : value
    }

    function subtitleFontStep(delta) {
        // sub-font-size is the rendered font size in scaled pixels for
        // plain-text subtitles; ASS files keep their own script styles.
        var v = Util.clamp(Math.round(subtitleNumberProperty("sub-font-size", 50) + delta), 10, 120)
        mpv.setOption("sub-font-size", String(v))
        appSettings.subtitleFontSize = v
        osd.show("Subtitle font size " + v)
    }

    function subtitlePosStep(delta) {
        // mpv's sub-pos is 0 (top) to 100 (bottom); smaller values move up.
        var v = Util.clamp(subtitleNumberProperty("sub-pos", 100) + delta, 0, 100)
        mpv.setOption("sub-pos", String(v))
        appSettings.subtitlePosition = v
        osd.show("Subtitle position " + v + "%")
    }

    function resetSubtitlePos() {
        mpv.setOption("sub-pos", "100")
        appSettings.subtitlePosition = 100
        osd.show("Subtitle position 100%")
    }

    function setSubtitleBold(bold) {
        mpv.setOption("sub-bold", bold ? "yes" : "no")
        appSettings.subtitleBold = bold
        osd.show(bold ? "Subtitle bold on" : "Subtitle bold off")
    }

    function toggleSubtitleBold() {
        root.setSubtitleBold(mpv.getPropertyString("sub-bold") !== "yes")
    }

    function subtitleSpacingStep(axis, delta) {
        // sub-spacing is the gap between characters, sub-line-spacing the gap
        // between lines. sub-margin-x/y only move the whole text block, which
        // looks like nothing for centred text and duplicates sub-pos.
        var name = axis === "x" ? "sub-spacing" : "sub-line-spacing"
        var v = subtitleNumberProperty(name, 0) + delta
        if (axis === "x") {
            v = Math.round(Util.clamp(v, -10, 10) * 10) / 10
            appSettings.subtitleSpacingX = v
        } else {
            v = Math.round(Util.clamp(v, -50, 50))
            appSettings.subtitleSpacingY = v
        }
        mpv.setOption(name, String(v))
        osd.show((axis === "x" ? "Horizontal" : "Vertical")
                 + " subtitle spacing " + v)
    }

    function selectSubtitleTrack(id, label) {
        if (id < 0) {
            root.disableSubtitles()
            return
        }
        mpv.selectSubtitleTrack(id)
        osd.show("Subtitle: " + label)
    }

    function disableSubtitles() {
        mpv.selectSubtitleTrack(-1)
        osd.show("Subtitles off")
    }

    function cycleSubtitleTrack() {
        if (!mpv.hasMedia)
            return
        mpv.cycleSubtitleTrack()
        osd.show("Subtitle track")
    }

    function reloadSubtitles() {
        if (!mpv.hasMedia)
            return
        mpv.reloadSubtitles()
        osd.show("Subtitles reloaded")
    }

    function openSubtitleFile() {
        if (!mpv.hasMedia) {
            osd.show("Open a video before adding subtitles")
            return
        }
        portalPurpose = "subtitle"
        PortalFileDialog.openSubtitles(root, "Load subtitle")
    }

    function loadSubtitleUrls(urls) {
        if (!urls || urls.length === 0)
            return
        if (!mpv.hasMedia) {
            osd.show("Open a video before adding subtitles")
            return
        }
        for (var i = 0; i < urls.length; ++i)
            mpv.addSubtitleFile(urls[i])
        if (urls.length === 1)
            osd.show("Subtitle loaded: " + Util.fileTitle(urls[0]))
        else
            osd.show(urls.length + " subtitles loaded")
    }

    // ---- A-B repeat -------------------------------------------------------
    function abRead(which) {
        var value = parseFloat(mpv.getPropertyString("ab-loop-" + which))
        return isNaN(value) ? -1 : value
    }

    function abSet(which) {
        if (!mpv.hasMedia)
            return
        mpv.setOption("ab-loop-" + which, String(mpv.position))
        var a = abRead("a")
        var b = abRead("b")
        if (a >= 0 && b >= 0) {
            mpv.setOption("ab-loop-count", "inf")
            osd.show("A-B " + Util.fmtLong(a) + " – " + Util.fmtLong(b))
        } else {
            osd.show("A-B " + which.toUpperCase() + " " + Util.fmtLong(mpv.position))
        }
    }

    function abReset(which) {
        mpv.setOption("ab-loop-" + which, "no")
        osd.show("A-B " + which.toUpperCase() + " reset")
    }

    function abMove(which, delta) {
        var current = abRead(which)
        if (current < 0) {
            osd.show("A-B " + which.toUpperCase() + " not set")
            return
        }
        var value = Math.max(0, current + delta)
        mpv.setOption("ab-loop-" + which, String(value))
        osd.show("A-B " + which.toUpperCase() + " " + Util.fmtLong(value))
    }

    function abMoveBoth(delta) {
        var a = abRead("a")
        var b = abRead("b")
        if (a < 0 || b < 0) {
            osd.show("Set A and B first")
            return
        }
        a = Math.max(0, a + delta)
        b = Math.max(0, b + delta)
        mpv.setOption("ab-loop-a", String(a))
        mpv.setOption("ab-loop-b", String(b))
        osd.show("A-B " + Util.fmtLong(a) + " – " + Util.fmtLong(b))
    }

    function abToggle() {
        if (!mpv.hasMedia)
            return
        if (abRead("a") < 0 || abRead("b") < 0) {
            osd.show("Set A and B first")
            return
        }
        if (mpv.getPropertyString("ab-loop-count") === "0") {
            mpv.setOption("ab-loop-count", "inf")
            osd.show("A-B repeat on")
        } else {
            mpv.setOption("ab-loop-count", "0")
            osd.show("A-B repeat off")
        }
    }

    function abRepeatSection() {
        var a = abRead("a")
        var b = abRead("b")
        if (a < 0 || b < 0) {
            osd.show("Set A and B first")
            return
        }
        mpv.setOption("ab-loop-count", "inf")
        mpv.seek(a)
        osd.show("Repeating A-B section")
    }

    function colorStep(name, delta) {
        var current = Number(mpv.getPropertyString(name))
        if (isNaN(current))
            current = 0
        var v = Util.clamp(Math.round(current + delta), -100, 100)
        mpv.setOption(name, String(v))
        osd.show(name.charAt(0).toUpperCase() + name.slice(1) + " " + v)
    }

    function resetColor() {
        mpv.setOption("brightness", "0")
        mpv.setOption("contrast", "0")
        mpv.setOption("saturation", "0")
        mpv.setOption("hue", "0")
        osd.show("Colour controls reset")
    }

    function toggleFilter(name, label) {
        mpv.command(["vf", "toggle", name])
        osd.show(label + " toggled")
    }

    function cycleDeinterlace() {
        var current = mpv.getPropertyString("deinterlace")
        var next = current === "no" ? "auto" : current === "auto" ? "yes" : "no"
        mpv.setOption("deinterlace", next)
        osd.show("Deinterlace: " + next)
    }

    function cycleAspect() {
        var current = mpv.getPropertyString("video-aspect-override")
        var next = current === "16:9" ? "4:3" : current === "4:3" ? "no" : "16:9"
        mpv.setOption("video-aspect-override", next)
        osd.show("Aspect: " + (next === "no" ? "auto" : next))
    }

    function cycleRotation() {
        var current = Number(mpv.getPropertyString("video-rotate"))
        if (isNaN(current))
            current = 0
        var next = (Math.round(current / 90) * 90 + 90) % 360
        mpv.setOption("video-rotate", String(next))
        osd.show("Rotation: " + next + "°")
    }

    function reopenLast() {
        var target = String(mpv.currentFile).length > 0
                ? mpv.currentFile : mpv.lastFile
        if (String(target).length > 0 && String(target) !== "undefined") {
            mpv.loadFile(target)
            osd.show("Reopening")
        }
    }

    function showMediaInfo(compact) {
        if (!mpv.hasMedia) {
            osd.show("No media loaded")
            return
        }
        if (compact) {
            osd.show(mpv.mediaTitle + "\n" + Util.fmtLong(mpv.position)
                     + " / " + Util.fmtLong(mpv.duration), 3000)
            return
        }
        var lines = []
        var title = mpv.getPropertyString("media-title")
        if (title.length > 0)
            lines.push(title.length > 72 ? title.substring(0, 72) + "…" : title)
        var vcodec = mpv.getPropertyString("video-codec")
        if (vcodec.length > 0) {
            var video = "Video: " + vcodec
            var w = mpv.getPropertyString("video-params/w")
            var h = mpv.getPropertyString("video-params/h")
            if (w.length > 0 && h.length > 0)
                video += "  " + w + "x" + h
            var fps = Number(mpv.getPropertyString("container-fps"))
            if (fps > 0)
                video += "  " + fps.toFixed(2) + " fps"
            lines.push(video)
        }
        var acodec = mpv.getPropertyString("audio-codec-name")
        if (acodec.length > 0) {
            var audio = "Audio: " + acodec
            var ch = mpv.getPropertyString("audio-params/channel-count")
            if (ch.length > 0)
                audio += "  " + ch + " ch"
            var sr = Number(mpv.getPropertyString("audio-params/samplerate"))
            if (sr > 0)
                audio += "  " + (sr / 1000).toFixed(1) + " kHz"
            lines.push(audio)
        }
        osd.show(lines.join("\n"), 4000)
    }

    Connections {
        target: PortalFileDialog
        function onFilesSelected(urls) { root.handleSelectedFiles(urls) }
        function onFolderSelected(url) {
            if (root.portalPurpose === "capture") {
                settingsDialog.captureDirectory = Util.urlToPath(url)
                return
            }
            if (root.portalPurpose === "tabFolder") {
                playlistTabDialog.folderPath = Util.urlToPath(url)
                return
            }
            panel.openFolder(url)
            root.showPlaylist()
        }
        function onFailed(message) {
            osd.show("Native dialog unavailable: " + message)
            if (root.portalPurpose === "capture")
                return
            if (root.portalPurpose === "tabFolder") {
                folderDialog.open()
                return
            }
            if (root.portalPurpose === "tabPlaylist") {
                playlistDialog.open()
                return
            }
            if (root.portalPurpose === "folder")
                folderDialog.open()
            else if (root.portalPurpose === "subtitle")
                subtitleDialog.open()
            else
                openDialog.open()
        }
    }

    Timer {
        id: hideTimer
        interval: Theme.hideDelay
        repeat: false
        onTriggered: {
            if (root.fullscreen && !mpv.paused && !controlBar.hovered
                    && !mainMenu.opened && !panelVisible)
                root.controlsVisible = false
        }
    }

    // Debounce volume writes: dragging the slider emits a stream of changes.
    Timer {
        id: volumeSaveTimer
        interval: 800
        repeat: false
        onTriggered: appSettings.volume = mpv.volume
    }

    Connections {
        target: Theme
        function onReducedMotionChanged() {
            appSettings.reducedMotion = Theme.reducedMotion
        }
    }

    // ---- video surface ----------------------------------------------------
    // Reference skin uses #101010 behind the video, not the window colour.
    // Windowed mode keeps the control bar as a permanent strip, so the video
    // stops above it instead of running underneath. Fullscreen keeps the bar
    // as an auto-hiding overlay, so the video fills the whole screen.
    Rectangle {
        anchors {
            top: root.fullscreen ? parent.top : titleBar.bottom
            left: parent.left
            right: panelVisible ? panel.left : parent.right
            bottom: root.fullscreen || !controlBar.shown
                    ? parent.bottom : controlBar.top
        }
        color: Theme.videoBackground
    }

    MpvObject {
        id: mpv
        anchors {
            top: root.fullscreen ? parent.top : titleBar.bottom
            left: parent.left
            right: panelVisible ? panel.left : parent.right
            bottom: root.fullscreen || !controlBar.shown
                    ? parent.bottom : controlBar.top
        }
    }

    // Declared after the MpvObject so `target: mpv` resolves immediately.
    Connections {
        target: mpv
        function onFileLoaded(url) {
            panel.loadDirectory(url)
            mpv.setOption("sub-visibility", appSettings.subtitleVisible ? "yes" : "no")
            if (root.pendingSubtitles.length > 0) {
                var subtitles = root.pendingSubtitles
                root.pendingSubtitles = []
                root.loadSubtitleUrls(subtitles)
            }
        }
        function onFileEnded(reason) {
            panel.handleEndFile(reason)
        }
        function onPausedChanged() {
            root.showControls()
            if (mpv.paused) {
                root.controlsVisible = true
                hideTimer.stop()
            }
        }
        function onErrorOccurred(message) {
            // Keep playback errors on screen long enough to read.
            osd.show("Error: " + message, 10000)
        }
        function onSpeedChanged() {
            if (mpv.hasMedia)
                osd.show("Speed " + mpv.speed.toFixed(2) + "×")
        }
        function onVolumeChanged() {
            volumeSaveTimer.restart()
        }
        function onMutedChanged() {
            appSettings.muted = mpv.muted
        }
    }

    MouseArea {
        id: videoMouse
        anchors.fill: mpv
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: root.controlsVisible ? Qt.ArrowCursor : Qt.BlankCursor

        onPositionChanged: root.showControls()
        onPressed: if (root.activeFocusItem) root.contentItem.forceActiveFocus()
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton)
                mainMenu.popup()
            else
                root.play()
        }
        onDoubleClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton)
                root.toggleFullscreen()
        }
        onWheel: (wheel) => {
            root.volumeStep(wheel.angleDelta.y > 0 ? 5 : -5)
            wheel.accepted = true
        }
    }

    DropArea {
        anchors.fill: parent
        onDropped: (drop) => {
            if (!drop.hasUrls)
                return

            // Subtitles are added to the current playback; everything else is
            // queued in the playlist as before. Process media first so a
            // dropped video and subtitle pair attaches to the new file.
            var media = []
            var subtitles = []
            for (var i = 0; i < drop.urls.length; ++i) {
                if (Util.isSubtitleUrl(drop.urls[i]))
                    subtitles.push(drop.urls[i])
                else
                    media.push(drop.urls[i])
            }

            for (var m = 0; m < media.length; ++m) {
                if (m === 0)
                    panel.addAndPlay(media[m])
                else
                    panel.addFile(media[m])
            }
            if (subtitles.length > 0) {
                if (media.length > 0)
                    root.pendingSubtitles = subtitles
                else
                    root.loadSubtitleUrls(subtitles)
            }

            root.showControls()
            drop.acceptProposedAction()
        }
    }

    // ---- custom chrome ----------------------------------------------------
    TitleBar {
        id: titleBar
        visible: !root.fullscreen
        anchors { left: parent.left; right: parent.right; top: parent.top }
        windowRoot: root
        mediaTitle: mpv.hasMedia ? mpv.mediaTitle : ""
        pinned: root.pinned
        maximized: root.maximized
        fullscreen: root.fullscreen

        // Left-aligned with the window, directly below the app-name button.
        onMenuRequested: mainMenu.popup(0, titleBar.height)
        onFullscreenRequested: root.toggleFullscreen()
        onPinRequested: root.togglePin()
        onMinimizeRequested: root.showMinimized()
        onMaximizeRequested: root.toggleMaximize()
        onCloseRequested: root.close()
    }

    PlaylistPanel {
        id: panel
        visible: root.panelVisible
        player: mpv
        repeatPlaylist: root.repeatPlaylist
        loadFolderSiblings: appSettings.loadFolderSiblings
        anchors {
            top: root.fullscreen ? parent.top : titleBar.bottom
            right: parent.right
            bottom: parent.bottom
        }
        onCloseRequested: root.closePlaylist()
        onAddRequested: root.openFiles("add")
        onNewTabRequested: playlistTabDialog.openNew()
        onStateChanged: (json) => appSettings.playlistsJson = json
    }

    ControlPanel {
        id: controlPanel
        player: mpv
        app: root
        playlistPanel: panel
        repeat: root.repeatPlaylist
        onRepeatChanged: root.repeatPlaylist = repeat
        volumeMaximum: root.volumeMaximum
        captureDirectory: appSettings.captureDirectory
    }

    ControlBar {
        id: controlBar
        anchors {
            left: parent.left
            right: root.panelVisible ? panel.left : parent.right
            bottom: parent.bottom
        }
        player: mpv
        shown: root.controlsVisible
        fullscreen: root.fullscreen
        panelVisible: root.panelVisible
        panelPersistent: root.panelPersistent
        controlPanelVisible: controlPanel.visible
        volumeMaximum: root.volumeMaximum
        showSeekPreview: appSettings.seekPreview
        previewCacheEnabled: appSettings.previewCacheEnabled

        onPlayRequested: root.play()
        onOpenRequested: root.openFiles("play")
        onPlaylistRequested: root.togglePlaylist(true)
        onPlaylistSessionRequested: root.togglePlaylist(false)
        onControlPanelRequested: controlPanel.open()
        onPreviousRequested: panel.playPrevious()
        onNextRequested: panel.playNext()
    }

    Osd {
        id: osd
        topInset: root.fullscreen ? 0 : Theme.titleBarHeight
    }

    ResizeHandles {
        windowRoot: root
        active: !root.fullscreen && !root.maximized
    }

    // ---- menus and dialogs ------------------------------------------------
    SubtitleMenu {
        id: subtitleMenu
        parent: Overlay.overlay
        player: mpv
        app: root
        onLoadRequested: root.openSubtitleFile()
    }

    MainMenu {
        id: mainMenu
        parent: Overlay.overlay
        player: mpv
        app: root

        onPlayPauseRequested: root.play()
        onOpenRequested: root.openFiles("play")
        onUrlRequested: urlDialog.open()
        onFolderRequested: root.openFolders()
        onPlaylistRequested: root.togglePlaylistDefault()
        onSettingsRequested: settingsDialog.open()
        onHotkeysRequested: hotkeysDialog.open()
        onAboutRequested: aboutDialog.open()
        onExitRequested: root.close()
        onFullscreenRequested: root.toggleFullscreen()
    }

    SettingsDialog {
        id: settingsDialog
        parent: Overlay.overlay
        player: mpv
        allowOveramp: root.allowOveramp
        seekPreview: appSettings.seekPreview
        previewCacheEnabled: appSettings.previewCacheEnabled
        rememberPosition: appSettings.rememberPosition
        loadFolderSiblings: appSettings.loadFolderSiblings
        captureDirectory: appSettings.captureDirectory
        localCacheEnabled: appSettings.localCacheEnabled
        localCacheMiB: appSettings.localCacheMiB
        networkCacheEnabled: appSettings.networkCacheEnabled
        networkCacheMiB: appSettings.networkCacheMiB
        onOverampChanged: (enabled) => root.allowOveramp = enabled
        onSeekPreviewChanged: appSettings.seekPreview = seekPreview
        onPreviewCacheEnabledChanged: appSettings.previewCacheEnabled = previewCacheEnabled
        onRememberPositionChanged: {
            appSettings.rememberPosition = rememberPosition
            mpv.resumePlayback = rememberPosition
        }
        onLoadFolderSiblingsChanged: appSettings.loadFolderSiblings = loadFolderSiblings
        onCaptureDirectoryChanged: appSettings.captureDirectory = captureDirectory
        onLocalCacheEnabledChanged: {
            appSettings.localCacheEnabled = localCacheEnabled
            mpv.localCacheEnabled = localCacheEnabled
        }
        onLocalCacheMiBChanged: {
            appSettings.localCacheMiB = localCacheMiB
            mpv.localCacheMiB = localCacheMiB
        }
        onNetworkCacheEnabledChanged: {
            appSettings.networkCacheEnabled = networkCacheEnabled
            mpv.networkCacheEnabled = networkCacheEnabled
        }
        onNetworkCacheMiBChanged: {
            appSettings.networkCacheMiB = networkCacheMiB
            mpv.networkCacheMiB = networkCacheMiB
        }
        onBrowseCaptureRequested: root.chooseCaptureFolder()
        onProfileChanged: (name) => appSettings.profile = name
    }

    HotkeysDialog {
        id: hotkeysDialog
        parent: Overlay.overlay
    }

    // Fallback only: used when the desktop portal is unavailable.
    FileDialog {
        id: subtitleDialog
        title: "Load subtitle"
        fileMode: FileDialog.OpenFiles
        nameFilters: [
            "Subtitle files (*.srt *.ass *.ssa *.sub *.idx *.vtt *.sup "
            + "*.smi *.sami *.mpl *.txt)",
            "All files (*)"
        ]
        onAccepted: root.loadSubtitleUrls(selectedFiles)
    }

    FileDialog {
        id: openDialog
        title: "Open media"
        fileMode: FileDialog.OpenFiles
        nameFilters: [
            "Media files (*.mp4 *.mkv *.webm *.avi *.mov *.m4v *.wmv *.flv "
            + "*.ts *.m2ts *.mpg *.mpeg *.mp3 *.flac *.wav *.m4a *.ogg *.opus)",
            "All files (*)"
        ]
        onAccepted: root.handleSelectedFiles(selectedFiles)
    }

    FolderDialog {
        id: folderDialog
        title: "Open folder in browser"
        onAccepted: {
            if (root.portalPurpose === "tabFolder") {
                playlistTabDialog.folderPath = Util.urlToPath(selectedFolder)
                return
            }
            panel.openFolder(selectedFolder)
            root.showPlaylist()
        }
    }

    // Fallback playlist picker for the New Playlist Tab dialog.
    FileDialog {
        id: playlistDialog
        title: "Open playlist"
        fileMode: FileDialog.OpenFile
        nameFilters: [
            "Playlist files (*.m3u *.m3u8 *.pls)",
            "All files (*)"
        ]
        onAccepted: playlistTabDialog.playlistPath = Util.urlToPath(selectedFile)
    }

    PlaylistTabDialog {
        id: playlistTabDialog
        parent: Overlay.overlay
        onBrowseRequested: (kind) => {
            if (kind === "folder") {
                root.portalPurpose = "tabFolder"
                PortalFileDialog.openFolder(root, "Choose folder for playlist tab")
            } else {
                root.portalPurpose = "tabPlaylist"
                PortalFileDialog.openPlaylistFile(root, "Choose playlist file")
            }
        }
        onCreateRequested: (name, kind, path) => panel.createTab(name, kind, path)
    }

    Dialog {
        id: urlDialog
        title: "Open URL"
        modal: true
        width: 500
        parent: Overlay.overlay
        x: parent ? (parent.width - width) / 2 : 0
        y: parent ? (parent.height - height) / 2 : 0

        palette.window: Theme.dialog
        palette.windowText: Theme.text
        palette.text: Theme.text
        palette.buttonText: Theme.text
        palette.button: Theme.controlBar
        palette.base: Theme.controlBar
        palette.highlight: Theme.accent
        palette.highlightedText: Theme.bg

        header: Rectangle {
            implicitHeight: 40
            color: Theme.dialog

            Text {
                anchors {
                    left: parent.left
                    leftMargin: 14
                    verticalCenter: parent.verticalCenter
                }
                text: urlDialog.title
                color: Theme.text
                font.pixelSize: Theme.fontSize + 1
                font.weight: Font.DemiBold
            }

            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 1
                color: Theme.menuBorder
            }
        }

        function looksLikeUrlOrPath(text) {
            if (text.length === 0)
                return false
            if (/^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//.test(text))
                return true
            if (/^(magnet|ed2k|rtmp|rtsp|smb|ftp|file|http|https|udp|rtp):/i.test(text))
                return true
            if (text.charAt(0) === "/" || text.indexOf("~/") === 0
                    || text.indexOf("./") === 0 || text.indexOf("../") === 0)
                return true
            if (/^[A-Za-z]:[\\/]/.test(text))
                return true
            return false
        }

        function clipboardUrlOrPath() {
            clipProbe.text = ""
            clipProbe.paste()
            var text = clipProbe.text.split(/\r?\n/)[0].trim()
            clipProbe.text = ""
            return looksLikeUrlOrPath(text) ? text : ""
        }

        onOpened: {
            // Refresh on every open: replace any previous text with the
            // current clipboard entry, even if the clipboard changed since
            // the last time the dialog was shown.
            urlField.text = clipboardUrlOrPath()
            urlField.forceActiveFocus()
        }
        onClosed: urlField.text = ""
        onAccepted: {
            if (urlField.text.length > 0) {
                panel.addAndPlay(urlField.text)
                urlField.text = ""
            }
        }

        background: Rectangle {
            color: Theme.dialog
            border.color: Theme.menuBorder
            radius: 0
        }

        contentItem: Column {
            spacing: 10
            anchors.margins: 16

            Text {
                text: "Enter a URL or local path"
                color: Theme.textDim
                font.pixelSize: Theme.smallFontSize
            }

            TextField {
                id: urlField
                width: parent.width
                placeholderText: "https://…"
                color: Theme.text
                font.pixelSize: Theme.fontSize
                palette.window: Theme.controlBar
                palette.text: Theme.text
                palette.highlight: Theme.accent
                background: Rectangle {
                    color: Theme.controlBar
                    border.color: Theme.menuBorder
                    radius: 3
                }
            }
        }

        // Hidden helper used to read the clipboard; TextEdit.paste() works
        // without focus, unlike requesting the clipboard from the window.
        TextEdit {
            id: clipProbe
            visible: false
            width: 0
            height: 0
        }

        footer: Rectangle {
            implicitHeight: 46
            color: Theme.dialog

            Rectangle {
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 1
                color: Theme.menuBorder
            }

            Row {
                anchors {
                    right: parent.right
                    rightMargin: 12
                    verticalCenter: parent.verticalCenter
                }
                spacing: 8

                Button {
                    id: urlCancelButton
                    width: 88
                    height: 30
                    text: "Cancel"
                    onClicked: urlDialog.reject()

                    background: Rectangle {
                        radius: 3
                        color: urlCancelButton.pressed ? Theme.pressed
                             : urlCancelButton.hovered ? Theme.hover
                             : Theme.controlBar
                        border.color: Theme.menuBorder
                    }

                    contentItem: Text {
                        text: urlCancelButton.text
                        color: Theme.text
                        font.pixelSize: Theme.fontSize
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                Button {
                    id: urlOpenButton
                    width: 88
                    height: 30
                    text: "Open"
                    onClicked: urlDialog.accept()

                    background: Rectangle {
                        radius: 3
                        color: urlOpenButton.pressed ? Theme.pressed
                             : urlOpenButton.hovered ? Theme.hover
                             : Theme.controlBar
                        border.color: Theme.menuBorder
                    }

                    contentItem: Text {
                        text: urlOpenButton.text
                        color: Theme.text
                        font.pixelSize: Theme.fontSize
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }
    }

    Dialog {
        id: jumpDialog
        title: "Jump to time"
        modal: true
        width: 400
        parent: Overlay.overlay
        x: parent ? (parent.width - width) / 2 : 0
        y: parent ? (parent.height - height) / 2 : 0

        palette.window: Theme.dialog
        palette.windowText: Theme.text
        palette.text: Theme.text
        palette.buttonText: Theme.text
        palette.button: Theme.controlBar
        palette.base: Theme.controlBar
        palette.highlight: Theme.accent
        palette.highlightedText: Theme.bg

        header: Rectangle {
            implicitHeight: 40
            color: Theme.dialog

            Text {
                anchors {
                    left: parent.left
                    leftMargin: 14
                    verticalCenter: parent.verticalCenter
                }
                text: jumpDialog.title
                color: Theme.text
                font.pixelSize: Theme.fontSize + 1
                font.weight: Font.DemiBold
            }

            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 1
                color: Theme.menuBorder
            }
        }

        onOpened: {
            jumpField.text = ""
            jumpField.forceActiveFocus()
        }
        onAccepted: {
            var seconds = root.parseTime(jumpField.text)
            if (seconds >= 0 && mpv.hasMedia) {
                mpv.seek(seconds)
                osd.show("Jump to " + Util.fmtLong(seconds))
            } else {
                osd.show("Invalid time")
            }
        }

        background: Rectangle {
            color: Theme.dialog
            border.color: Theme.menuBorder
            radius: 0
        }

        contentItem: Column {
            spacing: 10
            anchors.margins: 16

            Text {
                text: "Enter a time (hh:mm:ss, mm:ss or seconds)"
                color: Theme.textDim
                font.pixelSize: Theme.smallFontSize
            }

            TextField {
                id: jumpField
                width: parent.width
                placeholderText: "00:00:00"
                color: Theme.text
                font.pixelSize: Theme.fontSize
                palette.window: Theme.controlBar
                palette.text: Theme.text
                palette.highlight: Theme.accent
                background: Rectangle {
                    color: Theme.controlBar
                    border.color: Theme.menuBorder
                    radius: 3
                }
                onAccepted: jumpDialog.accept()
            }
        }

        footer: Rectangle {
            implicitHeight: 46
            color: Theme.dialog

            Rectangle {
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 1
                color: Theme.menuBorder
            }

            Row {
                anchors {
                    right: parent.right
                    rightMargin: 12
                    verticalCenter: parent.verticalCenter
                }
                spacing: 8

                Button {
                    id: jumpCancelButton
                    width: 88
                    height: 30
                    text: "Cancel"
                    onClicked: jumpDialog.reject()

                    background: Rectangle {
                        radius: 3
                        color: jumpCancelButton.pressed ? Theme.pressed
                             : jumpCancelButton.hovered ? Theme.hover
                             : Theme.controlBar
                        border.color: Theme.menuBorder
                    }

                    contentItem: Text {
                        text: jumpCancelButton.text
                        color: Theme.text
                        font.pixelSize: Theme.fontSize
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                Button {
                    id: jumpOkButton
                    width: 88
                    height: 30
                    text: "OK"
                    onClicked: jumpDialog.accept()

                    background: Rectangle {
                        radius: 3
                        color: jumpOkButton.pressed ? Theme.pressed
                             : jumpOkButton.hovered ? Theme.hover
                             : Theme.controlBar
                        border.color: Theme.menuBorder
                    }

                    contentItem: Text {
                        text: jumpOkButton.text
                        color: Theme.text
                        font.pixelSize: Theme.fontSize
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }
    }

    Dialog {
        id: aboutDialog
        title: "About Lumaplay"
        modal: true
        width: 440
        parent: Overlay.overlay
        x: parent ? (parent.width - width) / 2 : 0
        y: parent ? (parent.height - height) / 2 : 0

        palette.window: Theme.dialog
        palette.windowText: Theme.text
        palette.text: Theme.text
        palette.buttonText: Theme.text
        palette.button: Theme.controlBar
        palette.base: Theme.controlBar
        palette.highlight: Theme.accent
        palette.highlightedText: Theme.bg

        header: Rectangle {
            implicitHeight: 40
            color: Theme.dialog

            Text {
                anchors {
                    left: parent.left
                    leftMargin: 14
                    verticalCenter: parent.verticalCenter
                }
                text: aboutDialog.title
                color: Theme.text
                font.pixelSize: Theme.fontSize + 1
                font.weight: Font.DemiBold
            }

            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 1
                color: Theme.menuBorder
            }
        }

        background: Rectangle {
            color: Theme.dialog
            border.color: Theme.menuBorder
            radius: 0
        }

        contentItem: Column {
            spacing: 10
            anchors.margins: 16

            Text {
                text: "Lumaplay 0.4.2"
                color: Theme.text
                font.pixelSize: Theme.largeFontSize
                font.weight: Font.DemiBold
            }
            Text {
                width: parent.width
                text: "A Qt 6 / QML media player built on libmpv. "
                      + "Original interface, icons and theme; no assets from "
                      + "the player it is calibrated against."
                color: Theme.textDim
                font.pixelSize: Theme.fontSize
                wrapMode: Text.WordWrap
            }
            Text {
                width: parent.width
                text: "Playback: libmpv · UI: Qt Quick · Renderer: OpenGL"
                color: Theme.textFaint
                font.pixelSize: Theme.smallFontSize
                wrapMode: Text.WordWrap
            }
        }

        footer: Rectangle {
            implicitHeight: 46
            color: Theme.dialog

            Rectangle {
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 1
                color: Theme.menuBorder
            }

            Button {
                id: aboutCloseButton
                anchors {
                    right: parent.right
                    rightMargin: 12
                    verticalCenter: parent.verticalCenter
                }
                width: 88
                height: 30
                text: "Close"
                onClicked: aboutDialog.close()

                background: Rectangle {
                    radius: 3
                    color: aboutCloseButton.pressed ? Theme.pressed
                         : aboutCloseButton.hovered ? Theme.hover
                         : Theme.controlBar
                    border.color: Theme.menuBorder
                }

                contentItem: Text {
                    text: aboutCloseButton.text
                    color: Theme.text
                    font.pixelSize: Theme.fontSize
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }

    // ---- shortcuts --------------------------------------------------------
    // Only the shortcuts backed by libmpv (or an existing window action) are
    // bound. Window-size presets are not implemented and are therefore
    // omitted. Global shortcuts pause while a menu/dialog is open or the
    // playlist search field is focused.

    // Playback
    Shortcut { sequence: "Space"; enabled: !root.modalOpen && !root.typing; onActivated: root.play() }
    Shortcut { sequence: "F4"; enabled: !root.modalOpen && !root.typing; onActivated: mpv.stop() }
    Shortcut { sequence: "Backspace"; enabled: !root.modalOpen && !root.typing; onActivated: root.seekToStart() }
    Shortcut { sequence: "Shift+Backspace"; enabled: !root.modalOpen && !root.typing; onActivated: root.seekNearEnd() }
    Shortcut { sequence: "Ctrl+Backspace"; enabled: !root.modalOpen && !root.typing; onActivated: root.seekMiddle() }
    Shortcut { sequence: "Left"; enabled: !root.modalOpen && !root.typing; onActivated: root.seekRelative(-5) }
    Shortcut { sequence: "Right"; enabled: !root.modalOpen && !root.typing; onActivated: root.seekRelative(5) }
    Shortcut { sequence: "Shift+Left"; enabled: !root.modalOpen && !root.typing; onActivated: root.seekRelative(-60) }
    Shortcut { sequence: "Shift+Right"; enabled: !root.modalOpen && !root.typing; onActivated: root.seekRelative(60) }
    Shortcut { sequence: "Ctrl+Left"; enabled: !root.modalOpen && !root.typing; onActivated: root.seekRelative(-30) }
    Shortcut { sequence: "Ctrl+Right"; enabled: !root.modalOpen && !root.typing; onActivated: root.seekRelative(30) }
    Shortcut { sequence: "Ctrl+Alt+Left"; enabled: !root.modalOpen && !root.typing; onActivated: root.seekRelative(-300) }
    Shortcut { sequence: "Ctrl+Alt+Right"; enabled: !root.modalOpen && !root.typing; onActivated: root.seekRelative(300) }
    Shortcut { sequence: "Ctrl+Shift+Left"; enabled: !root.modalOpen && !root.typing; onActivated: root.seekKeyframe(-1) }
    Shortcut { sequence: "Ctrl+Shift+Right"; enabled: !root.modalOpen && !root.typing; onActivated: root.seekKeyframe(1) }
    Shortcut { sequence: "D"; enabled: !root.modalOpen && !root.typing; onActivated: root.stepFrame(-1) }
    Shortcut { sequence: "F"; enabled: !root.modalOpen && !root.typing; onActivated: root.stepFrame(1) }
    Shortcut { sequence: "C"; enabled: !root.modalOpen && !root.typing; onActivated: root.speedStep(0.1) }
    Shortcut { sequence: "X"; enabled: !root.modalOpen && !root.typing; onActivated: root.speedStep(-0.1) }
    Shortcut { sequence: "Z"; enabled: !root.modalOpen && !root.typing; onActivated: root.resetSpeed() }
    Shortcut { sequence: "G"; enabled: !root.modalOpen && !root.typing; onActivated: jumpDialog.open() }
    Shortcut { sequence: "Alt+A"; enabled: !root.modalOpen && !root.typing; onActivated: root.cycleAudioTrack() }
    Shortcut { sequence: "Alt+V"; enabled: !root.modalOpen && !root.typing; onActivated: root.cycleVideoTrack() }
    Shortcut { sequence: "PgUp"; enabled: !root.modalOpen && !root.typing; onActivated: panel.playPrevious() }
    Shortcut { sequence: "PgDown"; enabled: !root.modalOpen && !root.typing; onActivated: panel.playNext() }

    // A-B repeat
    Shortcut { sequence: "["; enabled: !root.modalOpen && !root.typing; onActivated: root.abSet("a") }
    Shortcut { sequence: "]"; enabled: !root.modalOpen && !root.typing; onActivated: root.abSet("b") }
    Shortcut { sequence: "\\"; enabled: !root.modalOpen && !root.typing; onActivated: root.abToggle() }
    Shortcut { sequence: "B"; enabled: !root.modalOpen && !root.typing; onActivated: root.abToggle() }
    Shortcut { sequence: "Alt+["; enabled: !root.modalOpen && !root.typing; onActivated: root.abMove("a", 0.1) }
    Shortcut { sequence: "Alt+]"; enabled: !root.modalOpen && !root.typing; onActivated: root.abMove("b", 0.1) }
    Shortcut { sequence: "Ctrl+["; enabled: !root.modalOpen && !root.typing; onActivated: root.abMove("a", -0.1) }
    Shortcut { sequence: "Ctrl+]"; enabled: !root.modalOpen && !root.typing; onActivated: root.abMove("b", -0.1) }
    Shortcut { sequence: "Ctrl+Alt+["; enabled: !root.modalOpen && !root.typing; onActivated: root.abMoveBoth(-0.1) }
    Shortcut { sequence: "Ctrl+Alt+]"; enabled: !root.modalOpen && !root.typing; onActivated: root.abMoveBoth(0.1) }
    Shortcut { sequence: "{"; enabled: !root.modalOpen && !root.typing; onActivated: root.abReset("a") }
    Shortcut { sequence: "}"; enabled: !root.modalOpen && !root.typing; onActivated: root.abReset("b") }
    Shortcut { sequence: "Alt+\\"; enabled: !root.modalOpen && !root.typing; onActivated: root.abRepeatSection() }

    // Subtitles
    Shortcut { sequence: "Alt+H"; enabled: !root.modalOpen && !root.typing; onActivated: root.toggleSubtitles() }
    Shortcut { sequence: "Alt+L"; enabled: !root.modalOpen && !root.typing; onActivated: root.cycleSubtitleTrack() }
    Shortcut { sequence: "L"; enabled: !root.modalOpen && !root.typing; onActivated: subtitleMenu.popup(24, (root.fullscreen ? 0 : Theme.titleBarHeight) + 24) }
    Shortcut { sequence: "Alt+O"; enabled: !root.modalOpen && !root.typing; onActivated: root.openSubtitleFile() }
    Shortcut { sequence: "Ctrl+Alt+Y"; enabled: !root.modalOpen && !root.typing; onActivated: root.reloadSubtitles() }
    Shortcut { sequence: ","; enabled: !root.modalOpen && !root.typing; onActivated: root.subtitleDelayStep(-0.5) }
    Shortcut { sequence: "."; enabled: !root.modalOpen && !root.typing; onActivated: root.subtitleDelayStep(0.5) }
    Shortcut { sequence: "Alt+,"; enabled: !root.modalOpen && !root.typing; onActivated: root.subtitleDelayStep(-50) }
    Shortcut { sequence: "Alt+."; enabled: !root.modalOpen && !root.typing; onActivated: root.subtitleDelayStep(50) }
    Shortcut { sequence: "/"; enabled: !root.modalOpen && !root.typing; onActivated: root.resetSubtitleDelay() }
    Shortcut { sequence: "Alt+PgUp"; enabled: !root.modalOpen && !root.typing; onActivated: root.subtitleFontStep(2) }
    Shortcut { sequence: "Alt+PgDown"; enabled: !root.modalOpen && !root.typing; onActivated: root.subtitleFontStep(-2) }
    Shortcut { sequence: "Alt+Home"; enabled: !root.modalOpen && !root.typing; onActivated: root.resetSubtitlePos() }
    Shortcut { sequence: "Alt+Up"; enabled: !root.modalOpen && !root.typing; onActivated: root.subtitlePosStep(-2) }
    Shortcut { sequence: "Alt+Down"; enabled: !root.modalOpen && !root.typing; onActivated: root.subtitlePosStep(2) }
    Shortcut { sequence: "Alt+B"; enabled: !root.modalOpen && !root.typing; onActivated: root.toggleSubtitleBold() }
    Shortcut { sequence: "Alt+Num+8"; enabled: !root.modalOpen && !root.typing; onActivated: root.subtitleSpacingStep("y", 2) }
    Shortcut { sequence: "Alt+Num+2"; enabled: !root.modalOpen && !root.typing; onActivated: root.subtitleSpacingStep("y", -2) }
    Shortcut { sequence: "Alt+Num+6"; enabled: !root.modalOpen && !root.typing; onActivated: root.subtitleSpacingStep("x", 1) }
    Shortcut { sequence: "Alt+Num+4"; enabled: !root.modalOpen && !root.typing; onActivated: root.subtitleSpacingStep("x", -1) }

    // Audio
    Shortcut { sequence: "M"; enabled: !root.modalOpen && !root.typing; onActivated: root.toggleMute() }
    Shortcut { sequence: "Up"; enabled: !root.modalOpen && !root.typing; onActivated: root.volumeStep(5) }
    Shortcut { sequence: "Down"; enabled: !root.modalOpen && !root.typing; onActivated: root.volumeStep(-5) }
    Shortcut { sequence: "Shift+Up"; enabled: !root.modalOpen && !root.typing; onActivated: root.volumeStep(5) }
    Shortcut { sequence: "Shift+Down"; enabled: !root.modalOpen && !root.typing; onActivated: root.volumeStep(-5) }
    Shortcut { sequence: "Shift+,"; enabled: !root.modalOpen && !root.typing; onActivated: root.audioDelayStep(-0.1) }
    Shortcut { sequence: "Shift+."; enabled: !root.modalOpen && !root.typing; onActivated: root.audioDelayStep(0.1) }
    Shortcut { sequence: "Shift+/"; enabled: !root.modalOpen && !root.typing; onActivated: root.resetAudioDelay() }

    // Video
    Shortcut { sequence: "E"; enabled: !root.modalOpen && !root.typing; onActivated: root.colorStep("brightness", 1) }
    Shortcut { sequence: "W"; enabled: !root.modalOpen && !root.typing; onActivated: root.colorStep("brightness", -1) }
    Shortcut { sequence: "T"; enabled: !root.modalOpen && !root.typing; onActivated: root.colorStep("contrast", 1) }
    Shortcut { sequence: "R"; enabled: !root.modalOpen && !root.typing; onActivated: root.colorStep("contrast", -1) }
    Shortcut { sequence: "U"; enabled: !root.modalOpen && !root.typing; onActivated: root.colorStep("saturation", 1) }
    Shortcut { sequence: "Y"; enabled: !root.modalOpen && !root.typing; onActivated: root.colorStep("saturation", -1) }
    Shortcut { sequence: "O"; enabled: !root.modalOpen && !root.typing; onActivated: root.colorStep("hue", 1) }
    Shortcut { sequence: "I"; enabled: !root.modalOpen && !root.typing; onActivated: root.colorStep("hue", -1) }
    Shortcut { sequence: "Q"; enabled: !root.modalOpen && !root.typing; onActivated: root.resetColor() }
    Shortcut { sequence: "Ctrl+Z"; enabled: !root.modalOpen && !root.typing; onActivated: root.toggleFilter("hflip", "Horizontal flip") }
    Shortcut { sequence: "Ctrl+P"; enabled: !root.modalOpen && !root.typing; onActivated: root.toggleFilter("vflip", "Vertical flip") }
    Shortcut { sequence: "Ctrl+I"; enabled: !root.modalOpen && !root.typing; onActivated: root.cycleDeinterlace() }
    Shortcut { sequence: "Ctrl+F5"; enabled: !root.modalOpen && !root.typing; onActivated: root.cycleAspect() }
    Shortcut { sequence: "Alt+K"; enabled: !root.modalOpen && !root.typing; onActivated: root.cycleRotation() }

    // Open / window / application
    Shortcut { sequence: "Ctrl+O"; enabled: !root.modalOpen && !root.typing; onActivated: root.openFiles("play") }
    Shortcut { sequence: "Ctrl+U"; enabled: !root.modalOpen && !root.typing; onActivated: urlDialog.open() }
    Shortcut { sequence: "Ctrl+Y"; enabled: !root.modalOpen && !root.typing; onActivated: root.reopenLast() }
    Shortcut { sequence: "Ctrl+T"; enabled: !root.modalOpen && !root.typing; onActivated: root.togglePin() }
    Shortcut { sequence: "F1"; enabled: !root.modalOpen && !root.typing; onActivated: aboutDialog.open() }
    Shortcut { sequence: "F2"; enabled: !root.modalOpen && !root.typing; onActivated: root.openFolders() }
    Shortcut { sequence: "F3"; enabled: !root.modalOpen && !root.typing; onActivated: root.openFiles("play") }
    Shortcut { sequence: "F5"; enabled: !root.modalOpen && !root.typing; onActivated: settingsDialog.open() }
    Shortcut { sequence: "F6"; enabled: !root.modalOpen && !root.typing; onActivated: root.togglePlaylistDefault() }
    Shortcut { sequence: "F7"; enabled: !root.modalOpen && !root.typing; onActivated: root.controlsVisible = !root.controlsVisible }
    Shortcut { sequence: "F11"; enabled: !root.modalOpen && !root.typing; onActivated: root.toggleFullscreen() }
    Shortcut { sequence: "Return"; enabled: !root.modalOpen && !root.typing; onActivated: root.toggleFullscreen() }
    Shortcut { sequence: "Escape"; enabled: controlPanel.visible; onActivated: controlPanel.close() }
    Shortcut { sequence: "Escape"; enabled: root.fullscreen && !root.modalOpen && !root.typing && !controlPanel.visible; onActivated: root.toggleFullscreen() }
    Shortcut { sequence: "Tab"; enabled: !root.modalOpen && !root.typing; onActivated: root.showMediaInfo(false) }
    Shortcut { sequence: "Shift+Tab"; enabled: !root.modalOpen && !root.typing; onActivated: root.showMediaInfo(true) }
}
