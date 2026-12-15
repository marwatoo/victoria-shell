pragma Singleton
import QtQuick
import Quickshell

// Which kind of session Victoria Shell is running in. Decided once, at start-up, and read by everything else
// (Wm.qml, the window wrappers in shell.qml, the clipboard / screenshot / lock services ...).
//
//   X11 session (Qt platform "xcb")        -> dwm   : dwm-msg + picom, xclip, flameshot, client-side lock
//   Wayland session (Qt platform "wayland") -> mango : mmsg, wl-clipboard, grim, ext-session-lock
//
// The check is the Qt platform the shell itself runs on, not $DISPLAY: mango starts Xwayland, so $DISPLAY is set there too.
// To force one (for testing), start the shell with   VICTORIA_WM=dwm   or   VICTORIA_WM=mango   (windows still follow the real platform).
Singleton {
    id: root

    readonly property string platform: String(Qt.platform.pluginName || "")
    readonly property string override: String(Quickshell.env("VICTORIA_WM") || "").toLowerCase()

    // what the windows are drawn on: decides layer-shell (Wayland) vs plain panel windows (X11)
    readonly property bool wayland: platform.indexOf("wayland") >= 0
    readonly property bool x11: !wayland

    // which window manager the bar talks to
    readonly property string wm: override === "dwm" || override === "mango" ? override
                               : (wayland ? "mango" : "dwm")
    readonly property bool isDwm: wm === "dwm"
    readonly property bool isMango: wm === "mango"
}
