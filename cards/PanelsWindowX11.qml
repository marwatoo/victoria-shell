import QtQuick
import Quickshell
import "../core"

// dwm (X11): the overlay of the popup cards. No layer-shell here (its attached properties cannot be created on X11, the window would never load).
// Stretching by anchors is not applied reliably to a window created hidden and mapped later (it came up at Qt's default size,
// centred, so every card was cut off), so the screen's size is asked for explicitly. A focusable panel window takes the keyboard
// right away (arrows / Enter / Esc work without a click first).
PanelWindow {
    id: frame

    required property var modelData
    screen: modelData

    visible: body.shown
    anchors { top: true; left: true }
    implicitWidth: screen.width
    implicitHeight: screen.height
    focusable: body.active
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    aboveWindows: true

    PanelsBody { id: body; anchors.fill: parent; screen: frame.modelData }
}
