pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// The windows of the session, for the dock (Dock.qml). On Wayland Quickshell hands over a foreign-toplevel list; X11 has no such
// thing in Quickshell, so the list is built from what dwm already reports:
//   * which windows exist and on which monitor: the client lists of `dwm-msg get_monitors` (Dwm.monitors, updated by dwm's events)
//   * class, instance, title and tag mask of a window: Dwm.clientScript (xprop + `dwm-msg get_dwm_client`), run once for every
//     new window; the title of the focused window is kept fresh from Dwm.clientInfo
//
//   list = [{ id, appId, instance, title, activated, mon, tags }]     appId = WM_CLASS class ("Firefox", "Alacritty")
//
// activate(w): marwatu-dwmfocus.py (dwm has no "focus this window id" command).
// close(w) / closeAll(ws): marwatu-xwin.py sends WM_DELETE_WINDOW (what dwm's killclient does), kills the client if it ignores it.
Singleton {
    id: root

    property var list: []                  // see above, rebuilt when something in it changed
    property var info: ({})                // window id -> { appId, instance, title, tags, mon }
    property string listSig: ""

    // ---------------------------------------------------------------- what dwm says
    // [{ id, mon }] for every window of every monitor (a function, not a binding: it must be read after Dwm.monitors changed)
    function idList() {
        const out = [];
        const mons = Dwm.monitors;
        for (let i = 0; i < mons.length; i++) {
            const c = mons[i].clients;
            const all = c && c.all ? c.all : [];
            for (let k = 0; k < all.length; k++) out.push({ id: String(all[k]), mon: i });
        }
        return out;
    }

    Connections {
        target: Dwm
        function onMonitorsChanged() { root.sync(); }
        function onClientInfoChanged() { root.rebuild(); }
    }
    Component.onCompleted: if (Session.isDwm) sync()

    // new windows get looked up, gone ones forgotten, then the list is rebuilt
    function sync() {
        const have = {};
        for (const e of idList()) have[e.id] = true;
        let pruned = false;
        const keep = {};
        for (const k in info) { if (have[k]) keep[k] = info[k]; else pruned = true; }
        if (pruned) info = keep;
        fetch(false);
        rebuild();
    }

    function rebuild() {
        const mons = Dwm.monitors;
        let focused = "";
        for (const m of mons) if (m.is_selected && m.clients && m.clients.selected) focused = String(m.clients.selected);
        const out = [];
        for (const e of idList()) {
            const i = info[e.id];
            if (!i) continue;
            const live = Dwm.clientInfo[e.id];
            out.push({
                id: e.id, appId: i.appId, instance: i.instance,
                title: live && live.title ? live.title : i.title,
                activated: e.id === focused, mon: e.mon, tags: i.tags
            });
        }
        const sig = out.map(w => w.id + "|" + w.appId + "|" + w.title + "|" + (w.activated ? 1 : 0) + "|" + w.mon).join("\n");
        if (sig === listSig) return;
        listSig = sig;
        list = out;
    }

    // ---------------------------------------------------------------- class / title of the windows
    property bool fetchAgain: false
    property bool fetchAll: false
    Process {
        id: fetchProc
        environment: ({ DWM_MSG: Dwm.baseStr })
        stdout: StdioCollector { onStreamFinished: root.gotInfo(text) }
        onExited: if (root.fetchAgain) { const all = root.fetchAll; root.fetchAgain = false; root.fetchAll = false; root.fetch(all); }
    }
    // all = look every window up again (titles change; the dock menu asks for this when it opens)
    function fetch(all) {
        const want = [];
        for (const e of idList()) if (all || !info[e.id]) want.push(e.id);
        if (want.length === 0) return;
        if (fetchProc.running) { fetchAgain = true; fetchAll = fetchAll || all; return; }
        fetchProc.command = ["sh", "-c", Dwm.clientScript, "sh"].concat(want);
        fetchProc.running = true;
    }
    function refresh() { fetch(true); }

    // the tag mask of a get_dwm_client reply (the dwm-ipc patch prints it as tags.current)
    function tagMask(j) {
        if (!j || j.tags === undefined || j.tags === null) return 0;
        if (typeof j.tags === "number") return j.tags;
        return typeof j.tags.current === "number" ? j.tags.current : 0;
    }

    function gotInfo(text) {
        const next = Object.assign({}, info);
        for (const ln of text.split("\n")) {
            if (ln.trim() === "") continue;
            const p = ln.split("\t");
            let j = null;
            try { j = JSON.parse(p.slice(4).join("\t")); } catch (e) { }
            const wt = (p[3] || "").replace(/\\(["\\])/g, "$1");           // xprop escapes " and \
            next[p[0]] = {
                appId: p[1] || "", instance: p[2] || "",
                title: wt !== "" ? wt : ((j && j.name) ? String(j.name) : ""),
                tags: tagMask(j)
            };
        }
        info = next;
        rebuild();
    }

    // ---------------------------------------------------------------- focusing a window
    function activate(w) {
        if (!w) return;
        Quickshell.execDetached(["python3", Quickshell.shellPath("scripts/marwatu-dwmfocus.py"), String(w.id)].concat(Dwm.base));
        Dwm.settle();
    }

    // ---------------------------------------------------------------- closing
    function closeAll(ws) {
        if (!ws || ws.length === 0) return;
        Quickshell.execDetached(["python3", Quickshell.shellPath("scripts/marwatu-xwin.py"), "close"].concat(ws.map(w => String(w.id))));
        Dwm.settle();
    }
    function close(w) { if (w) closeAll([w]); }
}
