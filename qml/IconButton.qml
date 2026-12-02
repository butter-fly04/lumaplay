import QtQuick
import QtQuick.Controls
import Lumaplay

// Small icon button drawn as a rectangular cell, matching the reference
// player's transport/title-bar buttons: the whole box highlights on hover and
// an optional 1px separator marks the cell boundary. Icons are original SVG
// assets from resources/icons.
Item {
    id: btn

    property url icon
    property string tooltip: ""
    property bool checkable: false
    property bool checked: false
    property bool danger: false
    property bool separator: false
    // Flat buttons keep the bare icon look used by the reference title bar:
    // no hover cell, only the icon itself reacts.
    property bool flat: false
    property int buttonSize: Theme.buttonSize
    property int iconSize: Theme.iconSize

    signal clicked()

    implicitWidth: buttonSize
    implicitHeight: buttonSize
    opacity: enabled ? 1.0 : 0.35

    Rectangle {
        id: background
        anchors.fill: parent
        color: btn.flat
             ? (btn.danger && (mouse.pressed || mouse.containsMouse) ? Theme.danger
                : btn.checked ? Theme.checkedCell
                : "transparent")
             : btn.danger && (mouse.pressed || mouse.containsMouse) ? Theme.danger
             : mouse.pressed ? Theme.pressed
             : mouse.containsMouse ? Theme.hover
             : btn.checked ? Theme.checkedCell
             : "transparent"

        Behavior on color {
            ColorAnimation { duration: Theme.buttonHover; easing.type: Easing.OutCubic }
        }
    }

    Rectangle {
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
        width: 1
        visible: btn.separator
        color: Theme.separator
    }

    Image {
        anchors.centerIn: parent
        source: btn.icon
        sourceSize: Qt.size(btn.iconSize, btn.iconSize)
        fillMode: Image.PreserveAspectFit
        smooth: true
        opacity: btn.checked || mouse.containsMouse ? 1.0 : 0.86
        scale: mouse.pressed ? 0.9 : 1.0
        Behavior on scale {
            NumberAnimation { duration: Theme.buttonPress; easing.type: Easing.OutQuad }
        }
        Behavior on opacity {
            NumberAnimation { duration: Theme.buttonHover; easing.type: Easing.OutCubic }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.clicked()
    }

    ToolTip {
        id: tip
        visible: mouse.containsMouse && btn.tooltip.length > 0
        text: btn.tooltip
        delay: 500
        timeout: 4000
        background: Rectangle {
            color: Theme.menu
            border.color: Theme.menuBorder
            radius: 0
        }
        contentItem: Text {
            text: tip.text
            color: Theme.text
            font.pixelSize: Theme.smallFontSize
        }
    }
}
