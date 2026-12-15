import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"

// Wayland (mango): the switcher on the overlay layer, stretched over the screen, with the keyboard while it is open.
PanelWindow {
    id: frame

    required property var modelData
    screen: modelData

    visible: body.wanted
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "victoria-shell-switcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: body.wanted ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    SwitcherBody { id: body; anchors.fill: parent; screenName: frame.modelData.name }
}
