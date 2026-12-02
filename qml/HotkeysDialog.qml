import QtQuick
import QtQuick.Controls
import Lumaplay

// Scrollable list of the keyboard shortcuts Lumaplay implements.
Dialog {
    id: dialog

    title: "Hotkeys"
    modal: true
    width: 640
    height: 560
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

    background: Rectangle {
        color: Theme.dialog
        border.color: Theme.menuBorder
        radius: 0
    }

    header: Rectangle {
        implicitHeight: 40
        color: Theme.dialog

        Text {
            anchors {
                left: parent.left
                leftMargin: 14
                verticalCenter: parent.verticalCenter
            }
            text: dialog.title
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

    footer: Rectangle {
        implicitHeight: 46
        color: Theme.dialog

        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: 1
            color: Theme.menuBorder
        }

        Button {
            id: closeButton
            anchors {
                right: parent.right
                rightMargin: 12
                verticalCenter: parent.verticalCenter
            }
            width: 88
            height: 30
            text: "Close"
            onClicked: dialog.close()

            background: Rectangle {
                radius: 3
                color: closeButton.pressed ? Theme.pressed
                     : closeButton.hovered ? Theme.hover
                     : Theme.controlBar
                border.color: Theme.menuBorder
            }

            contentItem: Text {
                text: closeButton.text
                color: Theme.text
                font.pixelSize: Theme.fontSize
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }

    property var sections: [
        {
            title: "Playback",
            items: [
                { keys: "Space", action: "Play / pause" },
                { keys: "F4", action: "Close playback (stop)" },
                { keys: "Backspace", action: "Jump to the start" },
                { keys: "Shift+Backspace", action: "Jump to 30 s before the end" },
                { keys: "Ctrl+Backspace", action: "Jump to the middle" },
                { keys: "Left / Right", action: "Seek 5 s back / forward" },
                { keys: "Shift+Left / Right", action: "Seek 60 s back / forward" },
                { keys: "Ctrl+Left / Right", action: "Seek 30 s back / forward" },
                { keys: "Ctrl+Alt+Left / Right", action: "Seek 5 min back / forward" },
                { keys: "Ctrl+Shift+Left / Right", action: "Previous / next keyframe" },
                { keys: "D / F", action: "Previous / next frame" },
                { keys: "C / X", action: "Increase / decrease speed" },
                { keys: "Z", action: "Reset speed to 1.0x" },
                { keys: "G", action: "Jump to a time" },
                { keys: "Alt+A", action: "Cycle audio track" },
                { keys: "Alt+V", action: "Cycle video track" },
                { keys: "PgUp / PgDn", action: "Previous / next playlist item" }
            ]
        },
        {
            title: "A-B repeat",
            items: [
                { keys: "[", action: "Set starting point A" },
                { keys: "]", action: "Set ending point B" },
                { keys: "\\", action: "Start / stop A-B section repeat" },
                { keys: "B", action: "Toggle A-B repeat" },
                { keys: "Alt+[ / Alt+]", action: "Move point A / B 0.1 s forward" },
                { keys: "Ctrl+[ / Ctrl+]", action: "Move point A / B 0.1 s backward" },
                { keys: "Ctrl+Alt+[ / ]", action: "Move both points 0.1 s backward / forward" },
                { keys: "{ / }", action: "Reset point A / B" },
                { keys: "Alt+\\", action: "Repeat the marked A-B section" }
            ]
        },
        {
            title: "Audio",
            items: [
                { keys: "M", action: "Mute / unmute" },
                { keys: "Up / Down", action: "Volume up / down" },
                { keys: "Shift+Up / Down", action: "Volume up / down (master)" },
                { keys: "Shift+, / Shift+.", action: "Audio delay -0.1 s / +0.1 s" },
                { keys: "Shift+/", action: "Reset audio delay" }
            ]
        },
        {
            title: "Subtitles",
            items: [
                { keys: "L", action: "Add / select subtitles" },
                { keys: "Alt+L", action: "Cycle subtitle track" },
                { keys: "Alt+H", action: "Show / hide subtitles" },
                { keys: "Alt+O", action: "Load subtitle file" },
                { keys: "Ctrl+Alt+Y", action: "Reload subtitles" },
                { keys: ", / .", action: "Subtitle sync -0.5 s / +0.5 s" },
                { keys: "Alt+, / Alt+.", action: "Subtitle sync -50 s / +50 s" },
                { keys: "/", action: "Reset subtitle sync" },
                { keys: "Alt+PgUp / PgDown", action: "Increase / decrease font size" },
                { keys: "Alt+Up / Alt+Down", action: "Move subtitles up / down" },
                { keys: "Alt+Home", action: "Default subtitle position" },
                { keys: "Alt+B", action: "Toggle bold subtitles" },
                { keys: "Alt+Num+2 / 8", action: "Decrease / increase vertical spacing" },
                { keys: "Alt+Num+4 / 6", action: "Decrease / increase horizontal spacing" }
            ]
        },
        {
            title: "Video",
            items: [
                { keys: "E / W", action: "Brightness +1 / -1" },
                { keys: "T / R", action: "Contrast +1 / -1" },
                { keys: "U / Y", action: "Saturation +1 / -1" },
                { keys: "O / I", action: "Hue +1 / -1" },
                { keys: "Q", action: "Reset colour controls" },
                { keys: "Ctrl+Z", action: "Toggle horizontal flip" },
                { keys: "Ctrl+P", action: "Toggle vertical flip" },
                { keys: "Ctrl+I", action: "Cycle deinterlacing" },
                { keys: "Ctrl+F5", action: "Cycle aspect ratio" },
                { keys: "Alt+K", action: "Cycle screen rotation" }
            ]
        },
        {
            title: "Open / window",
            items: [
                { keys: "Ctrl+O", action: "Open file(s)" },
                { keys: "Ctrl+U", action: "Open URL" },
                { keys: "F2", action: "Open folder" },
                { keys: "F3", action: "Open file(s)" },
                { keys: "Ctrl+Y", action: "Reopen current / last item" },
                { keys: "F1", action: "About Lumaplay" },
                { keys: "F5", action: "Preferences" },
                { keys: "F6", action: "Playlist" },
                { keys: "F7", action: "Toggle control bar" },
                { keys: "Ctrl+T", action: "Toggle stay on top" },
                { keys: "Enter / F11", action: "Fullscreen" },
                { keys: "Escape", action: "Exit fullscreen" },
                { keys: "Tab", action: "Show playback information" },
                { keys: "Shift+Tab", action: "Show short playback information" }
            ]
        }
    ]

    contentItem: Flickable {
        contentWidth: width
        contentHeight: contentColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar {
            id: scrollBar
            policy: ScrollBar.AsNeeded
            background: Rectangle { color: "transparent" }
            contentItem: Rectangle {
                implicitWidth: 6
                radius: 3
                color: Theme.track
                opacity: scrollBar.pressed ? 1 : 0.6
            }
        }

        Column {
            id: contentColumn
            width: parent.width
            spacing: 4

            Text {
                text: "Keyboard shortcuts implemented by Lumaplay"
                color: Theme.textDim
                font.pixelSize: Theme.smallFontSize
                bottomPadding: 4
            }

            Repeater {
                model: dialog.sections

                delegate: Column {
                    id: sectionColumn
                    property var section: modelData
                    width: contentColumn.width
                    spacing: 2

                    Text {
                        text: sectionColumn.section.title
                        color: Theme.accent
                        font.pixelSize: Theme.fontSize
                        font.weight: Font.DemiBold
                        topPadding: 10
                        bottomPadding: 2
                    }

                    Repeater {
                        model: sectionColumn.section.items

                        delegate: Row {
                            id: entryRow
                            property var entry: modelData
                            width: contentColumn.width
                            spacing: 12

                            Text {
                                width: 170
                                text: entryRow.entry.keys
                                color: Theme.text
                                font.pixelSize: Theme.fontSize
                                font.family: "monospace"
                            }

                            Text {
                                width: entryRow.width - 182
                                text: entryRow.entry.action
                                color: Theme.textDim
                                font.pixelSize: Theme.fontSize
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }
}
