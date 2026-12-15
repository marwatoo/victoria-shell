import QtQuick
import Quickshell
import Quickshell.Wayland

// mango (Wayland): one ext-session-lock surface per monitor (created by the WlSessionLock in LockWayland.qml).
// The contents are LockBody.qml.
WlSessionLockSurface {
    id: frame
    color: body.tint

    LockBody { id: body; anchors.fill: parent; screen: frame.screen }
}
