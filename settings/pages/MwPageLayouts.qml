import QtQuick
import QtQuick.Layouts
import Quickshell
import "../components"
import "../../wm"

MwPage {
    id: page

    readonly property var layoutNames: ["dwindle", "tile", "scroller", "monocle", "grid"]

    MwMangoNotice {}

    MwGroup {
        title: "This tag"
        description: "Switch the layout of the tag you are on. Every tag keeps its own layout."

        MwInfoRow { title: "Current layout"; value: Mango.forOutput(Mango.activeOutput).layoutName || Mango.forOutput(Mango.activeOutput).layout }
        MwRow {
            title: "Change to"
            Repeater {
                model: page.layoutNames
                delegate: MwButton {
                    required property string modelData
                    text: modelData.charAt(0).toUpperCase() + modelData.slice(1)
                    onClicked: Mango.setLayout(modelData)
                }
            }
        }
    }

    MwGroup {
        title: "Tags"

        MwMSwitch { title: "Tags wrap around"; subtitle: "Going past the last tag arrives at the first one"; key: "tag_carousel"; def: true }
    }

    MwGroup {
        title: "Master and stack"

        MwMSwitch { title: "New windows become master"; key: "new_is_master"; def: true }
        MwMSlider { title: "Master area size"; key: "default_mfact"; def: 0.5; from: 0.2; to: 0.8; step: 0.01; decimals: 2 }
        MwMSpin   { title: "Windows in the master area"; key: "default_nmaster"; def: 1; from: 1; to: 5 }
    }

    MwGroup {
        title: "Scroller"

        MwMSlider { title: "Default window width"; key: "scroller_default_proportion"; def: 0.8; from: 0.2; to: 1; step: 0.05; decimals: 2 }
        MwMSlider { title: "Width of a single window"; key: "scroller_default_proportion_single"; def: 1; from: 0.2; to: 1; step: 0.05; decimals: 2 }
        MwMSpin   { title: "Space kept at the edges"; key: "scroller_structs"; def: 20; from: 0; to: 200; step: 5; unit: " px" }
        MwMSwitch { title: "Keep the focused window centred"; key: "scroller_focus_center"; def: false }
        MwMSwitch { title: "Prefer centring"; key: "scroller_prefer_center"; def: false }
        MwMSwitch { title: "Pointer at the edge scrolls"; key: "edge_scroller_pointer_focus"; def: true }
    }

    MwGroup {
        title: "Dwindle"

        MwMSwitch { title: "Smart split"; key: "dwindle_smart_split"; def: false }
        MwMSwitch { title: "Simple split when dropping a window"; key: "dwindle_drop_simple_split"; def: true }
        MwMSwitch { title: "Manual split"; key: "dwindle_manual_split"; def: false }
        MwMSwitch { title: "Keep the split direction"; key: "dwindle_preserve_split"; def: false }
    }

    MwGroup {
        title: "Overview"

        MwMSwitch { title: "Hot corner"; subtitle: "Move the pointer into the corner to open the overview"; key: "enable_hotarea"; def: false }
        MwMSpin   { visible: MangoConf.bool("enable_hotarea", false); title: "Hot corner size"; key: "hotarea_size"; def: 10; from: 2; to: 60; unit: " px" }
        MwMSpin   { title: "Gap between windows"; key: "overviewgappi"; def: 5; from: 0; to: 60; step: 1; unit: " px" }
        MwMSpin   { title: "Gap to the edge"; key: "overviewgappo"; def: 30; from: 0; to: 120; step: 5; unit: " px" }
    }
}
