pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.components.containers
import qs.services

// NOTE(bongo): the floating bongo cat. It sits above windows on the first screen and bangs the
// keyboard while you type (BongoCat.qml). Drag it with the left button to move it; right-click
// docks it in the bar, where it shows your typing speed (modules/bar/components/BongoChip.qml) and a
// click brings it back. Where it sits and whether it's docked survive restarts (services/Bongo.qml).
Variants {
    model: Screens.screens.length > 0 ? [Screens.screens[0]] : []

    StyledWindow {
        id: win

        required property ShellScreen modelData

        readonly property int pad: 6
        readonly property real defaultX: (win.screen?.width ?? 1920) - implicitWidth - 40
        readonly property real defaultY: (win.screen?.height ?? 1080) - implicitHeight - 120
        property real dragX: Bongo.x >= 0 ? Bongo.x : defaultX
        property real dragY: Bongo.y >= 0 ? Bongo.y : defaultY

        function clampX(x: real): real {
            return Math.max(0, Math.min((win.screen?.width ?? 1920) - implicitWidth, x));
        }

        function clampY(y: real): real {
            return Math.max(0, Math.min((win.screen?.height ?? 1080) - implicitHeight, y));
        }

        name: "bongo"
        screen: modelData
        visible: !Bongo.docked

        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        anchors.top: true
        anchors.left: true
        margins.left: win.clampX(win.dragX)
        margins.top: win.clampY(win.dragY)

        implicitWidth: cat.implicitWidth + win.pad * 2
        implicitHeight: cat.implicitHeight + win.pad * 2

        BongoCat {
            id: cat

            anchors.centerIn: parent
        }

        MouseArea {
            property real pressX
            property real pressY
            property bool moved

            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor

            onPressed: mouse => {
                pressX = mouse.x;
                pressY = mouse.y;
                moved = false;
            }
            onPositionChanged: mouse => {
                if (!(pressedButtons & Qt.LeftButton))
                    return;
                // The window moves under the pointer, so the offset from the press point is the step
                win.dragX = win.clampX(win.margins.left + mouse.x - pressX);
                win.dragY = win.clampY(win.margins.top + mouse.y - pressY);
                moved = true;
            }
            onReleased: mouse => {
                if (mouse.button === Qt.LeftButton && moved)
                    Bongo.setPosition(win.dragX, win.dragY);
            }
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton)
                    Bongo.setDocked(true);
            }
        }
    }
}
