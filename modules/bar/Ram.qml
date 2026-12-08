import QtQuick

// View over SysStats: percentage in the bar, used/total in the hover detail.
Text {
    id: root
    color: SysStats.memPct >= 80 ? colors.red : SysStats.memPct >= 50 ? colors.yellow : colors.sapphire
    font.family: "IosevkaTermSlab Nerd Font"
    font.pixelSize: 14
    leftPadding: 0
    rightPadding: 10

    BarColors { id: colors }

    property bool hovering: false

    readonly property string memText: SysStats.memPct < 0 ? "--" : SysStats.memPct + "%"

    text: hovering ? "| 󰘚 " + SysStats.memDetail + " |" : "| 󰘚 " + memText + " |"

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onEntered: {
            root.hovering = true
            SysStats.refresh()
        }
        onExited: root.hovering = false
    }
}
