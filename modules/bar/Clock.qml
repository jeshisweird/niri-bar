import QtQuick

Text {
    id: root
    color: colors.text
    font.family: "IosevkaTermSlab Nerd Font"
    font.pixelSize: 13
    font.bold: true
    leftPadding: 15
    rightPadding: 15
    topPadding: 4
    BarColors { id: colors }

    property bool expanded: false

    // Formatted from a QML Date instead of spawning `date` every 10s. That was
    // 8,640 forks a day to display a changing string, and it could only tick
    // once per 10s because each tick cost a process. A Timer setting a Date
    // costs nothing, so the expanded form can update every second.
    property date now: new Date()

    text: expanded
        ? Qt.formatDateTime(now, "dddd, MMMM d, hh:mm:ss AP")
        : Qt.formatDateTime(now, "hh:mm AP")

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.expanded = !root.expanded
    }
}
