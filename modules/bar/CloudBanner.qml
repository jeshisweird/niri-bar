// Soft drifting cloud banner for the launcher.
//
// No halftone here: at 491x118 a dot grid only has ~30 cells of height, which
// reads as screen-door speckle rather than shading. This paints smooth masses
// instead -- a hazy band of distant cloud, a far bank, and a near bank whose
// top edge is a sum of slow sines plus noise, lit from above so the billows have
// volume. Everything drifts and the edges churn; nothing is a floating blob.
//
// The shader lives in shaders/cloud.frag and is baked to .qsb (Qt 6 cannot
// compile GLSL at runtime). After editing the .frag:
//
//   ./scripts/bake-cloud.sh
import QtQuick

Item {
    id: root

    property color skyColor: "#887fb2"
    property color cloudColor: "#d6d6da"
    // Halftone dot pitch in device pixels.
    property real cell: 4
    // Which scene the shader draws; shared state, see Scene.qml.
    property int scene: Scene.current
    // Only animate while visible: the shader is paused with the launcher closed.
    property bool animate: true

    ShaderEffect {
        id: fx

        anchors.fill: parent
        fragmentShader: "shaders/cloud.frag.qsb"

        property real time: 0
        property vector2d res: Qt.vector2d(width, height)
        property color skyColor: root.skyColor
        property color cloudColor: root.cloudColor
        property real cell: root.cell
        property int scene: root.scene
    }

    // Accumulate frameTime rather than using elapsedTime, so the sky keeps its
    // phase across open/close instead of jumping when it resumes.
    FrameAnimation {
        running: root.animate
        onTriggered: fx.time += frameTime
    }
}
