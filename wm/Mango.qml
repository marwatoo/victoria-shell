pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// MangoWM state, read from `mmsg watch all-monitors` (one JSON object per line):
//   {"monitors":[{ "name":"eDP-1", "active":true, "layout_symbol":"S",
//                  "tags":[{"index":1,"is_active":true,"is_urgent":false,"client_count":2},...],
//                  "active_client":{"id":..,"title":"..","appid":".."},
//                  "keyboardlayout":"French", ...}]}
Singleton {
    id: root

    property bool barVisible: true

    // { "eDP-1": { tags: [{state, clients}...], layout, title, appid }, ... }
    property var outputs: ({})
    property string kbName: ""
    property string activeOutput: ""      // the focused monitor

    readonly property var emptyOutput: ({ tags: [], layout: "", layoutName: "", title: "", appid: "" })

    function forOutput(name) {
        const o = outputs;
        if (o[name]) return o[name];
        const k = Object.keys(o);
        return k.length ? o[k[0]] : emptyOutput;
    }

    // "French" / "fr" -> FR,  "Arabic (Morocco)" / "ma" -> MA
    readonly property string kbCode: {
        const l = kbName.toLowerCase();
        if (l === "") return "--";
        if (Config.keyboardCodes[l]) return Config.keyboardCodes[l];
        if (/^fr|french|france/.test(l)) return "FR";
        if (/^ma($|[^a-z])|morocc|arab|berber|tifinagh|amazigh/.test(l)) return "MA";
        return l.substring(0, 2).toUpperCase();
    }

    // ---- which mmsg this mango has. Newer builds: `mmsg watch all-monitors` (JSON lines) and `mmsg dispatch <cmd>`.
    // Older builds (0.14 ...): `mmsg -w` (text lines "<monitor> <key> <value>") and `mmsg -d <cmd>`.
    // Found at run time: the JSON watcher is tried first; if it ends without ever printing a line, the text one is tried,
    // and the two are alternated until one answers. "" = not known yet.
    property string ipc: ""              // "json" | "legacy" | ""
    property bool _gotLine: false
    property bool _tryLegacy: false

    // ---- actions: `mmsg dispatch <func>,<args>` (same syntax as `bind=` lines); `mmsg -d <func>,<args>` on old mango
    function dispatchCmd(cmd) { return ipc === "legacy" ? ["mmsg", "-d", cmd] : ["mmsg", "dispatch", cmd]; }
    function dispatch(cmd)   { if (Session.isMango) Quickshell.execDetached(dispatchCmd(cmd)); }
    function view(n)         { dispatch("view," + n + ",0"); }
    // previous / next tag inside 1..Config.tagCount (wraps unless tag_carousel=0)
    function stepTag(dir) {
        const t = forOutput(activeOutput).tags;
        let cur = 0;
        const n = Config.tagCount;
        for (let i = 0; i < n; i++) if (t[i] && (t[i].state & 1)) { cur = i; break; }
        // wraps only while mango's tag_carousel option is on (Settings > Layouts > Tags wrap around)
        const next = MangoConf.bool("tag_carousel", true) ? (cur + dir + n) % n : Math.max(0, Math.min(n - 1, cur + dir));
        view(next + 1);
    }
    function moveToTag(n)    { dispatch("tag," + n + ",0"); }
    function cycleLayout()   { dispatch("switch_layout"); }
    function setLayout(name) {
        pendingLayout = name;
        pendingBefore = forOutput(activeOutput).layout;
        pendingTimer.restart();
        dispatch("setlayout," + name);
    }

    // layout name -> symbol shown in the bar. Learned: after `setlayout,<name>` the symbol that
    // appears is remembered (~/.local/state/victoria-shell/layouts.json), so the layout menu can mark
    // the current layout correctly whatever symbols your mango build uses.
    property var layoutSymbols: ({})
    property string pendingLayout: ""
    property string pendingBefore: ""
    function learnLayout() {
        if (pendingLayout === "") return;
        const cur = forOutput(activeOutput).layout;
        if (cur === "" || cur === pendingBefore) return;
        const l = Object.assign({}, layoutSymbols);
        l[pendingLayout] = cur;
        layoutSymbols = l;
        pendingLayout = "";
        layoutsFile.save(l);
    }
    Timer { id: pendingTimer; interval: 1500; onTriggered: root.pendingLayout = "" }
    StateFile {
        id: layoutsFile
        name: "layouts.json"
        onLoaded: { try { root.layoutSymbols = JSON.parse(text()); } catch (e) { } }
    }
    function switchKeyboard(){ dispatch("switch_keyboard_layout"); }

    // Go to the layout whose code is `code`, given the order of Config.keyboardLayouts (mango can only step to the next one)
    property int kbSteps: 0
    function setKeyboard(code) {
        const codes = Config.keyboardLayouts.map(l => l.code);
        const cur = codes.indexOf(kbCode), want = codes.indexOf(code);
        if (cur < 0 || want < 0 || cur === want) return;
        kbSteps = (want - cur + codes.length) % codes.length;
        kbStepper.restart();
    }
    Timer {
        id: kbStepper
        interval: 120
        repeat: true
        onTriggered: {
            if (root.kbSteps <= 0) { stop(); return; }
            root.switchKeyboard();
            root.kbSteps--;
        }
    }


    // ---- parsing (old mmsg -w): "eDP-1 tag 3 1 2 0", "eDP-1 title Foo", "eDP-1 appid foot", "eDP-1 layout T",
    // "eDP-1 selmon 1", "eDP-1 kb_layout us" ... The first word is the monitor, the second the key.
    property var legacyOut: ({})
    function handleLegacy(line) {
        const t = line.trim();
        if (t === "") return;
        const w = t.split(/\s+/);
        if (w.length < 3) return;
        const mon = w[0], key = w[1].toLowerCase();
        const rest = t.slice(t.indexOf(w[1], mon.length) + w[1].length).trim();
        const cur = legacyOut[mon] || { tags: [], layout: "", layoutName: "", title: "", appid: "" };
        const o = Object.assign({}, cur, { tags: cur.tags.slice() });
        let changed = true;
        if (key === "tag" && w.length >= 5) {
            const idx = parseInt(w[2]), st = parseInt(w[3]), n = parseInt(w[4]);
            if (!(idx >= 1)) return;
            o.tags[idx - 1] = { state: (st & 3), clients: isFinite(n) ? n : 0 };
        } else if (key === "title")  o.title = rest;
        else if (key === "appid")    o.appid = rest;
        else if (key === "layout")   o.layout = w[2];
        else if (key === "selmon")   { if (w[2] === "1") activeOutput = mon; changed = false; }
        else if (key === "kb_layout" || key === "keyboard" || key === "kblayout" || key === "keyboard_layout") { kbName = rest; changed = false; }
        else changed = false;
        if (changed) {
            const all = Object.assign({}, legacyOut);
            all[mon] = o;
            legacyOut = all;
            outputs = all;
            learnLayout();
        } else if (activeOutput === "" && legacyOut[mon]) activeOutput = mon;
    }

    function handle(line) {
        if (line.trim() === "") return;
        if (!_gotLine) { _gotLine = true; ipc = _tryLegacy ? "legacy" : "json"; }
        if (ipc === "legacy") { handleLegacy(line); return; }
        let obj;
        try { obj = JSON.parse(line); } catch (e) { return; }
        if (!obj || !obj.monitors) return;

        const all = {};
        for (const m of obj.monitors) {
            const tags = [];
            for (const t of (m.tags || []))
                tags[t.index - 1] = {
                    state: (t.is_active ? 1 : 0) | (t.is_urgent ? 2 : 0),
                    clients: t.client_count || 0
                };
            const ac = m.active_client || {};
            all[m.name] = {
                tags: tags,
                layout: m.layout_symbol || "",
                layoutName: m.layout_name || "",
                title: ac.title || "",
                appid: ac.appid || ac.app_id || ""
            };
            if (m.keyboardlayout) kbName = m.keyboardlayout;
            if (m.active) activeOutput = m.name;
        }
        outputs = all;
        learnLayout();
    }

    Process {
        id: watcher
        running: Session.isMango
        command: root._tryLegacy ? ["mmsg", "-w"] : ["mmsg", "watch", "all-monitors"]
        stdout: SplitParser { onRead: line => root.handle(line) }
        onExited: {
            // ended without a single line: this mmsg does not speak that syntax, try the other one next time
            if (!root._gotLine) root._tryLegacy = !root._tryLegacy;
            root._gotLine = false;
            restartTimer.start();
        }
    }
    Timer {
        id: restartTimer
        interval: 2000
        onTriggered: watcher.running = Session.isMango
    }
}
