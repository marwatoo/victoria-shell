pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../wm"

// Settings backup: copies settings.json (shell settings) and, under mango, marwatu.conf (MangoWC options) to a folder, and back.
//   export  ->  ~/marwatu-backup/<date-time>/  (and ~/marwatu-backup/latest points to it)
//   import  <-  any folder that holds settings.json and / or marwatu.conf (default: ~/marwatu-backup/latest)
// Importing replaces the values that the backup holds; everything else stays as it is.
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string baseDir: home + "/marwatu-backup"
    property string importDir: baseDir + "/latest"
    property string message: ""
    property bool ok: true
    property bool busy: false

    function expand(p) { p = String(p).trim(); return p.startsWith("~") ? home + p.slice(1) : p; }

    // ------------------------------------------------------------------ export
    function exportNow() {
        if (exporter.running) return;
        busy = true; message = "";
        exporter.command = ["sh", "-c", [
            'set -e',
            'd="$1/$(date +%Y%m%d-%H%M%S)"',
            'mkdir -p "$d"',
            '[ -f "$2" ] && cp "$2" "$d/settings.json"',
            '[ -f "$3" ] && cp "$3" "$d/marwatu.conf"',
            'ln -sfn "$d" "$1/latest"',
            'echo "$d"'
        ].join("\n"), "sh", baseDir, Store.dir + "/settings.json", Session.isMango ? MangoConf.overridePath : ""];
        exporter.running = true;
    }
    Process {
        id: exporter
        stdout: StdioCollector {
            onStreamFinished: { root.ok = text.trim() !== ""; if (root.ok) { root.importDir = root.baseDir + "/latest"; root.message = "Saved to " + text.trim(); } }
        }
        onExited: code => { root.busy = false; if (code !== 0) { root.ok = false; root.message = "Could not write the backup (is " + root.baseDir + " writable?)"; } }
    }

    // ------------------------------------------------------------------ import
    function importNow(dir) {
        const d = expand(dir !== undefined ? dir : importDir);
        if (d === "") return;
        busy = true; message = "";
        importer.dir = d;
        if (reader.path === d + "/settings.json") reader.reload(); else reader.path = d + "/settings.json";
    }
    FileView {
        id: reader
        printErrors: false
        onLoaded: {
            let n = 0;
            try { n = Settings.importObject(JSON.parse(text())); }
            catch (e) { root.busy = false; root.ok = false; root.message = "settings.json in that folder is not valid"; return; }
            root.nSettings = n;
            importer.command = ["sh", "-c", '[ -n "$2" ] && [ -f "$1/marwatu.conf" ] && cp "$1/marwatu.conf" "$2" && echo conf', "sh", importer.dir, Session.isMango ? MangoConf.overridePath : ""];
            importer.running = true;
        }
        onLoadFailed: {
            // no settings.json there: a folder with only marwatu.conf is still a backup
            root.nSettings = 0;
            importer.command = ["sh", "-c", '[ -n "$2" ] && [ -f "$1/marwatu.conf" ] && cp "$1/marwatu.conf" "$2" && echo conf', "sh", importer.dir, Session.isMango ? MangoConf.overridePath : ""];
            importer.running = true;
        }
    }
    property int nSettings: 0
    Process {
        id: importer
        property string dir: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const conf = text.trim() === "conf";
                root.busy = false;
                if (!conf && root.nSettings === 0) { root.ok = false; root.message = "No backup found in " + importer.dir; return; }
                root.ok = true;
                root.message = "Imported " + root.nSettings + " shell settings" + (conf ? " and the MangoWC options" : "");
                if (conf) { MangoConf.refresh(); MangoConf.reload(); }
            }
        }
    }
}
