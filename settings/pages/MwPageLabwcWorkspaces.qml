import QtQuick
import QtQuick.Layouts
import Quickshell
import "../components"
import "../../core"
import "../../wm"

MwPage {
    id: page
    onVisibleChanged: if (visible) LabwcConf.refresh()

    readonly property var names: LabwcConf.data.workspaces.length ? LabwcConf.data.workspaces : ["1"]
    function save(list) { LabwcConf.run(["workspaces", JSON.stringify(list)]); }

    MwGroup {
        title: "Workspaces"
        MwSpinRow {
            title: "Number of workspaces"
            value: page.names.length; from: 1; to: 12
            onMoved: v => page.save(Array.from({ length: v }, (x, i) => page.names[i] || String(i + 1)))
        }
        Repeater {
            model: page.names
            delegate: MwEntryRow {
                required property string modelData
                required property int index
                title: "Workspace " + (index + 1)
                text: modelData
                onAccepted: v => { const l = page.names.slice(); l[index] = v || String(index + 1); page.save(l); }
            }
        }
    }
}
