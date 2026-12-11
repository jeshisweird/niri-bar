import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: bar

    anchors {
        top: true
        left: true
        right: true
    }

    // Hidden state (Mod+B, see BarState) collapses the height instead of
    // unmapping: a PanelWindow that starts invisible is never instantiated,
    // so a persisted hidden state would leave nothing to toggle back with.
    // At 0 the surface also stops reserving its strip of the tiling layout.
    //
    // barAnim drives both the height and the fade: 1 shown, 0 hidden, and
    // the Behavior turns a toggle into a 120ms collapse instead of a jump.
    // Deriving height from it also means a persisted hidden state starts at
    // 0 with no opening animation, since the initial binding value is set
    // before the Behavior ever sees a change.
    property real barAnim: BarState.hidden ? 0 : 1

    Behavior on barAnim {
        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
    }

    implicitHeight: Math.round(24 * barAnim)
    color: "transparent"

    BarColors { id: colors }

    Rectangle {
        anchors.fill: parent
        // Clip so nothing draws outside the strip while it is collapsing or
        // closed; a 0-height parent with clip:false still paints its rows.
        clip: true
        // 0 height alone is not enough: the surface can still paint a 1px
        // slice of the vertically centred rows (cava tops, clock glyphs)
        // when hidden, visible as a dotted sliver against the wallpaper on
        // an empty workspace. So painting stops entirely at barAnim 0 and
        // fades in proportion to it; unlike the PanelWindow itself, an Item
        // can start invisible and still come back on a binding change.
        visible: bar.barAnim > 0.001
        opacity: Math.max(0, Math.min(1, bar.barAnim))
        color: Qt.alpha(colors.background, 0.9)

        // Left: Workspaces + Window title
        RowLayout {
            id: leftSection
            anchors {
                left: parent.left
                top: parent.top
                bottom: parent.bottom
            }
            spacing: 0

            Loader { active: true; sourceComponent: Workspaces { screenName: bar.screen.name } }

            // The title lives in its own module (WindowTitle.qml) so there's
            // one home for it, shimmer and all. Same layout sizing the inline
            // copy used to carry.
            WindowTitle {
                Layout.fillHeight: true
                Layout.minimumWidth: 100
                Layout.preferredWidth: 300
            }

            Cpu {}
            Ram {}

        }

        // Center: Clock
        RowLayout {

            anchors {
                horizontalCenter: parent.horizontalCenter
                verticalCenter: parent.verticalCenter
            }
            spacing: 0

            Cava {}
            Loader { active: true; sourceComponent: Clock {} }
            Cava {}
        }

        // Right: Music, Network, Backlight, Audio, Battery
        RowLayout {
            anchors {
                right: parent.right
                top: parent.top
                bottom: parent.bottom
                rightMargin: 5
            }
            spacing: 0

            Music { panelWindow: bar }
            Network { panelWindow: bar }
            Updates {}
            Backlight {}
            Audio { panelWindow: bar }
            Battery { panelWindow: bar }
        }
    }
}
