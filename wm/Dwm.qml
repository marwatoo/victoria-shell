pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// dwm, through its IPC socket (the dwm-ipc patch: `dwm-msg`).
//
//   dwm-msg get_tags | get_layouts | get_monitors | get_dwm_client <window id>
//   dwm-msg run_command <name> <arg>          (the list is `ipccommands[]` in your config.h)
//   dwm-msg subscribe <event> ...             (one JSON line per event: the bar updates at once, no polling)
//
// The state the bar and the settings pages read (through Wm.outputs):   outputs[<screen name>] = { tags: [{ state, clients }], layout, layoutName, title, appid, ... }
//   tag state: bit 0 = this tag is shown, bit 1 = urgent.   clients: 1 when the tag has windows (dwm does not count them).
Singleton {
    id: root

    // ------------------------------------------------------------------ socket
    // dwm-msg talks to /tmp/dwm.sock unless told otherwise (`ipcsockpath` in config.h; Config.dwmSocket must match)
    readonly property var base: (Config.dwmSocket === "" || Config.dwmSocket === "/tmp/dwm.sock") ? ["dwm-msg"] : ["dwm-msg", "-s", Config.dwmSocket]
    readonly property string baseStr: base.join(" ")

    // ------------------------------------------------------------------ raw state
    property var tags: []              // [{ mask, name }]            dwm-msg get_tags
    property var layouts: []           // [{ symbol, address }]       dwm-msg get_layouts
    property var monitors: []          // as printed by dwm-msg get_monitors
    property var clientInfo: ({})      // window id (string) -> { title, appid, instance, floating, fullscreen, urgent }
    property bool online: false        // dwm-msg answered the last time

    readonly property int tagCount: tags.length > 0 ? tags.length : 10
    readonly property var selMon: monitors.find(m => m.is_selected) || monitors[0] || null

    // layouts with a name for the layout menu: the order is the one of `layouts[]` in config.h (DwmKeys reads the arrange functions)
    readonly property var layoutList: layouts.map((l, i) => {
        const fn = DwmKeys.layoutFns[i] !== undefined && DwmKeys.layoutFns.length === layouts.length ? DwmKeys.layoutFns[i] : "";
        const nm = DwmKeys.layoutNameFor(fn, i);
        return { symbol: String(l.symbol), address: l.address, name: nm.id, label: nm.label, fn: fn };
    })
    function layoutNameOf(address) {
        const l = layoutList.find(x => x.address === address);
        return l ? l.name : "";
    }

    // ------------------------------------------------------------------ what the bar reads
    readonly property var outputs: build(monitors, clientInfo)
    readonly property string activeOutput: {
        for (const m of monitors) if (m.is_selected) return screenName(m);
        return "";
    }

    function screenName(m) {
        const g = m.monitor_geometry || {};
        const scr = Quickshell.screens;
        for (let i = 0; i < scr.length; i++)
            if (scr[i].x === g.x && scr[i].y === g.y) return scr[i].name;
        return (m.num >= 0 && m.num < scr.length) ? scr[m.num].name : "dwm-" + m.num;
    }
    function strip(sym) { return String(sym || "").replace(/^\[/, "").replace(/\]$/, ""); }

    function build(mons, info) {
        const out = {};
        for (const m of mons) {
            const ts = m.tag_state || {};
            const sel = ts.selected || 0, occ = ts.occupied || 0, urg = ts.urgent || 0;
            const tl = [];
            for (let i = 0; i < tagCount; i++)
                tl[i] = { state: (((sel >> i) & 1) ? 1 : 0) | (((urg >> i) & 1) ? 2 : 0), clients: ((occ >> i) & 1) ? 1 : 0 };
            const ci = (m.clients && m.clients.selected) ? info[String(m.clients.selected)] : null;
            const lay = m.layout || {};
            const addr = lay.address ? lay.address.current : 0;
            out[screenName(m)] = {
                tags: tl,
                layout: strip(lay.symbol ? lay.symbol.current : ""),
                layoutName: layoutNameOf(addr),
                layoutAddress: addr,
                title: ci ? ci.title : "",
                appid: ci ? ci.appid : "",
                floating: ci ? ci.floating : false,
                num: m.num,
                mfact: m.master_factor,
                nmaster: m.num_master,
                selected: !!m.is_selected,
                clients: (m.clients && m.clients.all) ? m.clients.all.length : 0,
                barShown: !!(m.bar && m.bar.is_shown)
            };
        }
        return out;
    }

    // ------------------------------------------------------------------ actions  (dwm-msg run_command ...)
    function maskOf(n) { return Math.pow(2, n - 1); }           // tag 1 = mask 1, tag 2 = mask 2, tag 3 = mask 4 ...

    function ipc(cmd, arg) {
        Quickshell.execDetached(base.concat(["run_command", cmd]).concat(arg === undefined ? [] : [String(arg)]));
        settle();
    }
    // Commands without an argument (zoom, togglefloating, quit): builds differ on whether they want a dummy value, so try
    // without and repeat with "0" when dwm-msg complains.
    readonly property string noneScript: [
        'out=$("$@" 2>&1)',
        'case "$out" in *rror*|*xpect*|*rgument*|*sage*|*nvalid*) "$@" 0 >/dev/null 2>&1;; esac'
    ].join("\n")
    function ipcNone(cmd) {
        Quickshell.execDetached(["sh", "-c", noneScript, "sh"].concat(base).concat(["run_command", cmd]));
        settle();
    }

    function view(mask)       { ipc("view", mask); }
    function viewTag(n)       { view(maskOf(n)); }
    function tag(mask)        { ipc("tag", mask); }
    function toggleView(mask) { ipc("toggleview", mask); }
    function toggleTag(mask)  { ipc("toggletag", mask); }
    function shiftView(d)     { ipc("shiftview", d); }
    function shiftTag(d)      { ipc("shifttag", d); }
    function focusStack(d)    { ipc("focusstack", d); }
    function focusMon(d)      { ipc("focusmon", d); }
    function tagMon(d)        { ipc("tagmon", d); }
    function incNmaster(d)    { ipc("incnmaster", d); }
    function setMfact(f)      { ipc("setmfact", f); }
    function killFocused()    { ipc("killclient", 0); }
    function zoom()           { ipcNone("zoom"); }
    function toggleFloating() { ipcNone("togglefloating"); }
    function quit()           { ipcNone("quit"); }

    function setLayout(address) { ipc("setlayoutsafe", address); }
    function currentLayoutIndex() {
        const a = selMon && selMon.layout && selMon.layout.address ? selMon.layout.address.current : 0;
        return layoutList.findIndex(l => l.address === a);
    }
    function cycleLayout(step) {
        const n = layoutList.length;
        if (n === 0) return;
        const i = currentLayoutIndex();
        setLayout(layoutList[((i < 0 ? 0 : i) + (step || 1) + n) % n].address);
    }

    // ------------------------------------------------------------------ reading
    function gotTags(text) {
        try {
            const a = JSON.parse(text);
            if (Array.isArray(a)) tags = a.map(t => ({ mask: t.bit_mask, name: String(t.name) })).sort((x, y) => x.mask - y.mask);
        } catch (e) { }
    }
    function gotLayouts(text) {
        try {
            const a = JSON.parse(text);
            if (Array.isArray(a)) layouts = a;
        } catch (e) { }
    }
    function gotMonitors(text) {
        let a = null;
        try { a = JSON.parse(text); } catch (e) { }
        if (!Array.isArray(a)) { online = false; return; }
        online = true;
        monitors = a;
        fetchClients();
    }

    Process {
        id: tagsProc
        command: root.base.concat(["get_tags"])
        stdout: StdioCollector { onStreamFinished: root.gotTags(text) }
    }
    Process {
        id: layoutsProc
        command: root.base.concat(["get_layouts"])
        stdout: StdioCollector { onStreamFinished: root.gotLayouts(text) }
    }

    property bool again: false
    Process {
        id: monProc
        command: root.base.concat(["get_monitors"])
        stdout: StdioCollector { onStreamFinished: root.gotMonitors(text) }
        onExited: code => {
            if (code !== 0) root.online = false;
            if (root.again) { root.again = false; monProc.running = true; }
        }
    }

    // title, class and floating state of the selected window of every monitor (get_dwm_client has no class: xprop gives it;
    // the title is also read with xprop (_NET_WM_NAME), which is the real window title, and dwm-msg's name is the fallback)
    readonly property string clientScript: [
        "q='\"'",
        "for id in \"$@\"; do",
        "  j=$($DWM_MSG get_dwm_client \"$id\" 2>/dev/null | tr -d '\\n')",
        "  x=$(xprop -id \"$id\" WM_CLASS 2>/dev/null)",
        "  ins=${x#*$q}; ins=${ins%%$q*}",
        "  cls=${x##*, $q}; cls=${cls%$q*}",
        "  t=$(xprop -id \"$id\" _NET_WM_NAME 2>/dev/null | head -n1)",
        "  case \"$t\" in *'= '*) ;; *) t=$(xprop -id \"$id\" WM_NAME 2>/dev/null | head -n1);; esac",
        "  case \"$t\" in *'= '*) t=${t#*= $q}; t=${t%$q};; *) t=\"\";; esac",
        "  t=$(printf '%s' \"$t\" | tr '\\t\\n' '  ')",
        "  printf '%s\\t%s\\t%s\\t%s\\t%s\\n' \"$id\" \"$cls\" \"$ins\" \"$t\" \"${j:-null}\"",
        "done"
    ].join("\n")
    property bool clientAgain: false
    Process {
        id: clientProc
        environment: ({ DWM_MSG: root.baseStr })
        stdout: StdioCollector { onStreamFinished: root.gotClients(text) }
        onExited: if (root.clientAgain) { root.clientAgain = false; root.fetchClients(); }
    }
    function fetchClients() {
        const ids = [];
        for (const m of monitors) if (m.clients && m.clients.selected) ids.push(String(m.clients.selected));
        if (ids.length === 0) { clientInfo = ({}); return; }
        if (clientProc.running) { clientAgain = true; return; }
        clientProc.command = ["sh", "-c", clientScript, "sh"].concat(ids);
        clientProc.running = true;
    }
    function gotClients(text) {
        const info = {};
        for (const ln of text.split("\n")) {
            if (ln.trim() === "") continue;
            const p = ln.split("\t");
            let j = null;
            try { j = JSON.parse(p.slice(4).join("\t")); } catch (e) { }
            const wt = (p[3] || "").replace(/\\(["\\])/g, "$1");      // the window's own title (xprop escapes " and \)
            const st = (j && j.states) ? j.states : {};
            info[p[0]] = {
                title: wt !== "" ? wt : ((j && j.name) ? String(j.name) : ""),
                appid: p[1] || "", instance: p[2] || "",
                floating: !!st.is_floating, fullscreen: !!st.is_fullscreen, urgent: !!st.is_urgent
            };
        }
        clientInfo = info;
    }

    function refresh() {
        if (!Session.isDwm) return;
        if (monProc.running) { again = true; return; }
        monProc.running = true;
    }
    function reloadStatic() {
        if (!Session.isDwm) return;
        tagsProc.running = true;
        layoutsProc.running = true;
    }
    function settle() { refreshSoon.restart(); }
    Timer { id: refreshSoon; interval: 70; onTriggered: root.refresh() }

    // ------------------------------------------------------------------ events
    // `dwm-msg subscribe` prints one JSON line per event. The line itself is not parsed (its layout differs between builds of
    // the dwm-ipc patch): any event simply triggers a fresh `get_monitors`.
    property int subFails: 0
    property double subStarted: 0
    Process {
        id: sub
        command: root.base.concat(["subscribe", "tag_change_event", "layout_change_event", "client_focus_change_event",
                                   "monitor_focus_change_event", "focused_title_change_event", "focused_state_change_event"])
        stdout: SplitParser { onRead: line => root.settle() }
        onStarted: root.subStarted = Date.now()
        onExited: {
            root.subFails = (Date.now() - root.subStarted < 1500) ? root.subFails + 1 : 0;
            restartSub.restart();
        }
    }
    Timer {
        id: restartSub
        interval: root.subFails > 3 ? 15000 : 2000
        onTriggered: if (Session.isDwm && !sub.running) sub.running = true
    }
    // events are the normal way; this is the safety net (and the only way when subscribing does not work on your build)
    Timer {
        interval: (sub.running && root.subFails === 0) ? 8000 : 1200
        repeat: true
        running: Session.isDwm
        onTriggered: root.refresh()
    }

    function start() {
        reloadStatic();
        refresh();
        if (!sub.running) sub.running = true;
    }
    Component.onCompleted: if (Session.isDwm) start()
}
