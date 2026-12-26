pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../wm"

// "Keep awake": while on, the screen does not blank / lock by idling.
//   dwm (X11): xset s off -dpms
//   dwm (X11): screen saver and DPMS are switched off with xset, and back on when you turn it off.
//   (xfce4-screensaver has its own idle timer: switch that one off in its settings if it still locks.)
// Toggle: bar icon (coffee cup) or  qs ipc call caffeine toggle
Singleton {
    id: root
    property bool on: false
    function toggle() { on = !on; }

    onOnChanged: {
        if (!Wm.isDwm) return;
        Quickshell.execDetached(["sh", "-c", on ? "xset s off -dpms" : "xset s on +dpms"]);
    }
}
