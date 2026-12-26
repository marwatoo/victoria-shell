pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// System time settings through timedatectl (time zone, NTP, manual time).
// Changing them needs permission: timedated asks polkit, so a polkit agent has to be running in your session.
Singleton {
    id: root

    property string timezone: ""
    property bool ntp: false
    property bool ntpKnown: false
    property var zones: []
    property string message: ""
    property bool busy: false

    function refresh() {
        statusProc.running = true;
        if (zones.length === 0) zonesProc.running = true;
    }
    function setNtp(on)  { run(["timedatectl", "set-ntp", on ? "true" : "false"]); }
    function setZone(z)  { run(["timedatectl", "set-timezone", z]); }
    function setTime(s)  { run(["timedatectl", "set-time", s]); }

    function run(cmd) {
        message = "";
        busy = true;
        act.command = cmd;
        act.running = true;
    }

    Process {
        id: statusProc
        command: ["timedatectl", "show", "-p", "Timezone", "-p", "NTP"]
        stdout: StdioCollector {
            onStreamFinished: {
                for (const l of text.split("\n")) {
                    if (l.startsWith("Timezone=")) root.timezone = l.slice(9).trim();
                    else if (l.startsWith("NTP=")) { root.ntp = l.slice(4).trim() === "yes"; root.ntpKnown = true; }
                }
            }
        }
    }
    Process {
        id: zonesProc
        command: ["timedatectl", "list-timezones", "--no-pager"]
        stdout: StdioCollector {
            onStreamFinished: root.zones = text.split("\n").map(s => s.trim()).filter(s => s !== "")
        }
    }
    Process {
        id: act
        stderr: StdioCollector { id: errc }
        onExited: code => {
            root.busy = false;
            if (code !== 0) root.message = errc.text.trim().split("\n").pop() || ("timedatectl failed (exit " + code + ")");
            root.refresh();
        }
    }
}
