pragma Singleton
import Quickshell

// Which hover popup currently owns the pointer flow ("audio", "wifi",
// "battery", "music", or "" for none). Adjacent bar widgets would otherwise
// show two overlapping cards for the length of the travel-grace timer:
// opening one popup closes the others immediately. A popup closing on its
// own (pointer left) clears the name; a popup closed by ANOTHER opening
// doesn't, so the closing popup can't clobber the opener.
Singleton {
    property string current: ""

    function open(name) {
        current = name
    }

    function closed(name) {
        if (current === name) current = ""
    }

    // Close whichever popup is open. Clearing `current` is enough: each
    // popup's Connections handler hides itself when it is no longer current.
    // Used when the bar is hidden, otherwise a card stays floating over the
    // desktop anchored to a widget that is no longer drawn.
    function dismissAll() {
        current = ""
    }
}
