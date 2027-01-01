pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// labwc's config (~/.config/labwc), read and edited through scripts/marwatu-labwc.py.
// Changes are written one at a time, then labwc is reconfigured.
Singleton {
    id: root

    property bool loaded: false
    property var data: ({ dir: "", error: "", values: {}, env: {}, binds: [], rules: [], workspaces: [], menus: [], clicks: {}, files: {}, backups: {}, saveError: {} })
    property var queue: []

    // unsaved text of the editor pages (kept while you visit other pages): { "rc.xml": { text, base } }
    property var drafts: ({})
    function setDraft(name, text) {                // text === null drops the draft
        const d = Object.assign({}, drafts);
        if (text === null || text === data.files[name]) delete d[name];
        else d[name] = { text: text, base: d[name] ? d[name].base : data.files[name] };
        drafts = d;
    }

    // what a shortcut, click or menu entry can do, in plain words
    readonly property var actions: [
        { v: "Execute", label: "Open an app or run a command" },
        { v: "Close", label: "Close the window" },
        { v: "ToggleMaximize", label: "Maximize / restore" },
        { v: "ToggleFullscreen", label: "Fullscreen on / off" },
        { v: "Iconify", label: "Minimize" },
        { v: "ToggleDecorations", label: "Title bar on / off" },
        { v: "ToggleAlwaysOnTop", label: "Always on top on / off" },
        { v: "GoToDesktop", label: "Go to a workspace" },
        { v: "SendToDesktop", label: "Move the window to a workspace" },
        { v: "ShowMenu", label: "Open a menu" },
        { v: "Reconfigure", label: "Reload labwc settings" },
        { v: "Exit", label: "Log out" }
    ]
    function needsArg(a) { return ["Execute", "GoToDesktop", "SendToDesktop", "ShowMenu"].indexOf(a) >= 0; }
    function describe(action, arg) {
        const a = actions.find(x => x.v === action);
        if (action === "Execute") return "Runs: " + arg;
        return (a ? a.label : action) + (arg ? ": " + arg : "");
    }

    function get(key, def)  { const v = data.values[key]; return v === undefined || v === "" ? def : v; }
    function num(key, def)  { const n = Number(get(key, def)); return isFinite(n) ? n : def; }
    function bool(key, def) { return /^(yes|true|on|1)$/i.test(String(get(key, def ? "yes" : "no"))); }
    function env(key)       { return data.env[key] || ""; }

    function run(args) { queue = queue.concat([args]); next(); }
    function next() {
        if (proc.running || queue.length === 0) return;
        proc.command = ["python3", Quickshell.shellPath("scripts/marwatu-labwc.py")].concat(queue[0]);
        queue = queue.slice(1);
        proc.running = true;
    }
    function set(key, v)     { run(["set", key, String(v)]); }
    function setBool(key, v) { set(key, v ? "yes" : "no"); }
    function refresh()       { run(["get"]); }

    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    for (const name in root.drafts)        // saved
                        if (d.files[name] === root.drafts[name].text.replace(/\n*$/, "\n")) root.setDraft(name, null);
                    root.data = d;
                    root.loaded = true;
                } catch (e) { }
            }
        }
        onExited: Qt.callLater(root.next)
    }
    Component.onCompleted: if (Session.isLabwc) refresh()
}
