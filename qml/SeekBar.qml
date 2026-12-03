import QtQuick
import Lumaplay
import "Util.js" as Util

// Gold seek bar with hover growth, a knob and an optional frame preview,
// matching the reference player's proportions.
Item {
    id: seekBar

    property double position: 0
    property double duration: 0
    property double buffered: 0
    // The hover preview (frame thumbnail + timestamp) is optional and off by
    // default. `source` is the file the preview handle should open.
    property bool showPreview: false
    property bool previewCacheEnabled: false
    property url source
    property double previewSeconds: 0
    property double appliedSeconds: -1

    signal seekRequested(double seconds)

    function updatePreview() {
        if (!showPreview || duration <= 0 || String(source).length === 0)
            return
        var seconds = Util.clamp(mouse.mouseX / Math.max(1, width), 0, 1) * duration
        previewSeconds = seconds
        var item = previewLoader.item
        if (item) {
            item.moveTo(mouse.mouseX)
            item.showAt(mouse.mouseX, seconds)
        }
    }

    function applyPreview() {
        var item = previewLoader.item
        if (!item)
            return
        var player = item.player
        if (!player)
            return
        if (String(player.currentFile) !== String(source)) {
            player.loadFile(source)
            appliedSeconds = -1
        }
        // The handle is paused; skip redundant seeks while the pointer rests.
        if (player.hasMedia && Math.abs(previewSeconds - appliedSeconds) < 0.001)
            return
        player.seek(previewSeconds)
        appliedSeconds = previewSeconds
    }

    function hidePreview() {
        appliedSeconds = -1
        var item = previewLoader.item
        if (item)
            item.hide()
    }

    implicitHeight: 22
    enabled: duration > 0
    opacity: enabled ? 1.0 : 0.6

    readonly property bool active: mouse.containsMouse || mouse.pressed
    readonly property double ratio: duration > 0
        ? Util.clamp(position / duration, 0, 1) : 0
    readonly property double bufferedRatio: duration > 0
        ? Util.clamp(buffered / duration, 0, 1) : 0

    Rectangle {
        id: track
        width: parent.width
        height: seekBar.active ? 4 : 3
        anchors.verticalCenter: parent.verticalCenter
        radius: height / 2
        color: Theme.track
        Behavior on height {
            NumberAnimation { duration: Theme.seekHeight; easing.type: Easing.OutQuad }
        }

        Rectangle {
            width: parent.width * seekBar.bufferedRatio
            height: parent.height
            radius: parent.radius
            color: Theme.trackBuffered
        }

        Rectangle {
            width: parent.width * seekBar.ratio
            height: parent.height
            radius: parent.radius
            color: Theme.accent
        }
    }

    Rectangle {
        id: knob
        width: 11
        height: 11
        radius: width / 2
        color: "white"
        x: track.width * seekBar.ratio - width / 2
        anchors.verticalCenter: parent.verticalCenter
        // The reference keeps the time bar clean; the thumb only shows while
        // the user is hovering or dragging.
        opacity: seekBar.active ? 1 : 0
        scale: mouse.pressed ? 1.2 : 1.0
        Behavior on opacity {
            NumberAnimation { duration: Theme.tooltipFade }
        }
        Behavior on scale {
            NumberAnimation { duration: Theme.knobPop; easing.type: Easing.OutBack }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        function target() {
            return Util.clamp(mouseX / Math.max(1, seekBar.width), 0, 1) * seekBar.duration
        }

        onEntered: seekBar.updatePreview()
        onPressed: seekBar.seekRequested(target())
        onPositionChanged: {
            if (pressed)
                seekBar.seekRequested(target())
            else
                seekBar.updatePreview()
        }
        onExited: seekBar.hidePreview()
    }

    Loader {
        id: previewLoader
        active: seekBar.showPreview && seekBar.duration > 0
        sourceComponent: previewComponent
    }

    // Throttle (not debounce) the seeks: keep updating while the pointer moves
    // instead of waiting for it to stop. mpc-qt does the same by seeking on
    // every hover update.
    Timer {
        id: previewTimer
        interval: 50
        repeat: true
        running: seekBar.showPreview && mouse.containsMouse
                 && !mouse.pressed && seekBar.duration > 0
        onTriggered: seekBar.applyPreview()
    }

    // A second, independent libmpv instance. It stays paused, has no audio or
    // subtitles, and seeks to the hovered position without touching the main
    // player or its cache.
    Component {
        id: previewComponent

        Item {
            id: previewPopup
            visible: false
            z: 100

            property real hoverX: 0
            property double previewPosition: 0
            property alias player: previewPlayer

            readonly property real aspect: previewPlayer.videoAspect > 0
                ? previewPlayer.videoAspect : 16 / 9
            readonly property real frameHeight: {
                var h = 180
                var w = h * aspect
                var maxW = seekBar.width > 0 ? seekBar.width : 320
                if (w > maxW) {
                    w = maxW
                    h = w / aspect
                }
                if (h > 240) {
                    h = 240
                    w = h * aspect
                }
                return Math.round(h)
            }
            readonly property real frameWidth: Math.round(frameHeight * aspect)

            width: frameWidth
            height: frameHeight + 22
            x: Math.max(0, Math.min(seekBar.width - width, hoverX - width / 2))
            y: -height - 8

            function showAt(mouseX, seconds) {
                hoverX = mouseX
                previewPosition = seconds
                previewTime.text = Util.fmtLong(seconds)
                visible = true
            }
            function moveTo(mouseX) {
                hoverX = mouseX
            }
            function hide() {
                visible = false
            }

            Rectangle {
                width: previewPopup.frameWidth
                height: previewPopup.frameHeight
                color: "#000000"
                border.color: Theme.menuBorder

                MpvObject {
                    id: previewPlayer
                    anchors.fill: parent
                    previewMode: true
                    previewCacheEnabled: seekBar.previewCacheEnabled
                    onFileLoaded: if (previewPopup.visible)
                                      previewPlayer.seek(previewPopup.previewPosition)
                }
            }

            Rectangle {
                y: previewPopup.frameHeight
                width: previewPopup.frameWidth
                height: 22
                color: Theme.menu
                border.color: Theme.menuBorder

                Text {
                    id: previewTime
                    anchors.centerIn: parent
                    color: Theme.text
                    font.pixelSize: Theme.smallFontSize
                }
            }
        }
    }
}
