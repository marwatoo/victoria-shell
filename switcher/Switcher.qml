pragma Singleton
import QtQuick
import Quickshell
import "../core"
import "../dock"
import "../wm"

// The Alt+Tab switcher: state, window order and actions. The window that draws it is SwitcherWindowWayland (mangowc only).
//
//   qs ipc call switcher next | prev          Alt+Tab / Alt+Shift+Tab: open, or step to the next / previous stop
//   qs ipc call switcher nextwindow | prevwindow   Alt+`  : step through the windows of the focused app only
//   qs ipc call switcher commit | cancel      what releasing Alt / pressing Esc do (the overlay does both itself)
//
// Stops (entries) come from Toplevels.list, most recently used first:
//   Settings.switcherCycle "windows": one stop per window (Settings.switcherGroup: windows of one app sit together)
//   Settings.switcherCycle "apps"   : one stop per app, it raises that app's most recently used window
//   entry = { name, icon, title, count, w (the window to raise), windows, groupStart, active }
Singleton {
    id: root

    readonly property bool ready: true

    // ---------------------------------------------------------------- state
    property bool open: false
    property bool revealed: false            // drawn yet (Settings.switcherDelay)
    property string screenName: ""
    property var entries: []
    property int index: 0                    // the selected stop
    property int cursor: 0                   // index without wrapping: the 3D style turns by this, so wrapping does not swing back
    property bool onlyApp: false             // opened by Alt+` : the windows of one app

    readonly property var current: entries.length > 0 && index >= 0 && index < entries.length ? entries[index] : null

    // ---------------------------------------------------------------- most recently used order
    property var mru: []                     // window objects, newest first (compared with same())

    function same(a, b) {
        if (a === b) return true;
        return !!a && !!b && a.id !== undefined && a.id !== null && a.id === b.id;
    }
    function touch(w) {
        if (!w) return;
        if (mru.length > 0 && same(mru[0], w)) { mru[0] = w; return; }
        const m = [w];
        for (let i = 0; i < mru.length; i++) if (!same(mru[i], w)) m.push(mru[i]);
        mru = m.slice(0, 60);
    }
    // every window that gets the focus goes to the front (toplevel handles are objects whose `activated` notifies)
    Instantiator {
        model: Toplevels.list
        delegate: QtObject {
            id: watch
            required property var modelData
            readonly property bool act: !!modelData && modelData.activated === true
            onActChanged: if (act) root.touch(modelData)
            Component.onCompleted: if (act) root.touch(modelData)
        }
    }

    function liveWindows() {
        const l = Toplevels.list || [];
        const out = [];
        for (let i = 0; i < l.length; i++) {
            const w = l[i];
            if (!w) continue;
            if ((w.appId || "") === "" && (w.title || "") === "") continue;
            out.push(w);
        }
        return out;
    }
    // the windows, most recently used first (windows never focused since start keep their list order, after the others)
    function ordered() {
        const live = liveWindows();
        const out = [];
        for (let i = 0; i < mru.length; i++)
            for (let k = 0; k < live.length; k++)
                if (same(live[k], mru[i])) { if (out.indexOf(live[k]) < 0) out.push(live[k]); break; }
        for (let k = 0; k < live.length; k++) if (out.indexOf(live[k]) < 0) out.push(live[k]);
        return out;
    }

    // ---------------------------------------------------------------- the stops
    function appKey(w) {
        const e = Dock.entryForAppId(w.appId || "", w.instance || "");
        return e ? String(e.id).toLowerCase() : "w:" + String(w.appId || w.title || "").toLowerCase();
    }
    function appName(w) {
        const e = Dock.entryForAppId(w.appId || "", w.instance || "");
        return e ? e.name : String(w.appId || w.title || "");
    }
    function appIcon(w) {
        const e = Dock.entryForAppId(w.appId || "", w.instance || "");
        return e ? e.icon : String(w.appId || "");
    }

    function build(onlyApp) {
        let ws = ordered();
        if (onlyApp && ws.length > 0) {
            const k = appKey(ws[0]);
            ws = ws.filter(w => appKey(w) === k);
        }
        // group the windows by app, groups in order of their most recent window
        const keys = [], by = {};
        for (const w of ws) {
            const k = appKey(w);
            if (!by[k]) { by[k] = []; keys.push(k); }
            by[k].push(w);
        }
        const out = [];
        if (!onlyApp && Settings.switcherCycle === "apps") {
            for (const k of keys) {
                const g = by[k];
                out.push({ name: appName(g[0]), icon: appIcon(g[0]), title: g[0].title || "", count: g.length, w: g[0],
                           windows: g, groupStart: false, active: g.some(x => x.activated === true) });
            }
            return out;
        }
        const seq = (!onlyApp && Settings.switcherGroup) ? [].concat.apply([], keys.map(k => by[k])) : ws;
        let prev = "";
        for (const w of seq) {
            const k = appKey(w);
            out.push({ name: appName(w), icon: appIcon(w), title: w.title || "", count: by[k].length, w: w, windows: [w],
                       groupStart: Settings.switcherGroup && !onlyApp && k !== prev && out.length > 0, active: w.activated === true });
            prev = k;
        }
        return out;
    }

    // ---------------------------------------------------------------- actions
    function start(dir, onlyApp) {
        if (!Session.wayland || !Settings.switcherEnabled) return;
        if (!open) {
            const e = build(onlyApp);
            if (e.length === 0) return;
            let at = -1;
            for (let i = 0; i < e.length; i++) if (e[i].active) { at = i; break; }
            Ui.close();
            entries = e;
            onlyApp = !!onlyApp;
            root.onlyApp = onlyApp;
            screenName = Ui.focusedScreen();
            index = at;
            cursor = at;
            open = true;
            revealed = Settings.switcherDelay <= 0;
            if (!revealed) revealTimer.restart();
        }
        step(dir);
    }
    function step(dir) {
        const n = entries.length;
        if (!open || n === 0) return;
        if (index < 0) { index = dir > 0 ? 0 : n - 1; cursor = index; return; }
        cursor += dir;
        index = ((cursor % n) + n) % n;
    }
    // jump to a stop (mouse), by the shortest way round
    function select(i) {
        const n = entries.length;
        if (!open || i < 0 || i >= n || i === index) return;
        let d = i - index;
        if (d > n / 2) d -= n;
        if (d < -n / 2) d += n;
        cursor += d;
        index = i;
    }
    function commit() {
        if (!open) return;
        const e = current;
        close();
        if (e && e.w) { pending = e.w; activateTimer.restart(); }
    }
    function cancel() { close(); }
    function close() {
        open = false;
        revealed = false;
        revealTimer.stop();
    }

    // raise the window only after the overlay has gone: its keyboard focus would otherwise win it back
    property var pending: null
    Timer { id: activateTimer; interval: 80; onTriggered: root.raise() }
    function raise() { if (pending) Toplevels.activate(pending); pending = null; }
    Timer { id: revealTimer; interval: Math.max(1, Settings.switcherDelay); onTriggered: if (root.open) root.revealed = true }
}
