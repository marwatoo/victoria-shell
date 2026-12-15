import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../components"
import "../../wm"

MwPage {
    id: page

    property var recent: []
    property string newApp: ""
    property int newTag: 0
    property bool newFloat: false
    readonly property string focusedApp: Mango.forOutput(Mango.activeOutput).appid

    onFocusedAppChanged: remember()
    Component.onCompleted: remember()
    function remember() {
        if (focusedApp === "" || recent.indexOf(focusedApp) >= 0) return;
        recent = [focusedApp].concat(recent).slice(0, 8);
    }

    // both spellings are read (app_id = appid ...), the rule written uses the one the running mango knows
    readonly property var alias: ({ app_id: "appid", is_floating: "isfloating", is_named_scratchpad: "isnamedscratchpad" })

    function props(v) {
        const o = {};
        for (const part of v.split(",")) {
            const i = part.indexOf(":");
            if (i > 0) o[alias[part.slice(0, i).trim()] || part.slice(0, i).trim()] = part.slice(i + 1).trim();
        }
        return o;
    }
    function summary(v) {
        const p = props(v), out = [];
        for (const k in p) {
            if (k === "appid") continue;
            if (k === "tags") out.push("tag " + p[k]);
            else if (k === "isfloating") out.push(p[k] === "1" ? "floating" : "tiled");
            else if (k === "isnamedscratchpad") out.push("scratchpad");
            else out.push(k + " " + p[k]);
        }
        return out.join("  ·  ");
    }
    function appOf(v) { const p = props(v); return p.appid || p.title || "(any window)"; }

    readonly property var fromConfig: MangoConf.multis.filter(m => MangoConf.isRule(m.key, "windowrule"))
    readonly property var added: MangoConf.extras.filter(l => l.startsWith("windowrule=") || l.startsWith("window_rule="))

    function build() {
        let r = MangoConf.ruleKey("windowrule") + "=";
        if (newTag > 0) r += "tags:" + newTag + ",";
        if (newFloat) r += MangoConf.ruleOpt("isfloating") + ":1,";
        return r + MangoConf.ruleOpt("appid") + ":" + newApp.trim();
    }
    function add() {
        if (newApp.trim() === "") return;
        MangoConf.addExtra(build());
        newApp = "";
    }

    MwMangoNotice {}

    MwGroup {
        title: "Add a rule"
        description: "Rules decide where a program opens. They are saved in marwatu.conf and apply to windows opened from now on."

        MwEntryRow {
            title: "App id"
            subtitle: "The class of the window, for example  firefox  or  org.gnome.Nautilus"
            text: page.newApp
            placeholder: "app id"
            onAccepted: v => page.newApp = v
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
                Text {
                    text: "Seen lately:"
                    color: Theme.dim
                    height: 30
                    verticalAlignment: Text.AlignVCenter
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
                }
                Repeater {
                    model: page.recent
                    delegate: MwButton {
                        required property string modelData
                        implicitHeight: 28
                        text: modelData
                        onClicked: page.newApp = modelData
                    }
                }
            }
        }
        MwSpinRow {
            title: "Open on tag"
            subtitle: "0 = leave it where it opens"
            from: 0; to: 9
            value: page.newTag
            onMoved: v => page.newTag = v
        }
        MwSwitchRow {
            title: "Open floating"
            checked: page.newFloat
            onToggled: v => page.newFloat = v
        }
        MwRow {
            title: "Rule"
            subtitle: page.newApp.trim() === "" ? "Fill in the app id" : page.build()
            MwButton { text: "Add rule"; kind: "suggested"; enabled: page.newApp.trim() !== ""; onClicked: page.add() }
        }
    }

    MwGroup {
        visible: page.added.length > 0
        title: "Added here"

        Repeater {
            model: page.added
            delegate: MwRow {
                required property string modelData
                title: page.appOf(modelData.slice(11))
                subtitle: page.summary(modelData.slice(11))
                MwButton { text: "Remove"; kind: "flat"; onClicked: MangoConf.removeExtra(modelData) }
            }
        }
    }

    MwGroup {
        title: "In your config.conf"
        description: "Read only. Edit these lines in the file itself."

        MwInfoRow { visible: page.fromConfig.length === 0; title: "No window rules found" }
        Repeater {
            model: page.fromConfig
            delegate: MwInfoRow {
                required property var modelData
                title: page.appOf(modelData.value)
                value: page.summary(modelData.value)
            }
        }
    }
}
