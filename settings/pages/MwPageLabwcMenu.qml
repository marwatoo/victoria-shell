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

    property string menuId: "root-menu"
    property int editing: -1                 // row being changed, -1 = adding a new one
    property string kind: "item"
    property string label: ""
    readonly property var menu: LabwcConf.data.menus.find(m => m.id === menuId) || LabwcConf.data.menus[0]
    readonly property var items: menu ? menu.items : []
    readonly property bool valid: kind === "separator" || (label !== "" && (kind === "menu"
                                  || !LabwcConf.needsArg(what.action) || what.arg !== ""))

    function reset() { editing = -1; kind = "item"; label = ""; what.action = "Execute"; what.arg = ""; what.search = ""; }
    function edit(i) {
        const e = items[i];
        editing = i; kind = e.type; label = e.label;
        what.action = e.action || "Execute"; what.arg = e.arg; what.search = "";
        page.toTop();
    }
    function save() {
        LabwcConf.run(["menu-save", menu.id, String(editing),
                       JSON.stringify({ type: kind, label: label, action: what.action, arg: what.arg })]);
        reset();
    }
    function change(args) { reset(); LabwcConf.run(args); }

    MwGroup {
        title: "Which menu?"
        description: "Changes are saved to menu.xml straight away. The previous file is kept as menu.xml.bak."
        MwChoiceRow {
            title: "Menu"
            options: LabwcConf.data.menus.map(m => ({ v: m.id, label: m.name }))
            current: page.menu ? page.menu.id : ""
            onPicked: v => { page.menuId = v; page.reset(); }
        }
    }
    MwGroup {
        title: page.editing < 0 ? "Add to this menu" : "Change this entry"
        MwChoiceRow {
            visible: page.editing < 0
            title: "Add a"
            options: [{ v: "item", label: "Entry" }, { v: "menu", label: "Submenu" }, { v: "separator", label: "Divider line" }]
            current: page.kind
            onPicked: v => page.kind = v
        }
        MwEntryRow { visible: page.kind !== "separator"; title: "Name shown in the menu"; placeholder: "Web browser"; text: page.label; onEdited: v => page.label = v }
        MwLabwcAction { id: what; visible: page.kind === "item" }
        MwRow {
            title: page.valid ? "Ready" : "Fill in the fields above"
            MwButton { visible: page.editing >= 0; text: "Cancel"; onClicked: page.reset() }
            MwButton { text: page.editing < 0 ? "Add" : "Save"; kind: "suggested"; enabled: page.valid && !!page.menu; onClicked: page.save() }
        }
    }
    MwGroup {
        title: "Entries, top to bottom"
        Repeater {
            model: page.items
            delegate: MwRow {
                required property var modelData
                required property int index
                title: modelData.type === "separator" ? "———  divider  ———" : modelData.label || modelData.id
                subtitle: modelData.type === "menu" ? "Submenu (choose it under Which menu? to fill it)"
                        : modelData.type === "item" ? LabwcConf.describe(modelData.action, modelData.arg) : ""
                MwButton { text: "↑"; kind: "flat"; enabled: index > 0; onClicked: page.change(["menu-move", page.menu.id, String(index), "-1"]) }
                MwButton { text: "↓"; kind: "flat"; enabled: index < page.items.length - 1; onClicked: page.change(["menu-move", page.menu.id, String(index), "1"]) }
                MwButton { visible: modelData.type === "item" && !modelData.custom; text: "Edit"; kind: "flat"; onClicked: page.edit(index) }
                MwButton { text: "Remove"; kind: "flat"; onClicked: page.change(["menu-remove", page.menu.id, String(index)]) }
            }
        }
    }
}
