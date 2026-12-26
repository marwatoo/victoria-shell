import QtQuick
import Quickshell.Wayland

// Wayland idle inhibitor for the "keep awake" toggle. Loaded through a Loader (see Bar.qml) so that,
// if this Quickshell build lacks the type, only this feature is lost instead of the whole bar.
Item {
    id: root
    property var window: null
    IdleInhibitor {
        window: root.window
        enabled: Caffeine.on && root.window !== null
    }
}
