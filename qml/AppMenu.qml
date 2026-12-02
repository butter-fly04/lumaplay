import QtQuick
import QtQuick.Controls
import Lumaplay

// Dark popup menu shared by the main menu and every nested submenu. The palette
// is applied per instance because child popups do not inherit the palette of
// the menu that opens them; without this the submenus fall back to the
// platform's light defaults (white background/text).
Menu {
    id: menu

    font.pixelSize: Theme.fontSize
    palette.window: Theme.menu
    palette.windowText: Theme.textDim
    palette.text: Theme.textDim
    palette.buttonText: Theme.textDim
    palette.highlight: Theme.menuSelection
    palette.highlightedText: Theme.accent
    palette.mid: Theme.menuBorder
    palette.dark: Theme.menuBorder

    background: Rectangle {
        implicitWidth: 240
        color: Theme.menu
        border.color: Theme.menuBorder
        radius: 0
    }

    // Reference popup rows: 24 px high, #bbbbbb text, #181818 selection with
    // #fae100 text and a 1 px #27282f separator.
    delegate: MenuItem {
        id: menuItem

        implicitHeight: 24
        leftPadding: 10
        rightPadding: 10
        topPadding: 0
        bottomPadding: 0
        font.pixelSize: Theme.fontSize

        contentItem: Text {
            text: menuItem.text
            font: menuItem.font
            color: !menuItem.enabled ? Theme.textFaint
                 : menuItem.highlighted ? Theme.accent
                 : Theme.textDim
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
            // Leave room for the submenu arrow, which the Fusion style draws
            // over the right edge of the row.
            rightPadding: menuItem.subMenu ? 22 : 0
        }

        background: Rectangle {
            color: menuItem.highlighted ? Theme.menuSelection : "transparent"
        }
    }
}
