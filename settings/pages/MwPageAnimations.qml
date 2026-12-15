import QtQuick
import QtQuick.Layouts
import Quickshell
import "../components"
import "../../wm"

MwPage {
    id: page

    readonly property var presets: ({
        marwatu: { animation_duration_move: 320, animation_duration_open: 340, animation_duration_tag: 300, animation_duration_close: 260, animation_duration_focus: 160,
                   animation_curve_open: "0.22,1.0,0.36,1", animation_curve_move: "0.22,1.0,0.36,1", animation_curve_tag: "0.25,1.0,0.3,1",
                   animation_curve_close: "0.32,0.72,0,1", animation_curve_focus: "0.25,0.8,0.25,1" },
        snappy:  { animation_duration_move: 200, animation_duration_open: 220, animation_duration_tag: 180, animation_duration_close: 160, animation_duration_focus: 100,
                   animation_curve_open: "0.16,1,0.3,1", animation_curve_move: "0.16,1,0.3,1", animation_curve_tag: "0.16,1,0.3,1",
                   animation_curve_close: "0.3,0,0.8,0.15", animation_curve_focus: "0.16,1,0.3,1" },
        relaxed: { animation_duration_move: 450, animation_duration_open: 480, animation_duration_tag: 420, animation_duration_close: 380, animation_duration_focus: 220,
                   animation_curve_open: "0.33,1,0.68,1", animation_curve_move: "0.33,1,0.68,1", animation_curve_tag: "0.33,1,0.68,1",
                   animation_curve_close: "0.32,0.72,0,1", animation_curve_focus: "0.33,1,0.68,1" }
    })

    MwMangoNotice {}

    MwGroup {
        title: "Animations"

        MwMSwitch { title: "Animate windows"; key: "animations"; def: true }
        MwMSwitch { title: "Animate bars and popups"; key: "layer_animations"; def: true }
        MwRow {
            title: "Preset"
            subtitle: "Sets every duration and curve below in one go"
            MwButton { text: "MARWATU"; onClicked: MangoConf.setMany(page.presets.marwatu) }
            MwButton { text: "Snappy";  onClicked: MangoConf.setMany(page.presets.snappy) }
            MwButton { text: "Relaxed"; onClicked: MangoConf.setMany(page.presets.relaxed) }
        }
    }

    MwGroup {
        title: "Style"

        MwMSeg {
            title: "Window opens with"; key: "animation_type_open"; def: "slide"
            options: [{ v: "slide", label: "Slide" }, { v: "zoom", label: "Zoom" }]
        }
        MwMSeg {
            title: "Window closes with"; key: "animation_type_close"; def: "slide"
            options: [{ v: "slide", label: "Slide" }, { v: "zoom", label: "Zoom" }]
        }
        MwMSwitch { title: "Fade in"; key: "animation_fade_in"; def: true }
        MwMSwitch { title: "Fade out"; key: "animation_fade_out"; def: true }
        MwMSeg {
            title: "Tags slide"; key: "tag_animation_direction"; def: 1; numeric: true
            options: [{ v: 1, label: "Sideways" }, { v: 0, label: "Up and down" }]
        }
        MwMSlider { title: "Zoom: start size"; key: "zoom_initial_ratio"; def: 0.4; from: 0.1; to: 1; step: 0.05; decimals: 2 }
        MwMSlider { title: "Zoom: end size"; key: "zoom_end_ratio"; def: 0.8; from: 0.1; to: 1; step: 0.05; decimals: 2 }
        MwMSlider { title: "Fade in starts at"; key: "fadein_begin_opacity"; def: 0.2; from: 0; to: 1; step: 0.05; decimals: 2 }
        MwMSlider { title: "Fade out starts at"; key: "fadeout_begin_opacity"; def: 0.8; from: 0; to: 1; step: 0.05; decimals: 2 }
    }

    MwGroup {
        title: "Speed"

        MwMSpin { title: "Moving and resizing"; key: "animation_duration_move"; def: 320; from: 0; to: 1500; step: 20; unit: " ms" }
        MwMSpin { title: "Opening"; key: "animation_duration_open"; def: 340; from: 0; to: 1500; step: 20; unit: " ms" }
        MwMSpin { title: "Closing"; key: "animation_duration_close"; def: 260; from: 0; to: 1500; step: 20; unit: " ms" }
        MwMSpin { title: "Changing tag"; key: "animation_duration_tag"; def: 300; from: 0; to: 1500; step: 20; unit: " ms" }
        MwMSpin { title: "Focus change"; key: "animation_duration_focus"; def: 160; from: 0; to: 1500; step: 20; unit: " ms" }
    }

    MwGroup {
        title: "Curves"
        description: "Four numbers x1,y1,x2,y2 of a cubic bézier (like CSS cubic-bezier). Try cubicbezier.com to design one."

        MwMEntry { title: "Opening"; key: "animation_curve_open"; def: "0.22,1.0,0.36,1"; fieldWidth: 200 }
        MwMEntry { title: "Moving"; key: "animation_curve_move"; def: "0.22,1.0,0.36,1"; fieldWidth: 200 }
        MwMEntry { title: "Tag change"; key: "animation_curve_tag"; def: "0.25,1.0,0.3,1"; fieldWidth: 200 }
        MwMEntry { title: "Closing"; key: "animation_curve_close"; def: "0.32,0.72,0,1"; fieldWidth: 200 }
        MwMEntry { title: "Focus"; key: "animation_curve_focus"; def: "0.25,0.8,0.25,1"; fieldWidth: 200 }
        MwMEntry { title: "Fade out"; key: "animation_curve_opafadeout"; def: "0.25,0.8,0.25,1"; fieldWidth: 200 }
        MwMEntry { title: "Fade in"; key: "animation_curve_opafadein"; def: "0.22,1.0,0.36,1"; fieldWidth: 200 }
    }
}
