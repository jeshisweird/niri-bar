import QtQuick
import Quickshell.Io

Text {
    id: root
    color: colors.sapphire
    font.family: "IosevkaTermSlab Nerd Font"
    font.pixelSize: 12
    leftPadding: 10
    rightPadding: 10

    readonly property var icons: ["󰤯", "󰤟", "󰤢", "󰤥", "󰤨"]

    BarColors { id: colors }

    // The bar window. The hover card needs it to place itself under this
    // widget; passed in by Bar.qml.
    property var panelWindow: null

    // True while the pointer is over this widget, used to keep the hover card
    // open when moving from the bar into the card.
    property bool hovered: false

    Process {
        id: netProc
        // Live signal from iw (kernel RSSI, updates continuously, no scan
        // needed); nmcli only provides the ssid, its own signal numbers are
        // frozen between NetworkManager's scans.
        command: ["sh", "-c",
            "I=$(iw dev 2>/dev/null | awk '/Interface/{print $2; exit}'); "
            + "D=$(iw dev \"$I\" link 2>/dev/null | awk '/signal:/{print int($2); exit}'); "
            + "S=$(nmcli -t -f active,ssid dev wifi | grep '^yes' | head -1 | cut -d: -f2-); "
            + "echo \"${D:--100}|${S:-}\""]
        running: true

        stdout: SplitParser {
            onRead: function(line) {
                let parts = line.split("|")
                let dbm = parseInt(parts[0])
                let ssid = parts[1] || ""
                if (ssid.length === 0 || isNaN(dbm) || dbm < -95) {
                    root.text = "󰤮 Disconnected"
                    root.color = colors.red
                    return
                }
                // Standard linear mapping: -50dBm -> 100%, -90dBm -> 20%.
                let quality = Math.max(0, Math.min(100, (dbm + 100) * 2))
                let idx = Math.min(Math.floor(quality / 20), 4)
                root.text = root.icons[idx] + " " + ssid
                root.color = colors.sapphire
            }
        }
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        onTriggered: netProc.running = true
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onEntered: {
            root.hovered = true
            popup.show()
        }
        onExited: root.hovered = false
    }

    // Hover card: wifi toggle, network list, connect. Separate file so this
    // one stays readable, same as the battery card.
    WifiPopup {
        id: popup
        target: root
        anchorHovered: root.hovered
        panelWindow: root.panelWindow
    }
}
