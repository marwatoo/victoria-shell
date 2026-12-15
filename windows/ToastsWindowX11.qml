import QtQuick
import Quickshell

import "../core"
import "../services"

// dwm (X11): no layer-shell; a dock-type window kept above the others, never focusable so it cannot steal the keyboard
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
    aboveWindows: true
    focusable: false

    onVisibleChanged: if (!visible) Notifs.hovered = false

    ToastsBody { id: body; anchors.fill: parent; screen: frame.screen }
}
