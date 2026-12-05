pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

// NOTE(bongo): the bongo cat that types along with you (modules/bongo). This holds what the
// floating cat and its bar entry share: key presses, the typing speed, whether the cat is docked
// in the bar, and where it floats.
//
// Key presses and the typing speed come from `bongo-keys` (bongo-keys/ in this repo), which reads
// the keyboards themselves (Wayland gives a client no keys but its own window's), so it needs
// read access to /dev/input: the user in the `input` group. It prints `k` for each key press and
// `w <n>` when the speed in words per minute changes, and never which key it was. It works the
// speed out properly (characters only, Backspace taking one back, shortcuts and pauses not
// counted); see its source. If it isn't installed or stops, it's tried again every 30 s.
Singleton {
    id: root

    readonly property string storePath: `${Paths.state}/bongo.json`

    // Typing
    signal keyPressed
    property bool available: true
    property int wpm: 0

    // The cat
    property bool docked: false
    property real x: -1 // -1: not placed yet, the window puts it in the bottom-right corner
    property real y: -1

    function setDocked(value: bool): void {
        if (root.docked === value)
            return;
        root.docked = value;
        root.save();
    }

    function setPosition(x: real, y: real): void {
        root.x = Math.round(x);
        root.y = Math.round(y);
        root.save();
    }

    function save(): void {
        const data = JSON.stringify({
            version: 1,
            docked: root.docked,
            x: root.x,
            y: root.y
        });
        Qt.callLater(() => storage.setText(data));
    }

    function load(text: string): void {
        try {
            const data = JSON.parse(text);
            if (data && typeof data === "object") {
                root.docked = data.docked === true;
                if (typeof data.x === "number")
                    root.x = data.x;
                if (typeof data.y === "number")
                    root.y = data.y;
            }
        } catch (e) {
            console.warn(lc, `Unable to parse the bongo state: ${e}`);
        }
    }

    // `caelestia-shell ipc call bongo dock|float|toggle`
    IpcHandler {
        function dock(): void {
            root.setDocked(true);
        }

        function float(): void {
            root.setDocked(false);
        }

        function toggle(): void {
            root.setDocked(!root.docked);
        }

        target: "bongo"
    }

    LoggingCategory {
        id: lc

        name: "caelestia.qml.services.bongo"
        defaultLogLevel: LoggingCategory.Warning
    }

    Process {
        id: keys

        running: true
        command: ["bongo-keys"]
        stdout: SplitParser {
            onRead: line => {
                if (line === "k")
                    root.keyPressed();
                else if (line.startsWith("w "))
                    root.wpm = parseInt(line.slice(2)) || 0;
            }
        }
        onRunningChanged: {
            if (running)
                root.available = true;
        }
        onExited: code => {
            root.available = false;
            root.wpm = 0;
            console.warn(lc, `bongo-keys exited (${code}): is it installed?`);
            retry.start();
        }
    }

    Timer {
        id: retry

        interval: 30000
        onTriggered: keys.running = true
    }

    FileView {
        id: storage

        printErrors: false
        path: root.storePath
        onLoaded: root.load(text())
        onLoadFailed: err => {
            if (err !== FileViewError.FileNotFound)
                console.warn(lc, `Unable to load the bongo state: ${err}`);
        }
    }
}
