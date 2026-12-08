pragma Singleton
import Quickshell
import Quickshell.Services.Notifications

// The bar itself acts as the notification daemon. Clients talk to this
// server; Notifs.qml renders whatever lands in trackedNotifications as
// animated cards colored from the wallpaper palette.
Singleton {
    id: root

    // A burst can otherwise push the stack off the bottom of the screen: six
    // cards with a six-line body each is ~700px, which fits any output we
    // drive. The oldest goes first (trackedNotifications is oldest-first, and
    // Notifs.qml draws it bottom-up so the newest sits at the top).
    readonly property int maxTracked: 6

    readonly property alias server: impl

    function trim() {
        // Snapshot: dismiss() mutates the model, but this array does not, so
        // index into it instead of shifting (a QObjectList has no shift()).
        const list = impl.trackedNotifications.values
        const excess = list.length - root.maxTracked
        for (let i = 0; i < excess && i < list.length; i++) {
            if (list[i]) list[i].dismiss()
        }
    }

    NotificationServer {
        id: impl

        // The server advertises nothing except body text by default, so
        // clients would send plain strings unless these are on. Everything
        // advertised here is something the cards actually render.
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        imageSupported: true
        actionsSupported: true

        onNotification: (notification) => {
            // Untracked notifications are destroyed as soon as this handler
            // returns; tracking keeps them alive in trackedNotifications.
            notification.tracked = true
            // The model hasn't taken the new object yet inside this handler,
            // so count on the next event-loop turn instead of here.
            Qt.callLater(root.trim)
        }
    }
}
