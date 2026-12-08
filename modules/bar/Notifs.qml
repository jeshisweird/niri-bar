import QtQuick
import Quickshell
import Quickshell.Wayland

// Notification stack. Every tracked notification from NotifServer renders
// here as a card. The window claims no screen space (ExclusionMode.Ignore)
// and is manually placed below the bar's 24px + the same 8px gap dunst used;
// cards slide in from its right edge, which sits 8px from the screen edge.
PanelWindow {
    id: root

    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; right: true }
    margins { top: 32; right: 8 }
    implicitWidth: 300
    // Always mapped: with no notifications contentHeight is 0, so this is a
    // 300x0 invisible surface. (Toggling `visible` on notification count
    // silently prevented the window from ever being instantiated.)
    implicitHeight: list.contentHeight
    color: "transparent"
    aboveWindows: true

    // PanelWindow alone cannot set the shell layer; the Wayland attached
    // object can. Overlay puts cards above everything, including fullscreen.
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "notifications"

    // Newest on top: with BottomToTop the highest model index (the newest
    // notification) lands at the top, matching mako's sort=-time.
    ListView {
        id: list

        anchors { top: parent.top; right: parent.right }
        width: 300
        height: contentHeight
        spacing: 8
        interactive: false
        verticalLayoutDirection: ListView.BottomToTop
        model: NotifServer.server.trackedNotifications

        delegate: NotifCard {
            width: list.width
            notif: modelData
        }
    }
}
