import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../services"

// the YouTube player as an ordinary window (mango and dwm): it opens on the current tag and can be moved like any other
FloatingWindow {
    title: "Victoria YouTube"
    implicitWidth: 1100
    implicitHeight: 720
    minimumSize: Qt.size(640, 400)
    color: Theme.bg
    fullscreen: YtSubs.full

    onVisibleChanged: if (!visible) YtSubs.open = false     // closed by the window manager

    // dwm never manages windows of class "quickshell" (quickbarclass): give this one its own class and map it again
    Process {
        running: Session.isDwm
        command: ["timeout", "5", "xdotool", "search", "--sync", "--onlyvisible", "--name", "^Victoria YouTube$",
            "set_window", "--classname", "victoria-yt", "--class", "victoria-yt", "windowunmap", "--sync", "windowmap"]
        onExited: code => { if (code !== 0) console.warn("YouTube window: xdotool failed (is it installed?)", code); }
    }

    YtBody { anchors.fill: parent; radius: 0; border.width: 0 }
}
