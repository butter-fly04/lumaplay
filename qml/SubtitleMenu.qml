import QtQuick
import QtQuick.Controls
import QtQml.Models
import Lumaplay
import "Util.js" as Util

// Subtitle track picker, backed by mpv's track-list property. Used both as the
// "Add/Select Subtitles" submenu and as a standalone popup for the L hotkey.
AppMenu {
    id: menu

    property MpvObject player
    property var app

    title: "Add/Select Subtitles"

    signal loadRequested()

    readonly property bool hasSelectedTrack: {
        if (!player)
            return false
        var tracks = player.subtitleTracks
        for (var i = 0; i < tracks.length; ++i) {
            if (tracks[i].selected)
                return true
        }
        return false
    }

    function trackLabel(track) {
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

    MenuItem {
        text: "No subtitles"
        checkable: true
        checked: !menu.hasSelectedTrack
        onTriggered: if (menu.app) menu.app.disableSubtitles()
    }

    MenuSeparator {}

    Instantiator {
        model: menu.player ? menu.player.subtitleTracks : []

        delegate: MenuItem {
            property var track: modelData
            text: menu.trackLabel(track)
            checkable: true
            checked: track.selected
            onTriggered: {
                if (menu.app)
                    menu.app.selectSubtitleTrack(track.id, menu.trackLabel(track))
            }
        }

        onObjectAdded: (index, object) => menu.insertItem(index + 2, object)
        onObjectRemoved: (index, object) => menu.removeItem(object)
    }

    MenuSeparator {}

    MenuItem {
        text: "Load Subtitle… (Alt+O)"
        onTriggered: menu.loadRequested()
    }
}
