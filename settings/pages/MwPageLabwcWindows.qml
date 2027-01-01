import QtQuick
import QtQuick.Layouts
import Quickshell
import "../components"
import "../../core"
import "../../wm"

MwPage {
    id: page
    onVisibleChanged: if (visible) LabwcConf.refresh()

    MwGroup {
        title: "Windows"
        description: LabwcConf.data.error || "Saved to rc.xml in " + LabwcConf.data.dir + " (the previous file is kept as rc.xml.bak)."
        MwSpinRow { title: "Gap"; value: LabwcConf.num("gap", 0); from: 0; to: 60; step: 2; unit: " px"; onMoved: v => LabwcConf.set("gap", v) }
        MwSpinRow { title: "Corner radius"; value: LabwcConf.num("cornerRadius", 8); from: 0; to: 30; unit: " px"; onMoved: v => LabwcConf.set("cornerRadius", v) }
        MwChoiceRow {
            title: "Decorations"
            options: [{ v: "server", label: "labwc draws them" }, { v: "client", label: "The app draws them" }]
            current: LabwcConf.get("decoration", "server")
            onPicked: v => LabwcConf.set("decoration", v)
        }
        MwChoiceRow {
            title: "New windows"
            options: [{ v: "cascade", label: "Cascade" }, { v: "center", label: "Centre" }, { v: "automatic", label: "Automatic" }, { v: "cursor", label: "Under the pointer" }]
            current: LabwcConf.get("placement", "cascade")
            onPicked: v => LabwcConf.set("placement", v)
        }
        MwSwitchRow { title: "Focus follows the mouse"; checked: LabwcConf.bool("followMouse", false); onToggled: v => LabwcConf.setBool("followMouse", v) }
        MwSwitchRow { title: "Raise on focus"; checked: LabwcConf.bool("raiseOnFocus", false); onToggled: v => LabwcConf.setBool("raiseOnFocus", v) }
    }
    MwGroup {
        title: "Theme"
        MwSwitchRow { title: "Follow the shell's colours"; subtitle: "Writes a block into themerc-override"; checked: Settings.labwcFollowTheme; onToggled: v => Settings.labwcFollowTheme = v }
        MwEntryRow { title: "Openbox theme"; placeholder: "default"; text: LabwcConf.get("themeName", ""); onAccepted: v => LabwcConf.set("themeName", v) }
        MwEntryRow { title: "Title font"; placeholder: "sans"; text: LabwcConf.get("fontName", ""); onAccepted: v => LabwcConf.set("fontName", v) }
        MwSpinRow { title: "Title font size"; value: LabwcConf.num("fontSize", 10); from: 6; to: 24; onMoved: v => LabwcConf.set("fontSize", v) }
    }
}
