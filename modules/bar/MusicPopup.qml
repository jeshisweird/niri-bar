import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Hover card for the music module: thumbnail, title, artist, and how far
// through the track we are.
PopupWindow {
    id: popup

    // Set by Music.qml. `target` is the bar widget to hang under,
    // `anchorHovered` is true while the pointer is over that widget, and
    // `panelWindow` is the bar window the card is positioned against.
    property var target: null
    property bool anchorHovered: false
    property var panelWindow: null

    // `shown` is the desired state. The window itself stays mapped until the
    // collapse finishes, otherwise there is nothing left on screen to animate.
    property bool shown: false

    // Animated 0..1. Not readonly, because Behavior needs a writable
    // property to drive; the binding below is what sets the target value.
    property real expand: shown ? 1 : 0

    visible: shown || expand > 0.001
    color: "transparent"
    implicitWidth: 300
    // The card grows a lyrics strip (~3 lines) when the shown mpd track has
    // synced lyrics; Behavior on the card's height animates the change.
    implicitHeight: 124

    Behavior on expand {
        NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
    }

    // The anchor rect is an offset within the bar window, so both values are
    // simple offsets in screen space. The defaults (edges Top|Left, gravity
    // Bottom|Right) put the popup's top-left corner on the rect's point, which
    // is what the old parentWindow/relativeX/relativeY did before quickshell
    // deprecated them.
    anchor.window: popup.panelWindow

    // Called when the card opens, not bound at creation: the bar has not laid
    // the widget out yet at that point and reports x = 0, which put the card at
    // the far left of the screen. Measured with this: card centre is within
    // half a pixel of the widget's centre, and the top edge sits exactly on the
    // bar's bottom edge.
    function placeUnderWidget() {
        if (!target) return
        const corner = target.mapToItem(null, 0, 0)
        anchor.rect.x = Math.round(corner.x + target.width / 2 - implicitWidth / 2)
        anchor.rect.y = Math.round(corner.y + target.height)
    }

    BarColors { id: colors }

    // --- what the player is doing right now ---

    property string status: ""
    property real positionUs: 0
    property real lengthUs: 0
    property string artist: ""
    property string title: ""
    property string artUrl: ""

    // Track-change cache for the mpd full-artist refetch (see metaProc).
    property string mpdTitleCache: ""

    // Fades the lyrics strip on every line change.

    Connections {
        target: popup
        function onLyricIndexChanged() {
        }
    }

    // --- synced lyrics (mpd only) ---

    // Raw .lrc text of the current track while being read, and the parsed
    // [{t: seconds, text: line}] list afterwards. Empty for non-mpd players
    // and for tracks without a sidecar .lrc.
    property string lyricsRaw: ""
    property var lyrics: []

    function parseLrc(text) {
        let out = []
        text.split("\n").forEach(function(line) {
            // Several stamps may precede one lyric line ("[00:01.2][00:05] x");
            // the text starts after the last one.
            const stamps = line.match(/\[\d{1,3}:\d{2}(?:\.\d{1,3})?\]/g)
            if (!stamps) return
            let text = line.substring(stamps.reduce(function(end, s) {
                return line.indexOf(s, end) + s.length
            }, 0)).trim()
            stamps.forEach(function(s) {
                const m = s.match(/\[(\d{1,3}):(\d{2})(?:\.(\d{1,3}))?\]/)
                out.push({ t: parseInt(m[1]) * 60 + parseInt(m[2])
                    + (m[3] ? parseFloat("0." + m[3]) : 0), text: text })
            })
        })
        out.sort(function(a, b) { return a.t - b.t })
        return out
    }

    // Line currently being sung: the last stamped line at or before the
    // position. Reevaluates on every position poll (1s), which is fine for
    // line-level karaoke.
    readonly property int lyricIndex: {
        let idx = -1
        const sec = positionUs / 1000000
        for (let i = 0; i < lyrics.length; i++) {
            if (lyrics[i].t <= sec) idx = i
            else break
        }
        return idx
    }

    // Same file, .lrc instead of the audio extension (LRCGET convention).
    Process {
        id: lyricProc
        command: ["sh", "-c",
            "F=$(mpc --format '%file%' current 2>/dev/null)"
            + " && LRC=\"${HOME}/Music/${F%.*}.lrc\""
            + " && [ -f \"$LRC\" ] && cat \"$LRC\""]

        onRunningChanged: if (running) popup.lyricsRaw = ""
        onExited: popup.lyrics = popup.parseLrc(popup.lyricsRaw)

        stdout: SplitParser {
            onRead: function(line) { popup.lyricsRaw += line + "\n" }
        }
    }

    function refreshLyrics() {
        lyricProc.running = false
        lyricProc.running = true
    }

    // The player the displayed line came from; seeks target this exact
    // player (not just the auto-ranked one at seek time).
    property string playerName: ""

    // Seek drag state. While dragging, the fill snaps to the pointer (the
    // 900ms smoothing is disabled) and the clock shows the drag position;
    // the actual seek happens once on release.
    property bool dragging: false
    property real dragFraction: 0

    readonly property real displayProgress: dragging ? dragFraction : progress

    function setDrag(f) {
        dragFraction = Math.max(0, Math.min(1, f))
    }

    function seekToFraction(frac) {
        if (lengthUs <= 0 || playerName.length === 0) return
        let targetUs = Math.max(0, Math.min(1, frac)) * lengthUs
        seekProc.command = ["sh", "-c",
            "playerctl -p '" + playerName.replace(/'/g, "'\\''")
            + "' position " + Math.round(targetUs / 1000000)]
        seekProc.running = false
        seekProc.running = true
        // Optimistic preview; held against stale polls by seekPending.
        positionUs = targetUs
        seekPending = true
        seekTargetUs = targetUs
        seekHoldTimer.restart()
    }

    // While a seek is in flight, position readings that disagree with the
    // target are pre-seek samples still in the pipeline; showing them makes
    // the bar jump back and re-animate forward. A reading within 3s of the
    // target confirms the seek; the timeout covers a player refusing it.
    property bool seekPending: false
    property real seekTargetUs: 0

    Timer {
        id: seekHoldTimer
        interval: 3000
        onTriggered: popup.seekPending = false
    }

    Process {
        id: seekProc
    }

    readonly property real progress: lengthUs > 0
        ? Math.max(0, Math.min(1, positionUs / lengthUs))
        : 0

    // MPRIS reports microseconds, both for position and for length.
    function clockText(us) {
        if (us <= 0) return "0:00"
        let total = Math.floor(us / 1000000)
        let mins = Math.floor(total / 60)
        let secs = total % 60
        return mins + ":" + (secs < 10 ? "0" + secs : secs)
    }

    // --- open / close ---

    // Keep-open via the overlay MouseArea (same mechanism as AudioPopup; the
    // switch glyph brightens geometrically via hoverIn).
    readonly property bool pointerInside: overlayMouse.containsMouse

    onPointerInsideChanged: if (!pointerInside) closeTimer.restart()

    function hoverIn(item) {
        if (!overlayMouse.containsMouse) return false
        const p = item.mapToItem(card, 0, 0)
        return overlayMouse.mouseX >= p.x && overlayMouse.mouseX < p.x + item.width
            && overlayMouse.mouseY >= p.y && overlayMouse.mouseY < p.y + item.height
    }

    function show() {
        PopupState.open("music")
        placeUnderWidget()
        shown = true
        refresh()
        refreshList()
    }

    function maybeHide() {
        if (!pointerInside && !anchorHovered) {
            shown = false
            PopupState.closed("music")
        }
    }

    // Opening a different popup closes this one instantly (see AudioPopup).
    Connections {
        target: PopupState
        function onCurrentChanged() {
            if (PopupState.current !== "music") popup.shown = false
        }
    }

    Timer {
        id: closeTimer
        interval: 300
        onTriggered: popup.maybeHide()
    }

    // Leaving the bar widget schedules a close; the timer gives the pointer
    // time to travel the gap into the card without it vanishing.
    onAnchorHoveredChanged: if (!anchorHovered) closeTimer.restart()

    function refresh() {
        metaProc.running = false
        metaProc.running = true
    }

    // --- switching which player is shown ---

    // Names of the active players, one per line, so the switch button knows
    // what it can cycle through. Filled by listProc each time the card opens.
    property var playerList: []
    property var listBuf: []

    function refreshList() {
        listProc.running = false
        listProc.running = true
    }

    // Cycle auto -> player1 -> player2 -> ... -> auto. Setting the override
    // makes both the card and the bar text re-poll for the chosen player
    // (each has a Connections on PlayerSelect.override).
    function cycleOverride() {
        let cycle = [""].concat(popup.playerList)
        let idx = cycle.indexOf(PlayerSelect.override)
        PlayerSelect.override = cycle[(idx + 1) % cycle.length]
    }

    Process {
        id: listProc
        command: ["sh", "-c", PlayerSelect.listCommand()]
        onRunningChanged: {
            if (running) popup.listBuf = []            // start fresh each poll
            else popup.playerList = popup.listBuf       // publish when done
        }
        stdout: SplitParser {
            onRead: function(line) {
                let n = line.trim()
                if (n.length > 0) popup.listBuf = popup.listBuf.concat([n])
            }
        }
    }

    // Re-read the card whenever the shown player changes (button press, or the
    // picked player vanished and Music fell back to auto).
    Connections {
        target: PlayerSelect
        function onOverrideChanged() { popup.refresh() }
    }

    // --- reading the player ---

    // Which player wins is decided in PlayerSelect, shared with the bar text.
    Process {
        id: metaProc
        command: ["sh", "-c",
            PlayerSelect.command("{{playerName}}|{{status}}|{{position}}|{{mpris:length}}|{{artist}}|{{title}}|{{mpris:artUrl}}")
            + " ; true"]

        stdout: SplitParser {
            onRead: function(line) {
                let clean = line.trim()
                if (clean === "") return
                let parts = clean.split("|")
                if (parts.length < 6) return

                popup.playerName = parts[0]
                popup.status = parts[1]

                // Drop pre-seek position samples (see seekPending above);
                // everything else in the line still applies.
                let us = parseFloat(parts[2]) || 0
                if (popup.seekPending) {
                    if (Math.abs(us - popup.seekTargetUs) < 3000000)
                        popup.seekPending = false
                    else
                        return
                }
                popup.positionUs = us
                popup.lengthUs = parseFloat(parts[3]) || 0
                popup.artist = parts[4]
                popup.artUrl = parts[parts.length - 1]
                popup.title = parts.slice(5, parts.length - 1).join("|")

                // MPD truncates multi-artist tags through MPRIS (last value
                // only); fetch the full list from the protocol when the track
                // changes and prefer it while it is available.
                if (popup.playerName === "mpd") {
                    if (popup.title !== popup.mpdTitleCache || popup.lyrics.length === 0) {
                        popup.mpdTitleCache = popup.title
                        PlayerSelect.refreshMpdArtist()
                        popup.refreshLyrics()
                    }
                    if (PlayerSelect.mpdArtists.length > 0)
                        popup.artist = PlayerSelect.mpdArtists
                } else if (popup.lyrics.length > 0) {
                    // Lyrics are mpd-only (the sidecar path comes from mpc,
                    // which knows nothing about other players).
                    popup.lyrics = []
                }
            }
        }
    }

    // Polled once a second while the card is open, and not at all otherwise.
    Timer {
        interval: 1000
        repeat: true
        running: popup.shown
        onTriggered: popup.refresh()
    }

    // --- the card itself ---

    // Same fill as the bar, square corners, no border: it should read as the
    // bar growing downwards, not as a separate floating panel. The height does
    // the animating so the contents are revealed from the top edge down.
    Rectangle {
        id: card

        width: parent.width
        height: popup.implicitHeight * popup.expand
        clip: true
        color: Qt.alpha(colors.background, 0.8)

        // Animate growth when the lyrics strip appears mid-track (card is
        // already visible; the height change is animated like the expand).
        Behavior on height {
            enabled: popup.expand >= 1
            NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
        }

        RowLayout {
            x: 4
            y: 4
            width: card.width - 8
            // Grows with the card so the lyrics strip (now inline, above the
            // progress bar) gets room instead of leaving a gap at the bottom.
            height: popup.implicitHeight - 8
            spacing: 8

            // Thumbnail. Browsers often report no art at all, so this falls
            // back to the music glyph instead of showing a broken image.
            Rectangle {
                Layout.preferredWidth: 96
                Layout.preferredHeight: 96
                Layout.alignment: Qt.AlignVCenter
                radius: 5
                clip: true
                color: "transparent"

                Image {
                    id: thumb
                    anchors.fill: parent
                    source: popup.artUrl
                    fillMode: thumb.sourceSize.height > 0
                        && (thumb.sourceSize.width / thumb.sourceSize.height) < (112 / 112)
                        ? Image.PreserveAspectFit
                        : Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    // `status` here is popup.status (Playing/Paused), never the
                    // image's load status, so the thumbnail never appeared.
                    visible: popup.artUrl.length > 0 && thumb.status === Image.Ready
                }

                Text {
                    anchors.centerIn: parent
                    visible: !thumb.visible
                    text: "󰎈"
                    color: colors.subtext
                    font.family: "IosevkaTermSlab Nerd Font"
                    font.pixelSize: 28
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 2

                // Title with the player-switch button pinned to its top right.
                RowLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: popup.title.length > 0 ? popup.title : "Unknown track"
                        color: colors.text
                        font.family: "IosevkaTermSlab Nerd Font"
                        font.pixelSize: 12
                        font.bold: true
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        wrapMode: Text.NoWrap
                    }

                    // Switch which player the card (and the bar) is showing.
                    // Cycles auto -> player1 -> player2 -> ... -> auto. Plain
                    // text that brightens on hover (the overlay owns hover;
                    // hoverIn answers geometrically). Clicks reach the
                    // MouseArea because the overlay sets NoButton.
                    Text {
                        id: switchText
                        Layout.alignment: Qt.AlignTop
                        text: "⇄"
                        color: popup.hoverIn(switchText) ? colors.text : colors.subtext
                        font.family: "IosevkaTermSlab Nerd Font"
                        font.pixelSize: 14

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: popup.cycleOverride()
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: popup.artist.length > 0 ? popup.artist : " "
                    color: colors.subtext
                    font.family: "IosevkaTermSlab Nerd Font"
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }

                // Synced lyrics (mpd only): the line being sung, sitting just
                // above the progress bar. Fixed height so wrapping never shifts
                // the artist/lyrics gap; only the bottom (progress bar) moves.
                Column {
                    Layout.fillWidth: true
                    visible: true
                    Layout.preferredHeight: 30
                    clip: true
                    opacity: 1

                    Text {
                        width: parent.width
                        text: (popup.playerName === "mpd" && popup.lyricIndex >= 0)
                            ? popup.lyrics[popup.lyricIndex].text : " "
                        color: colors.text
                        font.family: "IosevkaTermSlab Nerd Font"
                        font.pixelSize: 11
                        font.bold: true
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                }

                Item { Layout.preferredHeight: 2 }

                // Progress bar. Click seeks there; drag previews live and
                // seeks on release. The MouseArea is the whole 18px row and
                // shares the track's x-mapping, so the fill tracks the
                // pointer exactly (no margin offset).
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 18
                    color: "transparent"

                    Rectangle {
                        id: track
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                        height: 4
                        radius: 2
                        color: colors.surface

                        Rectangle {
                            width: parent.width * popup.displayProgress
                            height: parent.height
                            radius: 2
                            color: colors.accent

                            // Smooth instead of jumping once per poll. The
                            // duration matches the 1s poll so consecutive
                            // animations chain without a visible stall; it
                            // never runs while dragging, or the fill would
                            // lag the pointer.
                            Behavior on width {
                                enabled: !popup.dragging
                                NumberAnimation { duration: 1000; easing.type: Easing.Linear }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onPressed: (mouse) => {
                            popup.dragging = true
                            popup.setDrag(mouse.x / width)
                        }
                        onPositionChanged: (mouse) => {
                            if (popup.dragging) popup.setDrag(mouse.x / width)
                        }
                        onReleased: (mouse) => {
                            popup.seekToFraction(mouse.x / width)
                            popup.dragging = false
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        text: popup.clockText(popup.dragging
                            ? popup.dragFraction * popup.lengthUs
                            : popup.positionUs)
                        color: colors.subtext
                        font.family: "IosevkaTermSlab Nerd Font"
                        font.pixelSize: 10
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: popup.lengthUs > 0 ? popup.clockText(popup.lengthUs) : "--:--"
                        color: colors.subtext
                        font.family: "IosevkaTermSlab Nerd Font"
                        font.pixelSize: 10
                    }
                }
            }
        }
    }

    // The hover owner: topmost (declared last), so it receives hover for the
    // whole card; pointerInside and the control brightening both read from
    // it. NoButton lets clicks fall through to the controls underneath.
    MouseArea {
        id: overlayMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
    }
}
