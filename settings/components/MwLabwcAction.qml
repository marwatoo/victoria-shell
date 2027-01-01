import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../wm"

// "What should it do?": an action, then whatever that action needs (an app, a workspace, a menu).
ColumnLayout {
    id: root

    property string action: "Execute"
    property string arg: ""
    property string search: ""
    Layout.fillWidth: true
    spacing: 0

    readonly property var apps: {
        const q = search.trim().toLowerCase();
        if (q === "") return [];
        return DesktopEntries.applications.values.filter(e => e.name.toLowerCase().indexOf(q) >= 0).slice(0, 6);
    }
    function commandOf(e) { return e.command.map(c => /\s/.test(c) ? "'" + c + "'" : c).join(" "); }

    MwChoiceRow {
        title: "What it does"
        options: LabwcConf.actions
        current: root.action
        onPicked: v => { root.action = v; root.arg = ""; }
    }
    MwEntryRow {
        visible: root.action === "Execute"
        title: "Find an app"
        subtitle: "Type part of its name, then click it below"
        placeholder: "firefox"
        text: root.search
        onEdited: v => root.search = v
    }
    Repeater {
        model: root.action === "Execute" ? root.apps : []
        delegate: MwRow {
            required property var modelData
            title: modelData.name
            MwButton { text: "Use"; onClicked: { root.arg = root.commandOf(modelData); root.search = ""; } }
        }
    }
    MwEntryRow {
        visible: root.action === "Execute"
        title: "Command"
        subtitle: "Filled in by picking an app, or type your own"
        placeholder: "foot"
        text: root.arg
        onEdited: v => root.arg = v
    }
    MwChoiceRow {
        visible: root.action === "GoToDesktop" || root.action === "SendToDesktop"
        title: "Workspace"
        options: [{ v: "left", label: "The one to the left" }, { v: "right", label: "The one to the right" }]
                 .concat(LabwcConf.data.workspaces.map((n, i) => ({ v: String(i + 1), label: (i + 1) + "  " + n })))
        current: root.arg
        onPicked: v => root.arg = v
    }
    MwChoiceRow {
        visible: root.action === "ShowMenu"
        title: "Menu"
        options: LabwcConf.data.menus.map(m => ({ v: m.id, label: m.name }))
        current: root.arg
        onPicked: v => root.arg = v
    }
}
