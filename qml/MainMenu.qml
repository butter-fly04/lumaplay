import QtQuick
import QtQuick.Controls
import Lumaplay

// Main application menu, modelled on the reference player's two-column menu
// but implemented as an original single-column dark menu with submenus.
// Modal so that a click outside the menu closes it without also reaching the
// video surface and toggling playback.
//
// Submenus are intentionally shallow: only actions that are implemented are
// listed. Detailed layouts can be filled in once the reference screenshots are
// available.
AppMenu {
    id: menu

    property MpvObject player
    // The window; used for actions that need its state or dialogs.
    property var app

    signal playPauseRequested()
    signal openRequested()
    signal urlRequested()
    signal folderRequested()
    signal playlistRequested()
    signal settingsRequested()
    signal hotkeysRequested()
    signal aboutRequested()
    signal exitRequested()
    signal fullscreenRequested()

    modal: true
    Overlay.modal: Rectangle { color: "transparent" }

    MenuItem { text: "Open File(s)…"; onTriggered: menu.openRequested() }
    MenuItem { text: "Open URL…"; onTriggered: menu.urlRequested() }
    MenuItem { text: "Open Folder…"; onTriggered: menu.folderRequested() }
    MenuItem { text: "Reopen Current/Last Item"; onTriggered: if (menu.app) menu.app.reopenLast() }
    MenuItem { text: "Close Playback"; onTriggered: if (menu.player) menu.player.stop() }

    MenuSeparator {}

    AppMenu {
        title: "Playback"
        MenuItem { text: "Play / Pause"; onTriggered: menu.playPauseRequested() }
        MenuItem { text: "Stop"; onTriggered: if (menu.player) menu.player.stop() }
        MenuSeparator {}
        MenuItem { text: "Seek Back 5 s"; onTriggered: if (menu.app) menu.app.seekRelative(-5) }
        MenuItem { text: "Seek Forward 5 s"; onTriggered: if (menu.app) menu.app.seekRelative(5) }
        MenuItem { text: "Seek Back 30 s"; onTriggered: if (menu.app) menu.app.seekRelative(-30) }
        MenuItem { text: "Seek Forward 30 s"; onTriggered: if (menu.app) menu.app.seekRelative(30) }
        MenuItem { text: "Seek Back 60 s"; onTriggered: if (menu.app) menu.app.seekRelative(-60) }
        MenuItem { text: "Seek Forward 60 s"; onTriggered: if (menu.app) menu.app.seekRelative(60) }
        MenuItem { text: "Jump to Time…"; onTriggered: if (menu.app) menu.app.openJumpDialog() }
        MenuSeparator {}
        MenuItem { text: "Previous Frame"; onTriggered: if (menu.app) menu.app.stepFrame(-1) }
        MenuItem { text: "Next Frame"; onTriggered: if (menu.app) menu.app.stepFrame(1) }
        MenuItem { text: "Previous Keyframe"; onTriggered: if (menu.app) menu.app.seekKeyframe(-1) }
        MenuItem { text: "Next Keyframe"; onTriggered: if (menu.app) menu.app.seekKeyframe(1) }
        MenuSeparator {}
        AppMenu {
            title: "Speed"
            MenuItem { text: "0.5×"; onTriggered: if (menu.player) menu.player.setSpeed(0.5) }
            MenuItem { text: "0.75×"; onTriggered: if (menu.player) menu.player.setSpeed(0.75) }
            MenuItem { text: "1.0×"; onTriggered: if (menu.player) menu.player.setSpeed(1.0) }
            MenuItem { text: "1.25×"; onTriggered: if (menu.player) menu.player.setSpeed(1.25) }
            MenuItem { text: "1.5×"; onTriggered: if (menu.player) menu.player.setSpeed(1.5) }
            MenuItem { text: "2.0×"; onTriggered: if (menu.player) menu.player.setSpeed(2.0) }
        }
    }

    AppMenu {
        title: "Video"
        MenuItem { text: "Fullscreen"; onTriggered: menu.fullscreenRequested() }
        MenuSeparator {}
        AppMenu {
            title: "Aspect Ratio"
            MenuItem {
                text: "Default"
                onTriggered: if (menu.player) menu.player.setOption("video-aspect-override", "no")
            }
            MenuItem {
                text: "16:9"
                onTriggered: if (menu.player) menu.player.setOption("video-aspect-override", "16:9")
            }
            MenuItem {
                text: "4:3"
                onTriggered: if (menu.player) menu.player.setOption("video-aspect-override", "4:3")
            }
        }
        AppMenu {
            title: "Deinterlace"
            MenuItem {
                text: "Auto"
                onTriggered: if (menu.player) menu.player.setOption("deinterlace", "auto")
            }
            MenuItem {
                text: "On"
                onTriggered: if (menu.player) menu.player.setOption("deinterlace", "yes")
            }
            MenuItem {
                text: "Off"
                onTriggered: if (menu.player) menu.player.setOption("deinterlace", "no")
            }
        }
        MenuSeparator {}
        MenuItem { text: "Flip Horizontal"; onTriggered: if (menu.app) menu.app.toggleFilter("hflip", "Horizontal flip") }
        MenuItem { text: "Flip Vertical"; onTriggered: if (menu.app) menu.app.toggleFilter("vflip", "Vertical flip") }
        MenuItem {
            text: "Rotate 90°"
            onTriggered: if (menu.player) menu.player.setOption("video-rotate", "90")
        }
        MenuItem {
            text: "Reset Rotation"
            onTriggered: if (menu.player) menu.player.setOption("video-rotate", "0")
        }
        MenuSeparator {}
        MenuItem { text: "Next Video Track"; onTriggered: if (menu.app) menu.app.cycleVideoTrack() }
    }

    AppMenu {
        title: "Audio"

        AudioMenu {
            player: menu.player
            app: menu.app
        }

        MenuSeparator {}

        MenuItem { text: "Volume Up"; onTriggered: if (menu.app) menu.app.volumeStep(5) }
        MenuItem { text: "Volume Down"; onTriggered: if (menu.app) menu.app.volumeStep(-5) }
        MenuItem { text: "Mute"; onTriggered: if (menu.player) menu.player.toggleMute() }
        MenuSeparator {}
        MenuItem { text: "Next Audio Track"; onTriggered: if (menu.app) menu.app.cycleAudioTrack() }
        MenuSeparator {}
        MenuItem { text: "Audio Delay -0.1 s"; onTriggered: if (menu.app) menu.app.audioDelayStep(-0.1) }
        MenuItem { text: "Audio Delay +0.1 s"; onTriggered: if (menu.app) menu.app.audioDelayStep(0.1) }
        MenuItem { text: "Reset Audio Delay"; onTriggered: if (menu.app) menu.app.resetAudioDelay() }
    }

    AppMenu {
        title: "Subtitles"

        SubtitleMenu {
            player: menu.player
            app: menu.app
            onLoadRequested: if (menu.app) menu.app.openSubtitleFile()
        }

        MenuItem {
            text: "Show/Hide Subtitles"
            onTriggered: if (menu.app) menu.app.toggleSubtitles()
        }

        MenuSeparator {}

        AppMenu {
            title: "Subtitle Sync"
            MenuItem {
                text: "Decrease by 0.5 s"
                onTriggered: if (menu.app) menu.app.subtitleDelayStep(-0.5)
            }
            MenuItem {
                text: "Increase by 0.5 s"
                onTriggered: if (menu.app) menu.app.subtitleDelayStep(0.5)
            }
            MenuItem {
                text: "Decrease by 50 s"
                onTriggered: if (menu.app) menu.app.subtitleDelayStep(-50)
            }
            MenuItem {
                text: "Increase by 50 s"
                onTriggered: if (menu.app) menu.app.subtitleDelayStep(50)
            }
            MenuSeparator {}
            MenuItem {
                text: "Default Subtitle Sync"
                onTriggered: if (menu.app) menu.app.resetSubtitleDelay()
            }
        }

        AppMenu {
            title: "Subtitle Style"
            MenuItem {
                text: "Increase Font Size"
                onTriggered: if (menu.app) menu.app.subtitleFontStep(2)
            }
            MenuItem {
                text: "Decrease Font Size"
                onTriggered: if (menu.app) menu.app.subtitleFontStep(-2)
            }
            MenuSeparator {}
            MenuItem {
                text: "Move Up"
                onTriggered: if (menu.app) menu.app.subtitlePosStep(-2)
            }
            MenuItem {
                text: "Move Down"
                onTriggered: if (menu.app) menu.app.subtitlePosStep(2)
            }
            MenuItem {
                text: "Default Position"
                onTriggered: if (menu.app) menu.app.resetSubtitlePos()
            }
            MenuSeparator {}
            MenuItem {
                text: "Toggle Bold"
                onTriggered: if (menu.app) menu.app.toggleSubtitleBold()
            }
            MenuItem {
                text: "Increase Vertical Spacing"
                onTriggered: if (menu.app) menu.app.subtitleSpacingStep("y", 2)
            }
            MenuItem {
                text: "Decrease Vertical Spacing"
                onTriggered: if (menu.app) menu.app.subtitleSpacingStep("y", -2)
            }
            MenuItem {
                text: "Increase Horizontal Spacing"
                onTriggered: if (menu.app) menu.app.subtitleSpacingStep("x", 1)
            }
            MenuItem {
                text: "Decrease Horizontal Spacing"
                onTriggered: if (menu.app) menu.app.subtitleSpacingStep("x", -1)
            }
        }

        MenuSeparator {}

        MenuItem {
            text: "Cycle Subtitle Track"
            onTriggered: if (menu.app) menu.app.cycleSubtitleTrack()
        }
        MenuItem {
            text: "Reload Subtitles"
            onTriggered: if (menu.app) menu.app.reloadSubtitles()
        }
        MenuItem {
            text: "Load Subtitle…"
            onTriggered: if (menu.app) menu.app.openSubtitleFile()
        }
    }

    MenuSeparator {}

    MenuItem { text: "Playback Information"; onTriggered: if (menu.app) menu.app.showMediaInfo(false) }
    MenuItem { text: "Stay on Top"; onTriggered: if (menu.app) menu.app.togglePin() }

    MenuSeparator {}

    MenuItem { text: "Playlist"; onTriggered: menu.playlistRequested() }
    MenuItem { text: "Preferences…"; onTriggered: menu.settingsRequested() }
    MenuItem { text: "Hotkeys…"; onTriggered: menu.hotkeysRequested() }
    MenuItem { text: "About Lumaplay"; onTriggered: menu.aboutRequested() }

    MenuSeparator {}

    MenuItem { text: "Exit"; onTriggered: menu.exitRequested() }
}
