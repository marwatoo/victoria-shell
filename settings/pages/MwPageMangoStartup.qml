import QtQuick
import QtQuick.Layouts
import Quickshell
import "../components"
import "../../wm"

MwPage {
    id: page

    property string newCmd: ""
    onVisibleChanged: if (visible) Autostart.reload()

    function addStart() {
        if (Autostart.add(page.newCmd)) { page.newCmd = ""; entry.clear(); }
    }

    MwGroup {
        title: "Programs started at login"
        description: "Programs your autostart script starts at login (~/.config/mango/autostart.sh). Changes apply at the next login. Lines that are not simple program starts (comments, if / for blocks) are left untouched."

        MwInfoRow {
            visible: Autostart.loaded && Autostart.entries.length === 0
            title: Autostart.missing ? "autostart.sh not found - adding a program creates it" : "No startup programs found"
        }
        Repeater {
            model: Autostart.entries
            delegate: MwRow {
                required property var modelData
                title: Autostart.nameOf(modelData.cmd)
                subtitle: Autostart.label(modelData.cmd)
                opacity: modelData.on ? 1 : 0.55
                MwButton { text: "Run now"; kind: "flat"; onClicked: Autostart.runNow(modelData.cmd) }
                MwButton { text: "Remove"; kind: "flat"; onClicked: Autostart.remove(modelData.idx) }
                MwSwitch { checked: modelData.on; onToggled: v => Autostart.setOn(modelData.idx, v) }
            }
        }
        MwEntryRow {
            id: entry
            title: "Add a program"
            subtitle: "A command, for example  nm-applet  or  sleep 2; wl-paste --watch cliphist store. A trailing & is added for you"
            text: page.newCmd
            placeholder: "command"
            fieldWidth: 260
            commitOnFocusOut: false
            onAccepted: v => { page.newCmd = v; page.addStart(); }
        }
    }
}
