import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Hover card for the battery module: status, wattage, and time remaining.
// Open/close mechanics match MusicPopup: the window stays mapped until the
// collapse animation finishes, and a close timer covers the gap between the
// bar widget and the card.
PopupWindow {
    id: popup

    // Set by Battery.qml. `target` is the bar widget to hang under,
    // `anchorHovered` is true while the pointer is over that widget, and
    // `panelWindow` is the bar window the card is positioned against.
    property var target: null
    property bool anchorHovered: false
    property var panelWindow: null

    // `shown` is the desired state. The window itself stays mapped until the
    // collapse finishes, otherwise there is nothing left on screen to animate.
    property bool shown: false

    // Animated 0..1. Not readonly, because Behavior needs a writable
    // property to drive; the binding below is what sets the target value.
    property real expand: shown ? 1 : 0

    visible: shown || expand > 0.001
    color: "transparent"
    implicitWidth: 200
    implicitHeight: 104

    Behavior on expand {
        NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
    }

    // anchor.window + anchor.rect are the replacements for quickshell's
    // deprecated parentWindow/relativeX/relativeY (see MusicPopup).
    anchor.window: popup.panelWindow

    function placeUnderWidget() {
        if (!target) return
        const corner = target.mapToItem(null, 0, 0)
        let x = corner.x + target.width / 2 - implicitWidth / 2
        // The battery is the rightmost widget in the bar, so a centred card
        // would hang off the screen edge. Clamp it inside the bar window.
        if (panelWindow) x = Math.min(x, panelWindow.width - implicitWidth)
        anchor.rect.x = Math.round(Math.max(0, x))
        anchor.rect.y = Math.round(corner.y + target.height)
    }

    BarColors { id: colors }

    // --- battery numbers ---

    property int percent: 0
    property string state: ""
    property string rateText: ""
    property string timeText: ""

    // "pending-charge" counts as charging here too (matches the bar icon);
    // "fully-charged" is handled separately by `full` and must NOT match,
    // so no substring test.
    readonly property bool charging: state === "charging" || state === "pending-charge"
    readonly property bool full: state === "fully-charged"

    // Icon set mirrored from Battery.qml so the card and the bar always agree.
    readonly property var icons: ["󰁺","󰁻","󰁼","󰁽","󰁾","󰁿","󰂀","󰂁","󰂂","󰁹"]
    readonly property string icon: charging ? "󰂄" : full ? "󰁹" : icons[Math.min(Math.floor(percent / 10), 9)]

    // Same thresholds as the bar text.
    readonly property string percentColor: percent <= 15 ? colors.red : percent <= 30 ? colors.yellow : colors.blue

    function statusLabel() {
        if (state === "charging") return "Charging"
        if (state === "discharging") return "Discharging"
        if (state === "fully-charged") return "Full"
        if (state.length > 0) {
            // e.g. "pending-charge" -> "Pending charge"
            return state.charAt(0).toUpperCase() + state.slice(1).replace("-", " ")
        }
        return "…"
    }

    // upower only has an estimate after a few seconds on a new state, and has
    // none at all when idle on AC, so blank gets a per-state fallback.
    readonly property string timeLabel: timeText.length > 0 ? timeText
        : full ? "Full"
        : charging ? "estimating…"
        : "—"

    // upower reports durations as "2.3 hours" style strings; collapse them to
    // something compact like "2h 18m".
    function fmtTime(text) {
        let parts = text.trim().split(" ")
        let value = parseFloat(parts[0])
        if (isNaN(value)) return ""
        let unit = parts[1] || "minutes"
        let mins = value * (unit.startsWith("second") ? 1 / 60
            : unit.startsWith("minute") ? 1
            : unit.startsWith("hour") ? 60
            : unit.startsWith("day") ? 1440 : 1)
        if (mins < 60) return Math.round(mins) + "m"
        let h = Math.floor(mins / 60)
        let m = Math.round(mins % 60)
        if (h >= 24) return Math.floor(h / 24) + "d " + (h % 24) + "h"
        return h + "h " + (m < 10 ? "0" : "") + m + "m"
    }

    // --- open / close ---

    property bool pointerInside: false

    function show() {
        PopupState.open("battery")
        placeUnderWidget()
        shown = true
        refresh()
    }

    function maybeHide() {
        if (!pointerInside && !anchorHovered) {
            shown = false
            PopupState.closed("battery")
        }
    }

    // Opening a different popup closes this one instantly (see AudioPopup).
    Connections {
        target: PopupState
        function onCurrentChanged() {
            if (PopupState.current !== "battery") popup.shown = false
        }
    }

    Timer {
        id: closeTimer
        interval: 300
        onTriggered: popup.maybeHide()
    }

    onAnchorHoveredChanged: if (!anchorHovered) closeTimer.restart()

    // --- reading the battery ---

    function refresh() {
        statProc.running = false
        statProc.running = true
    }

    Process {
        id: statProc
        command: ["sh", "-c",
            "B=$(upower -e | grep -m1 BAT); upower -i $B | grep -E 'state:|energy-rate:|time to empty:|time to full:|percentage:'"]

        stdout: SplitParser {
            onRead: function(line) {
                let idx = line.indexOf(":")
                if (idx === -1) return
                let key = line.substring(0, idx).trim()
                let value = line.substring(idx + 1).trim()

                if (key === "state") {
                    popup.state = value
                } else if (key === "percentage") {
                    let cap = parseInt(value)
                    if (!isNaN(cap)) popup.percent = cap
                } else if (key === "energy-rate") {
                    let w = parseFloat(value)
                    popup.rateText = isNaN(w) ? "" : w.toFixed(1) + " W"
                } else if (key === "time to empty") {
                    popup.timeText = popup.fmtTime(value) + " left"
                } else if (key === "time to full") {
                    popup.timeText = popup.fmtTime(value) + " to full"
                }
            }
        }
    }

    // Polled while the card is open, and not at all otherwise. Wattage moves
    // around enough that the bar's 3s cadence is right.
    Timer {
        interval: 3000
        repeat: true
        running: popup.shown
        onTriggered: popup.refresh()
    }

    // --- the card itself ---

    // Same fill as the bar, square corners, no border: it should read as the
    // bar growing downwards, not as a separate floating panel. The height does
    // the animating so the contents are revealed from the top edge down.
    Rectangle {
        id: card

        width: parent.width
        height: popup.implicitHeight * popup.expand
        clip: true
        color: Qt.alpha(colors.background, 0.8)

        ColumnLayout {
            x: 10
            y: 10
            width: card.width - 20
            height: popup.implicitHeight - 20
            spacing: 6

            // Header: icon, charge level, current state.
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    text: popup.icon
                    color: popup.percentColor
                    font.family: "IosevkaTermSlab Nerd Font"
                    font.pixelSize: 24
                }

                Text {
                    text: popup.percent + "%"
                    color: colors.text
                    font.family: "IosevkaTermSlab Nerd Font"
                    font.pixelSize: 16
                    font.bold: true
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: popup.statusLabel()
                    color: colors.subtext
                    font.family: "IosevkaTermSlab Nerd Font"
                    font.pixelSize: 11
                }
            }

            // Stat rows: label left, value right.
            RowLayout {
                Layout.fillWidth: true

                Text {
                    text: "Power draw"
                    color: colors.subtext
                    font.family: "IosevkaTermSlab Nerd Font"
                    font.pixelSize: 11
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: popup.rateText.length > 0 ? popup.rateText : "—"
                    color: colors.text
                    font.family: "IosevkaTermSlab Nerd Font"
                    font.pixelSize: 11
                }
            }

            RowLayout {
                Layout.fillWidth: true

                Text {
                    text: popup.charging ? "Time to full" : "Time left"
                    color: colors.subtext
                    font.family: "IosevkaTermSlab Nerd Font"
                    font.pixelSize: 11
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: popup.timeLabel
                    color: colors.text
                    font.family: "IosevkaTermSlab Nerd Font"
                    font.pixelSize: 11
                }
            }
        }
    }

    // Keeps the card open while the pointer is over it, and sits on top of the
    // whole card. NoButton so it ignores clicks; hoverEnabled still tracks
    // pointerInside across the whole card.
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        onEntered: popup.pointerInside = true
        onExited: {
            popup.pointerInside = false
            closeTimer.restart()
        }
    }
}
