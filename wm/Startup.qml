pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// dwm's start.sh (Config.dwmStartScript): what starts with the session, and which of those programs MARWATU now replaces.
// Lines are switched off by commenting them out ("# [MARWATU off] ..."), never deleted (marwatu-startup.py).
Singleton {
    id: root

    readonly property string file: Config.dwmStartScript.replace(/^~/, Quickshell.env("HOME"))
    property bool loaded: false
    property bool exists: true
    property var entries: []
    property string error: ""

    // program -> what takes its place.  level: "yes" = fully replaced, "partly" = the main job only, "no" = keep it
    readonly property var replacements: ({
        "nitrogen":          { level: "yes",    by: "Wallpaper picker (restores the wallpaper at login)" },
        "slstatus":          { level: "yes",    by: "the MARWATU bar (clock, battery, volume ...)" },
        "xfce4-notifyd":     { level: "yes",    by: "MARWATU notifications. Only one program can own them: switch this one off" },
        "nm-applet":         { level: "yes",    by: "Network popup and Settings > Network" },
        "pnmixer":           { level: "yes",    by: "Audio popup and volume keys" },
        "gxkb":              { level: "yes",    by: "Keyboard layout module" },
        "blueman-applet":    { level: "partly", by: "Bluetooth popup (pairing prompts may still want the applet)" },
        "xfce4-power-manager": { level: "partly", by: "Battery warnings and power profile (lid / suspend handling stays with it)" },
        "xfce4-screensaver": { level: "no",     by: "keep: the lock screen of an X11 session" },
        "parcellite":        { level: "no",     by: "keep: it also keeps the clipboard alive after the app that copied it closes (X11)" },
        "picom":             { level: "no",     by: "keep: configured in the picom pages" },
        "lxpolkit":          { level: "no",     by: "keep: the polkit agent" },
        "libinput-gestures-setup": { level: "no", by: "keep" },
        "setxkbmap":         { level: "no",     by: "keep: sets the layouts" },
        "xset":              { level: "no",     by: "keep" }
    })
    function progOf(cmd) {
        const w = cmd.replace(/^#\s*\[MARWATU off\]\s*/, "").trim().split(/\s+/);
        for (const x of w) { if (x === "exec" || x === "setsid" || /=/.test(x)) continue; return x.split("/").pop(); }
        return "";
    }
    function infoOf(cmd) { return replacements[progOf(cmd)] || null; }
    readonly property bool hasShell: entries.some(e => e.enabled && /\bqs\b|quickshell/.test(e.cmd))
    readonly property var replaced: entries.filter(e => e.enabled && infoOf(e.cmd) && infoOf(e.cmd).level === "yes")

    function refresh() { if (!reader.running) reader.running = true; }
    function run(args) { editor.command = ["python3", Quickshell.shellPath("scripts/marwatu-startup.py"), file].concat(args); editor.running = true; }
    function setOff(list) { run(["off", list.map(e => e.n).join(",")]); }
    function setOn(list)  { run(["on", list.map(e => e.n).join(",")]); }
    function addShell()   { run(["add", "qs -c victoria-shell &"]); }

    Process {
        id: reader
        command: ["python3", Quickshell.shellPath("scripts/marwatu-startup.py"), root.file, "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                let o = null;
                try { o = JSON.parse(text); } catch (e) { }
                root.loaded = true;
                if (!o || !o.ok) { root.error = o ? (o.error || "") : "python3 is missing"; return; }
                root.error = "";
                root.exists = o.exists;
                root.entries = o.entries;
            }
        }
    }
    Process { id: editor; onExited: root.refresh() }
    Component.onCompleted: if (Wm.isDwm) refresh()
}
