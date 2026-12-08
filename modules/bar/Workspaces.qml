import QtQuick

// Workspace cells laid out in a plain Row so the indicator can anchor to
// root coordinates; a RowLayout as root would fight the indicator's x.
Item {
    id: root

    property string screenName: ""

    implicitWidth: cells.implicitWidth
    implicitHeight: 24

    // Row index (in the full model) of the focused workspace on screenName,
    // or -1 when focus is on another output. Driven from niri events.
    property int focusedRow: -1
    //armed only after the first sync, so the initial jump doesn't animate.
    property bool armed: false

    BarColors { id: colors }

    Row {
        id: cells
        anchors {
            left: parent.left
            top: parent.top
            bottom: parent.bottom
        }
        spacing: 0

        Repeater {
            id: repeater
            model: niri.workspaces

            Rectangle {
                width: 26
                height: 24
                color: "transparent"
                visible: model.output === root.screenName

                Text {
                    anchors.centerIn: parent
                    text: (model.index).toString()
                    color: model.isFocused ? colors.accent : model.isActive ? colors.blue : colors.subtext
                    font.family: "IosevkaTermSlab Nerd Font"
                    font.pixelSize: 12
                    font.bold: model.isFocused
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: niri.focusWorkspaceById(model.id)
                }
            }
        }
    }

    // Single under-bar that slides to whichever visible cell is focused.
    Rectangle {
        id: indicator

        readonly property Item target: root.focusedRow >= 0 ? repeater.itemAt(root.focusedRow) : null

        anchors.bottom: root.bottom
        height: 2
        x: target ? target.x : 0
        width: target ? target.width : 26
        visible: target !== null
        color: colors.accent

        Behavior on x {
            enabled: root.armed
            NumberAnimation {
                duration: 200
                easing.type: Easing.OutCubic
            }
        }
    }

    function setFocusedRow(row) {
        if (row === root.focusedRow) return
        const first = root.focusedRow < 0
        root.focusedRow = row
        // Arm the Behavior one frame after the first real position, so the
        // initial snap to the focused workspace doesn't animate past workspaces.
        if (first && row >= 0) Qt.callLater(function() { root.armed = true })
    }

    // Full rescan: only reliable path when the workspace list itself changed.
    function scanFocusedRow() {
        for (let i = 0; i < niri.workspaces.count; i++) {
            const ws = niri.workspaces.get(i)
            if (ws.output === root.screenName && ws.isFocused) {
                root.setFocusedRow(i)
                return
            }
        }
        root.setFocusedRow(-1)
    }

    Component.onCompleted: scanFocusedRow()

    Connections {
        target: niri

        function onRawEventReceived(event) {
            if (event.WorkspaceActivated !== undefined) {
                const act = event.WorkspaceActivated
                if (!act.focused) return
                const row = niri.workspaces.indexOfId(act.id)
                const ws = row >= 0 ? niri.workspaces.get(row) : null
                root.setFocusedRow(ws && ws.output === root.screenName ? row : -1)
            } else if (event.WorkspacesChanged !== undefined) {
                // List changed (workspace opened/closed/moved): rescan, and
                // nudge the target lookup one frame later so the Row has
                // repositioned the cells before the indicator follows.
                Qt.callLater(root.scanFocusedRow)
            }
        }
    }
}
