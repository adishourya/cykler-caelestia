import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.bongo

// NOTE(bongo): the bongo cat docked in the bar (right-click the floating cat to put it here): a
// small cat and your typing speed in words per minute, stacked in the side bar and in a row in a
// top/bottom bar (horizontal). Click it to set the cat floating again.
StyledRect {
    id: root

    property bool horizontal: false
    readonly property color colour: Colours.palette.m3tertiary
    readonly property int padding: Tokens.padding.small

    implicitWidth: horizontal ? layout.implicitWidth + padding * 2 : Tokens.sizes.bar.innerWidth
    implicitHeight: horizontal ? Tokens.sizes.bar.innerWidth : layout.implicitHeight + Tokens.padding.medium * 2

    color: "transparent"
    radius: Tokens.rounding.full

    StateLayer {
        radius: Tokens.rounding.full
        onClicked: Bongo.setDocked(false)
    }

    GridLayout {
        id: layout

        anchors.centerIn: parent
        flow: root.horizontal ? GridLayout.LeftToRight : GridLayout.TopToBottom
        columns: root.horizontal ? 3 : 1
        rowSpacing: 0
        columnSpacing: Tokens.spacing.small

        BongoCat {
            Layout.alignment: Qt.AlignCenter
            Layout.bottomMargin: root.horizontal ? 0 : Tokens.spacing.extraSmall
            // In a row it's as tall as the bar allows; stacked, as wide
            implicitWidth: root.horizontal ? (root.implicitHeight - root.padding) / aspect : Tokens.sizes.bar.innerWidth - root.padding * 2
        }

        StyledText {
            Layout.alignment: Qt.AlignCenter
            text: Bongo.available ? Bongo.wpm : "–"
            font: Tokens.font.body.builders.small.scale(1.1).build()
            color: root.colour
        }

        StyledText {
            Layout.alignment: root.horizontal ? Qt.AlignVCenter : Qt.AlignHCenter
            text: "wpm"
            font: Tokens.font.label.builders.small.scale(0.8).build()
            color: Colours.palette.m3onSurfaceVariant
        }
    }
}
