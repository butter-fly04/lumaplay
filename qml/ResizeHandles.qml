import QtQuick

// Invisible edge/corner grips for the frameless window. Uses the compositor's
// interactive resize on both X11 and Wayland.
Item {
    id: handles

    property var windowRoot
    property bool active: true

    anchors.fill: parent
    visible: active
    z: 1000

    readonly property int grip: 6

    MouseArea {
        x: 0; y: handles.grip
        width: handles.grip; height: parent.height - 2 * handles.grip
        cursorShape: Qt.SizeHorCursor
        onPressed: handles.windowRoot.startSystemResize(Qt.LeftEdge)
    }
    MouseArea {
        anchors.right: parent.right
        y: handles.grip
        width: handles.grip; height: parent.height - 2 * handles.grip
        cursorShape: Qt.SizeHorCursor
        onPressed: handles.windowRoot.startSystemResize(Qt.RightEdge)
    }
    MouseArea {
        x: handles.grip; y: 0
        width: parent.width - 2 * handles.grip; height: handles.grip
        cursorShape: Qt.SizeVerCursor
        onPressed: handles.windowRoot.startSystemResize(Qt.TopEdge)
    }
    MouseArea {
        x: handles.grip; anchors.bottom: parent.bottom
        width: parent.width - 2 * handles.grip; height: handles.grip
        cursorShape: Qt.SizeVerCursor
        onPressed: handles.windowRoot.startSystemResize(Qt.BottomEdge)
    }
    MouseArea {
        width: handles.grip; height: handles.grip
        cursorShape: Qt.SizeFDiagCursor
        onPressed: handles.windowRoot.startSystemResize(Qt.TopLeftEdge)
    }
    MouseArea {
        anchors.right: parent.right
        width: handles.grip; height: handles.grip
        cursorShape: Qt.SizeBDiagCursor
        onPressed: handles.windowRoot.startSystemResize(Qt.TopRightEdge)
    }
    MouseArea {
        anchors.bottom: parent.bottom
        width: handles.grip; height: handles.grip
        cursorShape: Qt.SizeBDiagCursor
        onPressed: handles.windowRoot.startSystemResize(Qt.BottomLeftEdge)
    }
    MouseArea {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: handles.grip; height: handles.grip
        cursorShape: Qt.SizeFDiagCursor
        onPressed: handles.windowRoot.startSystemResize(Qt.BottomRightEdge)
    }
}
