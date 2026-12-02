import QtQuick
import Lumaplay
import "Util.js" as Util

// Gold seek bar with hover growth, a knob and a time tooltip, matching the
// reference player's proportions.
Item {
    id: seek

    property double position: 0
    property double duration: 0
    property double buffered: 0

    signal seekRequested(double seconds)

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
        height: seek.active ? 4 : 3
        anchors.verticalCenter: parent.verticalCenter
        radius: height / 2
        color: Theme.track
        Behavior on height {
            NumberAnimation { duration: Theme.seekHeight; easing.type: Easing.OutQuad }
        }

        Rectangle {
            width: parent.width * seek.bufferedRatio
            height: parent.height
            radius: parent.radius
            color: Theme.trackBuffered
        }

        Rectangle {
            width: parent.width * seek.ratio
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
        x: track.width * seek.ratio - width / 2
        anchors.verticalCenter: parent.verticalCenter
        // The reference keeps the time bar clean; the thumb only shows while
        // the user is hovering or dragging.
        opacity: seek.active ? 1 : 0
        scale: mouse.pressed ? 1.2 : 1.0
        Behavior on opacity {
            NumberAnimation { duration: Theme.tooltipFade }
        }
        Behavior on scale {
            NumberAnimation { duration: Theme.knobPop; easing.type: Easing.OutBack }
        }
    }

    Rectangle {
        id: tooltip
        visible: opacity > 0
        opacity: mouse.containsMouse && seek.duration > 0 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.tooltipFade } }
        width: tooltipText.implicitWidth + 14
        height: tooltipText.implicitHeight + 6
        radius: 3
        color: Theme.menu
        border.color: Theme.menuBorder
        x: Math.max(0, Math.min(seek.width - width, mouse.mouseX - width / 2))
        y: -height - 6

        Text {
            id: tooltipText
            anchors.centerIn: parent
            color: Theme.text
            font.pixelSize: Theme.smallFontSize
            text: Util.fmtLong(mouse.mouseX / Math.max(1, seek.width) * seek.duration)
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        function target() {
            return Util.clamp(mouseX / Math.max(1, seek.width), 0, 1) * seek.duration
        }

        onPressed: seek.seekRequested(target())
        onPositionChanged: if (pressed) seek.seekRequested(target())
    }
}
