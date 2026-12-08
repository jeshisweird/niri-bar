import QtQuick
import Quickshell.Io

Text {
    id: root
    font.family: "IosevkaTermSlab Nerd Font"
    font.pixelSize: 12
    leftPadding: 10
    rightPadding: 10

    BarColors { id: colors }

    // The bar window. The hover card needs it to place itself under this
    // widget; passed in by Bar.qml.
    property var panelWindow: null

    // True while the pointer is over this widget, used to keep the hover card
    // open when moving from the bar into the card.
    property bool hovered: false

    // Volume lives in AudioState (shared with AudioPopup) so the bar icon
    // moves live while the popup's slider is dragged.
    text: {
        if (AudioState.muted) return "󰖁 Mute"
        let vol = Math.round(AudioState.volume * 100)
        let icon = vol < 30 ? "󰕿" : vol < 70 ? "󰖀" : "󰕾"
        return icon + " " + vol + "%"
    }

    color: AudioState.muted ? colors.subtext : colors.mauve

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onEntered: {
            root.hovered = true
            popup.show()
        }
        onExited: root.hovered = false
    }

    // Hover card: volume slider, mute, output device picker. Separate file so
    // this one stays readable, same as the battery card.
    AudioPopup {
        id: popup
        target: root
        anchorHovered: root.hovered
        panelWindow: root.panelWindow
    }
}
