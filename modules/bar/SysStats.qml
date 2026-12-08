pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// One poll for cpu, memory, swap, cpu temperature and backlight.
//
// These used to be three widgets, each with its own Process and its own Timer,
// each spawning `sh` plus awk/free/brightnessctl on a 1s, 2s or 3s cycle. Now
// there is one script invocation every 2s and the widgets are pure views.
//
// The script prints five fixed lines; the parser counts them positionally.
Singleton {
    id: root

    property int cpuPct: -1
    property int cpuTemp: -1
    property int memPct: -1
    property real memUsedMiB: -1
    property real memTotalMiB: -1
    property real swapUsedMiB: -1
    property real swapTotalMiB: -1
    property int backlightPct: -1

    // Rendered here rather than in the widget so both the bar text and the
    // hover card agree on the format.
    readonly property string memDetail: memTotalMiB > 0
        ? (memUsedMiB / 1024).toFixed(1) + "G/" + (memTotalMiB / 1024).toFixed(0) + "G"
        : "--"
    readonly property string swapDetail: swapTotalMiB > 0
        ? (swapUsedMiB / 1024).toFixed(1) + "G/" + (swapTotalMiB / 1024).toFixed(0) + "G"
        : "--"

    property int lineCount: 0

    // Lets a widget refresh immediately on hover instead of waiting up to 2s.
    function refresh() {
        proc.running = false
        root.lineCount = 0
        proc.running = true
    }

    Process {
        id: proc
        command: [Quickshell.shellPath("scripts/sysstats.sh")]
        running: true

        stdout: SplitParser {
            onRead: function(line) {
                root.lineCount++
                let parts = line.trim().split(/\s+/)
                switch (root.lineCount) {
                case 1:
                    root.cpuPct = parseInt(parts[0])
                    break
                case 2:
                    if (parts.length >= 3) {
                        root.memPct = parseInt(parts[0])
                        root.memUsedMiB = parseFloat(parts[1])
                        root.memTotalMiB = parseFloat(parts[2])
                    }
                    break
                case 3:
                    if (parts.length >= 2) {
                        root.swapUsedMiB = parseFloat(parts[0])
                        root.swapTotalMiB = parseFloat(parts[1])
                    }
                    break
                case 4:
                    root.cpuTemp = parseInt(parts[0])
                    break
                case 5:
                    root.backlightPct = parseInt(parts[0])
                    break
                }
            }
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: root.refresh()
    }
}
