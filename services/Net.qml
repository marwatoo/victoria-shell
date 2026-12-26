pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Network state + Wi-Fi management via NetworkManager (nmcli).
Singleton {
    id: root

    // ---- current connection (polled every 5 s)
    property string kind: "none"    // wifi | ethernet | none
    property string name: ""
    property int signal: 0          // 0..100

    // emitted (debounced) whenever NetworkManager reports a change; Vpn.qml and others reuse this instead of polling
    signal networkEvent()

    // ---- wifi panel state
    property bool radio: true
    property var aps: []            // [{ssid, signal, secure, active, saved}]
    property string pending: ""     // ssid waiting for a password
    property string message: ""     // last status / error line
    property bool busy: false

    readonly property string icon: {
        if (kind === "ethernet") return Theme.icEthernet;
        if (kind === "wifi") return signalIcon(signal);
        return Theme.icWifiOff;
    }

    function signalIcon(s) { return Theme.icWifi[Math.min(3, Math.floor(s / 25))]; }

    // split an `nmcli -t` line on unescaped ':' (nmcli escapes ':' and '\' with '\')
    function splitT(s) {
        const out = [];
        let cur = "";
        for (let i = 0; i < s.length; i++) {
            const c = s[i];
            if (c === "\\" && i + 1 < s.length) { cur += s[i + 1]; i++; }
            else if (c === ":") { out.push(cur); cur = ""; }
            else cur += c;
        }
        out.push(cur);
        return out;
    }

    // ---------------------------------------------------------------- actions
    function rescan() {
        message = "";
        rescanProc.running = true;
        refresh();
    }
    function refresh() { listProc.running = true; }

    function setRadio(on) {
        radioProc.command = ["nmcli", "radio", "wifi", on ? "on" : "off"];
        radioProc.running = true;
    }

    function connect(ssid, password) {
        busy = true;
        message = "Connecting to " + ssid + "…";
        pending = "";
        // the password never goes on a command line (visible in `ps`): nmcli --ask reads it from stdin
        _password = password || "";
        connProc.command = ["sh", "-c",
            "if nmcli -t -f NAME connection show | grep -Fxq \"$1\"; then nmcli connection up id \"$1\"; "
            + "elif [ \"$2\" = 1 ]; then nmcli --ask dev wifi connect \"$1\"; "
            + "else nmcli dev wifi connect \"$1\"; fi",
            "sh", ssid, _password !== "" ? "1" : "0"];
        connProc.running = true;
        if (_password !== "") pwTimer.restart();
    }
    property string _password: ""
    Timer {
        id: pwTimer
        interval: 120
        onTriggered: {
            if (connProc.running) connProc.write(root._password + "\n");
            root._password = "";
        }
    }
    function disconnect() {
        if (kind !== "wifi") return;
        Quickshell.execDetached(["nmcli", "connection", "down", "id", name]);
        statusTimer.restart();
    }
    function forget(ssid) {
        Quickshell.execDetached(["nmcli", "connection", "delete", "id", ssid]);
        message = "Forgot " + ssid;
        listTimer.restart();
    }

    // ------------------------------------------------------------- processes
    Process {
        id: rescanProc
        command: ["nmcli", "dev", "wifi", "rescan"]
        onExited: listTimer.restart()
    }
    Timer { id: listTimer; interval: 3000; onTriggered: root.refresh() }

    Process {
        id: radioProc
        onExited: { root.refresh(); statusTimer.restart(); }
    }

    Process {
        id: listProc
        command: ["sh", "-c", [
            "nmcli radio wifi 2>/dev/null | sed 's/^/R:/'",
            "nmcli -t -f NAME,TYPE connection show 2>/dev/null | sed 's/^/C:/'",
            "nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list 2>/dev/null | sed 's/^/A:/'"
        ].join("\n")]
        stdout: StdioCollector {
            onStreamFinished: {
                const saved = {};
                const best = {};
                for (const line of text.split("\n")) {
                    if (line.startsWith("R:")) {
                        root.radio = line.slice(2).trim() === "enabled";
                    } else if (line.startsWith("C:")) {
                        const f = root.splitT(line.slice(2));
                        if (f[1] === "802-11-wireless") saved[f[0]] = true;
                    } else if (line.startsWith("A:")) {
                        const f = root.splitT(line.slice(2));
                        const ssid = f[1];
                        if (!ssid) continue;
                        const ap = {
                            ssid: ssid,
                            signal: parseInt(f[2]) || 0,
                            secure: (f[3] || "") !== "" && f[3] !== "--",
                            active: f[0] === "*"
                        };
                        const old = best[ssid];
                        if (!old || ap.active || (!old.active && ap.signal > old.signal)) best[ssid] = ap;
                    }
                }
                const list = Object.values(best);
                for (const ap of list) ap.saved = !!saved[ap.ssid];
                list.sort((a, b) => (b.active - a.active) || (b.signal - a.signal));
                root.aps = list;
            }
        }
    }

    Process {
        id: connProc
        stdinEnabled: true
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onExited: code => {
            root.busy = false;
            if (code === 0) {
                root.message = "Connected";
                Ui.close();
            } else {
                const e = (stderr.text || stdout.text).trim().split("\n").pop();
                root.message = e || "Connection failed";
            }
            root.refresh();
            statusTimer.restart();
        }
    }

    // ---- current connection poll
    Process {
        id: statusProc
        command: ["sh", "-c", [
            "l=$(nmcli -t -f TYPE,STATE,CONNECTION dev 2>/dev/null | grep -E '^(wifi|ethernet):connected:' | head -n1)",
            "t=${l%%:*}; n=${l#*:connected:}; s=0",
            "[ \"$t\" = wifi ] && s=$(nmcli -t -f IN-USE,SIGNAL dev wifi 2>/dev/null | grep '^[*]' | cut -d: -f2)",
            "echo \"${t:-none}|$n|${s:-0}\""
        ].join("\n")]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split("|");
                root.kind = p[0] || "none";
                root.name = p[1] || "";
                root.signal = parseInt(p[2]) || 0;
            }
        }
    }
    // NetworkManager tells us when something changes: refresh then (the slow poll below is only a safety net)
    Process {
        id: monitorProc
        running: true
        command: ["nmcli", "monitor"]
        stdout: SplitParser { onRead: () => eventTimer.restart() }
        onExited: monitorRetry.start()
    }
    Timer { id: monitorRetry; interval: 5000; onTriggered: monitorProc.running = true }
    Timer {
        id: eventTimer
        interval: 500
        onTriggered: { statusProc.running = true; if (Ui.panel === "wifi") root.refresh(); root.networkEvent(); }
    }
    Timer {
        id: statusTimer
        interval: 30000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: statusProc.running = true
    }
}
