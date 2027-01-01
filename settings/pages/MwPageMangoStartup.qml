import QtQuick
import QtQuick.Layouts
import Quickshell
import "../components"
import "../../core"
import "../../wm"

MwPage {
    id: page

    property string newCmd: ""
    property string script: "autostart"
    readonly property bool quitting: script === "shutdown"
    function open() { Autostart.script = page.script; Autostart.reload(); }
    onVisibleChanged: if (visible) open()
    Component.onCompleted: open()
    Component.onDestruction: Autostart.script = "autostart"

    function addStart() {
        if (Autostart.add(page.newCmd)) { page.newCmd = ""; entry.clear(); }
    }

    MwGroup {
        title: page.quitting ? "Commands run when labwc quits" : "Programs started at login"
        description: (page.quitting ? "labwc runs these from " : "Your autostart script starts these at login, from ")
                     + Autostart.path.replace(Quickshell.env("HOME"), "~")
                     + (page.quitting ? " while it is shutting down." : ". Changes apply at the next login.")
                     + " Lines that are not simple commands (comments, if / for blocks) are left untouched."

        MwInfoRow {
            visible: Autostart.loaded && Autostart.entries.length === 0
            title: Autostart.missing ? "No " + page.script + " file yet - adding a command creates it" : "No commands yet"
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
            title: page.quitting ? "Add a command" : "Add a program"
            subtitle: page.quitting ? "For example  pkill kanshi" : "A command, for example  nm-applet  or  sleep 2; wl-paste --watch cliphist store. A trailing & is added for you"
            text: page.newCmd
            placeholder: "command"
            fieldWidth: 260
            commitOnFocusOut: false
            onAccepted: v => { page.newCmd = v; page.addStart(); }
        }
    }
}
