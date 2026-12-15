pragma Singleton
import QtQuick
import Quickshell
import "../core"

// State of the settings window (SettingsWindowX11.qml, created by a LazyLoader in shell.qml).
//   qs -c victoria-shell ipc call settings toggle | open | close | page <name>
Singleton {
    id: root

    property bool open: false
    property string page: "appearance"
    property string query: ""
    property string screenName: ""      // the monitor it opened on (the focused one)

    function show(p) {
        if (p) page = p;
        if (!open) { Ui.close(); screenName = Ui.focusedScreen(); }      // close any open popup first; open on the focused monitor
        open = true;
    }
    function hide()  { open = false; }
    function toggle() { if (open) hide(); else show(""); }
}
