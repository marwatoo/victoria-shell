import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../components"
import "../../widgets"
import "../../wm"

// dwm: layouts (dwm-msg get_layouts / setlayoutsafe) and the master area. gaps and borders are compiled into dwm: shown, not changed.
MwPage {
    id: page

    readonly property var mon: Wm.forOutput(Wm.activeOutput)

    Component.onCompleted: { DwmKeys.reload(); Dwm.reloadStatic(); Dwm.refresh(); }

    MwGroup {
        title: "This tag"
        description: "Every tag keeps its own layout."
        MwInfoRow { title: "Current layout"; value: (Dwm.layoutList.find(l => l.address === mon.layoutAddress) || { label: mon.layout }).label }
        MwInfoRow { title: "Windows on this monitor"; value: String(mon.clients || 0) }
    }

    MwGroup {
        title: "Layouts"
        description: "Click one to use it on the current tag."
        Repeater {
            model: Dwm.layoutList
            delegate: MwRow {
                id: lrow
                required property var modelData
                readonly property bool cur: modelData.address === page.mon.layoutAddress
                title: modelData.label
                subtitle: modelData.symbol + (modelData.fn === "NULL" ? "   windows float freely" : "")
                clickable: true
                onClicked: Dwm.setLayout(modelData.address)
                LayoutIcon {
                    Layout.preferredWidth: 40; Layout.preferredHeight: 26
                    name: lrow.modelData.name
                    highlight: lrow.cur
                }
                Text {
                    visible: lrow.cur
                    text: Theme.icCheck
                    color: Theme.accent
                    font.family: Theme.font; font.pixelSize: Theme.iconSize
                }
            }
        }
        MwRow {
            title: "Cycle"
            MwButton { text: "Previous"; onClicked: Dwm.cycleLayout(-1) }
            MwButton { text: "Next"; onClicked: Dwm.cycleLayout(1) }
        }
    }

    MwGroup {
        title: "Master and stack"
        description: "Changes the current tag only, until you change it again (dwm keeps these in memory)."
        MwRow {
            title: "Master area size"
            subtitle: Math.round((mon.mfact || 0.5) * 100) + " % of the screen"
            MwButton { text: "−"; onClicked: Dwm.setMfact(-0.05) }
            MwButton { text: "+"; onClicked: Dwm.setMfact(0.05) }
        }
        MwRow {
            title: "Windows in the master area"
            subtitle: String(mon.nmaster || 1)
            MwButton { text: "−"; onClicked: Dwm.incNmaster(-1) }
            MwButton { text: "+"; onClicked: Dwm.incNmaster(1) }
        }
        MwRow {
            title: "Focused window"
            MwButton { text: "Promote to master"; onClicked: Dwm.zoom() }
            MwButton { text: mon.floating ? "Tile it" : "Float it"; onClicked: Dwm.toggleFloating() }
        }
    }

    MwGroup {
        title: "Compiled into dwm (config.h)"
        description: DwmKeys.missing ? "config.h was not found. Set Config.dwmConfigH." : "To change these, edit config.h and rebuild dwm (Shortcuts page has the buttons)."
        MwInfoRow { title: "Window border"; value: DwmKeys.num("borderpx", 0) + " px" }
        MwInfoRow { title: "Gap between windows"; value: DwmKeys.num("gappx", 0) + " px" }
        MwInfoRow { title: "Default master size"; value: Math.round(DwmKeys.num("mfact", 0.5) * 100) + " %" }
        MwInfoRow { title: "Default master windows"; value: String(DwmKeys.num("nmaster", 1)) }
        MwInfoRow { title: "Quickshell bar instead of dwm's"; value: DwmKeys.num("quickbar", 0) === 1 ? "on (quickbar = 1)" : "off: quickbar = 0 in config.h" ; valueColor: DwmKeys.num("quickbar", 0) === 1 ? Theme.green : Theme.yellow }
        MwInfoRow { title: "Layouts"; value: String(DwmKeys.data.layouts.length) }
    }
}
