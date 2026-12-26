pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// System numbers for the bar modules "sysmon" (CPU / RAM / temperature + popup) and "netspeed" (download / upload).
// temperature, swap, load, disk, network speed, uptime and short histories for the popup graphs.
// Everything is read from /proc and /sys (no process per sample); it only runs while one of the modules is on or the popup is open.
Singleton {
    id: root

    readonly property bool wanted: Config.has("sysmon") || Config.has("netspeed") || Ui.shown === "sysmon"
    readonly property bool popup: Ui.shown === "sysmon"
    readonly property int histLen: 40

    property int cpu: 0                 // %
    property real memUsedGb: 0
    property real memTotalGb: 0
    property int memPercent: 0
    property real swapUsedGb: 0
    property real swapTotalGb: 0
    property real load1: 0
    property real load5: 0
    property real load15: 0
    property int temp: -1               // degrees C, -1 = no sensor
    property real rxBps: 0              // bytes per second
    property real txBps: 0
    property real diskUsedGb: 0
    property real diskTotalGb: 0
    property int diskPercent: 0
    property string uptime: ""
    property var cpuHist: []
    property var memHist: []
    property var rxHist: []
    property var txHist: []
    property real rxPeak: 1             // for scaling the graphs
    property real txPeak: 1

    property real _total: 0
    property real _idle: 0
    property real _rx: -1
    property real _tx: -1
    property double _t: 0
    property string tempPath: ""

    function push(arr, v) {
        const a = arr.concat([v]);
        return a.length > histLen ? a.slice(a.length - histLen) : a;
    }

    // "1.2M" / "340K" / "0K"   (bits = true -> bit rates)
    function rate(b, bits) {
        const v = bits ? b * 8 : b;
        const u = bits ? "b" : "";
        if (v >= 1e9) return (v / 1e9).toFixed(1) + "G" + u;
        if (v >= 1e6) return (v / 1e6).toFixed(v >= 1e7 ? 0 : 1) + "M" + u;
        if (v >= 1e3) return Math.round(v / 1e3) + "K" + u;
        return "0K" + u;
    }

    // ------------------------------------------------------------------ files
    FileView {
        id: stat
        path: "/proc/stat"
        printErrors: false
        onLoaded: {
            const f = text().split("\n")[0].trim().split(/\s+/).slice(1).map(Number);
            if (f.length < 5) return;
            const idle = f[3] + (f[4] || 0);
            const total = f.reduce((a, b) => a + b, 0);
            if (root._total > 0 && total > root._total) {
                root.cpu = Math.max(0, Math.min(100, Math.round(100 * (1 - (idle - root._idle) / (total - root._total)))));
                root.cpuHist = root.push(root.cpuHist, root.cpu / 100);
            }
            root._total = total;
            root._idle = idle;
        }
    }
    FileView {
        id: mem
        path: "/proc/meminfo"
        printErrors: false
        onLoaded: {
            const t = text();
            const kb = k => { const m = t.match(new RegExp("^" + k + ":\\s+(\\d+)", "m")); return m ? parseInt(m[1]) : 0; };
            const total = kb("MemTotal"), avail = kb("MemAvailable");
            if (total <= 0) return;
            const gb = 1048576;
            root.memTotalGb = Math.round(total / gb * 10) / 10;
            root.memUsedGb = Math.round((total - avail) / gb * 10) / 10;
            root.memPercent = Math.round(100 * (total - avail) / total);
            root.memHist = root.push(root.memHist, root.memPercent / 100);
            const st = kb("SwapTotal"), sf = kb("SwapFree");
            root.swapTotalGb = Math.round(st / gb * 10) / 10;
            root.swapUsedGb = Math.round((st - sf) / gb * 10) / 10;
        }
    }
    FileView {
        id: loadavg
        path: "/proc/loadavg"
        printErrors: false
        onLoaded: {
            const f = text().trim().split(/\s+/).map(parseFloat);
            if (f.length >= 3) { root.load1 = f[0]; root.load5 = f[1]; root.load15 = f[2]; }
        }
    }
    FileView {
        id: up
        path: "/proc/uptime"
        printErrors: false
        onLoaded: {
            const s = Math.floor(parseFloat(text().split(" ")[0]));
            if (!(s >= 0)) return;
            const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
            root.uptime = d > 0 ? d + "d " + h + "h" : h > 0 ? h + "h " + m + "m" : m + " min";
        }
    }
    FileView {
        id: therm
        path: root.tempPath
        printErrors: false
        onLoaded: {
            const v = parseInt(text());
            root.temp = v > 1000 ? Math.round(v / 1000) : (v > 0 ? v : -1);
        }
    }
    FileView {
        id: net
        path: "/proc/net/dev"
        printErrors: false
        onLoaded: {
            let rx = 0, tx = 0;
            const skip = /^(lo|docker|veth|br-|virbr|vboxnet|tun|wg|tailscale)/;
            for (const line of text().split("\n").slice(2)) {
                const c = line.indexOf(":");
                if (c < 0) continue;
                const name = line.slice(0, c).trim();
                if (skip.test(name)) continue;
                const f = line.slice(c + 1).trim().split(/\s+/);
                rx += parseFloat(f[0]) || 0;
                tx += parseFloat(f[8]) || 0;
            }
            const now = Date.now();
            if (root._rx >= 0 && now > root._t) {
                const dt = (now - root._t) / 1000;
                root.rxBps = Math.max(0, (rx - root._rx) / dt);
                root.txBps = Math.max(0, (tx - root._tx) / dt);
                root.rxHist = root.push(root.rxHist, root.rxBps);
                root.txHist = root.push(root.txHist, root.txBps);
                root.rxPeak = Math.max(1e5, Math.max.apply(null, root.rxHist));
                root.txPeak = Math.max(1e5, Math.max.apply(null, root.txHist));
            }
            root._rx = rx; root._tx = tx; root._t = now;
        }
    }

    // CPU package temperature sensor: found once
    Process {
        running: root.wanted && root.tempPath === ""
        command: ["sh", "-c", [
            'for h in /sys/class/hwmon/hwmon*; do n=$(cat "$h/name" 2>/dev/null); case "$n" in coretemp|k10temp|zenpower|cpu_thermal|soc_thermal) [ -r "$h/temp1_input" ] && { echo "$h/temp1_input"; exit 0; };; esac; done',
            'for z in /sys/class/thermal/thermal_zone*; do ty=$(cat "$z/type" 2>/dev/null); case "$ty" in x86_pkg_temp|cpu*|soc*) [ -r "$z/temp" ] && { echo "$z/temp"; exit 0; };; esac; done',
            '[ -r /sys/class/thermal/thermal_zone0/temp ] && echo /sys/class/thermal/thermal_zone0/temp'
        ].join("\n")]
        stdout: StdioCollector { onStreamFinished: { const p = text.trim(); if (p !== "") root.tempPath = p; } }
    }

    // disk usage of /  (df -Pk: Filesystem 1K-blocks Used Available Capacity Mounted)
    function refreshDisk() { if (!df.running) df.running = true; }
    Process {
        id: df
        command: ["df", "-Pk", "/"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n")[1];
                if (!l) return;
                const f = l.trim().split(/\s+/);
                const gb = 1048576;
                root.diskTotalGb = Math.round(parseFloat(f[1]) / gb * 10) / 10;
                root.diskUsedGb = Math.round(parseFloat(f[2]) / gb * 10) / 10;
                root.diskPercent = parseInt(f[4]) || 0;
            }
        }
    }
    Timer { interval: 60000; running: root.wanted; repeat: true; triggeredOnStart: true; onTriggered: root.refreshDisk() }

    function sample() {
        stat.reload(); mem.reload(); net.reload();
        if (tempPath !== "") therm.reload();
        if (popup) { loadavg.reload(); up.reload(); }
    }
    Timer {
        interval: Config.sysmonIntervalMs
        running: root.wanted
        repeat: true
        triggeredOnStart: true
        onTriggered: root.sample()
    }
    onPopupChanged: if (popup) { sample(); refreshDisk(); }
}
