pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// One cava process feeding every visualizer on the bar.
//
// The bar draws two Cava widgets (one either side of the clock). Each used to
// own its own Process, so cava ran twice at 30fps and both copies parsed and
// rebuilt a 16-element array independently. This singleton is the single
// producer: one process, one parser, one palette watcher. The Cava delegates
// are pure views over `levels`.
Singleton {
    id: root

    readonly property int barCount: 16
    readonly property int maxRange: 100

    property var levels: Array(barCount).fill(0)
    property string barColor: "#89b4fa"

    // Color is written by ~/.config/niri/scripts/wp.sh (cava-bar.color) so
    // it follows the current wallpaper scheme. blockAllReads makes the first
    // text() read synchronous so the saved color applies on bar startup.
    // fileChanged only signals that the file changed on disk; it does not
    // reload the cached text, so we have to call reload() and pick the new
    // value up once it actually lands (onLoaded), not synchronously here.
    FileView {
        id: colorFile
        path: Quickshell.shellPath("scripts/cava-bar.color")
        watchChanges: true
        blockAllReads: true

        onFileChanged: reload()
        onLoaded: { root.barColor = text().trim() || root.barColor }
        Component.onCompleted: { root.barColor = text().trim() || root.barColor }
    }

    Process {
        id: cavaProc
        command: ["cava", "-p", Quickshell.shellPath("scripts/cava-bar.conf")]
        running: true

        stdout: SplitParser {
            onRead: function(line) {
                let parts = line.split(";").filter(p => p.length > 0)
                if (parts.length !== root.barCount) return
                watchdog.receivedData = true

                // cava keeps emitting frames while nothing is playing, and
                // every assignment re-evaluates 32 bar heights and repaints the
                // bar. Skip frames that are within a pixel of the current
                // values, so a paused or muted player costs no repaints.
                let current = root.levels
                for (let i = 0; i < parts.length; i++) {
                    if (Math.abs(parseInt(parts[i]) - (current[i] || 0)) > 2) {
                        root.levels = parts.map(p => parseInt(p))
                        return
                    }
                }
            }
        }
    }

    // cava can start before pipewire/the default audio device is ready
    // (e.g. at niri startup, or a bluetooth sink reconnecting), and then
    // never picks up audio. Restart it if no frames have arrived recently.
    Timer {
        id: watchdog
        interval: 3000
        repeat: true
        running: true
        property bool receivedData: false

        onTriggered: {
            if (!receivedData) {
                cavaProc.running = false
                cavaProc.running = true
            }
            receivedData = false
        }
    }
}
