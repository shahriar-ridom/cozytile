pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Audio spectrum for the media wave, read from cava (scripts/cava-wave.conf).
// cava runs only while some wave is on screen and playing: each one adds itself to `clients`.
Singleton {
    id: root

    property int clients: 0
    // latest frames, newest first: each an array of bar heights 0..1 (bass in the middle)
    property var frames: []
    readonly property var bars: frames.length ? frames[0] : []
    readonly property bool ready: frames.length > 0     // false until cava sends data (or when it is missing)
    signal frame()

    Process {
        running: root.clients > 0
        command: ["cava", "-p", Quickshell.shellPath("scripts/cava-wave.conf")]
        onRunningChanged: if (!running) root.frames = []
        stdout: SplitParser {
            onRead: line => {
                const b = line.split(";").filter(s => s !== "").map(s => Math.min(1, s / 1000));
                if (!b.length) return;
                root.frames = [b].concat(root.frames.slice(0, 6));
                root.frame();
            }
        }
    }
}
