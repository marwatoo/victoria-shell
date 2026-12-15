pragma Singleton
import QtQuick
import Quickshell
import "../core"

// The open windows, whichever session this is. One list shape for the dock and its menu:
//   { id, appId, instance, title, activated, ... }
//   X11 (dwm)  -> ToplevelsX11.qml      (dwm-msg client lists + xprop class / title)
//   Wayland    -> ToplevelsWayland.qml  (foreign-toplevel, ToplevelHandle objects)
Singleton {
    readonly property var list: Session.x11 ? ToplevelsX11.list : ToplevelsWayland.list

    function activate(w)   { if (Session.x11) ToplevelsX11.activate(w); else ToplevelsWayland.activate(w); }
    function closeAll(ws)  { if (Session.x11) ToplevelsX11.closeAll(ws); else ToplevelsWayland.closeAll(ws); }
    function close(w)      { if (Session.x11) ToplevelsX11.close(w); else ToplevelsWayland.close(w); }
    function refresh()     { if (Session.x11) ToplevelsX11.refresh(); }
}
