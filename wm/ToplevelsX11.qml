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
// activate(w): dwm has no "focus this window id" command, so it is done with the commands dwm-msg does have:
//   focusmon (other monitor), view <tag> (the window's tag is not shown), focusstack +-1 (as many steps as it takes).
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
    property string wanted: ""             // window id being brought forward
    property int wantedMon: -1
    readonly property string tagScript: 'for id in "$@"; do printf "%s\\t" "$id"; $DWM_MSG get_dwm_client "$id" 2>/dev/null | tr -d "\\n"; echo; done'

    function activate(w) {
        if (!w) return;
        const mon = Dwm.monitors[w.mon];
        if (!mon || !mon.clients || !mon.clients.all) return;
        wanted = String(w.id);
        wantedMon = w.mon;
        // the tags of every window of that monitor decide how many steps focusstack needs
        tagProc.command = ["sh", "-c", tagScript, "sh"].concat(mon.clients.all.map(String));
        tagProc.running = true;
    }
    Process {
        id: tagProc
        environment: ({ DWM_MSG: Dwm.baseStr })
        stdout: StdioCollector { onStreamFinished: root.gotTags(text) }
    }
    function gotTags(text) {
        const tags = {};
        for (const ln of text.split("\n")) {
            if (ln.trim() === "") continue;
            const p = ln.split("\t");
            let j = null;
            try { j = JSON.parse(p.slice(1).join("\t")); } catch (e) { }
            tags[p[0]] = tagMask(j);
        }
        const cmds = plan(wanted, wantedMon, tags);
        if (cmds.length === 0) return;
        Quickshell.execDetached(["sh", "-c", cmds.map(c => Dwm.baseStr + " run_command " + c).join("\n")]);
        Dwm.settle();
    }

    // dwm-msg arguments (after run_command), in order, that put the focus on window `target` of monitor index `mi`
    function plan(target, mi, tags) {
        const cmds = [];
        const mons = Dwm.monitors;
        const mon = mons[mi];
        if (!mon) return cmds;
        const si = mons.findIndex(m => m.is_selected);
        if (si >= 0 && si !== mi) {                                   // focusmon walks the monitors in order
            const steps = ((mi - si) % mons.length + mons.length) % mons.length;
            for (let i = 0; i < steps; i++) cmds.push("focusmon 1");
        }
        const T = tags[target] || 0;
        let shown = mon.tag_state && mon.tag_state.selected ? mon.tag_state.selected : 0;
        let focused = mon.clients && mon.clients.selected !== undefined ? String(mon.clients.selected) : "";
        const all = (mon.clients.all || []).map(String);
        if (T > 0 && (T & shown) === 0) {
            const low = T & -T;                                       // the lowest tag the window is on
            cmds.push("view " + low);
            shown = low;
            // dwm now focuses the first window of its focus stack that can be seen
            const stack = (mon.clients.stack || []).map(String);
            focused = "";
            for (const id of stack) if ((tags[id] & shown) !== 0) { focused = id; break; }
        }
        const visible = all.filter(id => (tags[id] & shown) !== 0);
        const to = visible.indexOf(String(target));
        if (to < 0) return cmds;
        let from = visible.indexOf(focused);
        if (from < 0) from = 0;
        if (from === to) return cmds;
        const n = visible.length;
        const fwd = (to - from + n) % n;
        const back = n - fwd;
        for (let i = 0; i < Math.min(fwd, back); i++) cmds.push(fwd <= back ? "focusstack 1" : "focusstack -1");
        return cmds;
    }

    // ---------------------------------------------------------------- closing
    function closeAll(ws) {
        if (!ws || ws.length === 0) return;
        Quickshell.execDetached(["python3", Quickshell.shellPath("scripts/marwatu-xwin.py"), "close"].concat(ws.map(w => String(w.id))));
        Dwm.settle();
    }
    function close(w) { if (w) closeAll([w]); }
}
