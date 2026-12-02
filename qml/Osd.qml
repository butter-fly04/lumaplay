import QtQuick
import Lumaplay

// Transient on-screen feedback (volume/seek/speed/A-B) in the reference
// player's style: large blue text in the top-left corner of the video area.
Item {
    id: osd
    anchors.fill: parent
    visible: opacity > 0
    opacity: 0

    property string message: ""
    // Space reserved above the text for the title bar (zero in fullscreen).
    property int topInset: 0

    function show(text, ms) {
        message = text
        opacity = 1
        timer.interval = ms || 1200
        timer.restart()
    }

    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

    Timer {
        id: timer
        interval: 1200
        onTriggered: osd.opacity = 0
    }

    Text {
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            leftMargin: 24
            rightMargin: 24
            topMargin: osd.topInset + 16
        }
        text: osd.message
        color: Theme.osdText
        font.pixelSize: Theme.largeFontSize + 4
        font.weight: Font.DemiBold
        wrapMode: Text.WordWrap
    }
}
