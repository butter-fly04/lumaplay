import QtQuick
import QtQuick.Controls
import Lumaplay

// New playlist tab. The user picks one of three sources: an internal playlist
// stored by the app, a folder used as a playlist, or an external playlist file.
Dialog {
    id: dialog

    // "internal", "folder" or "external".
    property string kind: "internal"
    property string folderPath: ""
    property string playlistPath: ""

    signal browseRequested(string kind)
    signal createRequested(string name, string kind, string path)

    readonly property bool needsPath: kind !== "internal"
    readonly property string currentPath: kind === "folder" ? folderPath : playlistPath
    readonly property bool canCreate: !needsPath || currentPath.length > 0

    title: "New Playlist Tab"
    modal: true
    width: 500
    // Size to the content so the last description line is never clipped.
    height: contentColumn.implicitHeight + 40 + 46 + 32
    parent: Overlay.overlay
    x: parent ? (parent.width - width) / 2 : 0
    y: parent ? (parent.height - height) / 2 : 0
    closePolicy: Popup.CloseOnEscape

    palette.window: Theme.dialog
    palette.windowText: Theme.text
    palette.text: Theme.text
    palette.buttonText: Theme.text
    palette.button: Theme.controlBar
    palette.base: Theme.controlBar
    palette.highlight: Theme.accent
    palette.highlightedText: Theme.bg

    function setKind(value) {
        kind = value
        internalBox.checked = value === "internal"
        folderBox.checked = value === "folder"
        externalBox.checked = value === "external"
    }

    function openNew() {
        nameField.text = ""
        folderPath = ""
        playlistPath = ""
        setKind("internal")
        open()
    }

    onOpened: nameField.forceActiveFocus()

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

    background: Rectangle {
        color: Theme.dialog
        border.color: Theme.menuBorder
        radius: 0
    }

    contentItem: Item {
        Column {
            id: contentColumn
            anchors.fill: parent
            anchors.margins: 16
            spacing: 8

            Text {
                text: "Name"
                color: Theme.textDim
                font.pixelSize: Theme.smallFontSize
            }

            TextField {
                id: nameField
                width: parent.width
                height: 32
                placeholderText: "Playlist"
                color: Theme.text
                font.pixelSize: Theme.fontSize
                selectByMouse: true
                palette.window: Theme.controlBar
                palette.text: Theme.text
                palette.highlight: Theme.accent
                background: Rectangle {
                    color: Theme.controlBar
                    border.color: nameField.activeFocus ? Theme.accent : Theme.menuBorder
                    radius: 2
                }
            }

            Text {
                text: "SOURCE"
                color: Theme.accent
                font.pixelSize: Theme.smallFontSize
                font.letterSpacing: 1
            }

            PanelCheck {
                id: internalBox
                width: parent.width
                text: "Internal playlist"
                checked: true
                onToggled: {
                    if (checked)
                        dialog.setKind("internal")
                    else if (dialog.kind === "internal")
                        checked = true
                }
            }

            Text {
                x: 20
                text: "Stored by Lumaplay"
                color: Theme.textFaint
                font.pixelSize: Theme.smallFontSize
            }

            PanelCheck {
                id: folderBox
                width: parent.width
                text: "Local file navigator"
                onToggled: {
                    if (checked)
                        dialog.setKind("folder")
                    else if (dialog.kind === "folder")
                        checked = true
                }
            }

            Text {
                x: 20
                text: "Use a folder as a playlist"
                color: Theme.textFaint
                font.pixelSize: Theme.smallFontSize
            }

            PanelCheck {
                id: externalBox
                width: parent.width
                text: "External playlist"
                onToggled: {
                    if (checked)
                        dialog.setKind("external")
                    else if (dialog.kind === "external")
                        checked = true
                }
            }

            Text {
                x: 20
                text: "Use an .m3u, .m3u8 or .pls file"
                color: Theme.textFaint
                font.pixelSize: Theme.smallFontSize
            }

            Item {
                width: parent.width
                height: dialog.needsPath ? 32 : 0
                visible: dialog.needsPath

                Rectangle {
                    anchors { left: parent.left; right: browseButton.left; verticalCenter: parent.verticalCenter; rightMargin: 8 }
                    height: 30
                    radius: 2
                    color: Theme.controlBar
                    border.color: Theme.menuBorder

                    Text {
                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: 8
                            rightMargin: 8
                        }
                        text: dialog.currentPath.length > 0
                              ? dialog.currentPath
                              : (dialog.kind === "folder"
                                 ? "No folder selected"
                                 : "No playlist file selected")
                        color: dialog.currentPath.length > 0 ? Theme.text : Theme.textFaint
                        font.pixelSize: Theme.smallFontSize
                        elide: Text.ElideMiddle
                    }
                }

                SmallButton {
                    id: browseButton
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: 84
                    text: "Browse…"
                    onClicked: dialog.browseRequested(dialog.kind)
                }
            }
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

            SmallButton {
                width: 88
                text: "Cancel"
                onClicked: dialog.reject()
            }

            SmallButton {
                width: 88
                text: "Create"
                enabled: dialog.canCreate
                onClicked: {
                    var path = dialog.kind === "folder" ? dialog.folderPath
                             : dialog.kind === "external" ? dialog.playlistPath : ""
                    dialog.createRequested(nameField.text, dialog.kind, path)
                    dialog.accept()
                }
            }
        }
    }

    component SmallButton: Button {
        id: button

        implicitWidth: 78
        implicitHeight: 30

        background: Rectangle {
            radius: 2
            color: button.pressed ? Theme.pressed
                 : button.hovered ? Theme.hover
                 : Theme.controlBar
            border.color: Theme.menuBorder
        }

        contentItem: Text {
            text: button.text
            color: button.enabled ? Theme.text : Theme.textFaint
            font.pixelSize: Theme.fontSize
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
}
