pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

// NOTE(bongo): the bongo cat that types along with you (modules/bongo). This holds what the
// floating cat and its bar entry share: key presses, the typing speed, whether the cat is docked
// in the bar, and where it floats.
//
// Key presses come from `libinput debug-events`, which reads the keyboards themselves (Wayland
// gives a client no keys but its own window's), so it needs read access to /dev/input: the user
// in the `input` group. libinput hides which key it was unless asked with --show-keycodes, so
// only "a key went down" ever reaches the shell. Without that access the process exits at once;
// it's tried again every 30 s, so joining the group and logging in again is all it takes.
Singleton {
    id: root

    readonly property string storePath: `${Paths.state}/bongo.json`

    // Typing
    signal keyPressed
    property bool available: true
    property int wpm: 0
    property var presses: [] // timestamps (ms) of the key presses in the last minute
    property real typingSince: 0 // when the current run of typing began (no 5 s gap)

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

    // Words per minute, a word being five key presses (the usual typing-test measure). Over the
    // last minute, or over the time since typing began when that's shorter, so it climbs quickly
    // instead of starting at a fifth of the real speed.
    function updateWpm(): void {
        const now = Date.now();
        const recent = root.presses.filter(t => now - t < 60000);
        root.presses = recent;
        if (recent.length === 0) {
            root.wpm = 0;
            return;
        }
        const span = Math.max(10000, Math.min(60000, now - root.typingSince));
        root.wpm = Math.round(recent.length / 5 * (60000 / span));
    }

    function press(): void {
        const now = Date.now();
        const last = root.presses.length > 0 ? root.presses[root.presses.length - 1] : 0;
        if (now - last > 5000)
            root.typingSince = now;
        root.presses.push(now);
        root.keyPressed();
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
        command: ["libinput", "debug-events"]
        stdout: SplitParser {
            onRead: line => {
                if (line.includes("KEYBOARD_KEY") && line.includes("pressed"))
                    root.press();
            }
        }
        onRunningChanged: {
            if (running)
                root.available = true;
        }
        onExited: code => {
            root.available = false;
            console.warn(lc, `libinput debug-events exited (${code}): is the user in the input group?`);
            retry.start();
        }
    }

    Timer {
        id: retry

        interval: 30000
        onTriggered: keys.running = true
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.updateWpm()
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
