pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../wm"

// LocalSend, driven by localsend.py running headless (`localsend.py --daemon`).
//
//   localsend.py  --stdout-->  one JSON state object per line   --> properties below
//   localsend.py  <--stdin---  one JSON command per line        <-- the functions below
//
// The daemon only runs while Settings > LocalSend > "Enable LocalSend" is on, and lives and dies with the bar: if
// quickshell exits, stdin closes and localsend.py stops. The settings (including the PIN) are sent on stdin, never
// on the command line, so they are not visible in `ps`.
Singleton {
    id: root

    // ------------------------------------------------------------------ config
    readonly property bool enabled: Settings.localsendEnabled
    readonly property string script: Quickshell.shellPath("scripts/localsend.py")
    readonly property string downloadDir: Settings.localsendDir !== "" ? Settings.localsendDir : Quickshell.env("HOME") + "/Downloads"
    readonly property string alias: Settings.localsendAlias      // empty = the daemon uses this computer's host name

    // ------------------------------------------------------------------- state
    property bool up: false              // daemon is running and has sent us a state
    property string fatal: ""            // why it is not running ("" = fine)
    property string selfName: ""
    property string fingerprint: ""
    property bool secure: true           // https (false = plain http: no openssl)
    property var ips: []
    property int port: 53317
    property var log: null               // {ts, msg, kind} last thing the daemon said

    // stable id lists + objects reused while unchanged: ListView delegates are not rebuilt on every progress update
    property var peerIds: []
    property var peerById: ({})
    property var transferIds: []
    property var transferById: ({})
    // The popup lists use these models, not the id arrays: a model gets single rows inserted / removed / moved, so the
    // rows of the other devices (and a half-typed text, an open PIN field, the focus) are left alone when a device
    // joins or leaves. A plain array as Repeater model would rebuild every row.
    readonly property alias peerModel: peerModelObj
    readonly property alias transferModel: transferModelObj
    ListModel { id: peerModelObj }
    ListModel { id: transferModelObj }
    function syncModel(model, ids) {
        for (let i = model.count - 1; i >= 0; i--)
            if (ids.indexOf(model.get(i).rid) < 0) model.remove(i);
        for (let i = 0; i < ids.length; i++) {
            if (i < model.count && model.get(i).rid === ids[i]) continue;
            let j = -1;
            for (let k = i + 1; k < model.count; k++) if (model.get(k).rid === ids[i]) { j = k; break; }
            if (j >= 0) model.move(j, i, 1); else model.insert(i, { rid: ids[i] });
        }
    }
    property string _peerKey: ""
    property string _transferKey: ""

    // derived, for the bar item
    property int pending: 0              // incoming requests waiting for you
    property int busy: 0                 // transfers running
    property int needPin: 0              // sends waiting for a PIN
    property int progress: -1            // % of the running transfer(s), -1 = none

    readonly property string icon: fatal !== "" ? Theme.icPhoneOff : Theme.icShare
    readonly property string label: {
        if (pending > 0) return String(pending);
        if (needPin > 0) return "PIN";
        if (progress >= 0) return progress + "%";
        return "";
    }

    property string _stderr: ""
    property var _notified: ({})

    // ---------------------------------------------------------------- commands
    function send(obj) {
        if (proc.running) proc.write(JSON.stringify(obj) + "\n");
    }
    function refresh()                   { send({ cmd: "refresh" }); }
    function addPeer(host, port)         { if (host !== "") send({ cmd: "add_peer", host: host, port: port || 0 }); }
    function sendFiles(id, paths)        { if (paths.length > 0) send({ cmd: "send", id: id, paths: paths }); }
    function sendText(id, text)          { if (text !== "") send({ cmd: "send", id: id, text: text }); }
    function retry(tid, pin)             { send({ cmd: "retry", tid: tid, pin: pin }); }
    function accept(tid)                 { send({ cmd: "accept", tid: tid }); }
    function reject(tid)                 { send({ cmd: "reject", tid: tid }); }
    function cancel(tid)                 { send({ cmd: "cancel", tid: tid }); }
    function clear()                     { send({ cmd: "clear" }); }
    function dismiss(tid)                { send({ cmd: "dismiss", tid: tid }); }

    function sendConfig() {
        send({ cmd: "config", alias: alias, port: Settings.localsendPort, https: Settings.localsendHttps,
               dir: downloadDir, pin: Settings.localsendPin, accept: Settings.localsendAccept });
    }

    function restart(quick) {
        fatal = "";
        _quick = !!quick;
        restartTimer.stop();
        if (!enabled) return;
        if (!proc.running) proc.running = true;
        else send({ cmd: "quit" });          // onExited starts it again
    }
    property bool _quick: false

    // dwm is X11: xclip instead of wl-clipboard
    readonly property bool x11: Wm.isDwm
    function copy(text)   {
        Quickshell.execDetached(["sh", "-c", x11 ? 'printf %s "$1" | xclip -selection clipboard -i >/dev/null 2>&1'
                                                  : 'printf %s "$1" | wl-copy --type text/plain', "sh", text]);
    }
    function openDir()    { Quickshell.execDetached(["xdg-open", downloadDir]); }
    function openPath(p)  { Quickshell.execDetached(["xdg-open", p]); }

    function fmtSize(n) {
        if (n < 1024) return n + " B";
        const u = ["KB", "MB", "GB", "TB"];
        let i = -1;
        do { n /= 1024; i++; } while (n >= 1024 && i < u.length - 1);
        return (n >= 100 ? Math.round(n) : Math.round(n * 10) / 10) + " " + u[i];
    }

    // ------------------------------------------------------------ pickers
    // The panel is an overlay above every window, so it must close before a dialog can be used.
    property string _pickTarget: ""
    function pickFiles(id, folder) {
        _pickTarget = id;
        Ui.close();
        picker.command = ["sh", "-c", [
            "sep=$(printf '\\037')",
            'dir=""; [ "$1" = folder ] && dir=1',
            "if command -v zenity >/dev/null 2>&1; then",
            '  if [ -n "$dir" ]; then zenity --file-selection --directory --multiple --title="Send with LocalSend" --separator="$sep" | tr "\\037" "\\n"',
            '  else zenity --file-selection --multiple --title="Send with LocalSend" --separator="$sep" | tr "\\037" "\\n"; fi',
            "elif command -v kdialog >/dev/null 2>&1; then",
            '  if [ -n "$dir" ]; then kdialog --getexistingdirectory "$HOME" --title "Send with LocalSend"',
            '  else kdialog --getopenfilename "$HOME" --multiple --separate-output --title "Send with LocalSend"; fi',
            "elif command -v yad >/dev/null 2>&1; then",
            '  if [ -n "$dir" ]; then yad --file --directory --multiple --title="Send with LocalSend" --separator="$sep" | tr "\\037" "\\n"',
            '  else yad --file --multiple --title="Send with LocalSend" --separator="$sep" | tr "\\037" "\\n"; fi',
            "else exit 127; fi"
        ].join("\n"), "sh", folder ? "folder" : "files"];
        picker.running = true;
    }
    function sendClipboard(id) {
        _clipTarget = id;
        clipRead.running = true;
    }
    property string _clipTarget: ""

    Process {
        id: picker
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
    Process {
        id: clipRead
        command: root.x11 ? ["xclip", "-selection", "clipboard", "-o"] : ["wl-paste", "--no-newline", "--type", "text/plain"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text !== "") root.sendText(root._clipTarget, text);
                else root.log = { ts: Date.now() / 1000, kind: "amber", msg: "the clipboard holds no text" };
            }
        }
    }

    // ------------------------------------------------------------------ daemon
    Process {
        id: proc
        command: ["python3", root.script, "--daemon", "--state-dir", Store.dir + "/localsend"]
        stdinEnabled: true
        // the daemon waits for this line before it listens (so the PIN never goes on a command line)
        onRunningChanged: if (running) Qt.callLater(root.sendConfig)

        stdout: SplitParser {
            onRead: data => root.onLine(data)
        }
        stderr: SplitParser {
            onRead: data => root._stderr = data
        }
        onExited: (code, status) => {
            root.up = false;
            root.peerIds = []; root.peerById = ({}); root._peerKey = ""; peerModelObj.clear();
            root.transferIds = []; root.transferById = ({}); root._transferKey = ""; transferModelObj.clear();
            root.pending = 0; root.busy = 0; root.needPin = 0; root.progress = -1;
            if (!root.enabled) { root.fatal = ""; return; }
            if (!root._quick && root.fatal === "")
                root.fatal = (root._stderr !== "" ? root._stderr : "localsend.py stopped") + " (exit " + code + ")";
            restartTimer.interval = root._quick ? 300 : 10000;
            root._quick = false;
            restartTimer.restart();
        }
    }

    // try again later (e.g. the port was taken, python crashed); quickly after a deliberate restart
    Timer {
        id: restartTimer
        interval: 10000
        onTriggered: {
            if (root.enabled && !proc.running) proc.running = true;
        }
    }

    // switch on / off from the settings page
    onEnabledChanged: {
        if (enabled) restart(true);
        else {
            restartTimer.stop();
            if (proc.running) send({ cmd: "quit" });
            fatal = "";
        }
    }

    // alias, port and protocol are read once by the daemon: restart it. The rest is applied at once.
    readonly property string restartKey: alias + "|" + Settings.localsendPort + "|" + Settings.localsendHttps
    onRestartKeyChanged: if (enabled && proc.running) reconfigure.restart()
    Timer { id: reconfigure; interval: 700; onTriggered: root.restart(true) }
    readonly property string liveKey: downloadDir + "|" + Settings.localsendPin + "|" + Settings.localsendAccept
    onLiveKeyChanged: if (up) sendConfig()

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
        fingerprint = s.fingerprint || "";
        secure = !!s.https;
        ips = s.ips || [];
        port = s.port || 53317;
        log = s.log;

        // devices
        const pids = [], pnext = {};
        for (const p of s.peers) {
            const k = JSON.stringify(p);
            const old = peerById[p.id];
            pnext[p.id] = (old && old._k === k) ? old : Object.assign(p, { _k: k });
            pids.push(p.id);
        }
        peerById = pnext;
        const pk = pids.join(",");
        if (pk !== _peerKey) { _peerKey = pk; peerIds = pids; syncModel(peerModelObj, pids); }

        // transfers
        const tids = [], tnext = {};
        let pend = 0, run = 0, pin = 0, done = 0, total = 0;
        for (const t of s.transfers) {
            const k = JSON.stringify(t);
            const old = transferById[t.id];
            tnext[t.id] = (old && old._k === k) ? old : Object.assign(t, { _k: k });
            tids.push(t.id);
            if (t.dir === "recv" && t.state === "pending") pend++;
            if (t.state === "active") { run++; done += t.done; total += t.total; }
            if (t.state === "pin") pin++;
            notifyFor(t);
        }
        transferById = tnext;
        const tk = tids.join(",");
        if (tk !== _transferKey) { _transferKey = tk; transferIds = tids; syncModel(transferModelObj, tids); }
        pending = pend;
        busy = run;
        needPin = pin;
        progress = run > 0 && total > 0 ? Math.min(100, Math.round(100 * done / total)) : (run > 0 ? 0 : -1);
    }

    // a notification (through notify-send, so it shows in the bar's notification center) when something needs you or arrived
    function notifyFor(t) {
        if (t.dir !== "recv") return;
        const key = t.id + ":" + t.state;
        if (_notified[key]) return;
        let title = "", body = "";
        if (t.state === "pending") {
            title = t.peerName + " wants to send you " + (t.text !== "" ? "a message" : (t.count === 1 ? t.name : t.count + " files"));
            body = t.text !== "" ? t.text.slice(0, 200) : LocalSend.fmtSize(t.total) + " - open the LocalSend popup to accept";
        } else if (t.state === "done") {
            title = t.text !== "" ? "Message from " + t.peerName : "Received " + t.name;
            body = t.text !== "" ? t.text.slice(0, 200) : "From " + t.peerName + ", saved in " + downloadDir;
        } else return;
        _notified[key] = true;
        // -t: the toast goes away by itself (it used to stay until the notification server's default ran out)
        Quickshell.execDetached(["notify-send", "-a", "LocalSend", "-i", "send-to", "-u", "normal", "-t", "8000", title, body]);
    }
}
