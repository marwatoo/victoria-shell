import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../components"
import "../../wm"

// dwm: start.sh, the programs started with the session. Programs that Victoria Shell replaces can be switched off (commented out, never deleted).
MwPage {
    id: page

    Component.onCompleted: Startup.refresh()

    function levelText(l) { return l === "yes" ? "replaced" : l === "partly" ? "partly replaced" : ""; }

    MwGroup {
        title: "start.sh"
        description: "Changes apply at the next login."
        MwInfoRow { title: "File"; value: Startup.file }
        MwRow {
            visible: Startup.error !== ""
            title: "Cannot read it"; subtitle: Startup.error; icon: Theme.glyph(0xf02fd); danger: true
        }
        MwRow {
            visible: Startup.loaded && !Startup.hasShell
            title: "The shell is not started here"
            subtitle: "No line starts qs. Without it there is no bar after login."
            icon: Theme.glyph(0xf02fd); danger: true
            MwButton { text: "Add  qs -c victoria-shell"; kind: "suggested"; onClicked: Startup.addShell() }
        }
        MwRow {
            visible: Startup.replaced.length > 0
            title: Startup.replaced.length + " program(s) are replaced by Victoria Shell"
            subtitle: Startup.replaced.map(e => Startup.progOf(e.cmd)).join(", ")
            MwButton { text: "Switch them off"; kind: "suggested"; onClicked: Startup.setOff(Startup.replaced) }
        }
    }

    MwGroup {
        title: "Programs"
        MwInfoRow { visible: Startup.entries.length === 0; title: "Nothing found" }
        Repeater {
            model: Startup.entries
            delegate: MwSwitchRow {
                required property var modelData
                readonly property var info: Startup.infoOf(modelData.cmd)
                title: Startup.progOf(modelData.cmd)
                subtitle: (info ? info.by + "\n" : "") + modelData.cmd.replace(/^#\s*\[MARWATU off\]\s*/, "")
                checked: modelData.enabled
                onToggled: v => { if (v) Startup.setOn([modelData]); else Startup.setOff([modelData]); }
            }
        }
    }
}
