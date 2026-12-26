pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Screen backlight through `brightnessctl`.  smoother and quicker than 0.1.
//
//  * level   : the value the interface shows. It jumps to the new value at once (OSD, slider, bar), so key repeat feels instant.
//  * the screen itself fades there (Settings.briSmooth): a few small steps in ~200 ms, written through ONE long-running
//    `brightnessctl` loop instead of a new process per step. Switch the fade off in Display & Night light.
//  * changes made by something else (keys bound straight to `brightnessctl`, another program) are noticed within
//    ~0.4 s by reading the sysfs file, so the on-screen display still appears. Our own writes are never mistaken for them.
Singleton {
    id: root

    property bool available: false
    property real level: 0                  // 0..1, what the interface shows
    readonly property int percent: Math.round(level * 100)
    readonly property real minLevel: 0.02   // never go fully black

    property string device: ""
    property int maxRaw: 0
    property real hw: 0                     // backlight as we last wrote it (0..1)
    property real target: 0
    property int lastRaw: -1
    property double lastSet: 0

    function refresh() { if (!info.running) info.running = true; }

    function clamp(v) { return Math.max(minLevel, Math.min(1, v)); }

    // the interface follows at once, the screen fades
    function set(v) {
        if (!available) return;
        const l = clamp(v);
        lastSet = Date.now();
        level = l;
        target = l;
        if (Settings.briSmooth) ramp.start();
        else { hw = l; write(l); }
    }
    function step(d) { set(target + d); }

    function write(f) {
        const raw = Math.max(1, Math.min(maxRaw, Math.round(f * maxRaw)));
        if (raw === lastRaw) return;
        lastRaw = raw;
        if (writer.running) writer.write(raw + "\n");
        else Quickshell.execDetached(["brightnessctl", "-q", "-d", device, "set", String(raw)]);
    }

    Timer {
        id: ramp
        interval: 16
        repeat: true
        onTriggered: {
            const d = root.target - root.hw;
            const one = 1 / Math.max(1, root.maxRaw);
            if (Math.abs(d) <= one * 0.5) {
                root.hw = root.target;
                root.write(root.hw);
                stop();
                return;
            }
            let move = d * 0.38;
            if (Math.abs(move) < one) move = d > 0 ? one : -one;        // always at least one hardware step
            root.hw += move;
            root.write(root.hw);
        }
    }

    // one shell that applies every number it is sent
    Process {
        id: writer
        running: root.available && root.device !== ""
        stdinEnabled: true
        command: ["sh", "-c", 'while read -r v; do brightnessctl -q -d "$1" set "$v" >/dev/null 2>&1; done', "sh", root.device]
    }

    // find the backlight: name,class,current,percent%,max
    Process {
        id: info
        command: ["brightnessctl", "-m", "-c", "backlight", "info"]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim().split("\n")[0].split(",");
                const cur = parseFloat(f[2]), max = parseFloat(f[4]);
                if (f.length >= 5 && max > 0) {
                    root.device = f[0];
                    root.maxRaw = max;
                    const l = cur / max;
                    if (!root.available) {
                        root.level = l; root.hw = l; root.target = l;
                        root.lastRaw = Math.round(cur);
                    }
                    root.available = true;
                } else {
                    root.available = false;
                }
            }
        }
        onExited: code => { if (code !== 0) root.available = false; }
    }

    // sysfs: the real value, read every 0.4 s (a small file, no process)
    FileView {
        id: raw
        path: root.available && root.device !== "" ? "/sys/class/backlight/" + root.device + "/brightness" : ""
        printErrors: false
        onLoaded: {
            const v = parseInt(text());
            if (!(v >= 0) || root.maxRaw <= 0) return;
            const real = v / root.maxRaw;
            // ignore while we are writing, or right after we did (the read can lag behind the write)
            if (ramp.running || Date.now() - root.lastSet < 900) return;
            if (Math.abs(real - root.hw) > 1.5 / root.maxRaw) {
                root.hw = real; root.target = real; root.lastRaw = v;
                root.level = Math.max(root.minLevel, real);
            }
        }
    }
    Timer {
        interval: 400
        running: root.available
        repeat: true
        onTriggered: raw.reload()
    }

    // not found yet (no backlight, or brightnessctl missing): look again now and then
    Timer {
        interval: 10000
        running: !root.available
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
