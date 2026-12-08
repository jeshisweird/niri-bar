import QtQuick

// View over SysStats. Both the CPU percentage and the hover detail (temp) come
// from the shared poll instead of two separate `sh -c awk /proc/stat` forks.
Text {
    id: root
    color: SysStats.cpuPct >= 80 ? colors.red : SysStats.cpuPct >= 50 ? colors.yellow : colors.mauve
    font.family: "IosevkaTermSlab Nerd Font"
    font.pixelSize: 14
    leftPadding: 10
    rightPadding: 0

    BarColors { id: colors }

    property bool hovering: false

    readonly property string cpuText: SysStats.cpuPct < 0 ? "--" : SysStats.cpuPct + "%"
    readonly property string detailText: SysStats.cpuPct < 0
        ? "| 󰍛 -- |"
        : "| 󰍛 " + SysStats.cpuPct + "% · " + SysStats.cpuTemp + "°C |"

    text: hovering ? detailText : "| 󰍛 " + cpuText + " |"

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
