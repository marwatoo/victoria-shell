import QtQuick
import Quickshell.Io

// Lists one folder with `find`. entries: [{name, path, isDir, isLink, broken, isExe, size, mtime, perm, owner}]
// Set `dir` and call refresh(). `finished(code)` is emitted when the listing is complete.
QtObject {
    id: root

    property string dir: ""
    property var entries: []
    property string error: ""
    property int code: 0
    signal finished(int code)

    property var buf: []
    property string runDir: ""
    property bool again: false

    function refresh() {
        if (dir === "") { entries = []; return; }
        if (proc.running) { again = true; return; }
        buf = [];
        error = "";
        runDir = dir;
        proc.command = ["find", runDir, "-mindepth", "1", "-maxdepth", "1", "-printf", "%y%Y\\t%s\\t%T@\\t%M\\t%u\\t%f\\036"];
        proc.running = true;
    }

    property Process proc: Process {
        stdout: SplitParser {
            splitMarker: "\x1e"
            onRead: data => {
                const f = data.split("\t");
                if (f.length < 6) return;
                const name = f.slice(5).join("\t");
                const kind = f[0].charAt(0), target = f[0].charAt(1);
                const link = kind === "l";
                root.buf.push({
                    name: name, path: root.runDir === "/" ? "/" + name : root.runDir + "/" + name,
                    isDir: target === "d", isLink: link,
                    broken: link && (target === "N" || target === "?" || target === "L"),
                    isExe: target !== "d" && /x/.test(f[3].slice(1)),
                    size: Number(f[1]) || 0, mtime: Number(f[2]) || 0, perm: f[3], owner: f[4]
                });
            }
        }
        stderr: StdioCollector {
            onStreamFinished: { const l = text.trim().split("\n")[0]; if (l !== "") root.error = l.replace(/^find: /, ""); }
        }
        onExited: code => {
            root.entries = root.buf;
            root.code = code;
            root.finished(code);
            if (root.again) { root.again = false; root.refresh(); }
        }
    }
}
