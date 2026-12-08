import QtQuick
import QtQuick.Layouts

// Pure view over CavaLevels. No process, no timers: the shared singleton in
// CavaLevels.qml owns the single cava instance and the palette file.
//
// There is deliberately no Behavior on height. cava already updates at 20fps,
// so a 50ms interpolator on top of a 50ms data source only added a second
// moving part and made the bars lag the audio.
Item {
    id: root
    Layout.fillHeight: true
    Layout.preferredWidth: barCount * barWidth + (barCount - 1) * barSpacing
    readonly property int barCount: CavaLevels.barCount
    readonly property int barWidth: 3
    readonly property int barSpacing: 2
    readonly property int maxBarHeight: 18

    Repeater {
        model: root.barCount

        delegate: Rectangle {
            x: index * (root.barWidth + root.barSpacing)
            anchors.verticalCenter: root.verticalCenter
            width: root.barWidth
            radius: 1
            color: CavaLevels.barColor
            height: Math.max(2, (CavaLevels.levels[index] / CavaLevels.maxRange) * root.maxBarHeight)
        }
    }
}
