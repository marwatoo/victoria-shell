pragma Singleton
import QtQuick
import Quickshell

// Identity of the shell and the layout constants of the settings window.
// (The singleton keeps its old name, `Marwatu`, so every file that reads it still works. The internal helper scripts, the
// pam service and the marwatu.conf file keep their marwatu-* names too, so an existing setup carries over.)
Singleton {
    readonly property string name: "Victoria Shell"
    readonly property string id: "victoria-shell"       // config folder name, `qs -c victoria-shell`
    readonly property string version: "0.3"            // internal (file headers, backups)
    readonly property string edition: ""               // optional label shown next to the name ("" = none)
    readonly property string tagline: "A desktop shell for dwm (X11) and MangoWC (Wayland), built on Quickshell"
    readonly property string title: edition !== "" ? name + " " + edition : name

    readonly property int cardRadius: Theme.radius + 6
    readonly property int rowMinH: 54
    readonly property int pad: 16
    readonly property int sideW: 252
    readonly property int pageMaxW: 700
}
