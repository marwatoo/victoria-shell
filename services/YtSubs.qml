pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Subscriptions + player choice (scripts/ytsubs.py)
Singleton {
    id: root
    property bool open: false
    property bool full: false
    property string screenName: ""
    readonly property real volume: Settings.ytVolume / 100
    property var watched: ({})           // video id -> { pos, dur, done }
    function posOf(id) { const w = watched[id]; return w && !w.done ? w.pos : 0; }
    function fraction(id) { const w = watched[id]; return !w ? 0 : w.done ? 1 : w.pos / w.dur; }
    function savePos(id, pos, dur) {
        if (!id) return;
        const done = pos >= dur - Math.max(15000, dur * 0.05);
        const o = Object.assign({}, watched); o[id] = { pos: done ? 0 : Math.floor(pos), dur: dur, done: done };
        watched = o; store.save(o);
    }
    StateFile { id: store; name: "yt-watched.json"; onLoaded: { try { root.watched = JSON.parse(text()); } catch (e) { } } }
    property var channels: []
    property var videos: []
    property var players: []
    property var avatars: ({})            // channel id -> profile picture file
    property bool avatarsAgain: false
    property string msg: ""
    readonly property bool busy: proc.running
    property var queue: []
    property var urlCache: ({})          // built-in player: quality + page -> { urls, until }

    // command line for an external player; o = { title, ua, ref, start (seconds) }
    function externalCmd(p, url, o) {
        const pre = p.id.startsWith("mpv") ? "--" : p.id.startsWith("celluloid") ? "--mpv-" : "";   // others take the address only
        const a = [];
        if (pre) {
            if (o.title) a.push(pre + "force-media-title=" + o.title);
            if (o.ua) a.push(pre + "user-agent=" + o.ua);
            if (o.ref) a.push(pre + "referrer=" + o.ref);
            if (o.start) a.push(pre + "start=" + o.start);
        }
        return p.cmd.concat(a, [url]);
    }
    function run(args) { queue.push(args); next(); }
    function next() {
        if (proc.running || !queue.length) return;
        proc.command = ["python3", Quickshell.shellPath("scripts/ytsubs.py")].concat(queue.shift());
        proc.running = true;
    }
    // separate process: slow picture downloads must not hold back the feed
    function fetchAvatars() {
        if (!open) return;
        if (avProc.running) { avatarsAgain = true; return; }
        avProc.running = true;
    }
    onOpenChanged: fetchAvatars()
    onChannelsChanged: fetchAvatars()
    Process {
        id: avProc
        command: ["python3", Quickshell.shellPath("scripts/ytsubs.py"), "avatars"]
        stdout: SplitParser {
            onRead: line => {
                const f = line.split("\t");
                if (f.length < 2 || root.avatars[f[0]] === f[1]) return;
                const a = Object.assign({}, root.avatars);
                a[f[0]] = f[1];
                root.avatars = a;
            }
        }
        onExited: if (root.avatarsAgain) { root.avatarsAgain = false; Qt.callLater(root.fetchAvatars); }
    }
    function toggle() {
        if (!Settings.ytEnabled) { Yt.notify("dialog-information", "YouTube Player", "Enable it in Settings > YouTube"); return; }
        if (!open) { Ui.close(); screenName = Ui.focusedScreen(); }
        open = !open;
        if (open) { run(["players"]); run(["feed"]); }
    }
    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                let j;
                try { j = JSON.parse(text); } catch (e) { root.msg = "ytsubs.py failed (is python3 installed?)"; return; }
                if (j.players) root.players = j.players;
                if (j.channels) { root.channels = j.channels; root.msg = j.msg; }
                if (j.videos) root.videos = j.videos;
            }
        }
        onExited: Qt.callLater(root.next)
    }
    Component.onCompleted: { run(["players"]); run(["list"]); }
}
