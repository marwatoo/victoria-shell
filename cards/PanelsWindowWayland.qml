import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"

// Wayland (mango): the overlay of the popup cards, on the overlay layer, all four anchors = the compositor stretches it over the screen.
PanelWindow {
    id: frame

    required property var modelData
    screen: modelData

    visible: body.shown
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "victoria-shell-panel"
    WlrLayershell.layer: WlrLayer.Overlay
    // every open panel takes the keyboard right away (arrows / Enter / Esc work without a click first)
    WlrLayershell.keyboardFocus: body.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    PanelsBody { id: body; anchors.fill: parent; screen: frame.modelData }
}
