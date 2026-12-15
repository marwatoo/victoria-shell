pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Finds the picture for an icon name. Qt's theme lookup (Quickshell.iconPath) only knows the current icon theme, so on Debian
// many apps show nothing: icons that live in /usr/share/pixmaps, in another theme, or in flatpak / snap folders. When the
// theme has no such icon, this falls back to a one-time scan of the icon folders (marwatu-icons.sh).
//
// SVG: svg icons draw only when Qt has its svg image plugin (Debian: `apt install libqt6svg6`, Fedora: `dnf install qt6-qtsvg`). The scan reports whether it is
// there (svgOk). If it is, svg files are used as they are. If it is not, every svg is rendered to a PNG on demand
// (marwatu-svg2png.sh, needs rsvg-convert, inkscape or imagemagick) and the PNG is shown instead, so launcher, dock, tray,
// notifications and menus all keep working. Config.svgMode forces "native" or "convert".
Singleton {
    id: root

    property var map: ({})              // icon name -> file
    property bool scanned: false
    property bool svgOk: true           // Qt can draw svg files itself
    property var cache: ({})            // svg file -> rendered png ("" = could not be converted)
    property var inDir: ({})            // "dir<TAB>name" -> file found in a tray app's own icon folder ("" = none)

    readonly property string missing: "mb-no-such-icon"
    readonly property int pngSize: 128

    // The full scan of every icon folder can take many seconds on a big theme, so the result of the last scan is kept on disk:
    // "cached" answers at once (and tells whether Qt has its svg plugin), "scan" then refreshes it in the background.
    function apply(text, full) {
        const m = {};
        const lines = text.split("\n");
        for (let i = 0; i < lines.length; i++) {
            const t = lines[i].indexOf("\t");
            if (t <= 0) continue;
            const k = lines[i].slice(0, t), v = lines[i].slice(t + 1);
            if (k === "#svg") root.svgOk = v.trim() === "1";
            else m[k] = v;
        }
        if (Object.keys(m).length > 0 || full) root.map = m;
        root.scanned = true;
    }
    Process {
        running: true
        command: ["sh", Quickshell.shellPath("scripts/marwatu-icons.sh"), Config.svgMode, "cached"]
        stdout: StdioCollector { onStreamFinished: if (!scan.done) root.apply(text, false) }
    }
    Process {
        id: scan
        property bool done: false
        running: true
        command: ["sh", Quickshell.shellPath("scripts/marwatu-icons.sh"), Config.svgMode, "scan"]
        stdout: StdioCollector { onStreamFinished: { scan.done = true; root.apply(text, true); } }
    }

    // ---------------------------------------------------------------- svg -> png (only without Qt's svg plugin)
    property var _queue: []
    property var _asked: ({})           // plain bookkeeping, deliberately not reactive
    property int _active: 0
    readonly property int convJobs: 4   // converted side by side
    Component {
        id: converter
        Process {
            id: cp
            property string file: ""
            stdout: StdioCollector {
                onStreamFinished: {
                    const m = Object.assign({}, root.cache);
                    m[cp.file] = text.trim();
                    root.cache = m;
                    root._active--;
                    cp.destroy();
                    root._nextConv();
                }
            }
        }
    }
    function _nextConv() {
        while (root._active < root.convJobs && root._queue.length > 0) {
            const f = root._queue.shift();
            root._active++;
            converter.createObject(root, { file: f, command: ["sh", Quickshell.shellPath("scripts/marwatu-svg2png.sh"), f, String(root.pngSize)], running: true });
        }
    }
    function _askConv(f) {
        if (root._asked[f]) return;
        root._asked[f] = true;
        root._queue.push(f);
        Qt.callLater(root._nextConv);
    }

    // ---------------------------------------------------------------- helpers
    function themed(name) {
        const p = String(Quickshell.iconPath(name, root.missing));
        return (p === "" || p.indexOf(root.missing) >= 0) ? "" : p;
    }

    // a file as a URL: IconImage takes a bare "/usr/..." string for an icon name and draws nothing
    function url(f) { return f ? ((f.startsWith("/") ? "file://" : "") + f) : ""; }

    // a file Qt can draw, as a URL: an svg becomes its rendered PNG when Qt has no svg plugin ("" while that is being made)
    function render(f) {
        if (!f) return "";
        let p = String(f);
        if (p.startsWith("file://")) p = p.slice(7);
        if (root.svgOk || !/\.svgz?$/i.test(p)) return url(p);
        const c = root.cache[p];
        if (c === undefined) { root._askConv(p); return ""; }
        return url(c);
    }

    // icon name (or absolute path) -> URL, "" when nothing is found
    function lookup(name) {
        const n = String(name === undefined || name === null ? "" : name).trim();
        if (n === "") return "";
        if (n.startsWith("file://")) return render(n);
        if (n.startsWith("/")) return render(n);
        // a file found by the scan first, then Qt's own theme lookup
        const f = root.map[n] || root.map[n.toLowerCase()] || root.map[n.replace(/\.(png|svg|svgz|xpm)$/i, "")];
        const r = render(f);
        if (r !== "") return r;
        const t = themed(n);
        return t !== "" ? render(t) : "";
    }

    // name: an icon name or an absolute path; fallback: the icon name to use when nothing is found
    function path(name, fallback) {
        const r = lookup(name);
        if (r !== "") return r;
        const fb = fallback || "application-x-executable";
        return render(root.map[fb]) || render(themed(fb));
    }

    // ---------------------------------------------------------------- tray / menu icons
    // StatusNotifier apps may ship their own icon folder ("image://icon/<name>?path=<folder>"): find the best file in it.
    Component {
        id: finder
        Process {
            id: fp
            property string key: ""
            property string dir: ""
            property string nm: ""
            command: ["sh", "-c", 'find -L "$1" -type f \\( -name "$2.svg" -o -name "$2.svgz" -o -name "$2.png" -o -name "$2.xpm" \\) 2>/dev/null | head -60', "sh", dir, nm]
            stdout: StdioCollector {
                onStreamFinished: {
                    const m = Object.assign({}, root.inDir);
                    m[fp.key] = root.best(text.split("\n"));
                    root.inDir = m;
                    fp.destroy();
                }
            }
        }
    }
    function best(files) {
        let bp = "", bs = -1;
        for (const p of files) {
            if (!p) continue;
            let s = 1;
            if (/\.svgz?$/i.test(p) || /\/scalable\//.test(p)) s = root.svgOk ? 1000 : 40;
            else {
                const m = p.match(/\/(\d+)x\d+/);
                s = m ? Math.min(+m[1], 256) : 48;
                if (/\.xpm$/.test(p)) s = 0.5;
            }
            if (/symbolic/.test(p)) s /= 100;
            if (s > bs) { bs = s; bp = p; }
        }
        return bp;
    }
    property var _askedDir: ({})
    function lookupIn(dir, name) {
        const key = dir + "\t" + name;
        const v = root.inDir[key];
        if (v !== undefined) return render(v);
        if (!root._askedDir[key]) {
            root._askedDir[key] = true;
            Qt.callLater(() => finder.createObject(root, { key: key, dir: dir, nm: name, running: true }));
        }
        return "";
    }

    // what a tray item (or a tray menu entry) gives as its icon -> something IconImage can draw.
    // Handles "image://icon/<name>[?path=<folder>]", bare names, absolute paths; pixmaps ("image://qspixmap/...") pass through.
    function tray(src) {
        const s = String(src === undefined || src === null ? "" : src);
        if (s === "") return "";
        const pre = "image://icon/";
        let name = s, dir = "";
        if (s.startsWith(pre)) {
            name = s.slice(pre.length);
            const q = name.indexOf("?path=");
            if (q >= 0) { dir = name.slice(q + 6); name = name.slice(0, q); }
            try { name = decodeURIComponent(name); dir = decodeURIComponent(dir); } catch (e) {}
        } else if (s.indexOf("://") >= 0 && !s.startsWith("file://")) {
            return s;
        }
        if (dir !== "" && !name.startsWith("/")) {
            const d = lookupIn(dir, name.replace(/\.(png|svg|svgz|xpm)$/i, ""));
            if (d !== "") return d;
        }
        const r = lookup(name);
        if (r !== "") return r;
        // not found anywhere: let Qt try (draws nothing for svg when it has no plugin, which is why the above comes first)
        return s.startsWith(pre) ? s : "";
    }
}
