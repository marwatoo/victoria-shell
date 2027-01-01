pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Reads and edits  ~/.config/mango/autostart.sh  (the script your config.mango starts with exec-once, or exec_once on mango 0.18+).
//
//  * Every line of the file is kept as it is. Only lines that look like a program start are shown as entries:
//      cmd args &          -> on
//      #[off] cmd args &   -> off (written by the toggle in Settings > Applications)
//      # cmd args &        -> off (an old commented-out start line, recognised because it ends with "&")
//    Shebang, blank lines, normal comments and shell blocks (if / for / functions ...) are never touched.
//  * Switching an entry on or off, adding or removing one rewrites the file. Changes apply at the next login
//    (or use "Run now" on a row).
Singleton {
    id: root

    // "autostart", or (labwc only) "shutdown": the script labwc runs while quitting
    property string script: "autostart"
    readonly property bool quitting: Session.isLabwc && script === "shutdown"
    onPathChanged: { loaded = false; missing = false; lines = []; }

    readonly property string path: Session.isLabwc ? (LabwcConf.data.dir || Quickshell.env("HOME") + "/.config/labwc") + "/" + script
                                                      : Quickshell.env("HOME") + "/.config/mango/autostart.sh"
    readonly property string offMark: "#[off]"

    property bool loaded: false
    property bool missing: false
    property var lines: []               // raw lines of the file

    // [{ idx, cmd, on }] in file order
    readonly property var entries: {
        const out = [];
        for (let i = 0; i < lines.length; i++) {
            const e = parse(lines[i]);
            if (e) out.push({ idx: i, cmd: e.cmd, on: e.on });
        }
        return out;
    }

    readonly property var blockRe: /^(if|then|else|elif|fi|for|while|until|do|done|case|esac|function|select|\{|\}|\)|export|set|trap|local|return|exit|source|\.)(\s|$|\()/
    readonly property var assignRe: /^[A-Za-z_][A-Za-z0-9_]*=/

    function parse(line) {
        const t = line.trim();
        if (t === "" || t.startsWith("#!")) return null;
        if (t.startsWith("#")) {
            if (t.startsWith(offMark)) {
                const c = t.slice(offMark.length).trim();
                return c === "" ? null : { cmd: c, on: false };
            }
            const c = t.replace(/^#+\s*/, "");
            // an old commented-out start line: a single command ending in "&"
            if (/&\s*$/.test(c) && !blockRe.test(c) && !assignRe.test(c)) return { cmd: c, on: false };
            return null;
        }
        if (line.charAt(0) === " " || line.charAt(0) === "\t") return null;   // inside a block
        if (blockRe.test(t) || assignRe.test(t) || /\\$/.test(t)) return null;
        return { cmd: t, on: true };
    }

    // text shown for an entry: the command without the trailing "&"
    function label(cmd) { return cmd.replace(/\s*&\s*$/, "").trim(); }

    // a short name: the program (skips `sleep N;` and env/setsid prefixes)
    function nameOf(cmd) {
        let c = label(cmd).replace(/^sleep\s+[0-9.]+\s*(;|&&)\s*/, "").replace(/^(env|setsid|nohup|exec)\s+/, "");
        c = c.replace(/^(\w+=\S+\s+)+/, "");
        const w = c.split(/\s+/)[0] || cmd;
        const slash = w.lastIndexOf("/");
        return slash >= 0 ? w.slice(slash + 1) : w;
    }

    // ------------------------------------------------------------------ editing
    function save(newLines) {
        lines = newLines;
        let t = newLines.join("\n");
        if (!t.endsWith("\n")) t += "\n";
        file.setText(t);
    }
    function setOn(idx, on) {
        const e = parse(lines[idx]);
        if (!e || e.on === on) return;
        const l = lines.slice();
        l[idx] = on ? e.cmd : offMark + " " + e.cmd;
        save(l);
    }
    function remove(idx) {
        const l = lines.slice();
        l.splice(idx, 1);
        save(l);
    }
    function add(cmd) {
        let c = cmd.trim();
        if (!loaded || c === "") return false;
        // quit commands run in the foreground, so they finish before the session ends
        if (!quitting && !/&\s*$/.test(c)) c += " &";
        if (entries.some(e => label(e.cmd) === label(c))) return false;
        const l = lines.slice();
        while (l.length > 0 && l[l.length - 1].trim() === "") l.pop();
        if (l.length === 0) l.push(Session.isLabwc ? "#!/bin/sh" : "#!/bin/bash");
        l.push(c);
        save(l);
        return true;
    }
    function runNow(cmd) { Quickshell.execDetached(["bash", "-c", cmd]); }
    function reload() { file.reload(); }

    FileView {
        id: file
        path: root.path
        printErrors: false
        atomicWrites: true
        onLoaded: {
            const t = text();
            root.lines = t === "" ? [] : t.replace(/\n$/, "").split("\n");
            root.missing = false;
            root.loaded = true;
        }
        onLoadFailed: {
            root.lines = ["#!/bin/bash"];
            root.missing = true;
            root.loaded = true;
        }
        onSaved: {
            root.missing = false;
            Quickshell.execDetached(["chmod", "+x", root.path]);
        }
    }
}
