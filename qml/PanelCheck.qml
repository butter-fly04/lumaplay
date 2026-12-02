import QtQuick
import QtQuick.Controls
import Lumaplay

// Square, flat checkbox used by the Control Panel and Preferences. It mirrors
// the reference skin's small filled check cells instead of Fusion's tick mark.
CheckBox {
    id: cb

    font.pixelSize: Theme.fontSize
    palette.window: Theme.dialog
    palette.windowText: Theme.textDim
    palette.text: Theme.textDim
    palette.buttonText: Theme.textDim

    indicator: Rectangle {
        implicitWidth: 14
        implicitHeight: 14
        x: cb.leftPadding
        y: cb.height / 2 - height / 2
        radius: 2
        color: cb.checked ? Theme.accent : Theme.menu
        border.color: cb.checked ? Theme.accent : Theme.menuBorder

        Rectangle {
            visible: cb.checked
            anchors.centerIn: parent
            width: 6
            height: 6
            radius: 1
            color: Theme.bg
        }
    }

    contentItem: Text {
        leftPadding: cb.indicator.width + 6
        text: cb.text
        color: Theme.textDim
        font: cb.font
        verticalAlignment: Text.AlignVCenter
    }
}
