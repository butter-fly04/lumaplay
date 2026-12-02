import QtQuick
import QtQuick.Layouts
import Lumaplay

// Custom frameless title bar. The application name doubles as the menu button
// (name + chevron, as in the reference), the media title follows, and the
// window buttons use rectangular hover cells. Dragging is delegated to the
// compositor via startSystemMove.
Item {
    id: titleBar

    property var windowRoot
    property string mediaTitle: ""
    property bool pinned: false
    property bool maximized: false
    property bool fullscreen: false

    signal menuRequested()
    signal fullscreenRequested()
    signal pinRequested()
    signal minimizeRequested()
    signal maximizeRequested()
    signal closeRequested()

    height: Theme.titleBarHeight

    Rectangle {
        anchors.fill: parent
        color: Theme.titleBar
    }

    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 1
        color: Theme.titleBarBorder
    }

    MouseArea {
        anchors.fill: parent
        anchors.rightMargin: 150
        onPressed: if (titleBar.windowRoot) titleBar.windowRoot.startSystemMove()
        onDoubleClicked: titleBar.maximizeRequested()
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // Reference skin: 1 px inset, then the fixed 89 px menu cell.
        Item {
            Layout.preferredWidth: 1
            Layout.fillHeight: true
        }

        // Application name + chevron: this whole cell opens the menu.  The
        // reference skin reserves a fixed 89 px for it.
        Rectangle {
            id: nameCell
            Layout.preferredWidth: 89
            Layout.preferredHeight: 30
            Layout.alignment: Qt.AlignVCenter
            color: nameMouse.containsMouse ? Theme.hover : "transparent"

            Behavior on color {
                ColorAnimation { duration: Theme.buttonHover; easing.type: Easing.OutCubic }
            }

            Row {
                id: nameRow
                anchors.centerIn: parent
                spacing: 5

                Text {
                    text: "Lumaplay"
                    color: Theme.text
                    font.pixelSize: Theme.fontSize
                    font.weight: Font.DemiBold
                }

                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    source: "icons/chevron-down.svg"
                    sourceSize: Qt.size(12, 12)
                    opacity: 0.8
                }
            }

            MouseArea {
                id: nameMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: titleBar.menuRequested()
            }
        }

        // Reference: 5 px gap after the menu cell, then the title label.
        Item {
            Layout.preferredWidth: 5
            Layout.fillHeight: true
        }

        Text {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            text: titleBar.mediaTitle
            color: Theme.text
            font.pixelSize: Theme.fontSize
            elide: Text.ElideRight
            maximumLineCount: 1
        }

        // Reference right cluster: separator, then 28 px window cells with
        // 14 px icons. The last cell is flush with the window edge so its
        // hover/press area reaches the corner, like a native title bar.
        Item {
            Layout.preferredWidth: 8
            Layout.fillHeight: true
        }

        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            color: Theme.separator
        }

        IconButton {
            Layout.fillHeight: true
            Layout.preferredWidth: Theme.titleButtonSize
            buttonSize: Theme.titleButtonSize
            iconSize: Theme.titleIconSize
            icon: "icons/pin.svg"
            tooltip: titleBar.pinned ? "Unpin window" : "Keep on top"
            checkable: true
            checked: titleBar.pinned
            onClicked: titleBar.pinRequested()
        }

        IconButton {
            Layout.fillHeight: true
            Layout.preferredWidth: Theme.titleButtonSize
            buttonSize: Theme.titleButtonSize
            iconSize: Theme.titleIconSize
            icon: "icons/minimize.svg"
            tooltip: "Minimize"
            onClicked: titleBar.minimizeRequested()
        }

        IconButton {
            Layout.fillHeight: true
            Layout.preferredWidth: Theme.titleButtonSize
            buttonSize: Theme.titleButtonSize
            iconSize: Theme.titleIconSize
            icon: titleBar.maximized ? "icons/restore.svg" : "icons/maximize.svg"
            tooltip: titleBar.maximized ? "Restore" : "Maximize"
            onClicked: titleBar.maximizeRequested()
        }

        IconButton {
            Layout.fillHeight: true
            Layout.preferredWidth: Theme.titleButtonSize
            buttonSize: Theme.titleButtonSize
            iconSize: Theme.titleIconSize
            icon: titleBar.fullscreen ? "icons/fullscreen-exit.svg" : "icons/fullscreen.svg"
            tooltip: titleBar.fullscreen ? "Exit fullscreen (F11)" : "Fullscreen (F11)"
            onClicked: titleBar.fullscreenRequested()
        }

        IconButton {
            Layout.fillHeight: true
            Layout.preferredWidth: Theme.titleButtonSize
            buttonSize: Theme.titleButtonSize
            iconSize: Theme.titleIconSize
            icon: "icons/close.svg"
            tooltip: "Close"
            danger: true
            onClicked: titleBar.closeRequested()
        }
    }
}
