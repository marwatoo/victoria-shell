pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Settings > Clean: delete your temporary files, core dumps, cache and the trash can (marwatu-clean.sh does the work and
// documents exactly what each one touches). The page shows how much each holds (scan) and the result of the last clean.
// Settings.cleanCoreStartup also removes core dumps from your home folder each time the bar starts.
Singleton {
    id: root

    readonly property bool ready: true

    property bool busy: false
    property string action: ""
    property string message: ""
    property bool ok: true
    property var sizes: ({ tmp: -1, core: -1, cache: -1, trash: -1 })      // bytes, -1 = not measured yet

    function fmt(b) {
        if (b < 0) return "…";
        const u = ["B", "KB", "MB", "GB", "TB"];
        let i = 0, v = b;
        while (v >= 1024 && i < u.length - 1) { v /= 1024; i++; }
        return (i === 0 ? String(Math.round(v)) : v.toFixed(1)) + " " + u[i];
    }

    readonly property var labels: ({ tmp: "Temporary files", core: "Core dumps", cache: "Cache", trash: "Trash", all: "Everything" })

    function start(a) {
        if (busy) return;
        busy = true;
        action = a;
        proc.command = ["bash", Quickshell.shellPath("scripts/marwatu-clean.sh"), a];
        proc.running = true;
    }
    function scan() { start("scan"); }
    function clean(what) { start(what); }

    function finished(text) {
        const o = {};
        for (const l of String(text).split("\n")) {
            const i = l.indexOf("=");
            if (i > 0) o[l.slice(0, i)] = l.slice(i + 1).trim();
        }
        const a = root.action;
        root.busy = false;
        if (a === "scan") {
            const n = {};
            for (const k of ["tmp", "core", "cache", "trash"]) { const v = parseInt(o[k]); n[k] = isNaN(v) ? -1 : v; }
            root.sizes = n;
            return;
        }
        const items = parseInt(o.items) || 0, skipped = parseInt(o.skipped) || 0;
        root.ok = o.freed !== undefined;
        root.message = !root.ok ? (labels[a] + ": the cleaner did not run")
                     : items === 0 && skipped === 0 ? labels[a] + ": nothing to clean"
                     : labels[a] + ": freed " + fmt(parseInt(o.freed) || 0) + " (" + items + " item" + (items === 1 ? "" : "s") + ")"
                       + (skipped > 0 ? ", " + skipped + " could not be removed" : "");
        root.scan();
    }

    Process {
        id: proc
        stdout: StdioCollector { onStreamFinished: root.finished(text) }
    }

    // ---- core dumps at start-up: each time the bar starts (and when the switch is turned on), once per start
    readonly property bool startupWanted: Settings.loaded && Settings.cleanCoreStartup
    property bool startupDone: false
    function startup() {
        if (!startupWanted || startupDone) return;
        startupDone = true;
        Quickshell.execDetached(["bash", Quickshell.shellPath("scripts/marwatu-clean.sh"), "startup-core"]);
    }
    onStartupWantedChanged: startup()
    Component.onCompleted: startup()
}
