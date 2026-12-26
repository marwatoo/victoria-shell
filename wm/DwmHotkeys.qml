pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Names and key-cap labels for the shortcut lists (HotkeysCard.qml, the dwm Shortcuts page). The shortcuts themselves are read
// from your dwm config.h by DwmKeys.qml.
Singleton {
    id: root

    readonly property bool loaded: DwmKeys.loaded
    readonly property var sections: DwmKeys.sections
    readonly property bool missing: DwmKeys.missing

    function reload() { DwmKeys.reload(); }

    // ------------------------------------------------------------------ key caps and names
    // What is drawn on a key cap. The names used by DwmKeys ("Super"...) stay the internal ones (sorting, search, the
    // modifier set); only the drawing is replaced, so "Super" can show as the Windows icon.
    // Nerd Font icons (in "JetBrainsMonoNL NFP"); delete a line to get the word back
    readonly property var capLabels: ({
        "Super": "\ue70f",                          // nf-dev-windows
        "Ctrl":  String.fromCodePoint(0xf0634),      // nf-md-apple_keyboard_control
        "Alt":   String.fromCodePoint(0xf0635),      // nf-md-apple_keyboard_option
        "Shift": String.fromCodePoint(0xf0636),      // nf-md-apple_keyboard_shift
        // laptop Fn-row keys (XF86...), keyed by the short names of the `xf86` table above
        "Vol+":     Theme.icVolHigh,
        "Vol-":     Theme.icVolLow,
        "Mute":     Theme.icVolMute,
        "MicMute":  Theme.icMicOff,
        "Bri+":     String.fromCodePoint(0xf00e0),   // nf-md-brightness_7
        "Bri-":     String.fromCodePoint(0xf00de),   // nf-md-brightness_5
        "Play":     Theme.icPlay,
        "Pause":    Theme.icPause,
        "Next":     String.fromCodePoint(0xf04ad),   // nf-md-skip_next
        "Prev":     String.fromCodePoint(0xf04ae),   // nf-md-skip_previous
        "Stop":     String.fromCodePoint(0xf04db),   // nf-md-stop
        "Power":    String.fromCodePoint(0xf0425),   // nf-md-power
        "Sleep":    String.fromCodePoint(0xf04b2)    // nf-md-sleep
    })
    function capLabel(c) { return capLabels[c] !== undefined ? capLabels[c] : c; }

    readonly property var keyNames: ({
        "Return": "Enter", "space": "Space", "Escape": "Esc", "BackSpace": "Bksp", "Left": "←", "Right": "→", "Up": "↑",
        "Down": "↓", "grave": "`", "minus": "-", "equal": "=", "comma": ",", "period": ".", "slash": "/",
        "backslash": "\\", "semicolon": ";", "apostrophe": "'", "bracketleft": "[", "bracketright": "]",
        "Prior": "PgUp", "Next": "PgDn", "Delete": "Del", "Insert": "Ins", "Print": "Print"
    })
    // XF86 keys: [label, short key name]
    readonly property var xf86: ({
        "AudioRaiseVolume": ["Volume up", "Vol+"], "AudioLowerVolume": ["Volume down", "Vol-"], "AudioMute": ["Mute", "Mute"],
        "AudioMicMute": ["Mic mute", "MicMute"], "MonBrightnessUp": ["Brightness up", "Bri+"],
        "MonBrightnessDown": ["Brightness down", "Bri-"], "AudioPlay": ["Play / pause", "Play"],
        "AudioPause": ["Pause", "Pause"], "AudioNext": ["Next track", "Next"], "AudioPrev": ["Previous track", "Prev"],
        "AudioStop": ["Stop", "Stop"], "PowerOff": ["Power button", "Power"], "Sleep": ["Sleep", "Sleep"]
    })
    // panel names for `qs ipc call panel toggle <name>`
    readonly property var panelLabels: ({
        "wifi": "Wi-Fi", "bt": "Bluetooth", "kdc": "Phone (KDE Connect)", "localsend": "LocalSend", "notifs": "Notifications", "clip": "Clipboard",
        "emoji": "Emoji Picker", "shot": "Screenshot menu", "audio": "Audio panel", "clock": "Calendar",
        "battery": "Battery panel", "media": "Media panel", "layout": "Layout menu", "brightness": "Brightness panel",
        "power": "Power menu", "launcher": "App Launcher", "browsers": "Web Browsers", "hotkeys": "Hotkeys",
        "files": "File Manager", "yt": "YouTube", "ytdl": "YouTube Download",
        "sysmon": "System monitor", "weather": "Weather"
    })
    readonly property var ipcLabels: ({
        "launcher toggle": "App Launcher", "launcher open": "App Launcher", "power toggle": "Power menu",
        "audio up": "Volume up", "audio down": "Volume down", "audio mute": "Mute", "audio micmute": "Mic mute",
        "brightness up": "Brightness up", "brightness down": "Brightness down",
        "screenshot region": "Screenshot (region)", "screenshot full": "Screenshot (full)", "screenshot record": "Screen recording",
        "nightlight toggle": "Night light", "caffeine toggle": "Keep awake", "bar toggle": "Toggle bar",
        "lock lock": "Lock screen", "brightness set": "Brightness", "yt toggle": "YouTube", "ytdl toggle": "YouTube Download", "yt play": "Play last YouTube link", "notifs dnd": "Do not disturb", "notifs clear": "Clear notifications"
    })
    function keyName(k) {
        if (k.indexOf("XF86") === 0) { const x = xf86[k.slice(4)]; return x ? x[1] : k.slice(4); }
        if (keyNames[k]) return keyNames[k];
        if (/^code:/.test(k)) return ({ "code:24": "A", "code:25": "Z", "code:38": "Q", "code:52": "W", "code:47": "M" })[k] || k;   // AZERTY key labels
        return k.length === 1 ? k.toUpperCase() : k;
    }

    function humanize(cmd) {
        let first = (cmd.trim().split(/\s+/)[0] || cmd).split("/").pop();
        first = first.replace(/\.\w+$/, "").replace(/[_\-]+/g, " ");
        return first.charAt(0).toUpperCase() + first.slice(1) || "Run command";
    }

    // a `spawn` command -> a readable name (aliases from Config.hotkeyAliases, `qs ipc call ...` lines, else the program name)
    function funcLabel(func, args) {
        const a = args.trim();
        for (const al of Config.hotkeyAliases) if (a.indexOf(al[0]) >= 0) return al[1];
        let m = a.match(/ipc call panel toggle (\w+)/);
        if (m) return panelLabels[m[1]] || ("Panel " + m[1]);
        m = a.match(/ipc call (\w+) (\w+)/);
        if (m) return ipcLabels[m[1] + " " + m[2]] || (m[1] + " " + m[2]);
        return humanize(a);
    }
}
