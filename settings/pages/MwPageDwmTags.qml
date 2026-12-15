import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../components"
import "../../wm"

// dwm: the tags (workspaces). Names come from dwm itself (dwm-msg get_tags), the "opens here" lists from the rules[] of config.h.
MwPage {
    id: page

    readonly property var mon: Wm.forOutput(Wm.activeOutput)

    Component.onCompleted: { DwmKeys.reload(); Dwm.reloadStatic(); Dwm.refresh(); }

    function status(i) {
        const t = mon.tags[i] || ({ state: 0, clients: 0 });
        const parts = [];
        if (t.state & 1) parts.push("shown");
        if (t.state & 2) parts.push("urgent");
        parts.push(t.clients > 0 ? "has windows" : "empty");
        return parts.join("  ·  ");
    }
    function opensHere(i) {
        const r = DwmKeys.rulesForTag(i).map(x => x.cls);
        return r.length === 0 ? "" : "Opens here: " + r.join(", ");
    }

    MwGroup {
        visible: !Dwm.online
        MwRow {
            title: "dwm does not answer"
            subtitle: "Needs a dwm built with the IPC patch and `dwm-msg` in your PATH (socket " + Config.dwmSocket + "). Set Config.dwmSocket if yours differs."
            icon: Theme.glyph(0xf02fd)
            danger: true
            MwButton { text: "Try again"; onClicked: { Dwm.reloadStatic(); Dwm.refresh(); } }
        }
    }

    MwGroup {
        title: "Tags"
        description: "Click Go to switch to a tag, or Move to send the focused window there. The icons are dwm's own (tags[] in config.h); you can change how the bar shows them in Top bar."

        Repeater {
            model: Dwm.tags
            delegate: MwRow {
                required property var modelData
                required property int index
                readonly property bool shown: ((page.mon.tags[index] || { state: 0 }).state & 1) !== 0
                icon: modelData.name
                title: "Tag " + (index + 1) + (shown ? "   (current)" : "")
                subtitle: page.status(index) + (page.opensHere(index) !== "" ? "\n" + page.opensHere(index) : "")
                MwButton { text: "Go"; kind: shown ? "suggested" : "default"; onClicked: Dwm.view(modelData.mask) }
                MwButton { text: "Move"; kind: "flat"; onClicked: Dwm.tag(modelData.mask) }
            }
        }
    }

    MwGroup {
        title: "Move around"
        MwRow {
            title: "Previous / next tag"
            MwButton { icon: Theme.icChevL; onClicked: Dwm.shiftView(-1) }
            MwButton { icon: Theme.icChevR; onClicked: Dwm.shiftView(1) }
        }
        MwRow {
            title: "Send the focused window to the previous / next tag"
            MwButton { icon: Theme.icChevL; onClicked: Dwm.shiftTag(-1) }
            MwButton { icon: Theme.icChevR; onClicked: Dwm.shiftTag(1) }
        }
    }

    MwGroup {
        title: "Floating windows"
        description: "Windows that config.h opens floating instead of tiled."
        MwInfoRow { visible: DwmKeys.floatingRules.length === 0; title: "None" }
        Repeater {
            model: DwmKeys.floatingRules
            delegate: MwInfoRow {
                required property var modelData
                title: modelData.cls
                value: modelData.tag >= 0 ? "tag " + (modelData.tag + 1) : "any tag"
            }
        }
    }

    MwGroup {
        title: "Rules in config.h"
        description: DwmKeys.missing ? "config.h was not found. Set Config.dwmConfigH."
                   : "Read only (" + DwmKeys.path + (DwmKeys.snapshot ? ", the copy shipped with this config" : "") + "). Rules are compiled into dwm: edit config.h and rebuild."
        MwInfoRow { title: "Window rules"; value: String(DwmKeys.rules.length) }
        MwInfoRow { title: "Quickshell windows"; value: "never managed (quickbarclass = \"quickshell\")" }
    }
}
