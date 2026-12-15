import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../components"
import "../../wm"

// picom: per-window rules. A rule is added at the END of the `rules = ( ... )` list, so it wins over the earlier ones.
MwPage {
    id: page

    property string cls: ""
    property bool noBlur: false
    property bool noShadow: false
    property bool noFade: false
    property real opacity100: 0          // 0 = leave it
    property var recent: []
    readonly property string focusedApp: Wm.forOutput(Wm.activeOutput).appid

    onFocusedAppChanged: remember()
    Component.onCompleted: { remember(); Picom.refresh(); }
    function remember() {
        if (focusedApp === "" || recent.indexOf(focusedApp) >= 0) return;
        recent = [focusedApp].concat(recent).slice(0, 8);
    }

    function props() {
        const p = {};
        if (noBlur) p["blur-background"] = false;
        if (noShadow) p["shadow"] = false;
        if (noFade) p["fading"] = false;
        if (opacity100 > 0) p["opacity"] = opacity100 / 100;
        return p;
    }
    function canAdd() { return cls.trim() !== "" && Object.keys(props()).length > 0; }
    function add() {
        if (!canAdd()) return;
        Picom.ruleAdd("class_g = '" + cls.trim().replace(/'/g, "") + "'", props());
        cls = ""; noBlur = false; noShadow = false; noFade = false; opacity100 = 0;
    }
    function summary(r) {
        const out = [];
        for (const k in r.props) {
            const v = r.props[k];
            if (k === "blur-background") out.push(v ? "blur" : "no blur");
            else if (k === "shadow") out.push(v ? "shadow" : "no shadow");
            else if (k === "fading") out.push(v ? "fading" : "no fading");
            else if (k === "opacity") out.push("opacity " + Math.round(v * 100) + " %");
            else if (k === "animations") out.push("own animations");
            else out.push(k + " " + v);
        }
        return out.join("  ·  ");
    }

    MwGroup {
        title: "Add a rule"
        description: "Choose a program and what picom should do for it."
        MwEntryRow {
            title: "Window class"
            subtitle: "dwm's rules use the same word (the class of the window)"
            text: page.cls
            placeholder: "firefox"
            onAccepted: v => page.cls = v
        }
        Item {
            visible: page.recent.length > 0
            Layout.fillWidth: true
            implicitHeight: chips.implicitHeight + 24
            Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: Theme.border; opacity: 0.7 }
            Flow {
                id: chips
                x: Marwatu.pad; y: 12
                width: parent.width - 2 * Marwatu.pad
                spacing: 6
                Text { text: "Seen lately:"; color: Theme.dim; height: 30; verticalAlignment: Text.AlignVCenter; font.family: Theme.font; font.pixelSize: Theme.fontSize - 2 }
                Repeater {
                    model: page.recent
                    delegate: MwButton { required property string modelData; implicitHeight: 28; text: modelData; onClicked: page.cls = modelData }
                }
            }
        }
        MwSwitchRow { title: "No blur behind it"; checked: page.noBlur; onToggled: v => page.noBlur = v }
        MwSwitchRow { title: "No shadow"; checked: page.noShadow; onToggled: v => page.noShadow = v }
        MwSwitchRow { title: "No fading"; checked: page.noFade; onToggled: v => page.noFade = v }
        MwSpinRow { title: "Opacity"; subtitle: "0 = leave it as it is"; from: 0; to: 100; step: 5; unit: " %"; value: page.opacity100; onMoved: v => page.opacity100 = Math.round(v) }
        MwRow {
            title: "Rule"
            subtitle: page.canAdd() ? "class_g = '" + page.cls.trim() + "'  ·  " + page.summary({ props: page.props() }) : "Fill in the class and pick at least one effect"
            MwButton { text: "Add rule"; kind: "suggested"; enabled: page.canAdd() && !Picom.busy; onClicked: page.add() }
        }
    }

    MwGroup {
        title: "Rules in the file"
        description: "In order: a later rule wins over an earlier one. Removing a rule also removes the comment lines right above it."
        MwInfoRow { visible: Picom.rules.length === 0; title: "No rules" }
        Repeater {
            model: Picom.rules
            delegate: MwRow {
                required property var modelData
                title: modelData.match
                subtitle: page.summary(modelData)
                MwButton { text: "Remove"; kind: "flat"; enabled: !Picom.busy; onClicked: Picom.ruleDel(modelData.i) }
            }
        }
    }
}
