import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Clipboard history picker (cliphist), styled like the launcher.
//
// Deliberately not a rofi dmenu: the point of this window is vim-ish browsing.
// Typing does nothing until you press `/`, so j/k can move the selection; `/`
// switches to search (Esc leaves it), Enter copies, Esc closes.
//
// Same skeleton as Launcher.qml: transparent banner over the wallpaper, a card
// panel below it, and the single IpcHandler lives in shell.qml so it can route
// to the instance on the focused output.
PanelWindow {
    id: root

    property bool shown: false
    property bool animating: false
    readonly property bool open: shown || animating
    property bool searching: false
    // History as { id, text }, newest first.
    property var entries: []
    property var filtered: []
    property int selected: 0
    readonly property int rowCount: 8
    readonly property int rowHeight: 30
    readonly property string mono: "JetBrainsMono Nerd Font"

    anchors { top: true }
    margins.top: (root.screen.height - contentCard.height) / 2
    implicitWidth: Math.max(440, root.screen.width * 0.32)
    implicitHeight: root.open ? contentCard.height : 0
    color: "transparent"
    aboveWindows: true
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "clipboard"
    WlrLayershell.keyboardFocus: root.shown
        ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Process {
        id: lister

        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: root.load(text)
        }
    }

    Process {
        id: copier
    }

    function load(raw) {
        const out = []
        for (const line of raw.split("\n")) {
            if (line.length === 0) continue
            const tab = line.indexOf("\t")
            if (tab < 0) continue
            out.push({ id: line.slice(0, tab), text: line.slice(tab + 1) })
        }
        // Newest first. cliphist list already prints id-descending, but
        // sort anyway so this does not depend on upstream ordering (a
        // plain reverse() here previously put the newest clip last).
        out.sort((a, b) => parseInt(b.id, 10) - parseInt(a.id, 10))
        root.entries = out
        root.refilter()
    }

    function refilter() {
        const q = searchField.text.trim().toLowerCase()
        root.filtered = q === ""
            ? root.entries
            : root.entries.filter(e => e.text.toLowerCase().includes(q))
        root.selected = 0
        list.positionViewAtBeginning()
    }

    function openNow() {
        exitTimer.stop()
        root.animating = false
        root.shown = true
        root.searching = false
        searchField.text = ""
        root.entries = []
        root.filtered = []
        lister.running = true
        list.forceActiveFocus()
    }

    function close() {
        if (!root.open) return
        root.shown = false
        root.searching = false
        if (root.animating) return
        root.animating = true
        exitTimer.restart()
    }

    // Lets the slide-up play before the surface collapses to 0, same as the
    // launcher's exitTimer.
    Timer {
        id: exitTimer
        interval: 220
        onTriggered: root.animating = false
    }

    function toggle() {
        if (root.shown) root.close()
        else root.open()
    }

    function copySelected() {
        if (root.selected < 0 || root.selected >= root.filtered.length) return
        const id = root.filtered[root.selected].id
        copier.command = ["sh", "-c", "cliphist decode " + id + " | wl-copy"]
        copier.running = true
        root.close()
    }

    function move(delta) {
        const n = root.filtered.length
        if (n === 0) return
        root.selected = (root.selected + delta + n) % n
        list.positionViewAtIndex(root.selected, ListView.Contain)
    }

    function startSearch() {
        root.searching = true
        searchField.forceActiveFocus()
    }

    function stopSearch() {
        searchField.text = ""
        root.searching = false
        list.forceActiveFocus()
    }

    Rectangle {
        id: contentCard

        width: parent.width
        height: contentCol.implicitHeight
        color: "transparent"
        y: root.shown ? 0 : -(height + 28)
        opacity: root.shown ? 1 : 0
        Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 200 } }

        Rectangle {
            y: banner.height
            width: parent.width
            height: contentCard.height - banner.height
            color: Qt.alpha(colors.background, 0.92)
        }

        // Scrim behind the banner: keeps the dither readable over the wallpaper.
        Rectangle {
            width: parent.width
            height: banner.height
            color: Qt.alpha(colors.background, 0.85)
        }

        Column {
            id: contentCol

            width: parent.width
            spacing: 0

            Item {
                id: banner

                width: parent.width
                height: Math.round(width * 0.24)
                clip: true

                CloudBanner {
                    anchors.fill: parent
                    skyColor: colors.accent
                    cloudColor: colors.text
                    animate: root.shown
                }
            }

            RowLayout {
                width: parent.width
                height: 40
                spacing: 8

                Text {
                    Layout.leftMargin: 16
                    text: "Copy:"
                    color: colors.accent
                    font.family: root.mono
                    font.pointSize: 9
                    font.bold: true
                }

                TextEdit {
                    id: searchField

                    visible: root.searching
                    Layout.fillWidth: true
                    Layout.rightMargin: 16
                    color: colors.text
                    font.family: root.mono
                    font.pointSize: 9
                    cursorVisible: root.searching
                    selectByMouse: true
                    wrapMode: TextEdit.NoWrap
                    onTextChanged: root.refilter()

                    // Same reason as the launcher: TextEdit claims arrows via
                    // ShortcutOverride, so keys are handled here.
                    Keys.onPressed: (event) => {
                        switch (event.key) {
                        case Qt.Key_Down:
                            root.move(1); event.accepted = true; break
                        case Qt.Key_Up:
                            root.move(-1); event.accepted = true; break
                        case Qt.Key_Return:
                        case Qt.Key_Enter:
                            root.copySelected(); event.accepted = true; break
                        case Qt.Key_Escape:
                            root.stopSearch(); event.accepted = true; break
                        }
                    }
                }

                Text {
                    visible: !root.searching
                    Layout.fillWidth: true
                    text: "j k move  ·  / search  ·  \u23CE copy  ·  esc close"
                    color: Qt.alpha(colors.text, 0.45)
                    font.family: root.mono
                    font.pointSize: 9
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Qt.alpha(colors.subtext, 0.45)
            }

            ListView {
                id: list

                width: parent.width
                height: root.rowCount * root.rowHeight
                spacing: 0
                clip: true
                interactive: false
                focus: !root.searching
                currentIndex: root.selected
                model: root.filtered

                Keys.onPressed: (event) => {
                    switch (event.key) {
                    case Qt.Key_J:
                        root.move(1); event.accepted = true; break
                    case Qt.Key_K:
                        root.move(-1); event.accepted = true; break
                    case Qt.Key_Down:
                        root.move(1); event.accepted = true; break
                    case Qt.Key_Up:
                        root.move(-1); event.accepted = true; break
                    case Qt.Key_Slash:
                        root.startSearch(); event.accepted = true; break
                    case Qt.Key_Return:
                    case Qt.Key_Enter:
                        root.copySelected(); event.accepted = true; break
                    case Qt.Key_Escape:
                        root.close(); event.accepted = true; break
                    }
                }

                delegate: Item {
                    id: row

                    property var entry: modelData
                    property bool isSelected: index === root.selected

                    width: list.width
                    height: root.rowHeight

                    Rectangle {
                        anchors.fill: parent
                        color: row.isSelected ? colors.accent
                            : hover.containsMouse ? Qt.alpha(colors.subtext, 0.12)
                            : "transparent"
                    }

                    Text {
                        anchors {
                            left: parent.left
                            right: parent.right
                            leftMargin: 16
                            rightMargin: 16
                            verticalCenter: parent.verticalCenter
                        }
                        // cliphist rows can be multi-line; keep one line here.
                        text: row.entry ? row.entry.text.replace(/\s+/g, " ").trim() : ""
                        color: row.isSelected ? colors.background : colors.text
                        font.family: root.mono
                        font.pointSize: 9
                        font.bold: row.isSelected
                        elide: Text.ElideRight
                    }

                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.selected = index
                            root.copySelected()
                        }
                    }
                }
            }
        }

        // Frame drawn above the content, so the banner can't paint over it.
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.width: 1
            border.color: Qt.alpha(colors.subtext, 0.55)
        }
    }

    BarColors { id: colors }
}
