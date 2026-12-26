pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Wayland

// Wayland (mango): the windows the compositor reports through foreign-toplevel (Quickshell's ToplevelManager).
// Each entry is a ToplevelHandle: appId, title, activated, activate(), close().
// If the compositor does not report windows, the dock still works as a launcher.
Singleton {
    readonly property var list: ToplevelManager.toplevels ? ToplevelManager.toplevels.values : []
    function activate(w) { if (w) w.activate(); }
    function closeAll(ws) { if (ws) for (let i = 0; i < ws.length; i++) ws[i].close(); }
    function close(w) { if (w) w.close(); }
    function refresh() { }
}
