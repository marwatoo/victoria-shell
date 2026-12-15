import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../components"
import "../../wm"

// picom: blur, shadows, corners, fading and the dimming of unfocused windows. Edits Config.picomConf in place (comments stay).
MwPage {
    id: page

    readonly property string inactiveMatch: "window_type = 'normal' && !class_g = 'Rofi' && !focused"
    readonly property string activeMatch: "focused"

    Component.onCompleted: Picom.refresh()

    MwGroup {
        title: "Compositor"
        description: "picom draws the blur, shadows and animations under dwm."
        MwInfoRow { title: "Config file"; value: Picom.conf }
        MwInfoRow { visible: Picom.missing; title: "File not found"; subtitle: "It is created when you change something here. Set Config.picomConf if yours is elsewhere."; valueColor: Theme.yellow }
        MwRow {
            visible: Picom.error !== ""
            title: "Problem"
            subtitle: Picom.error
            icon: Theme.glyph(0xf02fd)
            danger: true
        }
        MwRow {
            title: Picom.running ? "picom is running" : "picom is not running"
            subtitle: "A change is saved at once and picom reloads it by itself."
            MwButton { visible: !Picom.running; text: "Start"; kind: "suggested"; onClicked: Picom.start() }
            MwButton { visible: Picom.running; text: "Reload"; onClicked: Picom.reloadPicom() }
            MwButton { visible: Picom.running; text: "Restart"; kind: "flat"; onClicked: Picom.restart() }
            MwButton { visible: Picom.running; text: "Stop"; kind: "flat"; onClicked: Picom.stop() }
        }
    }

    MwGroup {
        title: "Rendering"
        MwSegRow {
            title: "Backend"
            subtitle: "glx is the fast one; xrender if glx gives trouble"
            options: [{ v: "glx", label: "glx" }, { v: "xrender", label: "xrender" }]
            current: Picom.get("backend", "glx")
            onPicked: v => Picom.set("backend", v)
        }
        MwSwitchRow { title: "Vsync"; subtitle: "No tearing"; checked: Picom.get("vsync", true); onToggled: v => Picom.set("vsync", v) }
        MwSwitchRow { title: "Use damage"; subtitle: "Redraw only what changed (saves power)"; checked: Picom.get("use-damage", true); onToggled: v => Picom.set("use-damage", v) }
        MwSwitchRow {
            title: "Skip the compositor for fullscreen windows"
            subtitle: "Faster games and video, but the blur may flicker when one starts"
            checked: Picom.get("unredir-if-possible", false)
            onToggled: v => Picom.set("unredir-if-possible", v)
        }
        MwSpinRow {
            title: "Rounded corners"
            subtitle: "0 = square (looks best with dwm's border)"
            from: 0; to: 24; step: 1; unit: " px"
            value: Picom.get("corner-radius", 0)
            onMoved: v => Picom.set("corner-radius", Math.round(v))
        }
    }

    MwGroup {
        title: "Blur"
        MwSegRow {
            title: "Method"
            options: [{ v: "dual_kawase", label: "Dual kawase" }, { v: "gaussian", label: "Gaussian" }, { v: "box", label: "Box" }, { v: "none", label: "Off" }]
            current: Picom.getIn("blur", "method", "none")
            onPicked: v => Picom.setIn("blur", "method", v)
        }
        MwSliderRow {
            visible: Picom.getIn("blur", "method", "none") !== "none"
            title: "Strength"
            subtitle: "Higher costs more GPU"
            from: 1; to: 10; step: 1
            value: Picom.getIn("blur", "strength", 5)
            onMoved: v => Picom.setIn("blur", "strength", Math.round(v))
        }
    }

    MwGroup {
        title: "Shadows"
        MwSwitchRow { title: "Shadows"; checked: Picom.get("shadow", false); onToggled: v => Picom.set("shadow", v) }
        MwSliderRow { visible: Picom.get("shadow", false); title: "Size"; from: 0; to: 40; step: 1; unit: " px"; value: Picom.get("shadow-radius", 12); onMoved: v => Picom.set("shadow-radius", Math.round(v)) }
        MwSliderRow { visible: Picom.get("shadow", false); title: "Strength"; from: 0; to: 1; step: 0.05; decimals: 2; value: Picom.get("shadow-opacity", 0.5); onMoved: v => Picom.set("shadow-opacity", v) }
        MwSpinRow { visible: Picom.get("shadow", false); title: "Offset left / right"; from: -40; to: 40; step: 1; unit: " px"; value: Picom.get("shadow-offset-x", -7); onMoved: v => Picom.set("shadow-offset-x", Math.round(v)) }
        MwSpinRow { visible: Picom.get("shadow", false); title: "Offset up / down"; from: -40; to: 40; step: 1; unit: " px"; value: Picom.get("shadow-offset-y", -7); onMoved: v => Picom.set("shadow-offset-y", Math.round(v)) }
    }

    MwGroup {
        title: "Dimming"
        description: "Windows that are not focused can be drawn a little transparent. These two values live in the first rules of your picom file that match “focused” and “not focused”; they are created if missing."
        MwSliderRow {
            title: "Focused window"
            subtitle: "Opacity (1 = solid)"
            from: 0.3; to: 1; step: 0.01; decimals: 2
            value: Picom.ruleValue(page.activeMatch, "opacity", 1)
            onMoved: v => Picom.ruleProp(page.activeMatch, "opacity", v)
        }
        MwSliderRow {
            title: "Other windows"
            from: 0.3; to: 1; step: 0.01; decimals: 2
            value: Picom.ruleValue(page.inactiveMatch, "opacity", 1)
            onMoved: v => Picom.ruleProp(page.inactiveMatch, "opacity", v)
        }
    }

    MwGroup {
        title: "Fading"
        MwSwitchRow { title: "Fade on focus change"; checked: Picom.get("fading", true); onToggled: v => Picom.set("fading", v) }
        MwSliderRow { visible: Picom.get("fading", true); title: "Fade in speed"; subtitle: "Bigger = quicker"; from: 0.01; to: 0.2; step: 0.01; decimals: 2; value: Picom.get("fade-in-step", 0.03); onMoved: v => Picom.set("fade-in-step", v) }
        MwSliderRow { visible: Picom.get("fading", true); title: "Fade out speed"; from: 0.01; to: 0.2; step: 0.01; decimals: 2; value: Picom.get("fade-out-step", 0.03); onMoved: v => Picom.set("fade-out-step", v) }
    }
}
