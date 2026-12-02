import QtQuick
import QtQuick.Controls
import Lumaplay

// Horizontal volume slider with the gold played portion. When over
// amplification is enabled the range is 0–200 and values above 100 % are shown
// in orange, with a tick marking 100 %. Set `maximum` to 100 to lock the
// slider at normal volume.
// The parent keeps `value` in sync with mpv; Binding restores the binding
// after a drag.
Item {
    id: root

    property real value: 100
    property real maximum: 200
    property bool muted: false
    signal moved(real value)

    readonly property real ratio: maximum > 0
        ? Math.max(0, Math.min(1, value / maximum)) : 0
    // Where 100 % sits on the track (1.0 when over amplification is off).
    readonly property real unityRatio: Math.min(1, 100 / Math.max(1, maximum))
    readonly property bool overamp: maximum > 100 && value > 100.5

    implicitWidth: 70
    implicitHeight: 12

    HoverHandler { id: hover }
    readonly property bool hovered: hover.hovered || slider.pressed

    Slider {
        id: slider
        anchors.fill: parent
        from: 0
        to: root.maximum
        stepSize: 1
        live: true

        Binding {
            target: slider
            property: "value"
            value: root.value
            restoreMode: Binding.RestoreBindingOrValue
        }

        onMoved: root.moved(value)

        background: Item {
            x: 0
            y: (slider.height - height) / 2
            width: slider.width
            height: 3

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Theme.track
            }

            // 0 – 100 %.
            Rectangle {
                width: parent.width * Math.min(root.ratio, root.unityRatio)
                height: parent.height
                radius: parent.height / 2
                color: root.muted ? Theme.textFaint : Theme.accent
            }

            // Above 100 %: over amplification (only when enabled).
            Rectangle {
                visible: root.ratio > root.unityRatio
                x: parent.width * root.unityRatio
                width: parent.width * Math.max(0, root.ratio - root.unityRatio)
                height: parent.height
                radius: parent.height / 2
                color: root.muted ? Theme.textFaint
                     : (root.hovered ? Theme.overampHover : Theme.overamp)
            }

            // Marker at 100 % (hidden when the range ends there).
            Rectangle {
                visible: root.maximum > 100
                x: parent.width * root.unityRatio - width / 2
                y: (parent.height - height) / 2
                width: 1
                height: 7
                color: root.overamp ? Theme.overamp : Theme.textDim
                opacity: 0.9
            }
        }

        handle: Rectangle {
            x: slider.visualPosition * (slider.width - width)
            y: (slider.height - height) / 2
            width: 11
            height: 11
            radius: width / 2
            color: slider.pressed ? Theme.accentHover
                 : root.overamp ? (root.hovered ? Theme.overampHover : Theme.overamp)
                 : "white"
        }
    }

    // Hover readout, including a "+" hint for over amplification.
    Rectangle {
        id: bubble
        visible: opacity > 0
        opacity: hover.hovered && !slider.pressed ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.tooltipFade } }
        width: bubbleText.implicitWidth + 12
        height: bubbleText.implicitHeight + 4
        radius: 3
        color: Theme.menu
        border.color: root.overamp ? Theme.overamp : Theme.menuBorder
        x: Math.max(0, Math.min(root.width - width,
                                slider.visualPosition * root.width - width / 2))
        y: -height - 4

        Text {
            id: bubbleText
            anchors.centerIn: parent
            color: root.overamp ? Theme.overampHover : Theme.text
            font.pixelSize: Theme.smallFontSize
            text: Math.round(root.value) + " %" + (root.overamp ? "  +" : "")
        }
    }

}
