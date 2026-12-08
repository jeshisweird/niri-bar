import QtQuick
import Quickshell.Services.UPower

// Battery comes from UPower instead of forking `sh -c "cat capacity; cat
// status"` every 3s. UPower pushes property changes over DBus, so there is no
// timer and no process: the text updates when the percentage or state changes.
Text {
    id: root
    font.family: "IosevkaTermSlab Nerd Font"
    font.pixelSize: 12
    leftPadding: 10
    rightPadding: 10

    BarColors { id: colors }

    readonly property var icons: ["󰁺","󰁻","󰁼","󰁽","󰁾","󰁿","󰂀","󰂁","󰂂","󰁹"]

    // displayDevice is the aggregate battery (what upower reports as BAT0 here).
    // It is null for the first moments after startup, hence the guards.
    // percentage comes from quickshell as 0..1, not upower's 0..100.
    readonly property var device: UPower.displayDevice
    readonly property bool present: device !== null && device !== undefined && device.isPresent
    readonly property int capacity: present ? Math.round(device.percentage * 100) : -1
    // "pending-charge" is what most batteries report while plugged in, and
    // FullyCharged means the same thing at 100%, so both count as charging.
    readonly property bool charging: present && (device.state === UPowerDeviceState.Charging
        || device.state === UPowerDeviceState.PendingCharge)

    property string normalText: capacity < 0
        ? "󰁹 --"
        : (charging ? "󰂄" : icons[Math.min(Math.floor(capacity / 10), 9)]) + " " + capacity + "%"

    text: normalText
    color: capacity >= 0 && capacity <= 15 ? colors.red
        : capacity >= 0 && capacity <= 30 ? colors.yellow
        : colors.blue

    // The bar window. The hover card needs it to place itself under this
    // widget; passed in by Bar.qml.
    property var panelWindow: null

    // True while the pointer is over this widget, used to keep the hover card
    // open when moving from the bar into the card.
    property bool hovered: false

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onEntered: {
            root.hovered = true
            popup.show()
        }
        onExited: root.hovered = false
    }

    // Hover card with wattage and time left. Separate file so this one stays
    // readable. The card re-polls upower itself, so it shows fresh numbers
    // every time it opens instead of only when the bar text happens to update.
    BatteryPopup {
        id: popup
        target: root
        anchorHovered: root.hovered
        panelWindow: root.panelWindow
    }
}
