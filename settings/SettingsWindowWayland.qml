import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"

// Victoria Shell settings under mango (Wayland): a floating dialog. The surface is only as big as the card, centred on the focused
// monitor, drawn above the windows and never tiled (a layer-shell overlay, so no window rule is needed). The desktop around it stays
// visible and clickable; the card takes the keyboard while it is open. Close it with Esc / Ctrl+W / the close button.
//   qs -c victoria-shell ipc call settings toggle        (bar gear icon, or bind it to a key)
//   qs -c victoria-shell ipc call settings page network  (open a given page)
// Created by a LazyLoader in shell.qml, so it costs nothing while closed. The contents are SettingsBody.qml (shared with dwm).
PanelWindow {
    id: win

    // the monitor it was opened on (the focused one)
    screen: Quickshell.screens.find(s => s.name === SettingsApp.screenName) || Quickshell.screens[0]
    // no anchors: the compositor centres a surface that is not stuck to an edge
    implicitWidth: Math.max(320, Math.min(1060, screen.width - 80))
    implicitHeight: Math.max(320, Math.min(720, screen.height - 80))
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "victoria-shell-settings"
    WlrLayershell.layer: WlrLayer.Overlay
    // Exclusive: Esc / typing work at once. Use WlrKeyboardFocus.OnDemand instead if other apps should get keys while it is open
    // (then click the card once before the keyboard reaches it).
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    onVisibleChanged: if (!visible) SettingsApp.open = false

    SettingsBody { anchors.fill: parent }
}
