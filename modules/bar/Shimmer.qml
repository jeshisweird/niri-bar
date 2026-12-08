import QtQuick
import Qt5Compat.GraphicalEffects

// A soft light band that sweeps across a text item, lighting only the glyphs.
//
// How it works, in three pieces:
//   1. `bandLayer` is a full-size, clipping box. Inside it a gradient Rectangle
//      (transparent -> white -> transparent) slides left to right.
//   2. A ShaderEffectSource captures bandLayer. Because bandLayer is sized to
//      the whole widget (not to the moving band), the capture always sees the
//      band wherever it currently sits. Capturing the moving rectangle directly
//      instead would stretch/misplace it.
//   3. OpacityMask clips that captured band to the shape of `maskSource` (the
//      text), so the light lands only on letters, not the gaps between them.
//
// Place this as a SIBLING of the text, both filling the same area. It must not
// be a child of maskSource, or the mask source would contain its own effect.
Item {
    id: root

    // The text (or text-containing item) whose glyphs get lit up.
    property Item maskSource: null

    // Gate the animation. Set false to freeze it wherever it currently is.
    property bool running: true

    // One sweep, then a pause before the next glint. A long pause keeps it from
    // feeling like constant motion.
    property int sweepDuration: 4200
    property int pauseDuration: 1900

    // Peak brightness of the glint, 0..1. Raise this if the sweep is too faint
    // to notice; it's the main "how obvious is it" dial.
    property real intensity: 0.5

    // How wide the soft band is, in px. Wider reads as a slower, softer wave.
    property int bandWidth: 80

    // How far the glint is pulled from pure white toward the theme accent, 0..1.
    // Kept small so it's a hint of the palette's warmth, not an orange streak.
    property real tintAmount: 0.4

    BarColors { id: colors }

    // The glint colour: white blended a little toward the accent. Reading as
    // near-white keeps the sweep subtle, but the tint ties it to the bar's
    // palette instead of a stark white flash. colors.accent is a hex string, so
    // assign it to a color property first to get at its .r/.g/.b channels.
    readonly property color accentCol: colors.accent
    readonly property color glintCol: Qt.rgba(
        (1 - tintAmount) + tintAmount * accentCol.r,
        (1 - tintAmount) + tintAmount * accentCol.g,
        (1 - tintAmount) + tintAmount * accentCol.b,
        1)

    implicitWidth: maskSource ? maskSource.width : 0
    implicitHeight: maskSource ? maskSource.height : 0

    Item {
        id: bandLayer
        anchors.fill: parent
        clip: true

        Rectangle {
            id: band
            width: root.bandWidth
            height: parent.height
            x: -width

            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(glintCol.r, glintCol.g, glintCol.b, 0) }
                GradientStop { position: 0.5; color: Qt.rgba(glintCol.r, glintCol.g, glintCol.b, root.intensity) }
                GradientStop { position: 1.0; color: Qt.rgba(glintCol.r, glintCol.g, glintCol.b, 0) }
            }

            SequentialAnimation on x {
                loops: Animation.Infinite
                running: root.running
                NumberAnimation {
                    from: -root.bandWidth
                    to: root.width + root.bandWidth
                    duration: root.sweepDuration
                    easing.type: Easing.InOutQuad
                }
                PauseAnimation { duration: root.pauseDuration }
            }
        }
    }

    OpacityMask {
        anchors.fill: parent
        // hideSource: true hides the raw band from normal rendering, so only
        // the masked (glyph-clipped) copy shows. Otherwise you also get the
        // plain gradient rectangle painted over the background.
        source: ShaderEffectSource { sourceItem: bandLayer; hideSource: true }
        maskSource: root.maskSource
    }
}
