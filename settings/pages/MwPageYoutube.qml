import QtQuick
import Quickshell
import "../../core"
import "../../services"
import "../components"
import ".."

// Settings > Shell > YouTube
MwPage {
    id: page
    property bool browsing: false
    DirLister { id: files; dir: Quickshell.env("HOME"); onDirChanged: refresh() }
    function go(d) { files.dir = d || "/"; files.refresh(); }
    readonly property var shown: !browsing ? [] : files.entries
        .filter(e => e.name[0] !== "." && (e.isDir || /\.(db|opml|xml|csv|json|txt)$/i.test(e.name)))
        .sort((a, b) => (b.isDir - a.isDir) || a.name.localeCompare(b.name))
    MwGroup {
        title: "Player"
        MwSwitchRow { title: "Enable YouTube player"; checked: Settings.ytEnabled; onToggled: v => Settings.set("ytEnabled", v) }
        MwSwitchRow { title: "Hide Shorts"; checked: Settings.ytHideShorts; onToggled: v => Settings.set("ytHideShorts", v) }
        MwRow { title: "Open the player"; subtitle: "qs ipc call ytplayer toggle"
            MwButton { text: "Open"; enabled: Settings.ytEnabled; onClicked: { SettingsApp.hide(); YtSubs.toggle(); } } }
        MwRow { title: "Built-in (Qt)"; clickable: true; onClicked: Settings.set("ytPlayer", "builtin")
            subtitle: Settings.ytPlayer === "builtin" ? "✓ default" : "" }
        MwSegRow { title: "Built-in quality (maximum)"; current: Settings.ytQuality
            options: [{ v: 480, label: "480p" }, { v: 720, label: "720p" }, { v: 1080, label: "1080p" }]
            onPicked: v => Settings.set("ytQuality", v) }
        Repeater {
            model: YtSubs.players
            MwRow { required property var modelData; title: modelData.name; clickable: true
                subtitle: Settings.ytPlayer === modelData.id ? "✓ default" : ""
                onClicked: Settings.set("ytPlayer", modelData.id) }
        }
    }
    MwGroup {
        title: "Channels (" + YtSubs.channels.length + ")"
        MwEntryRow { title: "Add channel"; placeholder: "link or @name"; commitOnFocusOut: false
            onAccepted: v => { if (v) YtSubs.run(["add", v]); clear(); } }
        MwEntryRow { title: "Import file"; placeholder: "~/Downloads/subscriptions.db"; commitOnFocusOut: false
            subtitle: YtSubs.msg
            onAccepted: v => { if (v) YtSubs.run(["import", v]); } }
        MwRow { title: page.browsing ? files.dir : "Choose a file"
            MwButton { text: page.browsing ? "Cancel" : "Browse"; onClicked: { page.browsing = !page.browsing; if (page.browsing) page.go(files.dir); } } }
        MwRow { visible: page.browsing; title: "../"; clickable: true; onClicked: page.go(files.dir.replace(/\/[^\/]*$/, "")) }
        Repeater {
            model: page.shown
            MwRow { required property var modelData; title: modelData.name + (modelData.isDir ? "/" : ""); clickable: true
                onClicked: {
                    if (modelData.isDir) page.go(modelData.path);
                    else { page.browsing = false; YtSubs.run(["import", modelData.path]); }
                } }
        }
        MwRow { title: "Remove all channels"; danger: true
            MwButton { property bool sure: false; text: sure ? "Confirm" : "Remove all"
                onClicked: { if (sure) YtSubs.run(["clear"]); sure = !sure; } } }
        Repeater {
            model: YtSubs.channels
            MwRow { required property var modelData; title: modelData.name
                MwButton { text: "Remove"; onClicked: YtSubs.run(["remove", modelData.id]) } }
        }
    }
}
