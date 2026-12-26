pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// KDE Connect, driven by kdc.py running headless (`kdc.py --daemon`).
//
//   kdc.py  --stdout-->  one JSON state object per line   --> properties below
//   kdc.py  <--stdin---  one JSON command per line        <-- the functions below
//
// The daemon lives and dies with the bar: if quickshell exits, stdin closes and kdc.py stops.
// kdc shares ONE identity with GSConnect (same certificate / pairings), so run only one of them.
Singleton {
    id: root

    // ------------------------------------------------------------------ config
    property bool enabled: Config.kdcEnabled
    property string script: Config.kdcScript
    // extra kdc.py flags, e.g. ["--standalone"] to ignore GSConnect, ["--name", "dwm"] ... (kdc.py is the one in this folder)
    // The phone's notifications / pings reach the bar's notification center through notify-send.
    // Add "--no-popups" to keep them out of it; add "--standalone" to ignore GSConnect.
    property var extraArgs: Config.kdcArgs

    // ------------------------------------------------------------------- state
    property bool up: false              // daemon is running and has sent us a state
    property string fatal: ""            // why it is not running ("" = fine)
    property string selfName: ""
    property var deviceIds: []           // stable list -> ListView delegates are not rebuilt on every update
    property var byId: ({})              // id -> device object (reused while unchanged)
    property bool clipSync: false
    property bool remoteOn: false
    property bool remoteOk: false        // a working input helper was found (wlrctl+wtype / ydotool / xdotool)
    property string remoteHint: ""       // what is missing or limited
    property var log: null               // {ts, msg, kind} last thing kdc said

    // derived, for the bar item
    property var online: []              // paired + connected
    property int pairRequests: 0
    property int notifCount: 0
    readonly property var primary: online.length > 0 ? online[0] : null

    readonly property string icon: {
        if (fatal !== "") return Theme.icPhoneOff;
        if (online.length > 0) return Theme.icPhoneLink;
        return Theme.icPhone;
    }
    // a phone is online and nearly empty (and not charging)
    readonly property bool lowBattery: online.some(d => d.battery !== undefined && d.battery >= 0 && d.battery <= 15 && !d.charging)

    readonly property string label: {
        if (pairRequests > 0) return "pair?";
        // battery glyph + level of up to two connected phones
        const parts = [];
        for (let i = 0; i < Math.min(2, online.length); i++) {
            const d = online[i];
            if (d.battery !== undefined && d.battery >= 0)
                parts.push((d.charging ? Theme.icBatCharge : Theme.icBat[Math.min(10, Math.round(d.battery / 10))])
                           + " " + d.battery + "%");
        }
        let s = parts.join("  ");
        if (notifCount > 0) s += (s ? "  " : "") + Theme.icBell + " " + notifCount;
        return s;
    }

    property string _idsKey: ""
    property string _stderr: ""

    // ---------------------------------------------------------------- commands
    function send(obj) {
        if (proc.running) proc.write(JSON.stringify(obj) + "\n");
    }
    function refresh()              { send({ cmd: "refresh" }); }
    function ping(id)               { send({ cmd: "ping", id: id }); }
    function find(id)               { send({ cmd: "find", id: id }); }
    function pair(id)               { send({ cmd: "pair", id: id }); }
    function accept(id)             { send({ cmd: "accept", id: id }); }
    function reject(id)             { send({ cmd: "reject", id: id }); }
    function unpair(id)             { send({ cmd: "unpair", id: id }); }
    function sendText(id, text)     { if (text !== "") send({ cmd: "send_text", id: id, text: text }); }
    function sendFiles(id, paths)   { if (paths.length > 0) send({ cmd: "send_files", id: id, paths: paths }); }
    function dismiss(id, nid)       { send({ cmd: "dismiss", id: id, nid: nid }); }
    function dismissAll(id)         { send({ cmd: "dismiss_all", id: id }); }
    function setClipSync(on)        { send({ cmd: "clip_sync", on: on }); }
    function setRemote(on)          { send({ cmd: "remote", on: on }); }
    // no id = every connected phone
    function sendClipboard(id)      { send(id ? { cmd: "send_clip", id: id } : { cmd: "send_clip" }); }

    function restart() {
        fatal = "";
        restartTimer.stop();
        if (!proc.running) proc.running = true;
        else send({ cmd: "quit" });          // onExited restarts it
    }

    // ------------------------------------------------------------ file picker
    // The panel is an overlay above every window, so it must close before a dialog can be used.
    property string _pickTarget: ""
    function pickFiles(id) {
        _pickTarget = id;
        Ui.close();
        picker.running = true;
    }

    Process {
        id: picker
        command: ["sh", "-c", [
            "sep=$(printf '\\037')",
            "if command -v zenity >/dev/null 2>&1; then",
            "  zenity --file-selection --multiple --title='Send to phone' --separator=\"$sep\" | tr '\\037' '\\n'",
            "elif command -v kdialog >/dev/null 2>&1; then",
            "  kdialog --getopenfilename \"$HOME\" --multiple --separate-output --title 'Send to phone'",
            "elif command -v yad >/dev/null 2>&1; then",
            "  yad --file --multiple --title='Send to phone' --separator=\"$sep\" | tr '\\037' '\\n'",
            "else exit 127; fi"
        ].join("\n")]
        stdout: StdioCollector {
            onStreamFinished: {
                const paths = text.split("\n").filter(p => p !== "");
                root.sendFiles(root._pickTarget, paths);
            }
        }
        onExited: code => {
            if (code === 127)
                root.log = { ts: Date.now() / 1000, kind: "red",
                             msg: "no file dialog found - install zenity, kdialog or yad" };
        }
    }

    // ------------------------------------------------------------------ daemon
    Process {
        id: proc
        command: ["python3", root.script, "--daemon"].concat(root.extraArgs)
        stdinEnabled: true

        stdout: SplitParser {
            onRead: data => root.onLine(data)
        }
        stderr: SplitParser {
            onRead: data => root._stderr = data
        }
        onExited: (code, status) => {
            root.up = false;
            root.online = [];
            root.pairRequests = 0;
            root.notifCount = 0;
            if (root.fatal === "")
                root.fatal = (root._stderr !== "" ? root._stderr : "kdc.py stopped") + " (exit " + code + ")";
            if (root.enabled) restartTimer.restart();
        }
    }

    // try again later (e.g. GSConnect was stopped, python crashed, script path fixed)
    Timer {
        id: restartTimer
        interval: 10000
        onTriggered: {
            if (root.enabled && !proc.running) proc.running = true;
        }
    }

    // Settings > KDE Connect > "Enable the phone module": start / stop the helper
    onEnabledChanged: {
        if (enabled) restart();
        else { restartTimer.stop(); if (proc.running) send({ cmd: "quit" }); fatal = ""; }
    }

    Component.onCompleted: if (enabled) proc.running = true

    function onLine(line) {
        let s;
        try { s = JSON.parse(line); } catch (e) { return; }
        if (s.fatal !== undefined) { fatal = s.fatal; return; }
        apply(s);
    }

    function apply(s) {
        fatal = "";
        up = true;
        selfName = s.name || "";
        clipSync = s.clipSync;
        remoteOn = s.remoteOn;
        remoteOk = s.remoteOk;
        remoteHint = s.remoteHint || "";
        log = s.log;

        const prev = byId, next = {}, ids = [], on = [];
        let pr = 0, nc = 0;
        for (const d of s.devices) {
            const k = JSON.stringify(d);
            let obj = prev[d.id];
            if (!obj || obj._k !== k) {
                obj = d;
                obj._k = k;
                obj.notifsShown = d.notifs.slice(-5).reverse();   // newest first
                obj.notifsMore = Math.max(0, d.notifs.length - 5);
            }
            next[d.id] = obj;
            ids.push(d.id);
            if (d.online && d.paired) on.push(obj);
            if (d.pair === "in") pr++;
            if (d.paired) nc += d.notifs.length;
        }
        byId = next;
        const ik = ids.join(",");
        if (ik !== _idsKey) { _idsKey = ik; deviceIds = ids; }
        online = on;
        pairRequests = pr;
        notifCount = nc;
    }
}
