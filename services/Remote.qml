pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// The web remote: runs scripts/remote.py (HTTP + WebSocket server for the browser) and talks to it with one JSON object per line.
//
//   remote.py  --stdout-->  { "c": "_info" | "_fatal" | <command from a browser> }   --> properties below / command(m)
//   remote.py  <--stdin---  { "t": "state" | "toast" | "newpin" | "signout" }        <-- send() / push() ...
//
// This singleton only owns the process and what it reports (address, PIN, browsers, input helper). What a browser asks for arrives as
// command(m); remote/RemoteBridge.qml carries it out and pushes the shell's state back. The server runs only while
// Settings > Remote control > "Enable remote control" is on (and Config.remoteAvailable), and dies with the shell: when quickshell
// exits, stdin closes and remote.py stops.
Singleton {
    id: root

    readonly property bool serving: Config.remoteAvailable && Settings.remoteEnabled && Settings.loaded && Store.ready
    property bool up: false
    property string fatal: ""
    property string err: ""
    property string pin: ""
    property var urls: []
    property int port: Settings.remotePort
    property bool tls: false                // the server speaks HTTPS (Settings > Remote control > Encrypt)
    property string fingerprint: ""         // SHA-256 of that certificate, to compare with what the browser's warning shows
    property int clients: 0                 // browsers connected right now
    property var input: ({})                // { ok, mouse, keys, hint }: can the touchpad / keyboard of the browser inject input?
    readonly property bool live: up && clients > 0

    signal command(var m)

    function send(o) { if (proc.running) proc.write(JSON.stringify(o) + "\n"); }
    // k = name of a piece of state, js = it as JSON text (the server only forwards it to the browsers when it changed)
    function push(k, js) { if (proc.running && js !== "") proc.write('{"t":"state","k":' + JSON.stringify(k) + ',"v":' + js + '}\n'); }
    function toast(msg) { send({ t: "toast", msg: msg }); }
    function newPin() { send({ t: "newpin" }); }
    function signOutAll() { send({ t: "signout" }); }

    // start again at once (the Restart button, a changed port)
    property bool _deliberate: false
    function restart() {
        fatal = "";
        _deliberate = true;
        _gap = 300;
        _started = 0;
        if (proc.running) proc.running = false;       // onExited, then the timer below starts it again
        else _deliberate = false;
    }

    property double _started: 0
    property int _gap: 2000                 // wait before the server is started again after it stopped: 2 s, longer while it keeps failing, 2 s again once it runs
    Process {
        id: proc
        command: ["python3", Config.remoteScript, "--port", String(Settings.remotePort), "--state-dir", Store.dir + "/remote"]
                 .concat(Settings.remoteHttps ? ["--https"] : []).concat(Config.remoteArgs)
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.onLine(line) }
        stderr: SplitParser { onRead: line => root.err = line }
        onExited: code => {
            root.up = false;
            root.clients = 0;
            root.pin = "";
            if (root._deliberate) { root._deliberate = false; return; }
            if (root.serving && root.fatal === "") root.fatal = (root.err !== "" ? root.err : "remote.py stopped") + " (exit " + code + ")";
            root._gap = Date.now() - root._started < 15000 ? Math.min(30000, root._gap * 2) : 2000;
        }
    }

    // keeps the process in line with the switch; a stopped one is started again after a while (longer while it keeps failing at once)
    function ensure() {
        if (root.serving) {
            if (!proc.running && Date.now() - root._started > root._gap) {
                root._started = Date.now();
                root.fatal = "";
                root.err = "";
                proc.running = true;
            }
        } else {
            if (proc.running) proc.running = false;
            if (root.fatal !== "") root.fatal = "";
        }
    }
    Timer { interval: 1000; running: true; repeat: true; onTriggered: root.ensure() }          // first check after 1 s: the bar is drawn first

    // the port and the protocol are read once by the server: a change restarts it
    readonly property string restartKey: Settings.remotePort + "|" + Settings.remoteHttps
    onRestartKeyChanged: if (serving && proc.running) restart()

    function onLine(line) {
        let m;
        try { m = JSON.parse(line); } catch (e) { return; }
        if (!m || typeof m.c !== "string") return;
        if (m.c === "_info") {
            up = true;
            _gap = 2000;
            fatal = "";
            pin = m.pin || "";
            if (JSON.stringify(urls) !== JSON.stringify(m.urls || [])) urls = m.urls || [];
            port = m.port || port;
            clients = m.clients || 0;
            tls = m.tls === true;
            fingerprint = m.fp || "";
            input = m.input || ({});
        } else if (m.c === "_fatal") {
            fatal = m.msg || "remote.py could not start";
        } else {
            command(m);
        }
    }
}
