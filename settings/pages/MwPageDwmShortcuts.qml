import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../components"
import "../../wm"

// dwm: the shortcuts of config.h (read only: they are compiled in). Buttons open config.h in your editor and rebuild dwm.
MwPage {
    id: page

    property string query: ""
    readonly property var groups: DwmKeys.grouped(query)
    readonly property string dir: DwmKeys.path.replace(/\/[^\/]*$/, "")
    // where dwm is built: Config.dwmSrcDir, else the folder of config.h
    readonly property string src: Config.dwmSrcDir !== "" ? Config.dwmSrcDir.replace(/^~/, Quickshell.env("HOME")) : page.dir

    Component.onCompleted: DwmKeys.reload()

    function inTerminal(script) {
        Quickshell.execDetached(Config.terminal.concat(["sh", "-c", script, "sh", DwmKeys.path, page.dir, page.src]));
    }
    function capsText(caps) { return caps.map(c => DwmHotkeys.capLabel(c)).join("  +  "); }
    function detail(e) { return e.cmd !== "" ? e.cmd : ""; }

    MwGroup {
        title: "config.h"
        description: DwmKeys.missing ? "config.h was not found. Set Config.dwmConfigH in Config.qml to the file you build dwm from."
                   : "Shortcuts are compiled into dwm. To change one: edit config.h, rebuild, then log out and in (or restart dwm)."
        MwInfoRow { title: "File"; value: DwmKeys.path !== "" ? DwmKeys.path : "not found" }
        MwInfoRow {
            visible: DwmKeys.snapshot
            title: "This is only a copy"
            subtitle: "The copy shipped with this config is shown because your own config.h was not found. Set Config.dwmConfigH."
            valueColor: Theme.yellow
        }
        MwRow {
            title: "Edit and rebuild"
            subtitle: "Edits and builds in " + page.src + " (Config.dwmSrcDir). Opens in " + Config.terminal.join(" ") + ". Rebuilding asks for your password (sudo make clean install), then refreshes the copy this page reads."
            MwButton { text: "Edit config.h"; enabled: DwmKeys.path !== "" && !DwmKeys.snapshot; onClicked: page.inTerminal('${EDITOR:-nano} "$3/config.h"') }
            MwButton { text: "Rebuild"; enabled: DwmKeys.path !== "" && !DwmKeys.snapshot; onClicked: page.inTerminal('cd "$3" && sudo make clean install && { [ "$3/config.h" -ef "$1" ] || cp "$3/config.h" "$1"; }; echo; read -p "Done. Press Enter " _') }
        }
        MwRow {
            visible: DwmKeys.duplicates.length > 0
            title: DwmKeys.duplicates.length + " shortcut(s) use the same keys twice"
            subtitle: DwmKeys.duplicates.map(d => page.capsText(d.caps) + ": " + d.first + " / " + d.second).join("\n")
            icon: Theme.glyph(0xf02fd)
            danger: true
        }
    }

    MwGroup {
        MwEntryRow {
            title: "Search"
            placeholder: "keys, action or command"
            text: page.query
            commitOnFocusOut: true
            onAccepted: v => page.query = v
        }
    }

    Repeater {
        model: page.groups
        delegate: MwGroup {
            required property var modelData
            title: modelData.title
            Repeater {
                model: modelData.rows
                delegate: MwRow {
                    required property var modelData
                    title: modelData.label
                    subtitle: page.detail(modelData)
                    Text {
                        text: page.capsText(modelData.caps)
                        color: Theme.accentLight
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1; font.bold: true
                    }
                }
            }
        }
    }
}
