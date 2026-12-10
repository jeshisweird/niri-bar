pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Whether the bar is hidden (Mod+B). Shared by every per-screen Bar and
// persisted, like Scene, so the choice survives restarts.
//
// The bars bind their height to this rather than toggling `visible`: a
// PanelWindow that starts with visible:false is never instantiated and cannot
// revive itself (gotcha 1), which would leave a persisted hidden state with
// no window left to toggle back. A mapped 0-height surface always exists, so
// the toggle stays reachable however the shell restarted.
Item {
    id: root

    property bool hidden: false
    // Set once the user toggles. Guards the load below: an IPC call that lands
    // before the state file has finished reading would otherwise be
    // overwritten when the load completes, which is exactly how a `show`
    // issued just after startup got lost in testing.
    property bool userSet: false

    function setHidden(value) {
        root.userSet = true
        // Persist even on the no-change path: a `show` that lands before the
        // state file has loaded finds hidden still false, and returning early
        // without writing would let the stale "1" win on the next restart.
        // Bare id, not root.file: QML ids are not properties of the root
        // object, so root.file is undefined and setText throws.
        file.setText(value ? "1" : "0")
        if (root.hidden === value) return
        root.hidden = value
        if (value) PopupState.dismissAll()
    }

    function toggle() { root.setHidden(!root.hidden) }
    function hide() { root.setHidden(true) }
    function show() { root.setHidden(false) }

    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.local/state/qs-bar-hidden"
        printErrors: false
        onLoaded: {
            if (root.userSet) return
            const v = file.text().trim()
            if (v === "1" || v === "0") root.hidden = (v === "1")
        }
    }
}
