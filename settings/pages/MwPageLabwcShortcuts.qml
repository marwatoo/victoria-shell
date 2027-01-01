import QtQuick
import QtQuick.Layouts
import Quickshell
import "../components"
import "../../core"
import "../../wm"

MwPage {
    id: page
    onVisibleChanged: if (visible) LabwcConf.refresh()
    Component.onCompleted: LabwcConf.refresh()

    property int editing: -1
    property var mods: ["W"]
    property string key: ""
    readonly property string combo: key === "" ? "" : ["W", "C", "A", "S"].filter(m => mods.indexOf(m) >= 0).concat([key]).join("-")
    readonly property bool valid: combo !== "" && (!LabwcConf.needsArg(what.action) || what.arg !== "")

    function toggle(m) { mods = mods.indexOf(m) >= 0 ? mods.filter(x => x !== m) : mods.concat([m]); }
    function reset() { editing = -1; mods = ["W"]; key = ""; what.action = "Execute"; what.arg = ""; what.search = ""; }
    function edit(i) {
        const b = LabwcConf.data.binds[i], p = b.key.split("-");
        editing = i; key = p.pop(); mods = p;
        what.action = b.action; what.arg = b.arg; what.search = "";
        page.toTop();
    }
    function save() {
        LabwcConf.run(editing < 0 ? ["bind-add", combo, what.action, what.arg]
                                  : ["bind-update", String(editing), combo, what.action, what.arg]);
        reset();
    }

    MwGroup {
        title: page.editing < 0 ? "New shortcut" : "Change shortcut"
        description: "Click the keys to hold down, then type the other key: t, Return, space, F1, Print..."
        MwRow {
            title: "Hold"
            subtitle: page.combo || "no key yet"
            Repeater {
                model: [{ m: "W", n: "Super" }, { m: "C", n: "Ctrl" }, { m: "A", n: "Alt" }, { m: "S", n: "Shift" }]
                delegate: MwButton {
                    required property var modelData
                    text: modelData.n
                    kind: page.mods.indexOf(modelData.m) >= 0 ? "suggested" : "default"
                    onClicked: page.toggle(modelData.m)
                }
            }
        }
        MwEntryRow { title: "Then press"; placeholder: "t"; text: page.key; onEdited: v => page.key = v.trim() }
        MwLabwcAction { id: what }
        MwRow {
            title: page.editing < 0 ? "A key already in use is replaced" : ""
            MwButton { visible: page.editing >= 0; text: "Cancel"; onClicked: page.reset() }
            MwButton { text: page.editing < 0 ? "Add shortcut" : "Save"; kind: "suggested"; enabled: page.valid; onClicked: page.save() }
        }
    }
    MwGroup {
        title: "Your shortcuts"
        MwRow {
            title: "Add Victoria Shell's shortcuts"
            subtitle: "Launcher, panels, media keys, Alt+Tab, Super+number. Keys already in use are left alone"
            MwButton { text: "Add"; onClicked: { page.reset(); LabwcConf.run(["bind-shell", "victoria-shell"]); } }
        }
        Repeater {
            model: LabwcConf.data.binds
            delegate: MwRow {
                required property var modelData
                required property int index
                title: modelData.key.replace(/^((?:[WCAS]-)+)/, m => m.replace("W-", "Super + ").replace("C-", "Ctrl + ").replace("A-", "Alt + ").replace("S-", "Shift + "))
                subtitle: LabwcConf.describe(modelData.action, modelData.arg)
                MwButton { text: "Edit"; kind: "flat"; onClicked: page.edit(index) }
                MwButton { text: "Remove"; kind: "flat"; onClicked: { page.reset(); LabwcConf.run(["bind-remove", String(index)]); } }
            }
        }
    }
    MwGroup {
        id: clickGroup
        title: "Clicking the empty desktop"
        property string button: "Right"
        readonly property var now: LabwcConf.data.clicks[button]
        MwChoiceRow {
            title: "Mouse button"
            options: [{ v: "Left", label: "Left" }, { v: "Middle", label: "Middle" }, { v: "Right", label: "Right" }]
            current: clickGroup.button
            onPicked: v => clickGroup.button = v
        }
        MwInfoRow { title: "Now"; value: clickGroup.now ? LabwcConf.describe(clickGroup.now.action, clickGroup.now.arg) : "labwc default" }
        MwLabwcAction { id: click; action: "ShowMenu"; arg: "root-menu" }
        MwRow {
            title: "Apply to this button"
            MwButton { text: "Use default"; onClicked: LabwcConf.run(["click", clickGroup.button, "", ""]) }
            MwButton { text: "Save"; kind: "suggested"; enabled: !LabwcConf.needsArg(click.action) || click.arg !== ""; onClicked: LabwcConf.run(["click", clickGroup.button, click.action, click.arg]) }
        }
    }
}
