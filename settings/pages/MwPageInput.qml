import QtQuick
import QtQuick.Layouts
import Quickshell
import "../components"
import "../../wm"
import "../../core"

MwPage {
    id: page

    readonly property var switchKeys: [
        { v: "",                     label: "None" },
        { v: "grp:caps_toggle",      label: "Caps Lock" },
        { v: "grp:alt_shift_toggle", label: "Alt + Shift" },
        { v: "grp:ctrl_shift_toggle", label: "Ctrl + Shift" },
        { v: "grp:win_space_toggle", label: "Super + Space" },
        { v: "grp:alt_space_toggle", label: "Alt + Space" }
    ]
    readonly property string xkbOptions: MangoConf.get("xkb_rules_options", "")
    readonly property string grp: { const m = /grp:[a-z_]+/.exec(xkbOptions); return m ? m[0] : ""; }

    function withGrp(g) {
        const parts = xkbOptions.split(",").map(s => s.trim()).filter(s => s !== "" && s.indexOf("grp:") !== 0);
        if (g !== "") parts.push(g);
        if (parts.length === 0) MangoConf.unset("xkb_rules_options");
        else MangoConf.set("xkb_rules_options", parts.join(","));
    }

    MwMangoNotice {}

    MwGroup {
        title: "Keyboard"
        description: "mango reads the keyboard options when it starts: log out and in again after changing the layouts. The layout names shown in the bar popup come from Config.keyboardLayouts."

        MwMEntry {
            title: "Layouts"
            subtitle: "Comma separated xkb layouts, for example  fr,ma  or  us,de"
            key: "xkb_rules_layout"
            def: "us"
            fieldWidth: 200
        }
        MwChoiceRow {
            title: "Switch layout with"
            options: page.switchKeys
            current: page.grp
            onPicked: v => page.withGrp(v)
        }
        MwMSpin   { title: "Repeat rate"; subtitle: "Characters per second while a key is held"; key: "repeat_rate"; def: 25; from: 1; to: 100; step: 1; unit: " /s" }
        MwMSpin   { title: "Repeat delay"; subtitle: "Time before a held key starts repeating"; key: "repeat_delay"; def: 600; from: 100; to: 1000; step: 50; unit: " ms" }
        MwMSwitch { title: "Num Lock on at start"; key: "numlockon"; def: false }
    }

    MwGroup {
        title: "Touchpad"
        description: "These options are only read when mango starts: log out and in again to apply them."

        MwMSwitch { title: "Tap to click"; key: "tap_to_click"; def: true }
        MwMSwitch { title: "Tap and drag"; key: "tap_and_drag"; def: true }
        MwMSwitch { title: "Drag lock"; subtitle: "Keep dragging after lifting the finger for a moment"; key: "drag_lock"; def: true }
        MwMSwitch { title: "Natural scrolling"; subtitle: "Content follows the fingers"; key: "trackpad_natural_scrolling"; def: false }
        MwMSwitch { title: "Disable while typing"; key: "disable_while_typing"; def: true }
        MwMSwitch { title: "Left handed"; key: "left_handed"; def: false }
        MwMSwitch { title: "Middle button emulation"; subtitle: "Press both buttons to middle click"; key: "middle_button_emulation"; def: false }
        MwMSwitch { title: "Turn the touchpad off"; key: "disable_trackpad"; def: false }
    }

    MwGroup {
        title: "Mouse"

        MwMSwitch { title: "Natural scrolling"; key: "mouse_natural_scrolling"; def: false }
    }
}
