import QtQuick
import QtQuick.Layouts
import Quickshell
import "../components"
import "../../core"
import "../../wm"

MwPage {
    id: page
    onVisibleChanged: if (visible) LabwcConf.refresh()

    MwGroup {
        title: "Keyboard"
        description: "Layout and cursor settings live in the environment file and apply at the next login."
        MwEntryRow { title: "Layouts"; placeholder: "fr,ma"; text: LabwcConf.env("XKB_DEFAULT_LAYOUT"); onAccepted: v => LabwcConf.run(["env", "XKB_DEFAULT_LAYOUT", v]) }
        MwEntryRow { title: "XKB options"; placeholder: "grp:alt_shift_toggle"; text: LabwcConf.env("XKB_DEFAULT_OPTIONS"); onAccepted: v => LabwcConf.run(["env", "XKB_DEFAULT_OPTIONS", v]) }
        MwSpinRow { title: "Repeat rate"; value: LabwcConf.num("repeatRate", 25); from: 5; to: 80; step: 5; onMoved: v => LabwcConf.set("repeatRate", v) }
        MwSpinRow { title: "Repeat delay"; value: LabwcConf.num("repeatDelay", 600); from: 100; to: 1200; step: 50; unit: " ms"; onMoved: v => LabwcConf.set("repeatDelay", v) }
        MwSwitchRow { title: "Num Lock on"; checked: LabwcConf.bool("numlock", false); onToggled: v => LabwcConf.setBool("numlock", v) }
    }
    MwGroup {
        title: "Mouse and touchpad"
        MwSwitchRow { title: "Tap to click"; checked: LabwcConf.bool("tap", true); onToggled: v => LabwcConf.setBool("tap", v) }
        MwSwitchRow { title: "Natural scrolling"; checked: LabwcConf.bool("naturalScroll", false); onToggled: v => LabwcConf.setBool("naturalScroll", v) }
        MwSwitchRow { title: "Left handed"; checked: LabwcConf.bool("leftHanded", false); onToggled: v => LabwcConf.setBool("leftHanded", v) }
        MwSwitchRow { title: "Disable touchpad while typing"; checked: LabwcConf.bool("disableWhileTyping", true); onToggled: v => LabwcConf.setBool("disableWhileTyping", v) }
        MwSpinRow { title: "Pointer speed"; value: LabwcConf.num("pointerSpeed", 0); from: -1; to: 1; step: 0.1; decimals: 1; onMoved: v => LabwcConf.set("pointerSpeed", v) }
    }
    MwGroup {
        title: "Cursor"
        MwEntryRow { title: "Theme"; placeholder: "Adwaita"; text: LabwcConf.env("XCURSOR_THEME"); onAccepted: v => LabwcConf.run(["env", "XCURSOR_THEME", v]) }
        MwEntryRow { title: "Size"; placeholder: "24"; text: LabwcConf.env("XCURSOR_SIZE"); onAccepted: v => LabwcConf.run(["env", "XCURSOR_SIZE", v]) }
    }
}
