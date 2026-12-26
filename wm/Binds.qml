pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Keyboard shortcuts that can be changed from the settings window (Shortcuts page).
//
//  * entries   : every  bind / bindl / bindr ...  line of config.conf (and the files it sources) plus the ones added in
//                the settings window (marwatu.conf), with the keys split out.
//  * conflicts : the entries that already use a key combination.  The page shows them BEFORE anything is written.
//  * change()  : rewrites that ONE line in the file it lives in (marwatu-editbind.py; the original file is copied once to
//                <file>.marwatu-bak, every other line stays byte for byte the same) and reloads mango.
//                Lines of marwatu.conf are changed through MangoConf instead.
//  * disable() : comments the line out ("# [MARWATU disabled] ...");  enable() brings it back.
Singleton {
    id: root

    // ------------------------------------------------------------------ the list
    readonly property var entries: build(MangoConf.multis, MangoConf.extras)
    readonly property var disabledEntries: MangoConf.disabled.filter(d => /^bind[a-z]*$/.test(d.key)).map(d => describe(d.key, d.value, d.src, false, 0))

    function describe(key, value, src, isExtra, n) {
        const p = MangoHotkeys.splitN(value, 4);
        const mods = MangoHotkeys.parseMods(p[0] || "");
        const k = p[1] || "";
        const func = p[2] || "";
        const args = p[3] || "";
        const isX = k.indexOf("XF86") === 0;
        return {
            id: src + "|" + key + "|" + value + "|" + n,
            kind: key, value: value, src: src, isExtra: isExtra,
            mods: mods, key: k, keyNorm: k.toLowerCase(),
            func: func, args: args,
            label: MangoHotkeys.funcLabel(func, args),
            section: MangoHotkeys.sectionOf(func, isX, false),
            caps: mods.concat([MangoHotkeys.keyName(k)])
        };
    }

    function build(multis, extras) {
        const out = [];
        const seen = {};
        const add = (key, value, src, isExtra) => {
            if (!/^bind[a-z]*$/.test(key)) return;
            const sig = src + "|" + key + "|" + value;
            seen[sig] = (seen[sig] || 0) + 1;
            const e = describe(key, value, src, isExtra, seen[sig]);
            if (e.func !== "") out.push(e);
        };
        for (const m of multis) add(m.key, m.value, m.src, false);
        for (const l of extras) {
            const kv = MangoConf.split(l);
            if (kv) add(kv.key, kv.value, MangoConf.overridePath, true);
        }
        return out;
    }

    readonly property var sectionOrder: ["Apps", "Windows", "Layouts", "Workspaces", "Session", "Media", "Other"]
    function grouped(query) {
        const q = String(query || "").trim().toLowerCase();
        const by = {};
        for (const e of entries) {
            if (q !== "" && e.label.toLowerCase().indexOf(q) < 0 && e.caps.join(" ").toLowerCase().indexOf(q) < 0
                && e.value.toLowerCase().indexOf(q) < 0) continue;
            (by[e.section] = by[e.section] || []).push(e);
        }
        return sectionOrder.filter(s => by[s] && by[s].length > 0).map(s => ({ title: s, rows: by[s] }));
    }

    // ------------------------------------------------------------------ names
    readonly property var modOrder: ["Super", "Ctrl", "Alt", "Shift"]
    function canonMods(mods) { return modOrder.filter(m => mods.indexOf(m) >= 0).join("+"); }
    function modsToConf(mods) {
        const m = modOrder.filter(x => mods.indexOf(x) >= 0);
        return m.length ? m.map(x => x.toUpperCase()).join("+") : "NONE";
    }
    function validKey(k) { return /^[A-Za-z0-9_:\-]+$/.test(String(k).trim()); }
    function capsOf(mods, key) { return modOrder.filter(m => mods.indexOf(m) >= 0).concat([MangoHotkeys.keyName(String(key).trim())]).map(c => MangoHotkeys.capLabel(c)).join("  +  "); }

    // the entries that already use this combination (`except` = the entry being edited)
    function conflictsFor(mods, key, except) {
        const k = String(key).trim().toLowerCase();
        if (k === "") return [];
        const mk = canonMods(mods);
        return entries.filter(e => (!except || e.id !== except.id) && e.keyNorm === k && canonMods(e.mods) === mk);
    }

    // the value of a bind line with new keys: "MODS,key" + everything after the key (",func,args") unchanged
    function rebuild(value, mods, key) {
        const c1 = value.indexOf(",");
        const c2 = c1 < 0 ? -1 : value.indexOf(",", c1 + 1);
        return modsToConf(mods) + "," + String(key).trim() + (c2 < 0 ? "" : value.slice(c2));
    }

    // ------------------------------------------------------------------ key capture (Qt key event -> mango names)
    readonly property var qtKeyNames: ({
        [Qt.Key_Return]: "Return", [Qt.Key_Enter]: "Return", [Qt.Key_Space]: "space", [Qt.Key_Tab]: "Tab", [Qt.Key_Backtab]: "Tab",
        [Qt.Key_Escape]: "Escape", [Qt.Key_Backspace]: "BackSpace", [Qt.Key_Delete]: "Delete", [Qt.Key_Insert]: "Insert",
        [Qt.Key_Home]: "Home", [Qt.Key_End]: "End", [Qt.Key_PageUp]: "Prior", [Qt.Key_PageDown]: "Next",
        [Qt.Key_Left]: "Left", [Qt.Key_Right]: "Right", [Qt.Key_Up]: "Up", [Qt.Key_Down]: "Down", [Qt.Key_Print]: "Print",
        [Qt.Key_Minus]: "minus", [Qt.Key_Equal]: "equal", [Qt.Key_Comma]: "comma", [Qt.Key_Period]: "period",
        [Qt.Key_Slash]: "slash", [Qt.Key_Backslash]: "backslash", [Qt.Key_Semicolon]: "semicolon",
        [Qt.Key_Apostrophe]: "apostrophe", [Qt.Key_BracketLeft]: "bracketleft", [Qt.Key_BracketRight]: "bracketright",
        [Qt.Key_QuoteLeft]: "grave",
        [Qt.Key_VolumeUp]: "XF86AudioRaiseVolume", [Qt.Key_VolumeDown]: "XF86AudioLowerVolume", [Qt.Key_VolumeMute]: "XF86AudioMute",
        [Qt.Key_MicMute]: "XF86AudioMicMute", [Qt.Key_MonBrightnessUp]: "XF86MonBrightnessUp", [Qt.Key_MonBrightnessDown]: "XF86MonBrightnessDown",
        [Qt.Key_MediaPlay]: "XF86AudioPlay", [Qt.Key_MediaTogglePlayPause]: "XF86AudioPlay", [Qt.Key_MediaNext]: "XF86AudioNext",
        [Qt.Key_MediaPrevious]: "XF86AudioPrev", [Qt.Key_MediaStop]: "XF86AudioStop"
    })
    readonly property var modifierKeys: [Qt.Key_Shift, Qt.Key_Control, Qt.Key_Alt, Qt.Key_AltGr, Qt.Key_Meta, Qt.Key_Super_L, Qt.Key_Super_R,
                                         Qt.Key_Hyper_L, Qt.Key_Hyper_R, Qt.Key_CapsLock, Qt.Key_NumLock, Qt.Key_ScrollLock]

    // -> { mods: ["Super", ...], key: "j" } or null while only a modifier is held
    function fromEvent(k, modifiers, text, scanCode) {
        if (modifierKeys.indexOf(k) >= 0) return null;
        const mods = [];
        if (modifiers & Qt.MetaModifier) mods.push("Super");
        if (modifiers & Qt.ControlModifier) mods.push("Ctrl");
        if (modifiers & Qt.AltModifier) mods.push("Alt");
        if (modifiers & Qt.ShiftModifier) mods.push("Shift");
        let name = "";
        if (qtKeyNames[k] !== undefined) name = qtKeyNames[k];
        else if (k >= Qt.Key_F1 && k <= Qt.Key_F35) name = "F" + (k - Qt.Key_F1 + 1);
        else if (k >= Qt.Key_A && k <= Qt.Key_Z) name = String.fromCharCode(97 + k - Qt.Key_A);
        else if (k >= Qt.Key_0 && k <= Qt.Key_9) name = String(k - Qt.Key_0);
        else if (scanCode > 0) name = "code:" + scanCode;
        else if (text && text.length === 1 && text.charCodeAt(0) > 32) name = text.toLowerCase();
        return name === "" ? null : { mods: mods, key: name };
    }

    // ------------------------------------------------------------------ writing
    property bool busy: false
    property bool failed: false
    property string message: ""
    property var queue: []
    property var current: null
    property string lastOut: ""
    property int lastCode: 0

    function clearMessage() { message = ""; failed = false; }

    // entry: one of `entries`; mods: ["Super", ...]; key: "j"; disableList: conflicting entries to switch off first
    function change(entry, mods, key, disableList) {
        if (busy) return;
        if (!validKey(key)) { fail("“" + key + "” is not a key name (letters, digits, F5, Return, space, code:38 ...)"); return; }
        const v = rebuild(entry.value, mods, key);
        if (v === entry.value) { message = "Nothing changed"; failed = false; return; }
        clearMessage();
        const jobs = [];
        for (const d of (disableList || [])) {
            if (d.isExtra) MangoConf.removeExtra(d.kind + "=" + d.value);
            else jobs.push({ mode: "disable", file: d.src, key: d.kind, value: d.value, newValue: "" });
        }
        if (entry.isExtra) MangoConf.replaceExtra(entry.kind + "=" + entry.value, entry.kind + "=" + v);
        else jobs.push({ mode: "replace", file: entry.src, key: entry.kind, value: entry.value, newValue: v });
        start(jobs, "Shortcut changed");
    }

    // a brand new shortcut (marwatu.conf), after switching off the conflicting ones
    function addNew(line, disableList) {
        if (busy) return;
        clearMessage();
        const jobs = [];
        for (const d of (disableList || [])) {
            if (d.isExtra) MangoConf.removeExtra(d.kind + "=" + d.value);
            else jobs.push({ mode: "disable", file: d.src, key: d.kind, value: d.value, newValue: "" });
        }
        MangoConf.addExtra(line);
        start(jobs, "Shortcut added");
    }

    function disable(entry) {
        if (busy) return;
        clearMessage();
        if (entry.isExtra) { MangoConf.removeExtra(entry.kind + "=" + entry.value); message = "Shortcut removed"; return; }
        start([{ mode: "disable", file: entry.src, key: entry.kind, value: entry.value, newValue: "" }], "Shortcut disabled");
    }

    function enable(d) {
        if (busy) return;
        clearMessage();
        start([{ mode: "enable", file: d.src, key: d.kind, value: d.value, newValue: "" }], "Shortcut restored");
    }

    function fail(text) { message = text; failed = true; }

    property string doneText: ""
    function start(jobs, text) {
        doneText = text;
        queue = jobs;
        if (jobs.length === 0) { finish(); return; }
        busy = true;
        next();
    }
    function next() {
        if (queue.length === 0) { finish(); return; }
        const j = queue[0];
        queue = queue.slice(1);
        current = j;
        lastOut = "";
        proc.command = ["python3", Quickshell.shellPath("scripts/marwatu-editbind.py"), j.mode, j.file, j.key, j.value, j.newValue];
        proc.running = true;
    }
    function finish() {
        busy = false;
        if (!failed) message = doneText + ". mango reloaded; the original file is saved as <name>.marwatu-bak.";
        MangoConf.reload();
        MangoConf.refresh();
        MangoHotkeys.reload();
    }
    function jobDone() {
        if (lastCode === 0) { next(); return; }
        queue = [];
        busy = false;
        fail((lastOut.trim() !== "" ? lastOut.trim() : "Could not edit " + (current ? current.file : "the config")) + (lastCode === 3 && lastOut === "" ? " (is python3 installed?)" : ""));
        MangoConf.refresh();
    }

    Process {
        id: proc
        stdout: StdioCollector { onStreamFinished: root.lastOut = text }
        onExited: code => { root.lastCode = code; after.restart(); }
    }
    Timer { id: after; interval: 80; onTriggered: root.jobDone() }
}
