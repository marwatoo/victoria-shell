import QtQuick
import Quickshell
import "../core"

// dwm (X11): one lock window per monitor. No layer-shell here; a fullscreen window kept above the others, never focusable
// (marwatu-xlock.py holds the keyboard). The contents are LockBody.qml.
PanelWindow {
    id: frame

    required property var modelData
    screen: modelData
    anchors { top: true; left: true }
    implicitWidth: screen.width
    implicitHeight: screen.height
    exclusionMode: ExclusionMode.Ignore
    aboveWindows: true
    focusable: false
    color: body.tint

    LockBody { id: body; anchors.fill: parent; screen: frame.screen }
}
