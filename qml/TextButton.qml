import QtQuick
import Lumaplay

// Compact text button used by the playlist footer (ADD / DEL), matching the
// reference player's small uppercase actions.
Item {
    id: btn

    property string text: ""
    property int buttonWidth: 38
    property int buttonHeight: 22

    signal clicked()

    implicitWidth: buttonWidth
    implicitHeight: buttonHeight
    opacity: enabled ? 1.0 : 0.35

    Rectangle {
        anchors.fill: parent
        radius: 2
        color: mouse.pressed ? Theme.pressed
             : mouse.containsMouse ? Theme.hover : "transparent"
        border.color: mouse.containsMouse ? Theme.menuBorder : "transparent"

        Behavior on color {
            ColorAnimation { duration: Theme.buttonHover }
        }
    }

    Text {
        anchors.centerIn: parent
        text: btn.text
        color: Theme.textDim
        font.pixelSize: Theme.smallFontSize
        font.letterSpacing: 0.5
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.clicked()
    }
}
