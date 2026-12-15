import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../services"
import "../components"

MwPage {
    id: page

    // two clicks to delete: the first arms the button for a few seconds
    property string armed: ""
    Timer { id: disarm; interval: 4000; onTriggered: page.armed = "" }
    function press(what) {
        if (Clean.busy) return;
        if (page.armed === what) { page.armed = ""; Clean.clean(what); }
        else { page.armed = what; disarm.restart(); }
    }
    Component.onCompleted: Clean.scan()

    component CleanRow: MwRow {
        id: r
        property string what: ""
        property string hint: ""
        readonly property bool isArmed: page.armed === what
        subtitle: isArmed ? "Click again to confirm"
                          : (what === "all" ? "" : Clean.fmt(Clean.sizes[what]) + " to clean.  ") + hint
        danger: isArmed
        MwButton {
            text: r.isArmed ? "Confirm" : "Clean"
            kind: "destructive"
            enabled: !Clean.busy
            onClicked: page.press(r.what)
        }
    }

    MwGroup {
        title: "Clean now"
        description: "Only your own files are touched. Deleted files do not go to the trash."

        CleanRow {
            what: "tmp"
            title: "Temporary files"
            hint: "Your files in /tmp and /var/tmp that nothing has touched for 10 minutes. Sockets and running sessions are left alone"
        }
        CleanRow {
            what: "core"
            title: "Core dumps"
            hint: "core.22301 style files in your home folder (other core* names only if they are real core dumps)"
        }
        CleanRow {
            what: "cache"
            title: "Cache"
            hint: "Everything in ~/.cache except the bar's own icon cache. Programs rebuild what they need"
        }
        CleanRow {
            what: "trash"
            title: "Trash"
            hint: "Empties the trash can for good"
        }
        CleanRow {
            what: "all"
            title: "Clean everything above"
            hint: "Temporary files, core dumps, cache and trash in one go"
        }
        MwInfoRow {
            title: Clean.busy ? "Working…" : (Clean.ok ? "Last result" : "Problem")
            visible: Clean.busy || Clean.message !== ""
            value: Clean.busy ? "" : Clean.message
            valueColor: Clean.ok ? Theme.green : Theme.red
        }
        MwRow {
            title: "Measure again"
            subtitle: "The sizes above are read when this page opens"
            MwButton { text: "Refresh"; enabled: !Clean.busy; onClicked: Clean.scan() }
        }
    }

    MwGroup {
        title: "At start-up"

        MwSwitchRow {
            title: "Remove core dumps at start-up"
            subtitle: "Deletes core.<number> files (and real core dumps named core / core.xxx) from your home folder every time the bar starts"
            checked: Settings.cleanCoreStartup
            onToggled: v => Settings.set("cleanCoreStartup", v)
        }
    }
}
