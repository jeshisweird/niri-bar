import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

// Application launcher (drun replacement) with a banner header, rofi-style
// "Launch:" prompt and text rows: the procedural banner on top, then a query
// line, then a flat list where the selected row is a solid accent bar with
// inverted text.
//
// Modal input like Cliphist.qml: opens in normal mode (j/k move, typing
// does nothing), `/` enters search, Esc leaves search and Esc again closes,
// Enter launches the selected entry.
//
// The window reserves NO screen space (ExclusionMode.Ignore): rofi also
// floats, and reserving space would drag all tiled windows around.
PanelWindow {
    id: root

    property bool shown: false
    property bool animating: false
    readonly property bool open: shown || animating
    property bool searching: false

    property var filteredApps: []
    property int selected: 0
    // Launch frequency (entry.id -> {count, last}), persisted so the empty
    // query result is ordered most-used first, like rofi's usage history.
    property var launchCounts: ({})
    readonly property int rowCount: 8
    readonly property int rowHeight: 30
    readonly property string mono: "JetBrainsMono Nerd Font"

    // Placeholder art for the banner is no longer used: the banner is the
    // procedural CloudBanner (shaders/cloud.frag). assets/launcher-banner.*
    // is kept only as a fallback sketch.

    anchors { top: true }
    margins.top: (root.screen.height - contentCard.height) / 2
    implicitWidth: Math.max(440, root.screen.width * 0.32)
    implicitHeight: root.open ? contentCard.height : 0
    color: "transparent"
    aboveWindows: true
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "launcher"
    WlrLayershell.keyboardFocus: root.shown
        ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // No IpcHandler here: one instance exists per screen, and quickshell keeps
    // only ONE handler per target ("will not be used because another handler is
    // registered for target launcher"), so the toggle always landed on the same
    // screen. shell.qml owns the handler and routes to the focused screen.

    FileView {
        id: historyFile
        path: Quickshell.env("HOME") + "/.local/state/qs-launcher-history.json"
        // Missing file is the normal first-run state, not worth a warning.
        printErrors: false
        onLoaded: root.loadHistory()
        onLoadFailed: root.launchCounts = ({})
    }

    function loadHistory() {
        const raw = historyFile.text()
        try {
            root.launchCounts = raw.length > 0 ? JSON.parse(raw) : {}
        } catch (e) {
            root.launchCounts = {}
        }
        root.refilter()
    }

    // DesktopEntries.applications is built lazily on first access and scanned
    // asynchronously, so it is still empty for the first ~200ms after the shell
    // starts (and arrives in dribs). refilter() snapshots it, so without this
    // the first Mod+D after every start showed an empty or half-filled list
    // until you typed something.
    readonly property int appCount: DesktopEntries.applications.values.length
    onAppCountChanged: root.refilter()

    function bumpHistory(id) {
        if (!id || id.length === 0) return
        const rec = root.launchCounts[id] || { count: 0, last: 0 }
        rec.count += 1
        rec.last = Date.now()
        root.launchCounts[id] = rec
        historyFile.setText(JSON.stringify(root.launchCounts))
    }

    function toggle() {
        if (root.open) root.close()
        else root.openNow()
    }

    function openNow() {
        exitTimer.stop()
        root.animating = false
        root.shown = true
        root.searching = false
        searchField.text = ""
        root.refilter()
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

    function startSearch() {
        root.searching = true
        searchField.forceActiveFocus()
    }

    function stopSearch() {
        searchField.text = ""
        root.searching = false
        list.forceActiveFocus()
    }

    // Lets the slide-up animation play before the surface collapses to 0.
    Timer {
        id: exitTimer
        interval: 220
        onTriggered: root.animating = false
    }

    // DesktopEntry.execute() ignores runInTerminal (quickshell documents it),
    // so a Terminal=true entry like btop or htop used to be spawned detached
    // with no TTY: it died instantly and Enter looked like it did nothing.
    // Those open in kitty with an INTERACTIVE zsh (-i), the same shape the
    // wifi and audio popups use for nmtui/bluetuith, so ~/.zshrc is sourced
    // (aliases, PATH, prompt) before the command runs.
    readonly property string terminal: "kitty"

    function shellQuote(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'"
    }

    function launch(entry) {
        if (entry.runInTerminal) {
            const args = [root.terminal]
            if (entry.workingDirectory.length > 0)
                args.push("--directory", entry.workingDirectory)
            args.push("-e", "zsh", "-i", "-c",
                entry.command.map(root.shellQuote).join(" "))
            Quickshell.execDetached(args)
        } else {
            entry.execute()
        }
        root.bumpHistory(entry.id)
        root.close()
    }

    function launchSelected() {
        if (root.selected >= 0 && root.selected < root.filteredApps.length)
            root.launch(root.filteredApps[root.selected])
    }

    // Cycle like rofi's listview { cycle: true; }.
    // Wrapping jumps instantly (animating across the whole list is slow);
    // normal steps keep the default highlight animation.
    function moveDown() {
        const n = root.filteredApps.length
        if (n === 0) return
        const wrapping = root.selected === n - 1
        if (wrapping) list.highlightMoveDuration = 0
        root.selected = (root.selected + 1) % n
        if (wrapping) Qt.callLater(() => { list.highlightMoveDuration = 150 })
        list.positionViewAtIndex(root.selected, ListView.Contain)
    }

    function moveUp() {
        const n = root.filteredApps.length
        if (n === 0) return
        const wrapping = root.selected === 0
        if (wrapping) list.highlightMoveDuration = 0
        root.selected = (root.selected - 1 + n) % n
        if (wrapping) Qt.callLater(() => { list.highlightMoveDuration = 150 })
        list.positionViewAtIndex(root.selected, ListView.Contain)
    }

    function pageMove(delta) {
        const n = root.filteredApps.length
        if (n === 0) return
        root.selected = Math.max(0, Math.min(n - 1, root.selected + delta))
        list.positionViewAtIndex(root.selected, ListView.Contain)
    }

    // Substring scoring over name/generic/keywords/comment/id, closest to
    // rofi's normal matching: name prefixes first, then the other fields.
    function score(entry, q) {
        const contains = s => s.toLowerCase().includes(q)
        if (entry.name.toLowerCase().startsWith(q)) return 0
        if (contains(entry.name)) return 1
        if (contains(entry.genericName)) return 2
        if (entry.keywords.some(k => k.toLowerCase().includes(q))) return 3
        if (contains(entry.comment) || contains(entry.id)) return 4
        return -1
    }

    function refilter() {
        const q = searchField.text.trim().toLowerCase()
        const all = DesktopEntries.applications.values
        if (q === "") {
            // Most used first, recency ignored, name breaks ties.
            root.filteredApps = all.slice().sort((a, b) => {
                const ca = root.launchCounts[a.id] ? root.launchCounts[a.id].count : 0
                const cb = root.launchCounts[b.id] ? root.launchCounts[b.id].count : 0
                if (ca !== cb) return cb - ca
                return a.name.localeCompare(b.name)
            })
        } else {
            root.filteredApps = all
                .map(entry => { return { entry: entry, rank: score(entry, q) } })
                .filter(x => x.rank >= 0)
                .sort((a, b) => a.rank - b.rank
                    || (root.launchCounts[b.entry.id] ? root.launchCounts[b.entry.id].count : 0)
                     - (root.launchCounts[a.entry.id] ? root.launchCounts[a.entry.id].count : 0)
                    || a.entry.name.localeCompare(b.entry.name))
                .map(x => x.entry)
        }
        root.selected = 0
        list.positionViewAtBeginning()
    }

    // Square corners, palette border: a terminal-ish card rather than a rounded
    // popup. Contents are laid out in a plain Column so each band can own its
    // height (layouts would need Layout.preferredHeight for the same thing).
    Rectangle {
        id: contentCard

        width: parent.width
        height: contentCol.implicitHeight
        radius: 0
        // No fill: the banner region is genuinely transparent, so its dither sits
        // over the wallpaper. The panel below it carries the card colour.
        color: "transparent"

        // Card colour starts where the banner ends.
        Rectangle {
            y: banner.height
            width: parent.width
            height: contentCard.height - banner.height
            color: Qt.alpha(colors.background, 0.92)
        }

        // Scrim behind the banner only: the dither stays see-through, but the
        // wallpaper behind it no longer washes the dots out.
        Rectangle {
            width: parent.width
            height: banner.height
            color: Qt.alpha(colors.background, 0.85)
        }

        // Keyed on `shown`, not `open`: during the exit phase (`animating`)
        // the card slides up and fades while the surface stays tall; the 0x0
        // collapse happens only after exitTimer, so nothing is visible when
        // the height snaps to 0. Keying this off `open` skipped the animation
        // entirely and glitched a clipped frame at the top.
        y: root.shown ? 0 : -(height + 28)
        opacity: root.shown ? 1 : 0
        Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 200 } }

        Column {
            id: contentCol

            width: parent.width
            spacing: 0

            // --- Banner -------------------------------------------------
            Item {
                id: banner

                width: parent.width
                // Wide strip, like the reference. Keeps its aspect as the card
                // width changes.
                height: Math.round(width * 0.24)
                clip: true

                // Procedural animated cloud (shaders/cloud.frag). Colors come
                // from the wallpaper palette, so this recolors with `wp`.
                CloudBanner {
                    id: cloud

                    anchors.fill: parent
                    skyColor: colors.accent
                    cloudColor: colors.text
                    animate: root.open
                }
            }

            // --- Query line ---------------------------------------------
            RowLayout {
                id: headerRow

                width: parent.width
                height: 40
                spacing: 8

                Text {
                    Layout.leftMargin: 16
                    text: "Launch:"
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

                    // Handled here rather than via Shortcut elements:
                    // TextEdit emits ShortcutOverride for arrows and claims
                    // them, which silently killed the shortcuts.
                    Keys.onPressed: (event) => {
                        switch (event.key) {
                        case Qt.Key_Down:
                            root.moveDown(); event.accepted = true; break
                        case Qt.Key_Up:
                            root.moveUp(); event.accepted = true; break
                        case Qt.Key_PageDown:
                            root.pageMove(root.rowCount); event.accepted = true; break
                        case Qt.Key_PageUp:
                            root.pageMove(-root.rowCount); event.accepted = true; break
                        case Qt.Key_Return:
                        case Qt.Key_Enter:
                            root.launchSelected(); event.accepted = true; break
                        case Qt.Key_Escape:
                            root.stopSearch(); event.accepted = true; break
                        }
                    }
                }

                Text {
                    visible: !root.searching
                    Layout.fillWidth: true
                    Layout.rightMargin: 16
                    text: "j k move  ·  / search  ·  \u23CE launch  ·  esc close"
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

            // --- Results ------------------------------------------------
            // Flat, contiguous rows, no panel behind them. The selected row is
            // a solid accent bar with inverted text, the way fzf highlights.
            ListView {
                id: list

                width: parent.width
                // Fixed box, like the reference: the card keeps its size while
                // you type instead of jumping around per result count.
                height: root.rowCount * root.rowHeight
                spacing: 0
                interactive: false
                clip: true
                focus: !root.searching
                currentIndex: root.selected
                model: root.filteredApps

                // Normal mode: keys live here (the TextEdit only has focus
                // while searching). Same set as Cliphist.qml, plus the
                // launcher's PageUp/PageDown.
                Keys.onPressed: (event) => {
                    switch (event.key) {
                    case Qt.Key_J:
                        root.moveDown(); event.accepted = true; break
                    case Qt.Key_K:
                        root.moveUp(); event.accepted = true; break
                    case Qt.Key_Down:
                        root.moveDown(); event.accepted = true; break
                    case Qt.Key_Up:
                        root.moveUp(); event.accepted = true; break
                    case Qt.Key_PageDown:
                        root.pageMove(root.rowCount); event.accepted = true; break
                    case Qt.Key_PageUp:
                        root.pageMove(-root.rowCount); event.accepted = true; break
                    case Qt.Key_Slash:
                        root.startSearch(); event.accepted = true; break
                    case Qt.Key_Return:
                    case Qt.Key_Enter:
                        root.launchSelected(); event.accepted = true; break
                    case Qt.Key_Escape:
                        root.close(); event.accepted = true; break
                    }
                }

                delegate: Item {
                    id: row

                    // modelData is a DesktopEntry from the filtered array.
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

                    RowLayout {
                        anchors {
                            left: parent.left
                            right: parent.right
                            leftMargin: 16
                            rightMargin: 16
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 8

                        Text {
                            text: row.entry.name
                            color: row.isSelected ? colors.background : colors.text
                            font.family: root.mono
                            font.pointSize: 9
                            font.bold: row.isSelected
                            elide: Text.ElideRight
                            Layout.maximumWidth: row.width * 0.55
                        }

                        Text {
                            visible: row.entry.comment !== ""
                            Layout.fillWidth: true
                            text: row.entry.comment !== "" ? "(" + row.entry.comment + ")" : ""
                            color: row.isSelected ? Qt.alpha(colors.background, 0.65)
                                                  : Qt.alpha(colors.text, 0.55)
                            font.family: root.mono
                            font.pointSize: 9
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.launch(row.entry)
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
