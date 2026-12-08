import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Hover menu for the network module: just the network currently in use,
// with live signal (iw), a wifi on/off toggle, and the nmtui entry point.
// Deliberately compact - the full manager lives one click away, so the card
// stays a small strip instead of a list panel.
PopupWindow {
    id: popup

    // Set by Network.qml (same contract as BatteryPopup).
    property var target: null
    property bool anchorHovered: false
    property var panelWindow: null

    property bool shown: false
    property real expand: shown ? 1 : 0

    visible: shown || expand > 0.001
    color: "transparent"
    implicitWidth: 210
    implicitHeight: contentCol.implicitHeight + 20

    Behavior on expand {
        NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
    }

    anchor.window: popup.panelWindow

    function placeUnderWidget() {
        if (!target) return
        const corner = target.mapToItem(null, 0, 0)
        let x = corner.x + target.width / 2 - implicitWidth / 2
        if (panelWindow) x = Math.min(x, panelWindow.width - implicitWidth)
        anchor.rect.x = Math.round(Math.max(0, x))
        anchor.rect.y = Math.round(corner.y + target.height)
    }

    BarColors { id: colors }

    // --- state ---

    property bool wifiOn: true
    property string ssid: ""
    property int dbm: -100

    readonly property bool connected: wifiOn && ssid.length > 0
    // Standard linear mapping: -50dBm -> 100%, -90dBm -> 20%.
    readonly property int quality: connected
        ? Math.max(0, Math.min(100, (dbm + 100) * 2)) : 0
    readonly property var signalIcons: ["󰤯", "󰤟", "󰤢", "󰤥", "󰤨"]
    readonly property string signalIcon: connected
        ? signalIcons[Math.min(Math.floor(quality / 20), 4)] : "󰤭"

    // ssid + radio state + live RSSI, one shell round trip.
    function refresh() {
        stateProc.running = false
        stateProc.running = true
    }

    function toggleWifi() {
        runProc.command = ["sh", "-c",
            "nmcli radio wifi " + (popup.wifiOn ? "off" : "on")]
        runProc.running = false
        runProc.running = true
        // The radio takes a moment; re-read right after.
        refreshTimer.restart()
    }

    Timer {
        id: refreshTimer
        interval: 800
        onTriggered: popup.refresh()
    }

    // --- open / close ---

    // Keep-open via the overlay MouseArea (declared last = topmost; the
    // controls brighten geometrically off its pointer position - hoverIn).
    readonly property bool pointerInside: overlayMouse.containsMouse

    onPointerInsideChanged: if (!pointerInside) closeTimer.restart()

    function hoverIn(item) {
        if (!overlayMouse.containsMouse) return false
        const p = item.mapToItem(card, 0, 0)
        return overlayMouse.mouseX >= p.x && overlayMouse.mouseX < p.x + item.width
            && overlayMouse.mouseY >= p.y && overlayMouse.mouseY < p.y + item.height
    }

    function show() {
        PopupState.open("wifi")
        placeUnderWidget()
        shown = true
        refresh()
    }

    function maybeHide() {
        if (!pointerInside && !anchorHovered) {
            shown = false
            PopupState.closed("wifi")
        }
    }

    // Opening a different popup closes this one instantly (see AudioPopup).
    Connections {
        target: PopupState
        function onCurrentChanged() {
            if (PopupState.current !== "wifi") popup.shown = false
        }
    }

    Timer {
        id: closeTimer
        interval: 300
        onTriggered: popup.maybeHide()
    }

    onAnchorHoveredChanged: if (!anchorHovered) closeTimer.restart()

    // --- processes ---

    Process {
        id: stateProc
        command: ["sh", "-c",
            "echo \"wifi:$(nmcli radio wifi)\"; "
            + "echo \"ssid:$(nmcli -t -f active,ssid dev wifi | grep '^yes' | head -1 | cut -d: -f2-)\"; "
            + "I=$(iw dev 2>/dev/null | awk '/Interface/{print $2; exit}'); "
            + "echo \"dbm:$(iw dev \"$I\" link 2>/dev/null | awk '/signal:/{print int($2); exit}')\""]

        stdout: SplitParser {
            onRead: function(line) {
                let idx = line.indexOf(":")
                if (idx === -1) return
                let key = line.substring(0, idx)
                let value = line.substring(idx + 1)
                if (key === "wifi") {
                    popup.wifiOn = value === "enabled"
                } else if (key === "ssid") {
                    popup.ssid = value
                } else if (key === "dbm") {
                    let d = parseInt(value)
                    popup.dbm = isNaN(d) ? -100 : d
                }
            }
        }
    }

    Process {
        id: runProc
        onRunningChanged: if (!running) popup.refresh()
    }

    // Polled while open so the signal % tracks the environment.
    Timer {
        interval: 3000
        repeat: true
        running: popup.shown
        onTriggered: popup.refresh()
    }

    // --- the card ---

    // Same fill as the bar, square corners, no border: it should read as the
    // bar growing downwards, not as a separate floating panel.
    Rectangle {
        id: card

        width: parent.width
        height: popup.implicitHeight * popup.expand
        clip: true
        color: Qt.alpha(colors.background, 0.8)

        ColumnLayout {
            id: contentCol
            x: 10
            y: 10
            width: card.width - 20
            spacing: 8

            // The one row that matters: signal, network, strength, toggle.
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: popup.signalIcon
                    color: popup.connected ? colors.sapphire : colors.red
                    font.family: "IosevkaTermSlab Nerd Font"
                    font.pixelSize: 16
                }

                Text {
                    Layout.fillWidth: true
                    text: popup.connected ? popup.ssid
                        : popup.wifiOn ? "Disconnected" : "WiFi off"
                    color: popup.connected ? colors.text : colors.subtext
                    font.family: "IosevkaTermSlab Nerd Font"
                    font.pixelSize: 12
                    font.bold: popup.connected
                    elide: Text.ElideRight
                }

                Text {
                    text: popup.connected ? popup.quality + "%" : ""
                    color: colors.subtext
                    font.family: "IosevkaTermSlab Nerd Font"
                    font.pixelSize: 10
                }

                // Text-only toggle: "off" while on (the action), accent
                // "on" when the radio is down; brightens on hover.
                Text {
                    id: wifiText
                    text: popup.wifiOn ? "off" : "on"
                    color: popup.hoverIn(wifiText)
                        ? colors.text : popup.wifiOn ? colors.subtext : colors.accent
                    font.family: "IosevkaTermSlab Nerd Font"
                    font.pixelSize: 11
                    font.bold: !popup.wifiOn

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: popup.toggleWifi()
                    }
                }
            }

            // nmtui handles everything the card does not: joining new
            // networks, saved profiles, vpn, scanning. Plain text that
            // brightens on hover.
            Item {
                id: nmtuiEntry
                Layout.fillWidth: true
                implicitHeight: 16

                RowLayout {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    spacing: 6

                    Text {
                        text: "󰛳"
                        color: popup.hoverIn(nmtuiEntry) ? colors.text : colors.subtext
                        font.family: "IosevkaTermSlab Nerd Font"
                        font.pixelSize: 12
                    }

                    Text {
                        text: "Open nmtui…"
                        color: popup.hoverIn(nmtuiEntry) ? colors.text : colors.subtext
                        font.family: "IosevkaTermSlab Nerd Font"
                        font.pixelSize: 11
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: openNetworkMan.running = true
                }

                Process {
                    id: openNetworkMan
                    // zsh -i so it sources the zshrc and nmtui gets the
                    // user's terminal theme.
                    command: ["kitty", "--class", "floating", "-e", "zsh", "-i", "-c", "nmtui"]
                }
            }
        }
    }

    // The hover owner: declared last = topmost, so it receives hover for the
    // whole card (controls brighten geometrically via hoverIn). NoButton
    // lets clicks fall through to the controls below.
    MouseArea {
        id: overlayMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
    }
}
