pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

// Shared audio state for the bar text and the volume popup, so a drag in the
// popup moves the bar icon in the same frame instead of waiting for the bar's
// next poll (they used to poll independently and disagree for up to a second).
//
// Backed by Pipewire over DBus/native protocol instead of `wpctl get-volume`
// every second: the values arrive as change signals, so there is no timer and
// no process. The popup still writes with wpctl, which pipewire then reports
// back to us.
Singleton {
    id: state

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var audio: sink ? sink.audio : null

    // PwNode objects are lazy: without a tracker the node exists but its audio
    // properties read as zero (volume came back as 0 while wpctl said 0.50).
    // Tracking the default sink binds it so volumes/muted are populated, and
    // re-tracks when the default sink changes.
    PwObjectTracker {
        objects: state.sink ? [state.sink] : []
    }

    property real volume: 0    // 0..1 (linear, matches what wpctl prints)
    property bool muted: false

    // Optimistic update from the popup's slider; the pipewire signal confirms
    // it (and corrects it if wpctl/pipewire clamped the value).
    function setLocal(v) {
        state.volume = v
    }

    function refresh() {
        sync()
    }

    function sync() {
        if (!state.audio) return
        state.volume = state.audio.volume
        state.muted = state.audio.muted
    }

    // defaultAudioSink is null until pipewire is ready and stays stable across
    // sink switches; re-sync when it appears and when its audio iface changes.
    onAudioChanged: sync()
    Component.onCompleted: sync()

    Connections {
        target: state.audio
        ignoreUnknownSignals: true
        function onVolumesChanged() { state.volume = state.audio.volume }
        function onMutedChanged() { state.muted = state.audio.muted }
    }
}
