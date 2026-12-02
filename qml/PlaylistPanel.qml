import QtQuick
import QtQuick.Controls
import Qt.labs.folderlistmodel
import Qt.labs.platform as Platform
import Lumaplay
import "Util.js" as Util

// Right-hand dock with the reference player's Browser and Playlist tabs.
// The Playlist tab hosts sub-tabs: the built-in internal playlist (always
// first, not closable) plus user-created internal, folder and external tabs.
Item {
    id: panel

    required property MpvObject player
    property int currentIndex: -1
    property int tab: 1          // 0 = Browser, 1 = Playlist
    property string searchText: ""
    property url homePath: "file://" + Platform.StandardPaths.writableLocation(
                               Platform.StandardPaths.HomeLocation)

    // Sibling files of the currently playing media are listed by name only.
    property string loadedDir: ""
    property url pendingCurrentFile: ""
    property bool populating: false
    // App-level repeat: advance through the active tab and wrap at the end.
    property bool repeatPlaylist: false
    // When true, opening a file fills the Default tab with its folder siblings.
    property bool loadFolderSiblings: true

    // Playlist sub-tabs. tabModel holds the metadata, tabModels the matching
    // ListModel for each tab (index-aligned).
    property int currentTab: 0
    property var activeModel: null
    property var tabModels: []

    readonly property int activeCount: activeModel ? activeModel.count : 0
    readonly property bool activeEditable: tabModel.count > 0
                                            && currentTab >= 0
                                            && currentTab < tabModel.count
                                            && tabModel.get(currentTab).kind === "internal"
    // Used by the window to disable global hotkeys while the user is typing.
    readonly property bool searchHasFocus: searchField.activeFocus

    signal closeRequested()
    signal addRequested()
    signal newTabRequested()
    signal stateChanged(string json)
    signal fileActivated(url fileUrl)

    width: Theme.panelWidth

    ListModel { id: tabModel }

    Component { id: listModelComponent; ListModel {} }

    Timer {
        id: saveTimer
        interval: 300
        repeat: false
        onTriggered: panel.stateChanged(panel.serialize())
    }

    // The directory listing is lazy: it only feeds the playlist model with
    // names/URLs, never loads the media files themselves.
    FolderListModel {
        id: siblingModel
        folder: panel.loadedDir
        nameFilters: Util.MEDIA_FILTERS
        showDirs: false
        showFiles: true
        showDotAndDotDot: false
        sortField: FolderListModel.Name
        onStatusChanged: {
            // FolderListModel can report Ready once with an empty list and
            // then scan again; only populate once files are actually present.
            if (status === FolderListModel.Ready && panel.populating && count > 0)
                panel.populateFromSiblings()
        }
    }

    // ---- sub-tab management ----------------------------------------------

    function scheduleSave() {
        saveTimer.restart()
    }

    function addTab(name, kind, path, select) {
        var model = listModelComponent.createObject(panel)
        tabModel.append({ name: name, kind: kind, path: path })
        tabModels.push(model)
        if (select)
            selectTab(tabModel.count - 1)
        return tabModel.count - 1
    }

    // Called by the New Playlist Tab dialog.
    function createTab(name, kind, path) {
        var value = (kind === "folder" || kind === "external") ? kind : "internal"
        var label = String(name).trim()
        if (label.length === 0)
            label = value === "folder" ? "Folder" : "Playlist"
        var url = ""
        if (value !== "internal") {
            var parsed = PlaylistTools.toUrl(String(path))
            url = parsed.toString()
            if (url.length === 0)
                return
        }
        var index = addTab(label, value, url, true)
        refreshTab(index)
        scheduleSave()
    }

    function closeTab(i) {
        if (i <= 0 || i >= tabModel.count)
            return
        var model = tabModels[i]
        tabModels.splice(i, 1)
        tabModel.remove(i)
        if (currentTab > i)
            --currentTab
        else if (currentTab === i)
            currentTab = Math.min(i, tabModel.count - 1)
        if (currentTab < 0)
            currentTab = 0
        activeModel = tabModels[currentTab]
        if (model)
            model.destroy()
        searchText = ""
        syncCurrentIndex()
        scheduleSave()
    }

    function selectTab(i) {
        if (i < 0 || i >= tabModel.count)
            return
        currentTab = i
        activeModel = tabModels[i]
        searchText = ""
        syncCurrentIndex()
        scheduleSave()
    }

    function refreshTab(i) {
        if (i < 0 || i >= tabModel.count)
            return
        var meta = tabModel.get(i)
        var model = tabModels[i]
        if (!model || meta.kind === "internal")
            return
        model.clear()
        var entries = meta.kind === "folder"
            ? PlaylistTools.listFolder(meta.path)
            : PlaylistTools.readPlaylist(meta.path)
        // The helpers return { url, title }; ListModel entries use fileUrl.
        for (var j = 0; j < entries.length; ++j) {
            var entry = entries[j] || {}
            var url = String(entry.url || "")
            if (url.length === 0)
                continue
            model.append({ fileUrl: url,
                           title: String(entry.title || Util.fileTitle(url)) })
        }
        if (model === activeModel)
            syncCurrentIndex()
    }

    function syncCurrentIndex() {
        currentIndex = -1
        var model = activeModel
        var target = String(panel.player.currentFile)
        if (!model || target.length === 0)
            return
        for (var i = 0; i < model.count; ++i) {
            if (model.get(i).fileUrl === target) {
                currentIndex = i
                return
            }
        }
    }

    // ---- persistence ------------------------------------------------------

    function serialize() {
        var tabs = []
        for (var i = 0; i < tabModel.count; ++i) {
            var meta = tabModel.get(i)
            var data = { name: meta.name, kind: meta.kind, path: meta.path }
            if (meta.kind === "internal") {
                var items = []
                var model = tabModels[i]
                for (var j = 0; j < model.count; ++j) {
                    var item = model.get(j)
                    items.push({ url: item.fileUrl, title: item.title })
                }
                data.items = items
            }
            tabs.push(data)
        }
        return JSON.stringify({ tabs: tabs, current: currentTab })
    }

    function loadState(json) {
        for (var i = 0; i < tabModels.length; ++i) {
            if (tabModels[i])
                tabModels[i].destroy()
        }
        tabModels = []
        tabModel.clear()

        var data = null
        if (json && json.length > 0) {
            try {
                data = JSON.parse(json)
            } catch (error) {
                data = null
            }
        }
        var list = (data && data.tabs) ? data.tabs : []
        for (var k = 0; k < list.length; ++k) {
            var entry = list[k] || {}
            var kind = (entry.kind === "folder" || entry.kind === "external")
                    ? entry.kind : "internal"
            var index = addTab(String(entry.name || "Playlist"), kind,
                               String(entry.path || ""), false)
            if (kind === "internal" && entry.items) {
                var model = tabModels[index]
                for (var q = 0; q < entry.items.length; ++q) {
                    var item = entry.items[q] || {}
                    var url = String(item.url || "")
                    if (url.length === 0)
                        continue
                    model.append({ fileUrl: url,
                                   title: String(item.title || Util.fileTitle(url)) })
                }
            }
        }
        if (tabModel.count === 0)
            addTab("Default", "internal", "", false)
        for (var r = 0; r < tabModel.count; ++r)
            refreshTab(r)

        var current = (data && typeof data.current === "number") ? data.current : 0
        selectTab((current >= 0 && current < tabModel.count) ? current : 0)
    }

    // ---- default internal playlist ---------------------------------------

    function loadDirectory(url) {
        panel.pendingCurrentFile = url
        if (!panel.loadFolderSiblings) {
            // Only the opened file joins the Default tab; no folder scan.
            panel.populating = false
            panel.loadedDir = ""
            var model = tabModels.length > 0 ? tabModels[0] : null
            if (model) {
                var value = String(url)
                var known = false
                for (var i = 0; i < model.count; ++i) {
                    if (String(model.get(i).fileUrl) === value) {
                        known = true
                        break
                    }
                }
                if (!known)
                    model.append({ fileUrl: value, title: Util.fileTitle(value) })
                if (model === activeModel)
                    syncCurrentIndex()
                scheduleSave()
            }
            return
        }
        var dir = Util.directoryOf(url)
        if (panel.loadedDir === dir) {
            // Same folder but the list is empty: rebuild from the current model.
            if (siblingModel.status === FolderListModel.Ready
                    && tabModels.length > 0 && tabModels[0].count === 0)
                panel.populateFromSiblings()
            else
                panel.syncCurrentIndex()
            return
        }
        // A different folder: repoint the model and wait for its scan to
        // finish. Clear before assigning loadedDir: the model can reach Ready
        // synchronously, and populateFromSiblings() would otherwise be undone
        // by a trailing clear.
        panel.populating = true
        clearDefault()
        panel.loadedDir = dir
    }

    function populateFromSiblings() {
        panel.populating = false
        clearDefault()
        var model = tabModels[0]
        for (var i = 0; i < siblingModel.count; ++i) {
            var url = String(siblingModel.get(i, "fileUrl"))
            model.append({ fileUrl: url, title: Util.fileTitle(url) })
        }
        syncCurrentIndex()
        scheduleSave()
    }

    function clearDefault() {
        var model = tabModels.length > 0 ? tabModels[0] : null
        if (!model)
            return
        model.clear()
        if (model === activeModel)
            currentIndex = -1
    }

    // ---- item helpers -----------------------------------------------------

    // Browser/Open actions land in the active internal tab, or in the built-in
    // default tab when a read-only tab is selected.
    function targetModel() {
        if (activeEditable && activeModel)
            return activeModel
        return tabModels.length > 0 ? tabModels[0] : null
    }

    function addFile(url) {
        if (url === undefined || url === null)
            return
        var value = String(url)
        if (value.length === 0 || value === "undefined")
            return
        var model = targetModel()
        if (!model)
            return
        model.append({ fileUrl: value, title: Util.fileTitle(value) })
        scheduleSave()
    }

    function addUrls(urls) {
        for (var i = 0; i < urls.length; ++i)
            addFile(urls[i])
    }

    function addAndPlay(url) {
        var model = targetModel()
        if (!model)
            return
        addFile(url)
        playModelIndex(model, model.count - 1)
    }

    function playModelIndex(model, i) {
        if (!model || i < 0 || i >= model.count)
            return
        if (model === activeModel)
            currentIndex = i
        player.loadFile(model.get(i).fileUrl)
    }

    function playIndex(i) {
        playModelIndex(activeModel, i)
    }

    function playNext() {
        if (!activeModel || activeModel.count === 0)
            return
        var next = currentIndex < 0 ? 0 : (currentIndex + 1) % activeModel.count
        playModelIndex(activeModel, next)
    }

    function playPrevious() {
        if (!activeModel || activeModel.count === 0)
            return
        var previous = currentIndex <= 0 ? activeModel.count - 1 : currentIndex - 1
        playModelIndex(activeModel, previous)
    }

    // Called when mpv finishes a file. A natural end (EOF, reason 0) always
    // advances within the active tab; repeat decides whether the last entry
    // wraps back to the first or playback stops.
    function handleEndFile(reason) {
        if (reason !== 0)
            return
        var model = activeModel
        if (!model || model.count === 0)
            return
        // Find the finished file in the active tab instead of trusting a
        // possibly stale selection (e.g. when it was opened from the dialog).
        var target = String(panel.player.currentFile)
        var index = -1
        for (var i = 0; i < model.count; ++i) {
            if (String(model.get(i).fileUrl) === target) {
                index = i
                break
            }
        }
        if (index < 0)
            return
        var next = index + 1
        if (next >= model.count) {
            if (!repeatPlaylist)
                return
            next = 0
        }
        playModelIndex(model, next)
    }

    function removeIndex(i) {
        if (!activeEditable || !activeModel || i < 0 || i >= activeModel.count)
            return
        activeModel.remove(i)
        if (currentIndex === i)
            currentIndex = -1
        else if (currentIndex > i)
            --currentIndex
        scheduleSave()
    }

    function moveIndex(from, to) {
        if (!activeEditable || !activeModel)
            return
        if (from < 0 || from >= activeModel.count || to < 0 || to >= activeModel.count || from === to)
            return
        var item = activeModel.get(from)
        activeModel.remove(from)
        activeModel.insert(to, { fileUrl: item.fileUrl, title: item.title })
        if (currentIndex === from)
            currentIndex = to
        else if (from < currentIndex && to >= currentIndex)
            --currentIndex
        else if (from > currentIndex && to <= currentIndex)
            ++currentIndex
        scheduleSave()
    }

    function sortByTitle() {
        if (!activeEditable || !activeModel)
            return
        var model = activeModel
        var n = model.count
        for (var i = 0; i < n; ++i) {
            for (var j = 0; j < n - 1 - i; ++j) {
                var a = model.get(j)
                var b = model.get(j + 1)
                if (a.title.toLowerCase() > b.title.toLowerCase()) {
                    model.set(j, b)
                    model.set(j + 1, a)
                }
            }
        }
        syncCurrentIndex()
        scheduleSave()
    }

    function activateBrowserItem(fileUrl, isDir) {
        if (isDir) {
            folderModel.folder = fileUrl
        } else {
            addFile(fileUrl)
            var model = targetModel()
            playModelIndex(model, model.count - 1)
            fileActivated(fileUrl)
        }
    }

    function openFolder(url) {
        tab = 0
        folderModel.folder = url
    }

    // ---- chrome -----------------------------------------------------------

    Rectangle {
        anchors.fill: parent
        color: Theme.panel
    }

    Rectangle {
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
        width: 1
        color: Theme.controlBarBorder
    }

    // Keep clicks on empty panel space from reaching the video surface below
    // (which would toggle playback). Declared before the panel content.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
    }

    Item {
        id: header
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: Theme.panelHeaderHeight

        Rectangle {
            anchors.fill: parent
            color: Theme.panelHeader
        }

        Row {
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            Repeater {
                model: ["Browser", "Playlist"]
                delegate: Item {
                    width: 86
                    height: header.height
                    Text {
                        anchors.centerIn: parent
                        text: modelData
                        color: panel.tab === index ? Theme.text : Theme.textDim
                        font.pixelSize: Theme.fontSize
                        font.weight: panel.tab === index ? Font.DemiBold : Font.Normal
                    }
                    Rectangle {
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        height: 2
                        color: Theme.accent
                        visible: panel.tab === index
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.tab = index
                    }
                }
            }
        }

        IconButton {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: 2 }
            icon: "icons/close.svg"
            tooltip: "Close panel"
            buttonSize: 30
            iconSize: 14
            onClicked: panel.closeRequested()
        }
    }

    // ---- playlist sub-tabs ------------------------------------------------

    Item {
        id: subTabBar
        anchors { left: parent.left; right: parent.right; top: header.bottom }
        height: 26
        visible: panel.tab === 1

        Rectangle {
            anchors.fill: parent
            color: Theme.panelHeader
        }

        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 1
            color: Theme.controlBarBorder
        }

        Flickable {
            id: tabFlick
            anchors { left: parent.left; right: plusButton.left; top: parent.top; bottom: parent.bottom }
            contentWidth: tabsRow.width
            contentHeight: height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.HorizontalFlick

            Row {
                id: tabsRow
                height: tabFlick.height

                Repeater {
                    model: tabModel
                    delegate: Item {
                        width: 74
                        height: tabsRow.height

                        Rectangle {
                            anchors.fill: parent
                            color: index === panel.currentTab ? Theme.panel
                                 : tabMouse.containsMouse ? Theme.hover
                                 : "transparent"
                        }

                        Rectangle {
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                            height: 2
                            color: Theme.accent
                            visible: index === panel.currentTab
                        }

                        MouseArea {
                            id: tabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            onClicked: panel.selectTab(index)
                        }

                        Text {
                            anchors {
                                left: parent.left
                                right: closeButton.left
                                verticalCenter: parent.verticalCenter
                                leftMargin: 6
                                rightMargin: 2
                            }
                            text: name
                            color: index === panel.currentTab ? Theme.text : Theme.textDim
                            font.pixelSize: Theme.smallFontSize
                            font.weight: index === panel.currentTab ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                        }

                        IconButton {
                            id: closeButton
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: 1 }
                            visible: index > 0
                            icon: "icons/close.svg"
                            tooltip: "Close tab"
                            buttonSize: 18
                            iconSize: 9
                            onClicked: panel.closeTab(index)
                        }
                    }
                }
            }
        }

        IconButton {
            id: plusButton
            anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: 2 }
            icon: "icons/plus.svg"
            tooltip: "New playlist tab"
            buttonSize: 22
            iconSize: 12
            onClicked: panel.newTabRequested()
        }
    }

    // ---- Browser tab ------------------------------------------------------
    FolderListModel {
        id: folderModel
        folder: panel.homePath
        showDirs: true
        showFiles: true
        showHidden: false
        showDotAndDotDot: false
        sortField: FolderListModel.Name
    }

    Column {
        anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: footer.top }
        visible: panel.tab === 0

        Item {
            width: parent.width
            height: 30

            IconButton {
                anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 2 }
                icon: "icons/chevron-up.svg"
                tooltip: "Parent folder"
                buttonSize: 26
                iconSize: 14
                enabled: folderModel.parentFolder !== ""
                onClicked: folderModel.folder = folderModel.parentFolder
            }

            Text {
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 32; rightMargin: 8 }
                text: folderModel.folder
                color: Theme.textDim
                font.pixelSize: Theme.smallFontSize
                elide: Text.ElideLeft
            }
        }

        ListView {
            id: browserView
            width: parent.width
            height: parent.height - 30
            clip: true
            model: folderModel
            ScrollBar.vertical: ScrollBar {
                id: browserScroll
                contentItem: Rectangle {
                    implicitWidth: 6
                    radius: 3
                    color: Theme.track
                    opacity: browserScroll.pressed ? 1 : 0.6
                }
            }

            delegate: Rectangle {
                width: browserView.width
                height: Theme.panelRowHeight
                color: browserMouse.containsMouse ? Theme.hover
                     : (index % 2 ? Theme.panel : Theme.panelRowAlt)

                readonly property bool isMusic: {
                    var n = fileName.toLowerCase()
                    return n.endsWith(".mp3") || n.endsWith(".flac") || n.endsWith(".wav")
                        || n.endsWith(".m4a") || n.endsWith(".ogg") || n.endsWith(".opus")
                }

                Row {
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 6; rightMargin: 6 }
                    spacing: 6
                    Image {
                        width: 15; height: 15
                        source: fileIsDir ? "icons/folder.svg" : (parent.parent.isMusic ? "icons/music.svg" : "icons/video.svg")
                        sourceSize: Qt.size(15, 15)
                    }
                    Text {
                        width: parent.width - 27
                        text: fileName
                        color: Theme.text
                        font.pixelSize: Theme.fontSize
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    id: browserMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: panel.activateBrowserItem(fileUrl, fileIsDir)
                }
            }
        }
    }

    // ---- Playlist tab -----------------------------------------------------
    ListView {
        id: playlistView
        anchors { left: parent.left; right: parent.right; top: subTabBar.bottom; bottom: footer.top }
        visible: panel.tab === 1
        clip: true
        model: panel.activeModel
        ScrollBar.vertical: ScrollBar {
            id: playlistScroll
            contentItem: Rectangle {
                implicitWidth: 6
                radius: 3
                color: Theme.track
                opacity: playlistScroll.pressed ? 1 : 0.6
            }
        }

        delegate: Rectangle {
            readonly property bool matches: panel.searchText.length === 0
                || title.toLowerCase().indexOf(panel.searchText.toLowerCase()) >= 0

            width: playlistView.width
            height: matches ? Theme.panelRowHeight : 0
            visible: matches
            color: index === panel.currentIndex ? Theme.selected
                 : itemMouse.containsMouse ? Theme.hover
                 : (index % 2 ? Theme.panel : Theme.panelRowAlt)

            Row {
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 6; rightMargin: 8 }
                spacing: 6
                Text {
                    width: 26
                    text: (index + 1 < 10 ? "0" : "") + (index + 1)
                    color: index === panel.currentIndex ? Theme.accent : Theme.textFaint
                    font.pixelSize: Theme.smallFontSize
                    font.family: "monospace"
                }
                Text {
                    width: parent.width - 38
                    text: title
                    color: index === panel.currentIndex ? Theme.text : Theme.textDim
                    font.pixelSize: Theme.fontSize
                    elide: Text.ElideRight
                }
            }

            MouseArea {
                id: itemMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: panel.currentIndex = index
                onDoubleClicked: panel.playIndex(index)
            }
        }
    }

    // ---- Footer -----------------------------------------------------------
    Item {
        id: footer
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Theme.panelFooterHeight

        Rectangle {
            anchors.fill: parent
            color: Theme.panelHeader
        }

        Row {
            anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
            spacing: 0
            IconButton {
                icon: "icons/chevron-up.svg"
                tooltip: "Move up"
                buttonSize: 28; iconSize: 14
                enabled: panel.activeEditable && panel.currentIndex > 0
                onClicked: panel.moveIndex(panel.currentIndex, panel.currentIndex - 1)
            }
            IconButton {
                icon: "icons/chevron-down.svg"
                tooltip: "Move down"
                buttonSize: 28; iconSize: 14
                enabled: panel.activeEditable && panel.currentIndex >= 0
                         && panel.currentIndex < panel.activeCount - 1
                onClicked: panel.moveIndex(panel.currentIndex, panel.currentIndex + 1)
            }
            IconButton {
                icon: "icons/sort.svg"
                tooltip: "Sort by title"
                buttonSize: 28; iconSize: 14
                enabled: panel.activeEditable && panel.activeCount > 1
                onClicked: panel.sortByTitle()
            }
        }

        Row {
            anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
            spacing: 4

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 88
                height: 22
                radius: 2
                color: Theme.controlBar
                border.color: searchField.activeFocus ? Theme.accent : Theme.menuBorder

                TextInput {
                    id: searchField
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text
                    font.pixelSize: Theme.smallFontSize
                    clip: true
                    selectByMouse: true
                    onTextChanged: panel.searchText = text
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 6
                    visible: searchField.text.length === 0
                    text: "Search"
                    color: Theme.textFaint
                    font.pixelSize: Theme.smallFontSize
                }
            }

            TextButton {
                anchors.verticalCenter: parent.verticalCenter
                text: "ADD"
                enabled: panel.activeEditable
                onClicked: panel.addRequested()
            }

            TextButton {
                anchors.verticalCenter: parent.verticalCenter
                text: "DEL"
                enabled: panel.activeEditable && panel.currentIndex >= 0
                onClicked: panel.removeIndex(panel.currentIndex)
            }
        }
    }
}
