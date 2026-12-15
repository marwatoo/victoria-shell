import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../services"

// Wayland (mango): overlay layer, never takes the keyboard
PanelWindow {
    id: frame

    required property var modelData
    screen: modelData

    visible: body.wanted
    anchors { top: true; right: true }
    margins { top: Theme.barHeight + 12; right: 12 }
    implicitWidth: 360
    implicitHeight: body.wantH
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "victoria-shell-toasts"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    onVisibleChanged: if (!visible) Notifs.hovered = false

    ToastsBody { id: body; anchors.fill: parent; screen: frame.screen }
}
