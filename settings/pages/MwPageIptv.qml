import QtQuick
import Quickshell
import "../../core"
import "../../services"
import "../components"
import ".."

// Settings > Plugins > Live TV
MwPage {
    id: page
    property string mode: ""          // "" | import | export: what the folder browser is for
    property bool sure: false         // second click needed to overwrite
    property string name: "channels.m3u"
    DirLister { id: files; dir: Quickshell.env("HOME"); onDirChanged: refresh() }
    function go(d) { sure = false; files.dir = d || "/"; files.refresh(); }
    function browse(m) { mode = mode === m ? "" : m; if (mode) go(files.dir); }
    readonly property var shown: !mode ? [] : files.entries
        .filter(e => e.name[0] !== "." && (e.isDir || /\.m3u8?$/i.test(e.name)))
        .sort((a, b) => (b.isDir - a.isDir) || a.name.localeCompare(b.name))
    function exportHere() {
        let n = name.trim();
        if (!n || n.includes("/")) return;
        if (!/\.m3u8?$/i.test(n)) n += ".m3u";
        if (!sure && files.entries.some(e => e.name === n)) { sure = true; return; }
        mode = ""; sure = false;
        Iptv.run(["export", files.dir.replace(/\/$/, "") + "/" + n]);
    }
    component PlayerRow: MwRow {
        property string value: ""
        clickable: true; onClicked: Settings.set("iptvPlayer", value)
        subtitle: Settings.iptvPlayer === value ? "✓ default" : ""
    }
    MwGroup {
        title: "Live TV (IPTV)"
        MwSwitchRow { title: "Enable Live TV"; checked: Settings.iptvEnabled; onToggled: v => Settings.set("iptvEnabled", v) }
        MwRow { title: "Open"; subtitle: "qs ipc call iptv toggle"
            MwButton { text: "Open"; enabled: Settings.iptvEnabled; onClicked: { SettingsApp.hide(); Iptv.toggle(); } } }
    }
    MwGroup {
        title: "Player"
        PlayerRow { title: "Built-in (Qt)"; value: "builtin" }
        MwRow { visible: YtSubs.players.length === 0; title: "No external player found"; subtitle: "Install mpv, Celluloid or Clapper" }
        Repeater {
            model: YtSubs.players
            PlayerRow { required property var modelData; title: "External: " + modelData.name; value: modelData.id }
        }
    }
    MwGroup {
        title: "Playlists (" + Iptv.channels.length + " channels)"
        MwEntryRow { title: "Import link or path"; placeholder: "https://… or ~/list.m3u"; commitOnFocusOut: false
            subtitle: Iptv.msg; onAccepted: v => { if (v) Iptv.run(["import", v]); clear(); } }
        MwRow { title: "Import a file"
            MwButton { text: page.mode === "import" ? "Cancel" : "Browse"; onClicked: page.browse("import") } }
        MwRow { title: "Export all channels"
            MwButton { text: page.mode === "export" ? "Cancel" : "Browse"; onClicked: page.browse("export") } }
        MwEntryRow { visible: page.mode === "export"; title: "File name"; placeholder: page.name; commitOnFocusOut: true
            subtitle: "Saved as " + page.name; onAccepted: v => { if (v) { page.name = v; page.sure = false; } } }
        MwRow { visible: page.mode === "export"; title: files.dir
            MwButton { text: page.sure ? "Overwrite?" : "Save here"; onClicked: page.exportHere() } }
        MwRow { visible: page.mode !== ""; title: "../"; subtitle: files.dir; clickable: true; onClicked: page.go(files.dir.replace(/\/[^\/]*$/, "")) }
        Repeater {
            model: page.shown
            MwRow { required property var modelData; title: modelData.name + (modelData.isDir ? "/" : ""); clickable: true
                onClicked: {
                    if (modelData.isDir) page.go(modelData.path);
                    else if (page.mode === "export") { page.name = modelData.name; page.sure = false; }
                    else { page.mode = ""; Iptv.run(["import", modelData.path]); }
                } }
        }
        MwRow { title: "Remove all channels"; danger: true
            MwButton { property bool sure: false; text: sure ? "Confirm" : "Remove all"
                onClicked: { if (sure) Iptv.run(["clear"]); sure = !sure; } } }
    }
    Component.onCompleted: { Iptv.run(["list"]); YtSubs.run(["players"]); }
}
