import QtQuick
import QtQuick.Layouts
import Quickshell
import "../components"
import "../../core"
import "../../wm"

MwPage {
    id: page
    onVisibleChanged: if (visible) LabwcConf.refresh()

    property string match: "identifier"
    property string pattern: ""
    property string prop: "serverDecoration"
    property string value: "no"
    property int editing: -1
    function reset() { editing = -1; match = "identifier"; pattern = ""; prop = "serverDecoration"; value = "no"; }
    function edit(i) {
        const r = LabwcConf.data.rules[i];
        editing = i; match = r.by; pattern = r.pattern; prop = r.prop; value = r.value;
        page.toTop();
    }
    function save() {
        const a = [match, pattern, prop, value];
        LabwcConf.run(editing < 0 ? ["rule-add"].concat(a) : ["rule-update", String(editing)].concat(a));
        reset();
    }

    MwGroup {
        title: page.editing < 0 ? "New rule" : "Change rule"
        description: "Patterns may use * and ?. The identifier is the app id."
        MwChoiceRow {
            title: "Match by"
            options: [{ v: "identifier", label: "App id" }, { v: "title", label: "Window title" }]
            current: page.match
            onPicked: v => page.match = v
        }
        MwEntryRow { title: "Pattern"; placeholder: "foot"; text: page.pattern; onEdited: v => page.pattern = v }
        MwChoiceRow {
            title: "Rule"
            options: [{ v: "serverDecoration", label: "Server decorations" }, { v: "skipTaskbar", label: "Hide from taskbar" },
                      { v: "skipWindowSwitcher", label: "Hide from window switcher" }, { v: "SendToDesktop", label: "Open on workspace" }]
            current: page.prop
            onPicked: v => { page.prop = v; page.value = v === "SendToDesktop" ? "2" : v === "serverDecoration" ? "no" : "yes"; }
        }
        MwEntryRow { title: "Value"; subtitle: "yes / no, or a workspace number"; text: page.value; onEdited: v => page.value = v }
        MwRow {
            title: "Save"
            MwButton { visible: page.editing >= 0; text: "Cancel"; onClicked: page.reset() }
            MwButton { text: page.editing < 0 ? "Add rule" : "Save"; kind: "suggested"; enabled: page.pattern !== "" && page.value !== ""; onClicked: page.save() }
        }
    }
    MwGroup {
        title: "Rules in rc.xml"
        Repeater {
            model: LabwcConf.data.rules
            delegate: MwRow {
                required property var modelData
                required property int index
                title: modelData.match
                subtitle: modelData.props
                MwButton { text: "Edit"; kind: "flat"; onClicked: page.edit(index) }
                MwButton { text: "Remove"; kind: "flat"; onClicked: { page.reset(); LabwcConf.run(["rule-remove", String(index)]); } }
            }
        }
    }
}
