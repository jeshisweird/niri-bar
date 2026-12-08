pragma Singleton
import Quickshell
import Quickshell.Io

// One home for "which player does the bar speak for", so the bar text and the
// hover card can never pick different players.
Singleton {
    id: root

    // Browsers publish MPRIS like any music player, and they sort ahead of
    // real players by name, so a YouTube tab would win by default. Anything
    // whose player name starts with one of these is ranked last instead of
    // hidden: a browser is still better than nothing.
    readonly property var browserNames: [
        "firefox", "chromium", "chrome", "brave", "vivaldi",
        "epiphany", "opera", "helium", "zen"
    ]

    readonly property string browserPattern: "^(" + browserNames.join("|") + ")"

    // Manual override, set by the hover card's switch button. When non-empty
    // the bar and the card show THIS player instead of the rank winner, so a
    // paused MPD can be swapped out for a playing YouTube tab. "" means auto
    // (use the rank below). The ranking itself is untouched; an override just
    // bypasses it. If the chosen player disappears, Music.qml clears this so
    // the bar falls back to auto instead of going dead.
    property string override: ""

    // Shell that prints the winning player's line, or nothing. `format` is a
    // playerctl format whose fields are separated by |.
    //
    // With no override, ranking decides (lower wins):
    //   0 playing, not a browser    1 paused, not a browser
    //   2 playing, browser          3 paused, browser
    // Ties keep playerctl's own order, so this is a stable preference, not a
    // shuffle. Paused counts as present everywhere: only a closed tab or a
    // stopped player makes a line disappear.
    function command(format) {
        // Manual pick: fetch exactly this one player, bypassing the rank.
        if (root.override.length > 0) {
            return "playerctl -p '" + root.override + "' metadata --format '" + format + "' 2>/dev/null"
        }
        return "playerctl -a metadata --format '" + format + "' 2>/dev/null"
            + " | awk -F'|' -v browsers='" + browserPattern + "' '"
            + "BEGIN { best = 99 }"
            + " $2 ~ /^(Playing|Paused)$/ {"
            + "   rank = (tolower($1) ~ browsers ? 2 : 0) + ($2 == \"Playing\" ? 0 : 1);"
            + "   if (rank < best) { best = rank; line = $0 }"
            + " }"
            + " END { if (best < 99) print line }'"
    }

    // Prints the name of every currently active (playing/paused) player, one
    // per line. The switch button uses this to know what it can cycle through.
    function listCommand() {
        return "playerctl -a metadata --format '{{playerName}}|{{status}}' 2>/dev/null"
            + " | awk -F'|' '$2 ~ /^(Playing|Paused)$/ { print $1 }'"
    }

    // MPD hands MPRIS only the LAST artist of a multi-artist tag (a file
    // tagged "Porter Robinson;TEED" shows as just "TEED"), while the protocol
    // exposes every value. Consumers showing an mpd track call
    // refreshMpdArtist() when the track changes and display mpdArtists
    // instead of the {{artist}} field. Empty when nothing is playing.
    property string mpdArtists: ""

    function refreshMpdArtist() {
        mpdArtProc.running = false
        mpdArtProc.running = true
    }

    Process {
        id: mpdArtProc
        command: ["sh", "-c",
            "(printf 'currentsong\\nclose\\n'; sleep 0.2) | nc -q1 127.0.0.1 6600"
            + " | awk -F': ' '/^Artist:/{a = a (a ? \", \" : \"\") $2} END{print a}'"]

        stdout: SplitParser {
            onRead: function(line) {
                let a = line.trim()
                root.mpdArtists = a.length > 0 ? a : ""
            }
        }
    }
}
