import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Hover menu for the audio module: master volume slider, mute toggle, and
// the list of output sinks (click to switch the default). Open/close
// mechanics match BatteryPopup/MusicPopup.
PopupWindow {
    id: popup

    // Set by Audio.qml (same contract as BatteryPopup).
    property var target: null
    property bool anchorHovered: false
    property var panelWindow: null

    property bool shown: false
    property real expand: shown ? 1 : 0

    visible: shown || expand > 0.001
    color: "transparent"
    implicitWidth: 280
    implicitHeight: contentCol.implicitHeight + 20

    Behavior on expand {
        NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
    }

    anchor.window: popup.panelWindow

    function placeUnderWidget() {
        if (!target) return
        const corner = target.mapToItem(null, 0, 0)
        let x = corner.x + target.width / 2 - implicitWidth / 2
        if (panelWindow) x = Math.min(x, panelWindow.width - implicitWidth)
        anchor.rect.x = Math.round(Math.max(0, x))
        anchor.rect.y = Math.round(corner.y + target.height)
    }

    BarColors { id: colors }

    // --- volume state ---

    // Volume itself lives in the AudioState singleton (shared with the bar
    // text), so dragging the slider moves the bar icon live. This file only
    // adds the drag-preview plumbing.
    // While dragging, the fill previews the un-applied value so the slider
    // never fights the 1s poll.
    property bool dragging: false
    property real pendingVolume: 0

    readonly property real displayVolume: dragging ? pendingVolume : AudioState.volume

    function setVolumePreview(v) {
        // Snap to 5% steps: the fill, the label and what wpctl receives all move
        // in the same increments (0.05 = one step), so the readout never claims
        // 47% while the sink sits at 45%.
        pendingVolume = Math.round(Math.max(0, Math.min(1, v)) * 20) / 20
        applyTimer.restart()
    }

    // Coalesces a stream of drag positions into one wpctl call per 60ms.
    Timer {
        id: applyTimer
        interval: 60
        onTriggered: popup.applyVolume(popup.pendingVolume)
    }

    function applyVolume(v) {
        // Optimistic: the bar icon and the slider move immediately; the
        // singleton's poll confirms (or corrects, if wpctl clamped).
        AudioState.setLocal(v)
        applyProc.command = ["sh", "-c", "wpctl set-volume @DEFAULT_AUDIO_SINK@ " + v.toFixed(3)]
        applyProc.running = false
        applyProc.running = true
    }

    function toggleMute() {
        applyProc.command = ["sh", "-c", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"]
        applyProc.running = false
        applyProc.running = true
    }

    Process {
        id: applyProc
    }

    function refresh() {
        sinksProc.running = false
        sinksProc.running = true
    }

    // --- open / close ---

    // Keep-open is driven by the single overlay MouseArea (declared last, so
    // it owns hover for the whole card; brightening is geometric off its
    // pointer position - see hoverIn).
    readonly property bool pointerInside: overlayMouse.containsMouse

    onPointerInsideChanged: if (!pointerInside) closeTimer.restart()

    // True when the overlay's pointer is within item's bounds (item coords
    // mapped into card space, which shares the window's coordinate origin).
    // The overlay tracks mouseX/mouseY reactively, so any binding on this
    // re-evaluates as the pointer moves.
    function hoverIn(item) {
        if (!overlayMouse.containsMouse) return false
        const p = item.mapToItem(card, 0, 0)
        return overlayMouse.mouseX >= p.x && overlayMouse.mouseX < p.x + item.width
            && overlayMouse.mouseY >= p.y && overlayMouse.mouseY < p.y + item.height
    }

    function show() {
        PopupState.open("audio")
        placeUnderWidget()
        shown = true
        refresh()
    }

    function maybeHide() {
        if (!pointerInside && !anchorHovered) {
            shown = false
            PopupState.closed("audio")
        }
    }

    // Opening a different popup closes this one instantly; without this,
    // adjacent widgets (audio/battery/network are all in one corner) show two
    // overlapping cards for the travel-grace window.
    Connections {
        target: PopupState
        function onCurrentChanged() {
            if (PopupState.current !== "audio") popup.shown = false
        }
    }

    Timer {
        id: closeTimer
        interval: 300
        onTriggered: popup.maybeHide()
    }

    onAnchorHoveredChanged: if (!anchorHovered) closeTimer.restart()

    // (Volume polling lives in the AudioState singleton; this card only
    // reads it.)

    // --- the sink list ---

    // { id, name, isDefault }, parsed out of wpctl status between the
    // "Sinks:" and "Sources:" headings.
    property var sinks: []
    property var sinkBuf: []
    property bool inSinks: false

    Process {
        id: sinksProc
        command: ["sh", "-c", "wpctl status"]
        onRunningChanged: {
            if (running) {
                popup.sinkBuf = []
                popup.inSinks = false
            } else {
                popup.sinks = popup.sinkBuf
            }
        }

        stdout: SplitParser {
            onRead: function(line) {
                if (!popup.inSinks) {
                    if (line.includes("Sinks:")) popup.inSinks = true
                    return
                }
                if (line.includes("Sources:")) {
                    popup.inSinks = false
                    return
                }
                let clean = line.trim()
                // No ^ anchor: every line starts with wpctl's tree glyph
                // ("│"), which is not whitespace and broke the anchored
                // match, leaving the list empty.
                let match = clean.match(/(\*?)\s*(\d+)\.\s+(.*)$/)
                if (match === null) return
                let name = match[3].replace(/\s*\[vol:[^\]]*\]\s*$/, "")
                popup.sinkBuf = popup.sinkBuf.concat([{
                    id: match[2],
                    name: name,
                    isDefault: match[1] === "*"
                }])
            }
        }
    }

    function setDefaultSink(id) {
        applyProc.command = ["sh", "-c", "wpctl set-default " + id]
        applyProc.running = false
        applyProc.running = true
        // The * marker moves only after wpctl catches up; re-poll shortly.
        sinksTimer.restart()
    }

    Timer {
        id: sinksTimer
        interval: 600
        onTriggered: sinksProc.running = true
    }

    // --- the card ---

    // Same fill as the bar, square corners, no border: it should read as the
    // bar growing downwards, not as a separate floating panel.
    Rectangle {
        id: card

        width: parent.width
        height: popup.implicitHeight * popup.expand
        clip: true
        color: Qt.alpha(colors.background, 0.8)

        ColumnLayout {
            id: contentCol
            x: 10
            y: 10
            width: card.width - 20
            spacing: 8

            // Header: level, mute state. Reads AudioState (shared with the
            // bar icon), so both move together live.
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: AudioState.muted ? "󰖁" : AudioState.volume < 0.3 ? "󰕿" : AudioState.volume < 0.7 ? "󰖀" : "󰕾"
                    color: AudioState.muted ? colors.subtext : colors.mauve
                    font.family: "IosevkaTermSlab Nerd Font"
                    font.pixelSize: 18
                }

                Text {
                    text: Math.round(popup.displayVolume * 100) + "%"
                    color: AudioState.muted ? colors.subtext : colors.text
                    font.family: "IosevkaTermSlab Nerd Font"
                    font.pixelSize: 14
                    font.bold: true
                }

                Item { Layout.fillWidth: true }

                // Just text: state color normally, brightens on hover.
                Text {
                    id: muteText
                    text: AudioState.muted ? "muted" : "mute"
                    color: popup.hoverIn(muteText)
                        ? colors.text : AudioState.muted ? colors.red : colors.subtext
                    font.family: "IosevkaTermSlab Nerd Font"
                    font.pixelSize: 10
                    font.bold: AudioState.muted

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: popup.toggleMute()
                    }
                }
            }

            // Volume slider. The grab area extends past the 4px track so a
            // click anywhere on the row lands on the thumb.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 18
                color: "transparent"

                Rectangle {
                    id: track
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 4
                    radius: 2
                    color: colors.surface

                    Rectangle {
                        width: parent.width * popup.displayVolume
                        height: parent.height
                        radius: 2
                        color: AudioState.muted ? colors.subtext : colors.accent
                    }

                    MouseArea {
                        anchors { fill: parent; margins: -8 }
                        cursorShape: Qt.PointingHandCursor
                        onPressed: (mouse) => {
                            popup.dragging = true
                            popup.setVolumePreview(
                                Math.max(0, Math.min(1, mouse.x / width)))
                        }
                        onPositionChanged: (mouse) => {
                            if (!pressed) return
                            popup.setVolumePreview(
                                Math.max(0, Math.min(1, mouse.x / width)))
                        }
                        onReleased: {
                            popup.dragging = false
                            popup.applyVolume(popup.pendingVolume)
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Qt.alpha(colors.subtext, 0.35)
            }

            Text {
                text: "Output device"
                color: colors.subtext
                font.family: "IosevkaTermSlab Nerd Font"
                font.pixelSize: 10
            }

            Repeater {
                model: popup.sinks

                delegate: Rectangle {
                    id: sinkRow
                    // modelData is a sink object from the parsed array (same
                    // context-binding pattern as the launcher's rows).
                    property var sink: modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 22
                    radius: 4
                    color: "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        spacing: 6

                        Text {
                            text: sinkRow.sink.isDefault ? "●" : "○"
                            color: sinkRow.sink.isDefault ? colors.accent : colors.subtext
                            font.family: "IosevkaTermSlab Nerd Font"
                            font.pixelSize: 11
                        }

                        Text {
                            Layout.fillWidth: true
                            text: sinkRow.sink.name
                            color: popup.hoverIn(sinkRow) || sinkRow.sink.isDefault
                                ? colors.text : colors.subtext
                            font.family: "IosevkaTermSlab Nerd Font"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: popup.setDefaultSink(sinkRow.sink.id)
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Qt.alpha(colors.subtext, 0.35)
            }

            // Footer entry point: plain text that brightens on hover.
            Item {
                id: btEntry
                Layout.fillWidth: true
                implicitHeight: 16

                RowLayout {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    spacing: 6

                    Text {
                        text: "󰂯"
                        color: popup.hoverIn(btEntry) ? colors.text : colors.subtext
                        font.family: "IosevkaTermSlab Nerd Font"
                        font.pixelSize: 12
                    }

                    Text {
                        text: "Bluetooth devices…"
                        color: popup.hoverIn(btEntry) ? colors.text : colors.subtext
                        font.family: "IosevkaTermSlab Nerd Font"
                        font.pixelSize: 11
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: openBluetooth.running = true
                }

                Process {
                    id: openBluetooth
                    command: ["kitty", "--class", "floating", "-e", "bluetuith"]
                }
            }
        }
    }

    // The hover owner: declared last = topmost, so it receives hover for the
    // whole card (controls don't track hover; they test the overlay's pointer
    // position geometrically via hoverIn). NoButton lets clicks fall through
    // to the controls below.
    MouseArea {
        id: overlayMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
    }
}
