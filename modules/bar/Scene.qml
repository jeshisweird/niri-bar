pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Which banner scene is showing. Shared by every per-screen launcher (each has
// its own CloudBanner) and persisted so the choice survives restarts.
Item {
    id: root

    readonly property var names: ["clouds", "rain"]
    property int current: 0
    readonly property string name: root.names[root.current] || "clouds"

    function cycle() {
        root.select((root.current + 1) % root.names.length)
    }

    function select(index) {
        if (index < 0 || index >= root.names.length) return
        root.current = index
        file.setText(String(index))
    }

    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.local/state/qs-launcher-scene"
        printErrors: false
        onLoaded: {
            const v = parseInt(file.text(), 10)
            if (!isNaN(v) && v >= 0 && v < root.names.length) root.current = v
        }
    }
}
