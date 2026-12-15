import QtQuick
import QtQuick.Layouts
import Quickshell
import "../components"
import "../../wm"

MwPage {
    id: page

    MwMangoNotice {}

    MwGroup {
        title: "Gaps and borders"

        MwMSpin   { title: "Gap between windows (horizontal)"; key: "gappih"; def: 12; from: 0; to: 60; step: 2; unit: " px" }
        MwMSpin   { title: "Gap between windows (vertical)";   key: "gappiv"; def: 12; from: 0; to: 60; step: 2; unit: " px" }
        MwMSpin   { title: "Gap to the screen edge (horizontal)"; key: "gappoh"; def: 12; from: 0; to: 60; step: 2; unit: " px" }
        MwMSpin   { title: "Gap to the screen edge (vertical)";   key: "gappov"; def: 12; from: 0; to: 60; step: 2; unit: " px" }
        MwMSpin   { title: "Border width"; key: "borderpx"; def: 4; from: 0; to: 12; unit: " px" }
        MwMSpin   { title: "Corner radius"; key: "border_radius"; def: 6; from: 0; to: 30; unit: " px" }
        MwMSwitch { title: "No gaps with a single window"; key: "smartgaps"; def: false }
        MwMSwitch { title: "No border with a single window"; key: "no_border_when_single"; def: false }
        MwMSwitch { title: "No rounded corners with a single window"; key: "no_radius_when_single"; def: false }
    }

    MwGroup {
        title: "Transparency"

        MwMSlider { title: "Focused window"; key: "focused_opacity"; def: 1; from: 0.2; to: 1; step: 0.05; decimals: 2 }
        MwMSlider { title: "Other windows"; key: "unfocused_opacity"; def: 1; from: 0.2; to: 1; step: 0.05; decimals: 2 }
    }

    MwGroup {
        title: "Focus and moving"

        MwMSwitch { title: "Focus follows the mouse"; key: "sloppyfocus"; def: true }
        MwMSwitch { title: "Move the pointer to the focused window"; key: "warpcursor"; def: false }
        MwMSwitch { title: "Focus a window that asks for attention"; key: "focus_on_activate"; def: true }
        MwMSwitch { title: "Focus can cross to another screen"; key: "focus_cross_monitor"; def: false }
        MwMSwitch { title: "Focus can cross to another tag"; key: "focus_cross_tag"; def: false }
        MwMSwitch { title: "Snap floating windows to edges"; key: "enable_floating_snap"; def: false }
        MwMSpin   { visible: MangoConf.bool("enable_floating_snap", false); title: "Snap distance"; key: "snap_distance"; def: 30; from: 5; to: 100; step: 5; unit: " px" }
        MwMSwitch { title: "Drag a tiled window onto another to swap"; key: "drag_tile_to_tile"; def: true }
        MwMSwitch { title: "Visible windows do not block idle inhibit"; subtitle: "Idle inhibit from windows that are not on screen is ignored"; key: "idleinhibit_ignore_visible"; def: false }
    }

    MwGroup {
        title: "Blur"
        description: "Costs GPU time. Tune it on a laptop on battery."

        MwMSwitch { title: "Blur behind windows"; key: "blur"; def: false }
        MwMSwitch { visible: MangoConf.bool("blur", false); title: "Blur behind bars and popups"; key: "blur_layer"; def: false }
        MwMSwitch { visible: MangoConf.bool("blur", false); title: "Optimised blur"; subtitle: "Caches the background: faster"; key: "blur_optimized"; def: true }
        MwMSpin   { visible: MangoConf.bool("blur", false); title: "Passes"; key: "blur_params_num_passes"; def: 2; from: 1; to: 6 }
        MwMSpin   { visible: MangoConf.bool("blur", false); title: "Radius"; key: "blur_params_radius"; def: 5; from: 1; to: 20 }
        MwMSlider { visible: MangoConf.bool("blur", false); title: "Noise"; key: "blur_params_noise"; def: 0.02; from: 0; to: 0.2; step: 0.01; decimals: 2 }
        MwMSlider { visible: MangoConf.bool("blur", false); title: "Brightness"; key: "blur_params_brightness"; def: 0.9; from: 0.2; to: 1.5; step: 0.05; decimals: 2 }
        MwMSlider { visible: MangoConf.bool("blur", false); title: "Contrast"; key: "blur_params_contrast"; def: 0.9; from: 0.2; to: 1.5; step: 0.05; decimals: 2 }
        MwMSlider { visible: MangoConf.bool("blur", false); title: "Saturation"; key: "blur_params_saturation"; def: 1.2; from: 0; to: 2; step: 0.05; decimals: 2 }
    }

    MwGroup {
        title: "Shadows"

        MwMSwitch { title: "Window shadows"; key: "shadows"; def: false }
        MwMSwitch { title: "Shadows for bars and popups"; key: "layer_shadows"; def: false }
        MwMSwitch { visible: MangoConf.bool("shadows", false); title: "Only floating windows"; key: "shadow_only_floating"; def: true }
        MwMSpin   { visible: MangoConf.bool("shadows", false); title: "Size"; key: "shadows_size"; def: 10; from: 0; to: 60; step: 2; unit: " px" }
        MwMSpin   { visible: MangoConf.bool("shadows", false); title: "Blur"; key: "shadows_blur"; def: 15; from: 0; to: 60; step: 1; unit: " px" }
        MwMSpin   { visible: MangoConf.bool("shadows", false); title: "Offset X"; key: "shadows_position_x"; def: 0; from: -30; to: 30; step: 1; unit: " px" }
        MwMSpin   { visible: MangoConf.bool("shadows", false); title: "Offset Y"; key: "shadows_position_y"; def: 0; from: -30; to: 30; step: 1; unit: " px" }
        MwMColor  { visible: MangoConf.bool("shadows", false); title: "Shadow colour"; key: "shadowscolor"; def: "0x000000ff" }
    }

    MwGroup {
        title: "Scratchpad"

        MwMSlider { title: "Width"; subtitle: "Share of the screen"; key: "scratchpad_width_ratio"; def: 0.8; from: 0.3; to: 1; step: 0.05; decimals: 2 }
        MwMSlider { title: "Height"; key: "scratchpad_height_ratio"; def: 0.9; from: 0.3; to: 1; step: 0.05; decimals: 2 }
    }

    MwGroup {
        title: "Special colours"
        description: "Border and background colours follow the theme (Appearance page)."

        MwMColor { title: "Drop target"; key: "dropcolor"; def: "0x8FBA7C55" }
        MwMColor { title: "Split marker"; key: "splitcolor"; def: "0xEB441EFF" }
        MwMColor { title: "Maximised window"; key: "maximizescreencolor"; def: "0x89aa61ff" }
        MwMColor { title: "Pinned to all tags"; key: "globalcolor"; def: "0xb153a7ff" }
        MwMColor { title: "Overlay"; key: "overlaycolor"; def: "0x14a57cff" }
    }
}
