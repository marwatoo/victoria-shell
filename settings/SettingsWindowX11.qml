import QtQuick
import Quickshell

// Victoria Shell settings window under dwm (X11). No layer-shell here (its attached properties cannot be created on X11, which made the
// whole window fail to load), so: a dock-type panel pinned top-left with margins that centre it, `focusable` for the keyboard.
// The contents are SettingsBody.qml.
PanelWindow {
    id: win

    screen: Quickshell.screens.find(s => s.name === SettingsApp.screenName) || Quickshell.screens[0]
    anchors { top: true; left: true }
    margins {
        top: Math.round((screen.height - implicitHeight) / 2)
        left: Math.round((screen.width - implicitWidth) / 2)
    }
    implicitWidth: Math.max(320, Math.min(1060, screen.width - 80))
    implicitHeight: Math.max(320, Math.min(720, screen.height - 80))
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    aboveWindows: true
    focusable: true

    onVisibleChanged: if (!visible) SettingsApp.open = false

    SettingsBody { anchors.fill: parent }
}
