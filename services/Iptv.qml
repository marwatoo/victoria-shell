pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Live TV (scripts/iptv.py keeps the channel list)
Singleton {
    id: root
    property bool open: false
    property var channels: []
    property string msg: ""
    property var queue: []
    readonly property bool busy: proc.running
    function run(args) { queue.push(args); next(); }
    function next() {
        if (proc.running || !queue.length) return;
        proc.command = ["python3", Quickshell.shellPath("scripts/iptv.py")].concat(queue.shift());
        proc.running = true;
    }
    function toggle() {
        if (!Settings.iptvEnabled) { Yt.notify("dialog-information", "Live TV", "Enable it in Settings > Live TV"); return; }
        open = !open;
        if (open) run(["list"]);
    }
    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                try { const j = JSON.parse(text); root.channels = j.channels; root.msg = j.msg; }
                catch (e) { root.msg = "iptv.py failed"; }
            }
        }
        onExited: Qt.callLater(root.next)
    }
}
