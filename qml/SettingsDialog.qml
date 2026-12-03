import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt.labs.platform as Platform
import Lumaplay

// Preferences, grouped into Playback / Video / Capture / Interface sections.
// Checkboxes use the same flat square style as the Control Panel.
Dialog {
    id: dialog

    property MpvObject player
    property string currentProfile: "potlike"
    property bool allowOveramp: true
    property bool seekPreview: false
    property bool previewCacheEnabled: false
    property bool rememberPosition: true
    property bool loadFolderSiblings: true
    property string captureDirectory: ""
    property bool localCacheEnabled: true
    property int localCacheMiB: 32
    property bool networkCacheEnabled: true
    property int networkCacheMiB: 32

    signal profileChanged(string name)
    signal overampChanged(bool enabled)
    signal browseCaptureRequested()

    // Pictures/Lumaplay is used when no capture folder is configured.
    readonly property string defaultCaptureDirectory: {
        var pictures = Platform.StandardPaths.writableLocation(
                    Platform.StandardPaths.PicturesLocation)
        return pictures.length > 0 ? pictures + "/Lumaplay" : "Lumaplay"
    }

    title: "Preferences"
    modal: true
    width: 500
    height: 620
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

    onOpened: {
        var names = ["potlike", "potlike-sharp", "hq", "hdr-simple"]
        var i = names.indexOf(currentProfile)
        profileBox.currentIndex = i >= 0 ? i : 0

        var sizes = [0, 16, 32, 64]
        var j = sizes.indexOf(localCacheMiB)
        localCacheCombo.currentIndex = j >= 0 ? j : 2
        var k = sizes.indexOf(networkCacheMiB)
        networkCacheCombo.currentIndex = k >= 0 ? k : 2
    }

    background: Rectangle {
        color: Theme.dialog
        border.color: Theme.menuBorder
        radius: 0
    }

    contentItem: ScrollView {
        id: scroll
        clip: true
        contentWidth: availableWidth
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ScrollBar.vertical.policy: ScrollBar.AsNeeded

        ColumnLayout {
            width: scroll.availableWidth - 36
            x: 18
            spacing: 8

            // ---- Playback -------------------------------------------------
            Text {
                Layout.topMargin: 18
                text: "PLAYBACK"
                color: Theme.accent
                font.pixelSize: Theme.smallFontSize
                font.letterSpacing: 1
            }

            PanelCheck {
                id: rememberBox
                Layout.fillWidth: true
                text: "Remember playback position"
                checked: dialog.rememberPosition
                onToggled: dialog.rememberPosition = checked
            }

            PanelCheck {
                id: overampBox
                Layout.fillWidth: true
                text: "Allow overamplification above 100 %"
                checked: dialog.allowOveramp
                onToggled: {
                    dialog.allowOveramp = checked
                    dialog.overampChanged(checked)
                }
            }

            PanelCheck {
                id: folderSiblingsBox
                Layout.fillWidth: true
                text: "Open files in the same folder in the default playlist"
                checked: dialog.loadFolderSiblings
                onToggled: dialog.loadFolderSiblings = checked
            }

            Text {
                text: "When unchecked, opening a file adds only that file to "
                      + "the Default tab. Applies the next time a file is opened."
                color: Theme.textFaint
                font.pixelSize: Theme.smallFontSize
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                PanelCheck {
                    id: localCacheBox
                    Layout.fillWidth: true
                    text: "Cache local files"
                    checked: dialog.localCacheEnabled
                    onToggled: dialog.localCacheEnabled = checked
                }

                FlatCombo {
                    id: localCacheCombo
                    Layout.preferredWidth: 112
                    enabled: dialog.localCacheEnabled
                    model: ["Default", "16 MiB", "32 MiB", "64 MiB"]

                    onActivated: dialog.localCacheMiB = [0, 16, 32, 64][currentIndex]
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                PanelCheck {
                    id: networkCacheBox
                    Layout.fillWidth: true
                    text: "Cache network streams"
                    checked: dialog.networkCacheEnabled
                    onToggled: dialog.networkCacheEnabled = checked
                }

                FlatCombo {
                    id: networkCacheCombo
                    Layout.preferredWidth: 112
                    enabled: dialog.networkCacheEnabled
                    model: ["Default", "16 MiB", "32 MiB", "64 MiB"]

                    onActivated: dialog.networkCacheMiB = [0, 16, 32, 64][currentIndex]
                }
            }

            Text {
                text: "Default uses mpv's built-in limits: up to 150 MiB forward "
                      + "and 50 MiB back. Unchecked means no cache at all for "
                      + "that source. Changes apply the next time a file is "
                      + "opened."
                color: Theme.textFaint
                font.pixelSize: Theme.smallFontSize
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.menuBorder
                Layout.topMargin: 2
                Layout.bottomMargin: 2
            }

            // ---- Video ----------------------------------------------------
            Text {
                text: "VIDEO"
                color: Theme.accent
                font.pixelSize: Theme.smallFontSize
                font.letterSpacing: 1
            }

            Text {
                text: "Rendering preset"
                color: Theme.textDim
                font.pixelSize: Theme.smallFontSize
            }

            FlatCombo {
                id: profileBox
                Layout.fillWidth: true
                model: ["potlike", "potlike-sharp", "hq", "hdr-simple"]

                onActivated: {
                    if (dialog.player)
                        dialog.player.applyProfile(currentText)
                    dialog.currentProfile = currentText
                    dialog.profileChanged(currentText)
                }
            }

            Text {
                text: "Presets live in mpv/mpv.conf and can be tuned there."
                color: Theme.textFaint
                font.pixelSize: Theme.smallFontSize
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.menuBorder
                Layout.topMargin: 2
                Layout.bottomMargin: 2
            }

            // ---- Capture --------------------------------------------------
            Text {
                text: "CAPTURE"
                color: Theme.accent
                font.pixelSize: Theme.smallFontSize
                font.letterSpacing: 1
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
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
                        text: dialog.captureDirectory.length > 0
                              ? dialog.captureDirectory
                              : dialog.defaultCaptureDirectory
                        color: dialog.captureDirectory.length > 0
                               ? Theme.text : Theme.textFaint
                        font.pixelSize: Theme.smallFontSize
                        elide: Text.ElideMiddle
                    }
                }

                SmallButton {
                    text: "Browse…"
                    width: 84
                    onClicked: dialog.browseCaptureRequested()
                }

                SmallButton {
                    text: "Clear"
                    width: 64
                    enabled: dialog.captureDirectory.length > 0
                    onClicked: dialog.captureDirectory = ""
                }
            }

            Text {
                text: "Screenshots taken from the Control Panel are saved here. "
                      + "Leave empty to use Pictures/Lumaplay."
                color: Theme.textFaint
                font.pixelSize: Theme.smallFontSize
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.menuBorder
                Layout.topMargin: 2
                Layout.bottomMargin: 2
            }

            // ---- Interface ------------------------------------------------
            Text {
                text: "INTERFACE"
                color: Theme.accent
                font.pixelSize: Theme.smallFontSize
                font.letterSpacing: 1
            }

            PanelCheck {
                id: seekPreviewBox
                Layout.fillWidth: true
                text: "Show a video preview when hovering the seek bar"
                checked: dialog.seekPreview
                onToggled: dialog.seekPreview = checked
            }

            PanelCheck {
                id: previewCacheBox
                Layout.fillWidth: true
                enabled: dialog.seekPreview
                text: "Faster thumbnail preview (uses more memory)"
                checked: dialog.previewCacheEnabled
                onToggled: dialog.previewCacheEnabled = checked
            }

            Text {
                text: "The thumbnail instance uses libmpv's default demuxer "
                      + "cache instead of disabling caching. Hovering becomes "
                      + "more responsive, but it will use noticeably more memory."
                color: Theme.textFaint
                font.pixelSize: Theme.smallFontSize
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                Layout.leftMargin: 26
            }

            PanelCheck {
                id: reducedMotionBox
                Layout.fillWidth: true
                text: "Reduce motion (set every animation token to zero)"
                checked: Theme.reducedMotion
                onToggled: Theme.reducedMotion = checked
            }

            Text {
                Layout.bottomMargin: 18
                text: "Renderer: OpenGL (libmpv render API) · Hardware decode: auto-safe"
                color: Theme.textFaint
                font.pixelSize: Theme.smallFontSize
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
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

        SmallButton {
            anchors {
                right: parent.right
                rightMargin: 12
                verticalCenter: parent.verticalCenter
            }
            width: 88
            text: "Close"
            onClicked: dialog.close()
        }
    }

    // ---- small flat button ------------------------------------------------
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

    // ---- flat combo box ---------------------------------------------------
    component FlatCombo: ComboBox {
        id: combo

        // The custom background is a plain Rectangle with no implicit height,
        // and Qt 6.8's Fusion content item has no implicit height either, so
        // without this the control collapses and clips its text. Qt 6.11
        // happens to derive a height on its own, which is why only the older
        // Ubuntu build showed the problem.
        implicitHeight: 30

        font.pixelSize: Theme.fontSize
        palette.window: Theme.controlBar
        palette.windowText: Theme.text
        palette.text: Theme.text
        palette.buttonText: Theme.text
        palette.highlight: Theme.accent
        palette.highlightedText: "#111111"

        background: Rectangle {
            color: Theme.controlBar
            border.color: Theme.menuBorder
            radius: 2
        }
    }
}
