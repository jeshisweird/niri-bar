import QtQuick
import QtQuick.Layouts
import Quickshell.Io

// Now-playing text. Browsers publish MPRIS too, so a YouTube tab can end up
// here; PlayerSelect ranks real players above them but still shows a browser
// when it is the only thing playing.
Rectangle {
    id: root
    clip: true
    color: "transparent"
    Layout.fillHeight: true
    Layout.preferredWidth: Math.min(200, Math.max(50, textMetrics.width + leftMargin + rightMargin))

    readonly property int leftMargin: 14
    readonly property int rightMargin: 14
    readonly property int gapPixels: 40

    BarColors { id: colors }

    // Empty string means nothing is playing, which shows the placeholder.
    property string trackText: ""
    // The winning player from PlayerSelect, so clicks toggle *this* player
    // (and not, say, a paused YouTube tab in the background).
    property string playerName: ""
    readonly property string displayText: trackText.length > 0 ? trackText : "󰎈 No music"

    // True while the pointer is over this widget, used to keep the hover card
    // open when moving from the bar into the card.
    property bool hovered: false

    // The bar window. The hover card needs it to place itself under this
    // widget; passed in by Bar.qml.
    property var panelWindow: null

    // Measured from the plain string, and the same font the Text below draws
    // with. This is what makes the scroll wrap exactly, with no seam.
    TextMetrics {
        id: textMetrics
        font: firstText.font
        text: root.displayText
    }

    readonly property real scrollDistance: textMetrics.width + gapPixels
    readonly property bool needsScroll: textMetrics.width > width - leftMargin - rightMargin

    // Moves from 0 to scrollDistance, over and over. Because the second copy
    // sits exactly scrollDistance to the right of the first, the moment it
    // wraps the two are pixel-identical, so nothing visibly jumps.
    property real scrollOffset: 0

    Item {
        id: marquee
        anchors.fill: parent
        clip: true

        Text {
            id: firstText
            text: root.displayText
            x: root.leftMargin - root.scrollOffset
            y: (parent.height - height) / 2
            color: root.trackText.length > 0 ? colors.text : colors.subtext
            font.family: "IosevkaTermSlab Nerd Font"
            font.pixelSize: 11
        }

        Text {
            id: secondText
            visible: root.needsScroll
            text: root.displayText
            x: root.leftMargin + root.scrollDistance - root.scrollOffset
            y: firstText.y
            color: firstText.color
            font: firstText.font
        }
    }

    // A light glint sweeps across the now-playing text. Only shown while a
    // track is actually playing; paused or the "no music" placeholder stays
    // still so the motion means "something is on".
    Shimmer {
        anchors.fill: marquee
        maskSource: marquee
        running: root.trackText.length > 0
    }

    NumberAnimation {
        id: scrollAnim
        target: root
        property: "scrollOffset"
        from: 0
        to: root.scrollDistance
        duration: root.scrollDistance * 30
        loops: Animation.Infinite
        running: root.needsScroll
    }

    onNeedsScrollChanged: if (!needsScroll) root.scrollOffset = 0

    // A new track restarts the scroll from the beginning, which is also what
    // stops the old title from lingering mid-slide.
    onTrackTextChanged: root.scrollOffset = 0

    // Runs every 3 seconds. The shell always prints exactly one line, so an
    // empty line reliably means "no player is playing", instead of no output
    // arriving at all and the previous title sticking around forever.
    // Paused counts as present: a paused tab or track still exists, and only a
    // closed tab or stopped player should clear the bar.
    // Which player wins is decided in PlayerSelect, shared with the hover card.
    // Browsers are ranked last but still shown if nothing else is playing.
    // Track-change cache for the mpd full-artist refetch (see the handler).
    property string mpdTitleCache: ""

    Process {
        id: playerctlProc
        command: ["sh", "-c",
            "out=$(" + PlayerSelect.command("{{playerName}}|{{status}}|{{artist}}|{{title}}")
            + " | cut -d'|' -f1,3-); " +
            "printf '%s\\n' \"$out\""]

        stdout: SplitParser {
            onRead: function(line) {
                let clean = line.trim()
                if (clean === "") {
                    root.trackText = ""
                    root.playerName = ""
                    // The manually-picked player is gone (tab closed / player
                    // stopped). Drop the override so the next poll falls back
                    // to the rank winner instead of leaving the bar dead.
                    if (PlayerSelect.override.length > 0) PlayerSelect.override = ""
                    return
                }
                // Fields are "playerName|artist|title"; title may contain "|".
                let sep = clean.indexOf("|")
                if (sep === -1) {
                    root.trackText = clean
                    return
                }
                let name = clean.substring(0, sep)
                if (name !== root.playerName) root.playerName = name
                let artistTitle = clean.substring(sep + 1)
                sep = artistTitle.indexOf("|")
                let artist = sep === -1 ? artistTitle : artistTitle.substring(0, sep)
                let title = sep === -1 ? "" : artistTitle.substring(sep + 1).trim()
                artist = artist.trim()
                // MPD truncates multi-artist tags through MPRIS (last value
                // only); prefer the full list from the protocol when present.
                if (name === "mpd") {
                    if (title !== root.mpdTitleCache) {
                        root.mpdTitleCache = title
                        PlayerSelect.refreshMpdArtist()
                    }
                    if (PlayerSelect.mpdArtists.length > 0)
                        artist = PlayerSelect.mpdArtists
                }
                let joined = artist.length > 0 ? artist + " - " + title : title
                if (joined !== root.trackText) root.trackText = joined
            }
        }
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            playerctlProc.running = false
            playerctlProc.running = true
        }
    }

    // The switch button changed which player we show: re-poll right away so the
    // bar text swaps immediately instead of waiting up to 3s for the timer.
    Connections {
        target: PlayerSelect
        function onOverrideChanged() {
            playerctlProc.running = false
            playerctlProc.running = true
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: {
            root.hovered = true
            if (root.trackText.length > 0) playerPopup.show()
        }
        onExited: root.hovered = false
        onClicked: {
            // Toggle the player that is actually shown, not playerctl's default
            // (which can be a paused browser tab while music is playing).
            if (root.playerName.length > 0) {
                playPause.running = false
                playPause.running = true
            }
        }
    }

    // Hover card with thumbnail and progress. Separate file so this one stays
    // readable.
    MusicPopup {
        id: playerPopup
        target: root
        anchorHovered: root.hovered
        panelWindow: root.panelWindow
    }

    Process { id: playPause; command: ["playerctl", "play-pause", "-p", root.playerName] }
}
