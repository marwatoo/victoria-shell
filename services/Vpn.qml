pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Is a VPN connected? (bar module "vpn", shown only while one is up)
// NetworkManager VPN / WireGuard / tun connections, plus tunnel devices that NetworkManager does not manage
// (tailscale0, wg0, tun0, proton0, nordlynx ...). Checked when Net.qml's `nmcli monitor` reports a change, plus a slow
// 60 s safety net for tunnels NetworkManager does not announce; one tiny `sh` run each time.
Singleton {
    id: root

    property var names: []
    readonly property bool active: names.length > 0
    readonly property string label: names.length > 1 ? String(names.length) : (names.length === 1 ? names[0] : "")

    Process {
        id: probe
        command: ["sh", "-c", [
            "command -v nmcli >/dev/null 2>&1 && nmcli -t -f NAME,TYPE connection show --active 2>/dev/null | awk -F: '$2==\"vpn\"||$2==\"wireguard\"||$2==\"tun\"{print $1}'",
            "ip -o link show up 2>/dev/null | awk -F': ' '{print $2}' | sed 's/@.*//' | grep -E '^(tailscale|wg|tun|proton|mullvad|nordlynx|ppp)'"
        ].join("; ")]
        stdout: StdioCollector {
            onStreamFinished: {
                const seen = {};
                const out = [];
                for (const l of text.split("\n")) {
                    const n = l.trim();
                    if (n !== "" && !seen[n]) { seen[n] = true; out.push(n); }
                }
                root.names = out;
            }
        }
    }
    function check() { if (Config.has("vpn") && !probe.running) probe.running = true; }

    // NetworkManager events (connect, disconnect, device up / down) come from the monitor that Net.qml already runs
    Connections {
        target: Net
        function onNetworkEvent() { root.check(); }
    }
    Timer {
        interval: 60000
        running: Config.has("vpn")
        repeat: true
        triggeredOnStart: true
        onTriggered: root.check()
    }
}
