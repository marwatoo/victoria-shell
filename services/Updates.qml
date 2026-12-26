pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Pending package updates: pacman (checkupdates, else pacman -Qu), dnf, apt. Checked 45 s after start and then every
// Settings.updatesHours. Another package manager: set Config.updateCmd to a command that prints one package per line.
Singleton {
    id: root

    property var packages: []          // lines like "firefox 130.0-1 -> 131.0-1"
    property string manager: ""        // pacman | dnf | apt | custom | none
    property bool checking: false
    property real lastChecked: 0       // ms since epoch, 0 = never
    readonly property int count: packages.length
    readonly property bool unsupported: manager === "none"

    readonly property string script: [
        'if [ -n "$1" ]; then echo M:custom; sh -c "$1" 2>/dev/null; exit 0; fi',
        'if command -v checkupdates >/dev/null 2>&1; then echo M:pacman; checkupdates 2>/dev/null; exit 0; fi',
        'if command -v pacman >/dev/null 2>&1; then echo M:pacman; pacman -Qu 2>/dev/null; exit 0; fi',
        'if command -v dnf >/dev/null 2>&1; then echo M:dnf; dnf -q check-update 2>/dev/null | awk \'NF>=3 && $1 ~ /^[^ ]+\\.[A-Za-z0-9_]+$/ {print $1 " " $2}\'; exit 0; fi',
        'if command -v apt >/dev/null 2>&1; then echo M:apt; apt list --upgradable 2>/dev/null | awk -F\'[/ ]\' \'/upgradable/ {print $1 " " $3}\'; exit 0; fi',
        'echo M:none'
    ].join("\n")

    // what "Update now" runs in a terminal (Config.updateRunCmd overrides it)
    readonly property string runCmd: Config.updateRunCmd !== "" ? Config.updateRunCmd
        : manager === "pacman" ? "sudo pacman -Syu"
        : manager === "dnf" ? "sudo dnf upgrade"
        : manager === "apt" ? "sudo apt update && sudo apt upgrade" : ""

    function check() {
        if (checking) return;
        checking = true;
        proc.command = ["sh", "-c", script, "sh", Config.updateCmd];
        proc.running = true;
    }

    function upgrade() {
        if (runCmd === "") return;
        Quickshell.execDetached(Config.terminal.concat(["sh", "-c", runCmd + "; echo; printf 'Press Enter to close... '; read _"]));
    }

    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").map(s => s.trim()).filter(s => s !== "");
                let m = "";
                const pk = [];
                for (const l of lines) {
                    if (l.startsWith("M:")) m = l.slice(2);
                    else pk.push(l);
                }
                root.manager = m;
                root.packages = pk;
                root.lastChecked = Date.now();
                root.checking = false;
            }
        }
        onExited: root.checking = false
    }

    Timer {
        interval: 45000
        running: true
        onTriggered: if (Settings.updatesOn && Config.has("updates")) root.check()
    }
    Timer {
        interval: Math.max(1, Settings.updatesHours) * 3600000
        running: Settings.updatesOn && Config.has("updates")
        repeat: true
        onTriggered: root.check()
    }
    Connections {
        target: Settings
        function onUpdatesOnChanged() { if (Settings.updatesOn && Config.has("updates")) root.check(); }
    }
}
