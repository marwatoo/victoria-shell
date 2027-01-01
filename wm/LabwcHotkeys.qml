pragma Singleton
import QtQuick
import Quickshell

// The hotkeys card under labwc: the keybinds of rc.xml (labwc's built-in <default/> keys are not listed).
Singleton {
    id: root

    readonly property bool loaded: LabwcConf.loaded
    readonly property bool missing: LabwcConf.data.error !== ""
    readonly property var mods: ({ W: "Super", A: "Alt", C: "Ctrl", S: "Shift" })

    function caps(key) {
        const p = key.split("-");
        return p.map((k, i) => i < p.length - 1 && mods[k] ? mods[k] : k.replace(/^XF86_?/, ""));
    }
    function label(b) {
        const m = b.arg.match(/ipc call (.*)$/);
        if (m) return m[1];
        return b.action === "Execute" ? b.arg : (b.action + " " + b.arg).trim();
    }
    readonly property var sections: {
        const rows = LabwcConf.data.binds.filter(b => b.action !== "None")
            .map(b => ({ caps: caps(b.key), label: label(b), section: "labwc" }));
        return rows.length ? [{ title: "labwc", rows: rows }] : [];
    }
    function reload() { LabwcConf.refresh(); }
    function capLabel(c) { return c; }
}
