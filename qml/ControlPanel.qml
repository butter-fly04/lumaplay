import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Lumaplay
import "Util.js" as Util

// Floating "Control Panel" from the reference player: a compact, non-modal
// window with Audio / Video / Subtitle / Playback tabs, a master volume slider
// in its title bar and an A-B loop section.  The layout and palette follow the
// reference screenshots; the controls drive mpv where a direct property exists.
Popup {
    id: panel

    required property MpvObject player
    property var app
    property var playlistPanel
    property real volumeMaximum: 200
    property string captureDirectory: ""

    property int tab: 0
    property bool eqEnabled: false
    property bool soften: false
    property bool sharpen: false
    property bool deblock: false
    property bool repeat: false
    property bool shuffle: false

    property real brightness: 0
    property real contrast: 0
    property real saturation: 0
    property real hue: 0

    property bool subtitleVisible: true
    property int subtitleFontSize: 50
    property real subtitlePosition: 100
    property bool subtitleBold: true
    property real subtitleSpacingX: 0
    property int subtitleSpacingY: 0

    readonly property var subtitleTrackModel: {
        var out = ["No subtitles"]
        if (player) {
            var tracks = player.subtitleTracks
            for (var i = 0; i < tracks.length; ++i)
                out.push(subtitleTrackLabel(tracks[i]))
        }
        return out
    }

    readonly property int subtitleTrackIndex: {
        if (!player)
            return 0
        var tracks = player.subtitleTracks
        for (var i = 0; i < tracks.length; ++i) {
            if (tracks[i].selected)
                return i + 1
        }
        return 0
    }

    property real aPoint: -1
    property real bPoint: -1
    property string toastText: ""
    property real dragX: 0
    property real dragY: 0

    readonly property var eqFreqs: [60, 170, 310, 600, 1000, 3000, 6000, 12000, 14000, 16000]
    readonly property var eqFreqLabels: ["60", "170", "310", "600", "1K", "3K", "6K", "12K", "14K", "16K"]
    readonly property var eqPresets: ({
        "(Default)": [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        "Rock":      [5, 4, 3, 1, -1, -1, 1, 3, 4, 5],
        "Pop":       [-1, 2, 4, 5, 4, 2, 0, -1, -1, -1],
        "Jazz":      [4, 3, 1, 2, -1, -1, 0, 1, 3, 4],
        "Classical": [4, 3, 2, 1, -1, -1, 0, 2, 3, 4],
        "Vocal":     [-2, -1, 0, 2, 4, 4, 3, 1, 0, -1]
    })

    width: 430
    height: 320
    parent: Overlay.overlay
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: parent ? Math.round((parent.height - height) / 2) : 0
    padding: 0
    modal: false
    focus: false
    closePolicy: Popup.CloseOnEscape

    background: Rectangle {
        color: Theme.dialog
        border.color: Theme.menuBorder
        border.width: 1
    }

    onOpened: {
        loadState()
        syncSubtitleTrackCombo()
    }

    function readNum(name) {
        var v = parseFloat(player.getPropertyString(name))
        return isNaN(v) ? 0 : v
    }

    function readNumOr(name, fallback) {
        var v = parseFloat(player.getPropertyString(name))
        return isNaN(v) ? fallback : v
    }

    function subtitleTrackLabel(track) {
        var label = track.title && track.title.length > 0
                ? track.title
                : (track.filename && track.filename.length > 0
                   ? Util.fileTitle(track.filename)
                   : (track.lang && track.lang.length > 0
                      ? track.lang : "Subtitle " + track.id))
        if (track.lang && track.lang.length > 0
                && label.toLowerCase().indexOf(track.lang.toLowerCase()) < 0)
            label += " [" + track.lang + "]"
        if (track.forced)
            label += " (forced)"
        if (track.external)
            label += " (external)"
        return label
    }

    function syncSubtitleTrackCombo() {
        if (subtitleTrackBox)
            subtitleTrackBox.currentIndex = subtitleTrackIndex
    }

    function selectSubtitleIndex(index) {
        if (!player)
            return
        if (index <= 0) {
            if (app)
                app.disableSubtitles()
            else
                player.selectSubtitleTrack(-1)
            return
        }
        var tracks = player.subtitleTracks
        if (index - 1 >= tracks.length)
            return
        var track = tracks[index - 1]
        if (app)
            app.selectSubtitleTrack(track.id, subtitleTrackLabel(track))
        else
            player.selectSubtitleTrack(track.id)
    }

    function changeSubtitleFontSize(delta) {
        if (app)
            app.subtitleFontStep(delta)
        else
            player.setOption("sub-font-size", String(Math.round(readNumOr("sub-font-size", 50) + delta)))
        subtitleFontSize = Math.round(readNumOr("sub-font-size", 50))
    }

    function changeSubtitlePosition(delta) {
        if (app)
            app.subtitlePosStep(delta)
        else
            player.setOption("sub-pos", String(Util.clamp(readNumOr("sub-pos", 100) + delta, 0, 100)))
        subtitlePosition = readNumOr("sub-pos", 100)
    }

    function resetSubtitlePosition() {
        if (app)
            app.resetSubtitlePos()
        else
            player.setOption("sub-pos", "100")
        subtitlePosition = 100
    }

    function changeSubtitleSpacing(axis, delta) {
        var name = axis === "x" ? "sub-spacing" : "sub-line-spacing"
        if (app) {
            app.subtitleSpacingStep(axis, delta)
        } else {
            var v = readNumOr(name, 0) + delta
            if (axis === "x")
                v = Math.round(Util.clamp(v, -10, 10) * 10) / 10
            else
                v = Math.round(Util.clamp(v, -50, 50))
            player.setOption(name, String(v))
        }
        if (axis === "x")
            subtitleSpacingX = readNumOr("sub-spacing", 0)
        else
            subtitleSpacingY = Math.round(readNumOr("sub-line-spacing", 0))
    }

    function changeSubtitleDelay(delta) {
        if (app)
            app.subtitleDelayStep(delta)
        else
            player.setOption("sub-delay", String(readNum("sub-delay") + delta))
    }

    function resetSubtitleDelay() {
        if (app)
            app.resetSubtitleDelay()
        else
            player.setOption("sub-delay", "0")
    }

    function setSubtitleVisible(visible) {
        subtitleVisible = visible
        if (app)
            app.setSubtitlesVisible(visible)
        else
            player.setOption("sub-visibility", visible ? "yes" : "no")
    }

    function setSubtitleBold(bold) {
        subtitleBold = bold
        if (app)
            app.setSubtitleBold(bold)
        else
            player.setOption("sub-bold", bold ? "yes" : "no")
    }

    function loadState() {
        brightness = readNum("brightness")
        contrast = readNum("contrast")
        saturation = readNum("saturation")
        hue = readNum("hue")

        var a = player.getPropertyString("ab-loop-a")
        aPoint = (a.length === 0 || a === "no") ? -1 : parseFloat(a)
        var b = player.getPropertyString("ab-loop-b")
        bPoint = (b.length === 0 || b === "no") ? -1 : parseFloat(b)

        shuffle = player.getPropertyString("shuffle") === "yes"

        subtitleVisible = player.getPropertyString("sub-visibility") !== "no"
        subtitleFontSize = Math.round(readNumOr("sub-font-size", 50))
        subtitlePosition = readNumOr("sub-pos", 100)
        subtitleBold = player.getPropertyString("sub-bold") === "yes"
        subtitleSpacingX = readNumOr("sub-spacing", 0)
        subtitleSpacingY = Math.round(readNumOr("sub-line-spacing", 0))
    }

    function applyEqualizer() {
        if (!player)
            return
        if (!eqEnabled) {
            player.setOption("af", "")
            return
        }
        var parts = []
        for (var i = 0; i < eqFreqs.length; ++i) {
            var g = eqModel.get(i).gain
            if (Math.abs(g) > 0.01)
                parts.push("equalizer=f=" + eqFreqs[i] + ":t=q:w=1:g=" + g.toFixed(1))
        }
        player.setOption("af", parts.join(","))
    }

    function applyPreset(name) {
        var gains = eqPresets[name]
        if (!gains)
            return
        for (var i = 0; i < gains.length; ++i)
            eqModel.setProperty(i, "gain", gains[i])
        eqEnabled = true
        applyEqualizer()
    }

    function setVideoValue(prop, value) {
        var v = Math.round(value)
        switch (prop) {
        case "brightness": brightness = v; break
        case "contrast":   contrast = v; break
        case "saturation": saturation = v; break
        case "hue":        hue = v; break
        }
        player.setOption(prop, String(v))
    }

    function resetVideoValue(prop) {
        setVideoValue(prop, 0)
    }

    function applyVideoFilters() {
        setFilter("soften", soften, "gblur=sigma=1.0")
        setFilter("sharpen", sharpen, "unsharp=5:5:0.8")
        setFilter("deblock", deblock, "deblock=filter=strong")
    }

    function setFilter(name, on, spec) {
        if (on)
            player.command(["vf", "add", "@" + name + ":" + spec])
        else
            player.command(["vf", "remove", "@" + name])
    }

    function stepSpeed(delta) {
        var s = Math.round((player.speed + delta) * 10) / 10
        player.setSpeed(Util.clamp(s, 0.1, 4.0))
    }

    function setAPoint() {
        aPoint = player.position
        player.setOption("ab-loop-a", String(aPoint))
        if (bPoint >= 0)
            player.setOption("ab-loop-count", "inf")
    }

    function setBPoint() {
        bPoint = player.position
        player.setOption("ab-loop-b", String(bPoint))
        if (aPoint >= 0)
            player.setOption("ab-loop-count", "inf")
    }

    function clearAB() {
        aPoint = -1
        bPoint = -1
        player.setOption("ab-loop-a", "no")
        player.setOption("ab-loop-b", "no")
    }

    function capture() {
        var path = player.saveScreenshot(panel.captureDirectory)
        if (path.length === 0) {
            toast("Capture failed — folder is not writable")
            return
        }
        toast("Screenshot saved")
    }

    function toast(text) {
        toastText = text
        toastTimer.restart()
    }

    Timer {
        id: toastTimer
        interval: 2500
        onTriggered: panel.toastText = ""
    }

    ListModel {
        id: eqModel
        Component.onCompleted: {
            for (var i = 0; i < 10; ++i)
                append({ gain: 0 })
        }
    }

    Connections {
        target: panel.player
        function onSubtitleTracksChanged() {
            panel.syncSubtitleTrackCombo()
        }
    }

    Item {
        id: frame
        anchors.fill: parent

        // ---- title bar ----------------------------------------------------
        Item {
            id: titleBar
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: 34

            Rectangle {
                anchors.fill: parent
                color: Theme.titleBar
            }

            Text {
                anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                text: "Control Panel"
                color: Theme.text
                font.pixelSize: Theme.fontSize
                font.weight: Font.DemiBold
            }

            Row {
                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                spacing: 4

                VolumeSlider {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 64
                    value: panel.player.volume
                    maximum: panel.volumeMaximum
                    muted: panel.player.muted
                    onMoved: (v) => panel.player.volume = v
                }

                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    flat: true
                    buttonSize: 22
                    height: 22
                    iconSize: 14
                    icon: panel.player.muted || panel.player.volume <= 0
                          ? "icons/volume-mute.svg" : "icons/volume.svg"
                    tooltip: panel.player.muted ? "Unmute" : "Mute"
                    onClicked: panel.player.toggleMute()
                }

                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    flat: true
                    buttonSize: 22
                    height: 22
                    iconSize: 14
                    icon: "icons/close.svg"
                    tooltip: "Close"
                    onClicked: panel.close()
                }
            }

            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 1
                color: Theme.separator
            }

            DragHandler {
                target: null
                onActiveChanged: if (active) {
                    panel.dragX = panel.x
                    panel.dragY = panel.y
                }
                onTranslationChanged: {
                    if (!active || !panel.parent)
                        return
                    panel.x = Util.clamp(panel.dragX + activeTranslation.x,
                                         0, panel.parent.width - panel.width)
                    panel.y = Util.clamp(panel.dragY + activeTranslation.y,
                                         0, panel.parent.height - panel.height)
                }
            }
        }

        // ---- tab bar ------------------------------------------------------
        Item {
            id: tabBar
            anchors { left: parent.left; right: parent.right; top: titleBar.bottom }
            height: 32

            Rectangle {
                anchors.fill: parent
                color: Theme.bg
            }

            Row {
                anchors.fill: parent
                Repeater {
                    model: ["Audio", "Video", "Subtitle", "Playback"]
                    delegate: Item {
                        width: tabBar.width / 4
                        height: tabBar.height

                        Rectangle {
                            anchors.fill: parent
                            color: panel.tab === index ? Theme.dialog : "transparent"
                        }

                        Rectangle {
                            anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                            width: 1
                            color: Theme.separator
                        }

                        Text {
                            anchors.centerIn: parent
                            text: modelData
                            color: panel.tab === index ? Theme.text : Theme.textFaint
                            font.pixelSize: Theme.fontSize
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: panel.tab = index
                        }
                    }
                }
            }

            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 1
                color: Theme.separator
            }
        }

        // ---- content ------------------------------------------------------
        Item {
            anchors { left: parent.left; right: parent.right; top: tabBar.bottom; bottom: parent.bottom }

            // ================= Audio =================
            Item {
                anchors.fill: parent
                visible: panel.tab === 0

                PanelCheck {
                    id: eqCheck
                    x: 12
                    y: 8
                    text: "Equalizer"
                    checked: panel.eqEnabled
                    onToggled: {
                        panel.eqEnabled = checked
                        panel.applyEqualizer()
                    }
                }

                ComboBox {
                    id: presetBox
                    x: 118
                    y: 8
                    width: 148
                    height: 24
                    model: ["(Default)", "Rock", "Pop", "Jazz", "Classical", "Vocal"]
                    font.pixelSize: Theme.fontSize
                    palette.window: Theme.menu
                    palette.windowText: Theme.textDim
                    palette.base: Theme.menu
                    palette.text: Theme.textDim
                    palette.button: Theme.menu
                    palette.buttonText: Theme.textDim
                    palette.highlight: Theme.menuSelection
                    palette.highlightedText: Theme.accent

                    background: Rectangle {
                        color: Theme.menu
                        border.color: Theme.menuBorder
                        radius: 2
                    }

                    contentItem: Text {
                        leftPadding: 8
                        rightPadding: 20
                        text: presetBox.displayText
                        color: Theme.textDim
                        font.pixelSize: Theme.fontSize
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }

                    indicator: Text {
                        x: presetBox.width - width - 8
                        y: (presetBox.height - height) / 2
                        text: "▾"
                        color: Theme.textFaint
                        font.pixelSize: 12
                    }
                }

                PanelButton {
                    x: 272
                    y: 8
                    width: 64
                    height: 24
                    text: "Preset"
                    onClicked: panel.applyPreset(presetBox.currentText)
                }

                Row {
                    id: eqRow
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        bottom: parent.bottom
                        leftMargin: 16
                        rightMargin: 16
                        topMargin: 44
                        bottomMargin: 12
                    }
                    spacing: 0

                    Repeater {
                        model: eqModel
                        delegate: Item {
                            width: (eqRow.width - 45) / 10
                            height: eqRow.height

                            Text {
                                anchors { top: parent.top; horizontalCenter: parent.horizontalCenter }
                                text: panel.eqFreqLabels[index]
                                color: Theme.textFaint
                                font.pixelSize: 9
                            }

                            EqSlider {
                                id: eqSlider
                                anchors {
                                    top: parent.top
                                    topMargin: 15
                                    horizontalCenter: parent.horizontalCenter
                                }
                                width: 20
                                height: parent.height - 22
                                enabled: panel.eqEnabled
                                opacity: enabled ? 1.0 : 0.4

                                Binding {
                                    target: eqSlider
                                    property: "value"
                                    value: gain
                                    restoreMode: Binding.RestoreBindingOrValue
                                }

                                onMoved: eqModel.setProperty(index, "gain", value)
                                onPressedChanged: if (!pressed) panel.applyEqualizer()
                            }
                        }
                    }

                    Rectangle {
                        width: 1
                        height: parent.height - 20
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.separator
                    }

                    Item {
                        width: 44
                        height: eqRow.height

                        Text {
                            anchors { top: parent.top; horizontalCenter: parent.horizontalCenter }
                            text: "VOL"
                            color: Theme.textFaint
                            font.pixelSize: 9
                        }

                        EqSlider {
                            id: volSlider
                            anchors {
                                top: parent.top
                                topMargin: 15
                                horizontalCenter: parent.horizontalCenter
                            }
                            width: 20
                            height: parent.height - 40
                            from: 0
                            to: panel.volumeMaximum

                            Binding {
                                target: volSlider
                                property: "value"
                                value: panel.player.volume
                                restoreMode: Binding.RestoreBindingOrValue
                            }

                            onMoved: panel.player.volume = value
                        }

                        Text {
                            anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                            text: "MST"
                            color: Theme.textFaint
                            font.pixelSize: 9
                        }
                    }
                }
            }

            // ================= Video =================
            Item {
                anchors.fill: parent
                visible: panel.tab === 1

                Column {
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        leftMargin: 16
                        rightMargin: 16
                        topMargin: 12
                    }
                    spacing: 8

                    VideoRow {
                        label: "Brightness"
                        current: panel.brightness
                        onChanged: (v) => panel.setVideoValue("brightness", v)
                        onReset: panel.resetVideoValue("brightness")
                    }
                    VideoRow {
                        label: "Contrast"
                        current: panel.contrast
                        onChanged: (v) => panel.setVideoValue("contrast", v)
                        onReset: panel.resetVideoValue("contrast")
                    }
                    VideoRow {
                        label: "Saturation"
                        current: panel.saturation
                        onChanged: (v) => panel.setVideoValue("saturation", v)
                        onReset: panel.resetVideoValue("saturation")
                    }
                    VideoRow {
                        label: "Color"
                        current: panel.hue
                        onChanged: (v) => panel.setVideoValue("hue", v)
                        onReset: panel.resetVideoValue("hue")
                    }
                }

                Rectangle {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 52 }
                    height: 1
                    color: Theme.separator
                }

                Row {
                    anchors {
                        left: parent.left
                        leftMargin: 16
                        bottom: parent.bottom
                        bottomMargin: 12
                    }
                    spacing: 12

                    PanelCheck {
                        text: "Soften"
                        checked: panel.soften
                        onToggled: { panel.soften = checked; panel.applyVideoFilters() }
                    }
                    PanelCheck {
                        text: "Sharpen"
                        checked: panel.sharpen
                        onToggled: { panel.sharpen = checked; panel.applyVideoFilters() }
                    }
                    PanelCheck {
                        text: "Deblock"
                        checked: panel.deblock
                        onToggled: { panel.deblock = checked; panel.applyVideoFilters() }
                    }
                }

                PanelButton {
                    anchors {
                        right: parent.right
                        rightMargin: 16
                        bottom: parent.bottom
                        bottomMargin: 12
                    }
                    width: 80
                    height: 26
                    text: "Capture"
                    primary: true
                    onClicked: panel.capture()
                }
            }

            // ================= Subtitle =================
            Item {
                anchors.fill: parent
                visible: panel.tab === 2

                Column {
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        leftMargin: 16
                        rightMargin: 16
                        topMargin: 12
                    }
                    spacing: 8

                    Row {
                        width: parent.width
                        height: 28
                        spacing: 4

                        Text {
                            width: 48
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Track"
                            color: Theme.textDim
                            font.pixelSize: Theme.fontSize
                        }

                        ComboBox {
                            id: subtitleTrackBox
                            width: parent.width - 48 - 96 - 8
                            height: 26
                            anchors.verticalCenter: parent.verticalCenter
                            model: panel.subtitleTrackModel
                            currentIndex: 0
                            font.pixelSize: Theme.fontSize
                            palette.window: Theme.menu
                            palette.windowText: Theme.textDim
                            palette.text: Theme.textDim
                            palette.button: Theme.menu
                            palette.buttonText: Theme.textDim
                            palette.highlight: Theme.menuSelection
                            palette.highlightedText: Theme.accent

                            onActivated: (index) => panel.selectSubtitleIndex(index)

                            background: Rectangle {
                                color: Theme.menu
                                border.color: Theme.menuBorder
                                radius: 2
                            }

                            contentItem: Text {
                                leftPadding: 8
                                rightPadding: 20
                                text: subtitleTrackBox.displayText
                                color: Theme.textDim
                                font.pixelSize: Theme.fontSize
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideRight
                            }

                            indicator: Text {
                                x: subtitleTrackBox.width - width - 8
                                y: (subtitleTrackBox.height - height) / 2
                                text: "▾"
                                color: Theme.textFaint
                                font.pixelSize: 12
                            }
                        }

                        PanelButton {
                            width: 92
                            height: 26
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Load…"
                            onClicked: if (panel.app) panel.app.openSubtitleFile()
                        }
                    }

                    Row {
                        width: parent.width
                        height: 26
                        spacing: 12

                        PanelCheck {
                            text: "Show subtitles"
                            checked: panel.subtitleVisible
                            onToggled: panel.setSubtitleVisible(checked)
                        }

                        PanelButton {
                            width: 80
                            height: 26
                            text: "Reload"
                            onClicked: if (panel.app) panel.app.reloadSubtitles()
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Theme.separator
                    }

                    Row {
                        width: parent.width
                        height: 28
                        spacing: 4

                        Text {
                            width: 48
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Sync"
                            color: Theme.textDim
                            font.pixelSize: Theme.fontSize
                        }
                        PanelButton {
                            width: 64; height: 26; text: "-50 s"
                            onClicked: panel.changeSubtitleDelay(-50)
                        }
                        PanelButton {
                            width: 64; height: 26; text: "-0.5 s"
                            onClicked: panel.changeSubtitleDelay(-0.5)
                        }
                        PanelButton {
                            width: 64; height: 26; text: "Reset"
                            onClicked: panel.resetSubtitleDelay()
                        }
                        PanelButton {
                            width: 64; height: 26; text: "+0.5 s"
                            onClicked: panel.changeSubtitleDelay(0.5)
                        }
                        PanelButton {
                            width: 64; height: 26; text: "+50 s"
                            onClicked: panel.changeSubtitleDelay(50)
                        }
                    }

                    Row {
                        width: parent.width
                        height: 28
                        spacing: 4

                        Text {
                            width: 48
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Font"
                            color: Theme.textDim
                            font.pixelSize: Theme.fontSize
                        }
                        PanelButton {
                            width: 34; height: 26; text: "A−"
                            onClicked: panel.changeSubtitleFontSize(-2)
                        }
                        PanelButton {
                            width: 34; height: 26; text: "A+"
                            onClicked: panel.changeSubtitleFontSize(2)
                        }
                        Text {
                            width: 48
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter
                            text: String(panel.subtitleFontSize)
                            color: Theme.textDim
                            font.pixelSize: Theme.smallFontSize
                        }
                        Text {
                            width: 34
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Pos"
                            color: Theme.textDim
                            font.pixelSize: Theme.fontSize
                        }
                        PanelButton {
                            width: 34; height: 26; text: "↑"
                            onClicked: panel.changeSubtitlePosition(-2)
                        }
                        PanelButton {
                            width: 34; height: 26; text: "↓"
                            onClicked: panel.changeSubtitlePosition(2)
                        }
                        PanelButton {
                            width: 60; height: 26; text: "Default"
                            onClicked: panel.resetSubtitlePosition()
                        }
                    }

                    Row {
                        width: parent.width
                        height: 26
                        spacing: 4

                        Text {
                            width: 48
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Spacing"
                            color: Theme.textDim
                            font.pixelSize: Theme.fontSize
                        }
                        PanelButton {
                            width: 48; height: 26; text: "H −"
                            onClicked: panel.changeSubtitleSpacing("x", -1)
                        }
                        PanelButton {
                            width: 48; height: 26; text: "H +"
                            onClicked: panel.changeSubtitleSpacing("x", 1)
                        }
                        PanelButton {
                            width: 48; height: 26; text: "V −"
                            onClicked: panel.changeSubtitleSpacing("y", -2)
                        }
                        PanelButton {
                            width: 48; height: 26; text: "V +"
                            onClicked: panel.changeSubtitleSpacing("y", 2)
                        }
                        PanelCheck {
                            text: "Bold"
                            checked: panel.subtitleBold
                            onToggled: panel.setSubtitleBold(checked)
                        }
                    }

                    Text {
                        text: "Subtitle changes apply immediately and are remembered."
                        color: Theme.textFaint
                        font.pixelSize: Theme.smallFontSize
                        wrapMode: Text.WordWrap
                        width: parent.width
                    }
                }
            }

            // ================= Playback =================
            Item {
                anchors.fill: parent
                visible: panel.tab === 3

                Column {
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        leftMargin: 16
                        rightMargin: 16
                        topMargin: 16
                    }
                    spacing: 14

                    Row {
                        width: parent.width
                        height: 34
                        spacing: 6

                        PanelButton {
                            width: (parent.width - 18) / 4; height: 34
                            text: panel.player.paused ? "Play" : "Pause"
                            onClicked: panel.player.togglePause()
                        }
                        PanelButton {
                            width: (parent.width - 18) / 4; height: 34; text: "Stop"
                            onClicked: panel.player.stop()
                        }
                        PanelButton {
                            width: (parent.width - 18) / 4; height: 34; text: "Previous"
                            onClicked: if (panel.playlistPanel) panel.playlistPanel.playPrevious()
                        }
                        PanelButton {
                            width: (parent.width - 18) / 4; height: 34; text: "Next"
                            onClicked: if (panel.playlistPanel) panel.playlistPanel.playNext()
                        }
                    }

                    Row {
                        width: parent.width
                        height: 30
                        spacing: 8

                        Text {
                            width: 54
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Speed"
                            color: Theme.textDim
                            font.pixelSize: Theme.fontSize
                        }
                        PanelSlider {
                            id: speedSlider
                            width: parent.width - 54 - 54 - 76 - 24
                            anchors.verticalCenter: parent.verticalCenter
                            from: 0.25
                            to: 4.0
                            stepSize: 0.05
                            value: panel.player.speed
                            onMoved: panel.player.setSpeed(value)

                            // Follow external speed changes (hotkeys, Default)
                            // without fighting the user's drag.
                            Connections {
                                target: panel.player
                                function onSpeedChanged() {
                                    if (!speedSlider.pressed)
                                        speedSlider.value = panel.player.speed
                                }
                            }
                        }
                        Text {
                            width: 54
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            text: panel.player.speed.toFixed(2) + "×"
                            color: Theme.textDim
                            font.pixelSize: Theme.fontSize
                        }
                        PanelButton {
                            width: 76; height: 26; text: "Default"
                            anchors.verticalCenter: parent.verticalCenter
                            onClicked: panel.player.setSpeed(1.0)
                        }
                    }

                    Row {
                        width: parent.width
                        height: 26
                        spacing: 16

                        PanelCheck {
                            text: "Repeat playlist"
                            checked: panel.repeat
                            onToggled: panel.repeat = checked
                        }
                        PanelCheck {
                            text: "Shuffle"
                            checked: panel.shuffle
                            onToggled: {
                                panel.shuffle = checked
                                panel.player.setOption("shuffle", checked ? "yes" : "no")
                            }
                        }
                    }

                    Text {
                        text: "Playback controls"
                        color: Theme.textFaint
                        font.pixelSize: Theme.smallFontSize
                    }
                }
            }
        }

        // ---- toast --------------------------------------------------------
        Rectangle {
            visible: panel.toastText.length > 0
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: 10
            }
            width: toastLabel.implicitWidth + 20
            height: 26
            radius: 2
            color: "#aa000000"
            border.color: Theme.menuBorder
            z: 10

            Text {
                id: toastLabel
                anchors.centerIn: parent
                text: panel.toastText
                color: Theme.text
                font.pixelSize: Theme.smallFontSize
            }
        }
    }

    // ---- small reusable controls -----------------------------------------
    component PanelButton: Rectangle {
        id: pbtn

        property string text: ""
        property bool primary: false

        signal clicked()

        implicitWidth: 80
        implicitHeight: 26
        radius: 2
        color: pbtn.primary
             ? (mouse.pressed ? "#2a5cc0"
                : mouse.containsMouse ? Theme.controlAccentHover : Theme.controlAccent)
             : (mouse.pressed ? "#2c2c2c"
                : mouse.containsMouse ? "#565656" : "#444444")
        border.width: 1
        border.color: "#2a2a2a"

        Text {
            anchors.centerIn: parent
            text: pbtn.text
            color: pbtn.primary ? "#ffffff" : Theme.textDim
            font.pixelSize: Theme.fontSize
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pbtn.clicked()
        }
    }

    component PanelSlider: Slider {
        id: s

        from: -100
        to: 100
        stepSize: 1
        live: true
        implicitHeight: 18

        background: Item {
            x: 0
            y: (s.height - 3) / 2
            width: s.width
            height: 3

            Rectangle {
                anchors.fill: parent
                radius: 1.5
                color: Theme.track
            }
            Rectangle {
                width: Math.max(0, s.visualPosition * parent.width)
                height: parent.height
                radius: 1.5
                color: s.enabled ? Theme.controlAccent : Theme.textFaint
            }
        }

        handle: Rectangle {
            x: s.visualPosition * (s.width - width)
            y: (s.height - height) / 2
            width: 10
            height: 10
            radius: 5
            color: "#f0f0f0"
            border.color: "#1e1e1e"
            border.width: 1
        }
    }

    component EqSlider: Slider {
        id: es

        from: -12
        to: 12
        stepSize: 1
        live: true
        orientation: Qt.Vertical
        implicitWidth: 22
        implicitHeight: 120

        background: Item {
            x: (es.width - 3) / 2
            y: 0
            width: 3
            height: es.height

            Rectangle {
                anchors.fill: parent
                radius: 1.5
                color: Theme.track
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: Math.max(0, (1 - es.visualPosition) * parent.height)
                radius: 1.5
                color: es.enabled ? Theme.controlAccent : Theme.textFaint
            }
        }

        handle: Rectangle {
            x: (es.width - width) / 2
            y: es.visualPosition * (es.height - height)
            width: 10
            height: 10
            radius: 5
            color: "#f0f0f0"
            border.color: "#1e1e1e"
            border.width: 1
        }
    }

    component VideoRow: Row {
        id: vrow

        property string label: ""
        property real current: 0

        signal changed(real value)
        signal reset()

        width: parent ? parent.width : 0
        height: 30
        spacing: 8

        Text {
            width: 84
            anchors.verticalCenter: parent.verticalCenter
            text: vrow.label
            color: Theme.textDim
            font.pixelSize: Theme.fontSize
        }

        PanelSlider {
            id: vs
            width: vrow.width - 84 - 76 - 16
            anchors.verticalCenter: parent.verticalCenter
            from: -100
            to: 100

            Binding {
                target: vs
                property: "value"
                value: vrow.current
                restoreMode: Binding.RestoreBindingOrValue
            }

            onMoved: vrow.changed(value)
        }

        PanelButton {
            width: 76
            height: 24
            anchors.verticalCenter: parent.verticalCenter
            text: "Default"
            onClicked: vrow.reset()
        }
    }

    component TimeBox: Rectangle {
        id: tbox

        property string text: "00:00:00"

        signal clicked()

        implicitWidth: 68
        implicitHeight: 28
        color: Theme.panelRowAlt
        border.color: Theme.separator
        radius: 2

        Text {
            anchors.centerIn: parent
            text: tbox.text
            color: Theme.text
            font.pixelSize: Theme.fontSize
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: tbox.clicked()
        }
    }
}
