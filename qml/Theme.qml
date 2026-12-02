pragma Singleton
import QtQuick

// Central theme: colours, sizes and animation tokens. The timings are the
// design values and can be tuned to taste; setting reducedMotion drops them
// to zero.
QtObject {
    id: theme

    property bool reducedMotion: false

    // ---- colours ----------------------------------------------------------
    // Sampled from the reference default skin (Main.png, PlayList.png and the
    // popup-menu colour table) so the re-implementation matches its palette.
    readonly property color bg: "#1e1e1e"
    readonly property color videoBackground: "#101010"
    readonly property color titleBar: "#1f1f1f"
    readonly property color titleBarBorder: "#151515"
    readonly property color controlBar: "#1e1e1e"
    readonly property color controlBarBorder: "#151515"
    readonly property color panel: "#3b3b3b"
    readonly property color panelHeader: "#292929"
    readonly property color panelRowAlt: "#333333"
    readonly property color hover: "#444444"
    readonly property color pressed: "#555555"
    readonly property color selected: "#404040"
    readonly property color checkedCell: "#4b4016"
    readonly property color separator: "#151515"
    readonly property color menu: "#444444"
    readonly property color menuBorder: "#27282f"
    readonly property color menuSelection: "#181818"
    readonly property color dialog: "#333333"

    readonly property color text: "#f0f0f0"
    readonly property color textDim: "#bbbbbb"
    readonly property color textFaint: "#777777"

    readonly property color accent: "#fae100"       // reference gold
    readonly property color accentHover: "#ffe94d"
    readonly property color controlAccent: "#3d6fd6" // control-panel blue
    readonly property color controlAccentHover: "#5585ea"
    readonly property color overamp: "#e06000"      // volume above 100 %
    readonly property color overampHover: "#ff7a1a"
    readonly property color track: "#444444"
    readonly property color trackBuffered: "#5c5c5c"
    readonly property color danger: "#c42b1c"
    readonly property color osdText: "#3d5afe"      // on-screen feedback

    // ---- sizes ------------------------------------------------------------
    readonly property int titleBarHeight: 31
    readonly property int controlBarHeight: 62
    readonly property int panelWidth: 280
    readonly property int panelHeaderHeight: 31
    readonly property int panelRowHeight: 24
    readonly property int panelFooterHeight: 31
    readonly property int buttonSize: 41
    readonly property int iconSize: 20
    readonly property int titleButtonSize: 28
    readonly property int titleIconSize: 14
    readonly property int fontSize: 13
    readonly property int smallFontSize: 11
    readonly property int largeFontSize: 22

    // ---- animation tokens (ms) -------------------------------------------
    readonly property int controlsFade: theme.reducedMotion ? 0 : 220
    readonly property int controlsSlide: theme.reducedMotion ? 0 : 220
    readonly property int seekHeight: theme.reducedMotion ? 0 : 120
    readonly property int knobPop: theme.reducedMotion ? 0 : 120
    readonly property int tooltipFade: theme.reducedMotion ? 0 : 100
    readonly property int buttonHover: theme.reducedMotion ? 0 : 120
    readonly property int buttonPress: theme.reducedMotion ? 0 : 90
    readonly property int panelSlide: theme.reducedMotion ? 0 : 200
    readonly property int hideDelay: 2500
}
