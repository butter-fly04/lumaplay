import QtQuick
import QtQuick.Controls
import QtQml.Models
import Lumaplay

// Audio track picker, backed by mpv's track-list property. Multi-language
// files and streams that expose several audio tracks (for example YouTube's
// dubbed languages) show up here as separate entries.
AppMenu {
    id: menu

    property MpvObject player
    property var app

    title: "Audio Track"

    readonly property bool hasSelectedTrack: {
        if (!player)
            return false
        var tracks = player.audioTracks
        for (var i = 0; i < tracks.length; ++i) {
            if (tracks[i].selected)
                return true
        }
        return false
    }

    function trackLabel(track) {
        var label = track.title && track.title.length > 0
                ? track.title
                : (track.lang && track.lang.length > 0
                   ? track.lang : "Audio " + track.id)
        if (track.lang && track.lang.length > 0
                && label.toLowerCase().indexOf(track.lang.toLowerCase()) < 0)
            label += " [" + track.lang + "]"
        if (track.channels > 0)
            label += " · " + track.channels + " ch"
        if (track.codec && track.codec.length > 0)
            label += " · " + track.codec.toUpperCase()
        return label
    }

    MenuItem {
        text: "No audio"
        checkable: true
        checked: !menu.hasSelectedTrack
        onTriggered: if (menu.app) menu.app.disableAudio()
    }

    MenuSeparator {}

    Instantiator {
        model: menu.player ? menu.player.audioTracks : []

        delegate: MenuItem {
            property var track: modelData
            text: menu.trackLabel(track)
            checkable: true
            checked: track.selected
            onTriggered: {
                if (menu.app)
                    menu.app.selectAudioTrack(track.id, menu.trackLabel(track))
            }
        }

        onObjectAdded: (index, object) => menu.insertItem(index + 2, object)
        onObjectRemoved: (index, object) => menu.removeItem(object)
    }
}
