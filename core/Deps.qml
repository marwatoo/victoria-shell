pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "."

// Looks for the programs the shell relies on and tells you once, at startup, what is missing.
// What it looks for depends on the session (Session.qml): dwm (X11) or mango (Wayland). Install hints use the package manager found
// on this machine (apt, dnf or pacman).
Singleton {
    id: root

    // ---- dwm (X11): dwm-ipc's `dwm-msg`, xprop (window class), python3 (picom / start.sh / keyboard helpers)
    readonly property var requiredDwm: ["dwm-msg", "nmcli", "notify-send", "python3", "xprop"]
    readonly property var optionalDwm: ["picom", "flameshot", "slop", "nitrogen", "setxkbmap", "xset", "redshift", "xclip", "xdotool"]
    // ---- mango (Wayland)
    readonly property var requiredMango: ["mmsg", "nmcli", "notify-send", "wl-copy", "wl-paste", "grim", "wlsunset"]
    readonly property var optionalMango: ["swappy", "wf-recorder", "wlrctl", "wtype", "openssl"]
    // ---- labwc (Wayland)
    readonly property var requiredLabwc: ["labwc", "python3", "nmcli", "notify-send", "wl-copy", "wl-paste", "grim", "wlsunset"]
    // ---- both
    readonly property var optionalCommon: ["brightnessctl", "systemctl", "loginctl", "powerprofilesctl", "upower", "bluetoothctl", "wpctl", "xdg-open", "curl", "sqlite3", "celluloid", "yt-dlp", "ffmpeg", "ffprobe", "dbus-monitor", "systemd-inhibit"]

    readonly property var required: Session.isDwm ? requiredDwm : Session.isLabwc ? requiredLabwc : requiredMango
    readonly property var optional: (Session.isDwm ? optionalDwm : optionalMango).concat(optionalCommon)

    // screen lockers that can stand in for the built-in lock screen
    readonly property var lockers: Session.isDwm ? ["xfce4-screensaver-command", "i3lock", "slock"] : ["swaylock", "gtklock", "hyprlock", "waylock"]

    // ---- package names. A program not listed in a table is its own package.
    // Debian 13 (trixie):  sudo apt install <package>
    readonly property var debPackage: ({
        "nmcli": "network-manager", "notify-send": "libnotify-bin", "wl-copy": "wl-clipboard", "wl-paste": "wl-clipboard",
        "systemctl": "systemd", "loginctl": "systemd", "powerprofilesctl": "power-profiles-daemon",
        "bluetoothctl": "bluez", "wpctl": "wireplumber", "xdg-open": "xdg-utils", "ffprobe": "ffmpeg",
        "dbus-monitor": "dbus-bin", "systemd-inhibit": "systemd",
        "xprop": "x11-utils", "setxkbmap": "x11-xkb-utils", "xset": "x11-xserver-utils",
        "rsvg-convert": "librsvg2-bin", "qmllint": "qt6-declarative-dev-tools",
        "dwm-msg": "", "mmsg": ""
    })
    // Fedora:  sudo dnf install <package>
    readonly property var rpmPackage: ({
        "nmcli": "NetworkManager", "notify-send": "libnotify", "wl-copy": "wl-clipboard", "wl-paste": "wl-clipboard",
        "systemctl": "systemd", "loginctl": "systemd", "powerprofilesctl": "power-profiles-daemon",
        "bluetoothctl": "bluez", "wpctl": "wireplumber", "xdg-open": "xdg-utils", "sqlite3": "sqlite",
        "ffmpeg": "ffmpeg-free", "ffprobe": "ffmpeg-free", "dbus-monitor": "dbus-tools", "systemd-inhibit": "systemd",
        "xprop": "xorg-x11-utils", "setxkbmap": "setxkbmap", "xset": "xorg-x11-server-utils",
        "rsvg-convert": "librsvg2-tools", "qmllint": "qt6-qtdeclarative-devel",
        "dwm-msg": "", "mmsg": ""
    })
    // Arch:  sudo pacman -S <package>
    readonly property var archPackage: ({
        "nmcli": "networkmanager", "notify-send": "libnotify", "wl-copy": "wl-clipboard", "wl-paste": "wl-clipboard",
        "systemctl": "systemd", "loginctl": "systemd", "systemd-inhibit": "systemd", "powerprofilesctl": "power-profiles-daemon",
        "bluetoothctl": "bluez-utils", "wpctl": "wireplumber", "xdg-open": "xdg-utils", "sqlite3": "sqlite", "ffprobe": "ffmpeg",
        "dbus-monitor": "dbus", "xprop": "xorg-xprop", "setxkbmap": "xorg-setxkbmap", "xset": "xorg-xset",
        "rsvg-convert": "librsvg", "qmllint": "qt6-declarative", "python3": "python",
        "dwm-msg": "", "mmsg": ""
    })
    // notes for the programs that no package provides
    readonly property var note: ({
        "dwm-msg": "comes with the dwm-ipc patch (build it from your dwm source and put it in your PATH)",
        "mmsg": "comes with mango itself (build / install mangowm, then check your PATH)"
    })

    property string manager: ""           // apt | dnf | pacman | "" (not known yet)
    readonly property var table: manager === "dnf" ? rpmPackage : manager === "pacman" ? archPackage : debPackage
    readonly property string installPrefix: manager === "dnf" ? "sudo dnf install " : manager === "pacman" ? "sudo pacman -S " : "sudo apt install "

    function packageOf(prog) { return table[prog] !== undefined ? table[prog] : prog; }
    function installHint(prog) {
        if (note[prog] !== undefined) return note[prog];
        const p = packageOf(prog);
        return p === "" ? "" : installPrefix + p;
    }
    // one install line for a list of programs (duplicates and programs without a package left out)
    function installCommand(list) {
        const seen = {}, out = [];
        for (const prog of list) {
            if (note[prog] !== undefined) continue;
            const p = packageOf(prog);
            if (p !== "" && !seen[p]) { seen[p] = true; out.push(p); }
        }
        return out.length ? installPrefix + out.join(" ") : "";
    }

    property bool checked: false          // the start-up check has finished
    property var missing: []              // required programs not found
    property var missingOptional: []
    property bool noLocker: false
    function recheck() { if (!probe.running) probe.running = true; }       // Settings > System > Diagnostics > Check again

    Process {
        id: probe
        running: true
        command: ["sh", "-c", [
            "for m in apt dnf pacman; do command -v $m >/dev/null 2>&1 && { echo \"P:$m\"; break; }; done",
            "for t in " + root.required.join(" ") + "; do command -v $t >/dev/null 2>&1 || echo \"R:$t\"; done",
            "for t in " + root.optional.join(" ") + "; do command -v $t >/dev/null 2>&1 || echo \"O:$t\"; done",
            "for t in " + root.lockers.join(" ") + "; do command -v $t >/dev/null 2>&1 && exit 0; done; echo L:none"
        ].join("\n")]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").map(s => s.trim()).filter(s => s !== "");
                const pm = lines.find(l => l.startsWith("P:"));
                root.manager = pm ? pm.slice(2) : "apt";
                root.missing = lines.filter(l => l.startsWith("R:")).map(l => l.slice(2));
                root.missingOptional = lines.filter(l => l.startsWith("O:")).map(l => l.slice(2));
                // Wayland: the built-in lock screen needs no external locker; X11: one is the fallback if the bar dies while locked
                root.noLocker = (Session.isDwm || !Settings.lockBuiltin) && lines.indexOf("L:none") >= 0;
                root.checked = true;
                if (root.missing.length > 0 || root.noLocker) {
                    console.warn("victoria-shell: missing programs:", root.missing.join(", "), root.noLocker ? "(no screen locker)" : "");
                    warn.start();
                }
                if (root.missingOptional.length > 0)
                    console.warn("victoria-shell: optional programs not found:", root.missingOptional.join(", "));
            }
        }
    }
    Timer {                                // wait until the notification server is up
        id: warn
        interval: 4000
        onTriggered: {
            const what = root.missing.concat(root.noLocker ? ["a screen locker"] : []).join(", ");
            Quickshell.execDetached(["notify-send", "-a", "victoria-shell", "-u", "critical",
                                     "Missing programs", "Some shell features will not work: " + what]);
        }
    }
}
