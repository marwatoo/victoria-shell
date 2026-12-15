import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"

// Wayland (mango): overlay layer
PanelWindow {
    id: frame

    required property var modelData
    screen: modelData

    visible: body.wanted
    // one edge only is not centred reliably on X11, so pin it bottom-left and centre it with a left margin
    anchors { bottom: true; left: true }
    margins { bottom: 80; left: Math.round((screen.width - implicitWidth) / 2) }
    implicitWidth: 300
    implicitHeight: 64
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}              // ignores the pointer: clicks go to what is below
    WlrLayershell.namespace: "victoria-shell-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    OsdBody { id: body; anchors.fill: parent; screen: frame.screen }
}
