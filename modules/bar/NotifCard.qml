import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import Quickshell.Services.Notifications

// One notification card. Slides in from the right edge on arrival, slides
// back out before the notification is dismissed or expired, so the column
// below it visibly pulls up to fill the gap. Hovering pauses the countdown,
// the way mako did.
Item {
    id: root

    // The Notification object, bound from the delegate's modelData in
    // Notifs.qml. (ObjectModel doesn't initialize required properties, so a
    // plain property it is.)
    property var notif: null

    readonly property bool critical: notif !== null && notif.urgency === NotificationUrgency.Critical
    readonly property bool low: notif !== null && notif.urgency === NotificationUrgency.Low

    // Every action except "default": the default one is what a middle click
    // runs, the rest become the clickable row at the bottom of the card.
    // Capped so a chat client offering five buttons can't grow the card.
    readonly property var actionButtons: {
        if (notif === null) return []
        const out = []
        const acts = notif.actions
        for (let i = 0; i < acts.length && out.length < 3; i++)
            if (acts[i].identifier !== "default") out.push(acts[i])
        return out
    }

    width: 300
    height: card.height

    // mako semantics: the client's timeout wins when it provides one
    // (0 = never); otherwise 6000ms, except critical which never expires.
    // quickshell passes the raw D-Bus expire_timeout through, which is
    // milliseconds despite what the docs claim ("seconds" - disproven
    // empirically: -t 4000 arrives as 4000). -1 means the client gave no
    // timeout, so apply our own default.
    readonly property int timeoutMs: notif === null ? 0 : notif.expireTimeout < 0
        ? (critical ? 0 : 6000)
        : notif.expireTimeout

    property bool hovered: false
    property bool entered: false
    property bool exiting: false
    // 0 = dismissed by user, 1 = timed out. Passed to the client as the
    // close reason, like mako distinguished them.
    property int closeKind: 0

    Component.onCompleted: root.entered = true

    function beginExit(kind) {
        if (root.exiting) return
        root.closeKind = kind
        root.exiting = true
        exitTimer.restart()
    }

    // Middle click: invoke the default action (or the only one), the same
    // behavior dunst had. The card then closes.
    function invokeDefaultAction() {
        let actions = root.notif.actions
        if (actions.length === 0) return
        let chosen = actions.find(a => a.identifier === "default") || actions[0]
        chosen.invoke()
        root.beginExit(0)
    }

    Timer {
        id: timeoutTimer
        interval: root.timeoutMs
        running: interval > 0 && !root.exiting && !root.hovered
        onTriggered: root.beginExit(1)
    }

    // Lets the exit animation play before the notification object is
    // destroyed, otherwise there is nothing left on screen to animate.
    Timer {
        id: exitTimer
        interval: 220
        onTriggered: root.closeKind === 1 ? root.notif.expire() : root.notif.dismiss()
    }

    Rectangle {
        id: card

        width: parent.width
        height: contentRow.implicitHeight + 16 + (actionsRow.visible ? actionsRow.implicitHeight + 6 : 0)
        radius: 4
        color: Qt.alpha(colors.background, 0.93)
        border.width: 1
        border.color: root.critical ? colors.red
            : root.low ? colors.subtext
            : colors.accent

        // Slides from 28px off to the right into place, and back out when
        // exiting. The window clips anything past its edge, so the card
        // appears to emerge from the side of the screen.
        x: root.entered && !root.exiting ? 0 : root.width + 28
        opacity: root.exiting ? 0 : 1
        Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 200 } }

        RowLayout {
            id: contentRow
            x: 8
            y: 8
            width: card.width - 16
            spacing: 8

            // The notification's attached image (e.g. a chat avatar) wins
            // over the app icon, matching mako. Hidden entirely when the
            // client sent neither.
            IconImage {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                Layout.alignment: Qt.AlignVCenter
                visible: root.notif.image.length > 0 || root.notif.appIcon.length > 0
                source: root.notif.image.length > 0 ? root.notif.image : root.notif.appIcon
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: root.notif.summary
                    textFormat: Text.StyledText
                    color: colors.text
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 12
                    font.bold: true
                    elide: Text.ElideRight
                    visible: root.notif.summary.length > 0
                }

                // Bodies are advertised as markup, so render the StyledText
                // subset (bold, italics, links) and make links actually work.
                // Capped at 6 lines so one chatty client can't fill the screen.
                Text {
                    Layout.fillWidth: true
                    text: root.notif.body
                    textFormat: Text.StyledText
                    color: colors.text
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                    maximumLineCount: 6
                    elide: Text.ElideRight
                    visible: root.notif.body.length > 0
                    onLinkActivated: (link) => Qt.openUrlExternally(link)
                }
            }
        }

        // Left click dismisses (mako's default). Middle click runs the
        // notification's action. Hover tracking doubles as the pause for the
        // timeout timer. Declared before the content so the text sits above
        // it: a click on a link or an action button is accepted there, and
        // every other click falls through to this area.
        MouseArea {
            id: dismissArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            onEntered: root.hovered = true
            onExited: root.hovered = false
            onClicked: (mouse) => {
                if (mouse.button === Qt.LeftButton) root.beginExit(0)
                else root.invokeDefaultAction()
            }
        }

        // Non-default actions, drawn as plain labels so the card stays quiet.
        // Sits above dismissArea so its own MouseAreas get the clicks.
        Row {
            id: actionsRow
            z: 1
            x: 8
            y: contentRow.y + contentRow.implicitHeight + 6
            spacing: 20
            visible: root.actionButtons.length > 0

            Repeater {
                model: root.actionButtons

                delegate: Text {
                    id: actionLabel
                    property var action: modelData

                    text: action.text.length > 0 ? action.text : action.identifier
                    color: actionHover.containsMouse ? colors.mauve : colors.subtext
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    font.underline: actionHover.containsMouse

                    MouseArea {
                        id: actionHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            actionLabel.action.invoke()
                            root.beginExit(0)
                        }
                    }
                }
            }
        }
    }

    BarColors { id: colors }
}
