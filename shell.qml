import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Niri
import "./modules/bar/"

ShellRoot {
    id: root

    Niri {
        id: niri
        Component.onCompleted: connect()
        onConnected: console.info("Connected to niri")
        onErrorOccurred: function(error) {
            console.error("Niri error:", error)
        }
    }

    Variants {
        model: Quickshell.screens
        delegate: Component {
            Bar {
                property var modelData
                screen: modelData
            }
        }
    }

    // The notification window is a second per-screen window, so it gets its
    // own Variants block: a nested PanelWindow child never mapped on niri.
    Variants {
        model: Quickshell.screens
        delegate: Component {
            Notifs {
                property var modelData
                screen: modelData
            }
        }
    }

    // The launcher is the third per-screen window, same reason.
    Variants {
        id: launchers
        model: Quickshell.screens
        delegate: Component {
            Launcher {
                property var modelData
                screen: modelData
            }
        }
    }

    // Clipboard picker: a fourth per-screen window, same reason.
    Variants {
        id: clips
        model: Quickshell.screens
        delegate: Component {
            Cliphist {
                property var modelData
                screen: modelData
            }
        }
    }

    // Only ONE IpcHandler may own a target: quickshell logs "will not be used
    // because another handler is registered for target launcher" and keeps just
    // one, so a handler inside Launcher meant Mod+D always hit the same screen
    // whichever monitor had focus. This handler picks the instance whose screen
    // holds the focused workspace and drives that one.
    function focusedOutputName() {
        for (let i = 0; i < niri.workspaces.count; i++) {
            const ws = niri.workspaces.get(i)
            if (ws.isFocused) return ws.output
        }
        return ""
    }

    function launcherOn(outputName) {
        const all = launchers.instances
        for (let i = 0; i < all.length; i++) {
            if (all[i].screen && all[i].screen.name === outputName) return all[i]
        }
        return all.length > 0 ? all[0] : null
    }

    function clipOn(outputName) {
        const all = clips.instances
        for (let i = 0; i < all.length; i++) {
            if (all[i].screen && all[i].screen.name === outputName) return all[i]
        }
        return all.length > 0 ? all[0] : null
    }

    function hideClips(except) {
        const all = clips.instances
        for (let i = 0; i < all.length; i++) {
            if (all[i] !== except) all[i].close()
        }
    }

    function hideLaunchers(except) {
        const all = launchers.instances
        for (let i = 0; i < all.length; i++) {
            if (all[i] !== except) all[i].close()
        }
    }

    IpcHandler {
        target: "launcher"

        function toggle() {
            const target = root.launcherOn(root.focusedOutputName())
            if (!target) return
            if (target.open) {
                target.close()
                return
            }
            root.hideLaunchers(target)
            root.hideClips(null)
            target.openNow()
        }

        function close() { root.hideLaunchers(null) }

        // Mod+Shift+D: next banner scene (clouds -> rain -> ...).
        function cycleScene() { Scene.cycle() }

        // Mod+Shift+V: clipboard history on the focused output.
        function clipboard() {
            const clip = root.clipOn(root.focusedOutputName())
            if (!clip) return
            const open = clip.shown
            root.hideClips(null)
            if (open) return
            root.hideLaunchers(null)
            clip.openNow()
        }
    }

    // Mod+B: collapse every bar to 0 height. Separate target from `launcher`
    // for the same reason the launcher handler lives here: the state is a
    // singleton shared by all per-screen bars, so no per-screen instance owns
    // it. `reveal` is the guaranteed way back from a terminal if a press is
    // somehow missed while hidden. It is not called `show`: in a fresh
    // process `qs ipc call bar show` silently did nothing while toggle and
    // hide worked, which points at a built-in show() slot shadowing the QML
    // function in the handler's ancestry.
    IpcHandler {
        target: "bar"

        function toggle() { BarState.toggle() }
        function hide() { BarState.hide() }
        function reveal() { BarState.show() }
    }
}
