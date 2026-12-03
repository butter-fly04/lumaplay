import QtQuick
import QtQuick.Controls
import Lumaplay
import "Util.js" as Util

// Bottom control bar: seek bar, transport, volume, clock and the right-hand
// utility buttons from the reference layout. Transport/utility buttons are
// square bordered cells with full-box hover.
Item {
    id: bar

    required property MpvObject player
    property bool shown: true
    property bool fullscreen: false
    property bool panelVisible: false
    property bool panelPersistent: false
    property bool controlPanelVisible: false
    property bool showSeekPreview: false
    property bool previewCacheEnabled: false
    property real volumeMaximum: 200

    readonly property bool hovered: hover.hovered

    signal playRequested()
    signal openRequested()
    // Left playlist button: keep the dock open across restarts.
    signal playlistRequested()
    // Right menu button: open the dock for this session only.
    signal playlistSessionRequested()
    signal controlPanelRequested()
    signal previousRequested()
    signal nextRequested()

    height: Theme.controlBarHeight
    opacity: shown ? 1.0 : 0.0
    visible: opacity > 0.0

    Behavior on opacity {
        NumberAnimation { duration: Theme.controlsFade; easing.type: Easing.OutCubic }
    }

    transform: Translate {
        y: bar.shown ? 0 : 16
        Behavior on y {
            NumberAnimation { duration: Theme.controlsSlide; easing.type: Easing.OutCubic }
        }
    }

    HoverHandler { id: hover }

    Rectangle {
        anchors.fill: parent
        color: Theme.controlBar
        visible: !bar.fullscreen
    }

    Rectangle {
        anchors.fill: parent
        visible: bar.fullscreen
        gradient: Gradient {
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.55; color: "#99000000" }
            GradientStop { position: 1.0; color: "#e6000000" }
        }
    }

    Rectangle {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 1
        color: Theme.controlBarBorder
        visible: !bar.fullscreen
    }

    // Divider between the seek row and the transport cells.
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 40 }
        height: 1
        color: Theme.separator
        visible: !bar.fullscreen
    }

    // Swallow clicks on the bar background so they never reach the video
    // surface underneath (which would toggle playback). Declared before the
    // controls so they still receive their own clicks.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
    }

    // Volume lives on the same line as the seek bar at the right, as in the
    // reference player; the transport row below carries only the mute toggle.
    Item {
        id: volumeCluster
        anchors {
            right: parent.right
            top: parent.top
            rightMargin: 10
            topMargin: 0
        }
        width: 87
        height: 22

        Row {
            anchors.fill: parent
            spacing: 4

            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                buttonSize: 13
                height: 13
                iconSize: 13
                icon: bar.player.muted || bar.player.volume <= 0
                      ? "icons/volume-mute.svg" : "icons/volume.svg"
                tooltip: bar.player.muted ? "Unmute (M)" : "Mute (M)"
                onClicked: bar.player.toggleMute()
            }

            VolumeSlider {
                anchors.verticalCenter: parent.verticalCenter
                width: 70
                value: bar.player.volume
                maximum: bar.volumeMaximum
                muted: bar.player.muted
                onMoved: (v) => bar.player.volume = v
            }
        }
    }

    SeekBar {
        id: seekBar
        anchors {
            left: parent.left
            right: volumeCluster.left
            top: parent.top
            leftMargin: 12
            rightMargin: 10
            topMargin: 0
        }
        position: bar.player.position
        duration: bar.player.duration
        source: bar.player.currentFile
        showPreview: bar.showSeekPreview
        previewCacheEnabled: bar.previewCacheEnabled
        onSeekRequested: (seconds) => bar.player.seek(seconds)
    }

    Row {
        id: leftRow
        anchors {
            left: parent.left
            bottom: parent.bottom
        }
        height: 40
        spacing: 0

        IconButton {
            buttonSize: 41
            height: 40
            iconSize: 20
            separator: false
            icon: bar.player.paused ? "icons/play.svg" : "icons/pause.svg"
            tooltip: bar.player.paused ? "Play (Space)" : "Pause (Space)"
            onClicked: bar.playRequested()
        }

        IconButton {
            buttonSize: 41
            height: 40
            separator: true
            icon: "icons/stop.svg"
            tooltip: "Stop"
            onClicked: bar.player.stop()
        }

        IconButton {
            buttonSize: 41
            height: 40
            separator: true
            icon: "icons/prev.svg"
            tooltip: "Previous"
            onClicked: bar.previousRequested()
        }

        IconButton {
            buttonSize: 41
            height: 40
            separator: true
            icon: "icons/next.svg"
            tooltip: "Next"
            onClicked: bar.nextRequested()
        }

        IconButton {
            buttonSize: 41
            height: 40
            separator: true
            icon: "icons/open.svg"
            tooltip: "Open file (F3)"
            onClicked: bar.openRequested()
        }

        // Elapsed / total time sits in its own bordered cell.
        Item {
            width: timeText.implicitWidth + 20
            height: 40

            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: 1
                color: Theme.separator
            }

            Text {
                id: timeText
                anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                color: Theme.textFaint
                font.pixelSize: Theme.smallFontSize
                text: Util.fmtLong(bar.player.position) + " / "
                      + Util.fmtLong(bar.player.duration)
            }
        }
    }

    // Reference skin: small 23 x 22 cells with 8 px gaps, vertically centred in
    // the 40 px transport row.
    Row {
        anchors {
            right: parent.right
            bottom: parent.bottom
            rightMargin: 10
            bottomMargin: 9
        }
        spacing: 8

        IconButton {
            buttonSize: 23
            height: 22
            iconSize: 15
            separator: false
            icon: "icons/playlist.svg"
            tooltip: "Playlist (persistent)"
            checkable: true
            checked: bar.panelVisible && bar.panelPersistent
            onClicked: bar.playlistRequested()
        }

        IconButton {
            buttonSize: 23
            height: 22
            iconSize: 15
            separator: false
            icon: "icons/control-panel.svg"
            tooltip: "Control Panel"
            checkable: true
            checked: bar.controlPanelVisible
            onClicked: bar.controlPanelRequested()
        }

        // The reference's bottom-right hamburger is a second playlist button.
        IconButton {
            buttonSize: 23
            height: 22
            iconSize: 15
            separator: true
            icon: "icons/menu.svg"
            tooltip: "Playlist (this session)"
            checkable: true
            checked: bar.panelVisible && !bar.panelPersistent
            onClicked: bar.playlistSessionRequested()
        }
    }
}
