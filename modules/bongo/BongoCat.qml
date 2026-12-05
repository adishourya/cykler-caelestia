import QtQuick
import qs.services
import qs.utils

// NOTE(bongo): the cat itself, drawn from the dashboard's bongocat.gif. The gif has two frames,
// one paw down in each; every key press (services/Bongo.qml) swaps paws, and a moment after the
// last one both paws go up: the left half of one frame next to the right half of the other.
Item {
    id: root

    // Swap paws on each key press; off for a still cat (the bar's)
    property bool live: true
    property int pose: -1 // -1 resting, 0 or 1 a paw down

    readonly property string source: Paths.absolutePath("root:/assets/bongocat.gif")
    readonly property real aspect: 126 / 200

    implicitWidth: 120
    implicitHeight: implicitWidth * aspect

    component Frame: AnimatedImage {
        required property int frame

        width: root.width
        height: root.height
        source: root.source
        fillMode: Image.PreserveAspectFit
        smooth: true
        playing: true
        paused: true
        onStatusChanged: {
            if (status === AnimatedImage.Ready)
                currentFrame = frame;
        }
    }

    Connections {
        target: root.live ? Bongo : null

        function onKeyPressed(): void {
            root.pose = root.pose === 0 ? 1 : 0;
            rest.restart();
        }
    }

    Timer {
        id: rest

        interval: 220
        onTriggered: root.pose = -1
    }

    Frame {
        frame: 0
        visible: root.pose === 0
    }

    Frame {
        frame: 1
        visible: root.pose === 1
    }

    // Resting: both paws up
    Item {
        anchors.fill: parent
        visible: root.pose === -1

        Item {
            width: root.width / 2
            height: root.height
            clip: true

            Frame {
                frame: 0
            }
        }

        Item {
            x: root.width / 2
            width: root.width / 2
            height: root.height
            clip: true

            Frame {
                x: -root.width / 2
                frame: 1
            }
        }
    }
}
