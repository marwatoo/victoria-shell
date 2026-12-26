pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Reads the mango config (Config.mangoConfig, `source=` files included) and turns the
// bind= / mousebind= / axisbind= / gesturebind= lines into a cheat sheet for HotkeysCard.qml
// (same idea as hotkeys.py for dwm).
Singleton {
    id: root

    property string raw: ""
    property bool loaded: false
    readonly property var sections: loaded ? parse(raw) : []
    readonly property bool missing: loaded && /^#MISSING /.test(raw)

    function reload() { reader.running = true; }

    // prints the file, replacing every `source=path` line by that file's content (max 6 levels deep)
    readonly property string script: [
        'inc() {',
        '  [ "${2:-0}" -gt 6 ] && return',
        '  [ -r "$1" ] || { echo "#MISSING $1"; return; }',
        '  while IFS= read -r l || [ -n "$l" ]; do',
        '    case "$l" in',
        '      source=*|"source ="*|"source = "*)',
        '        p=${l#*=}; p=$(printf %s "$p" | sed "s/^[[:space:]]*//;s/[[:space:]]*$//")',
        '        case "$p" in "~"*) p="$HOME${p#"~"}";; /*) ;; *) p="$(dirname "$1")/$p";; esac',
        '        inc "$p" $(( ${2:-0} + 1 ));;',
        '      *) printf "%s\\n" "$l";;',
        '    esac',
        '  done < "$1"',
        '}',
        'inc "$1" 0'
    ].join("\n")

    Process {
        id: reader
        command: ["sh", "-c", root.script, "sh", Config.mangoConfig]
        stdout: StdioCollector {
            onStreamFinished: { root.raw = text; root.loaded = true; }
        }
    }

    // ------------------------------------------------------------------ parsing
    readonly property var modOrder: ["Super", "Ctrl", "Alt", "Shift"]
    readonly property var modNames: ({ "SUPER": "Super", "LOGO": "Super", "WIN": "Super", "MOD4": "Super",
                                       "ALT": "Alt", "MOD1": "Alt", "CTRL": "Ctrl", "CONTROL": "Ctrl", "SHIFT": "Shift" })
    // What is drawn on a key cap. The names above ("Super"...) stay the internal ones (sorting, search, the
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
    readonly property var buttons: ({ "btn_left": "Left click", "btn_right": "Right click", "btn_middle": "Middle click",
                                      "btn_side": "Side button", "btn_extra": "Extra button" })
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
    readonly property var funcLabels: ({
        "killclient": "Close window", "togglefloating": "Toggle floating", "togglefullscreen": "Fullscreen",
        "togglemaximizescreen": "Maximize", "togglefakefullscreen": "Fake fullscreen", "toggleglobal": "Pin to all tags",
        "minimized": "Minimize window", "restore_minimized": "Restore minimized", "toggleoverview": "Overview",
        "zoom": "Promote to master", "switch_layout": "Cycle layout", "quit": "Quit mango", "reload_config": "Reload config",
        "viewtoleft": "Previous tag", "viewtoright": "Next tag", "tagtoleft": "Window to previous tag",
        "tagtoright": "Window to next tag", "viewtoleft_have_client": "Previous tag with windows",
        "viewtoright_have_client": "Next tag with windows", "toggle_scratchpad": "Scratchpad",
        "togglegaps": "Toggle gaps", "incgaps": "Change gaps", "incnmaster": "Master count", "setmfact": "Master size",
        "exchange_client": "Swap window", "exchange_stack_client": "Swap with stack", "focusmon": "Focus monitor",
        "tagmon": "Window to monitor", "movewin": "Move window", "resizewin": "Resize window",
        "smartmovewin": "Move window (smart)", "smartresizewin": "Resize window (smart)", "toggleview": "Toggle tag in view",
        "toggletag": "Toggle window on tag", "setlayout": "Set layout", "centerwin": "Center window",
        "disable_monitor": "Disable monitor", "enable_monitor": "Enable monitor", "toggle_monitor": "Toggle monitor",
        "movecursor": "Move cursor", "moveresize": "Drag to move / resize window", "setkeymode": "Key mode", "canvas_pan": "Pan canvas"
    })

    function splitN(s, n) {
        const out = [];
        let rest = s;
        for (let i = 0; i < n - 1; i++) {
            const c = rest.indexOf(",");
            if (c < 0) break;
            out.push(rest.slice(0, c).trim());
            rest = rest.slice(c + 1);
        }
        out.push(rest.trim());
        return out;
    }

    function parseMods(s) {
        const set = {};
        for (const t of s.split(/[+\s]+/)) {
            const n = modNames[t.toUpperCase()];
            if (n) set[n] = true;
        }
        return modOrder.filter(m => set[m]);
    }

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

    function funcLabel(func, args) {
        const f = func.toLowerCase();
        const a = args.trim();
        if (f === "spawn" || f === "spawn_shell" || f === "spawn_on_empty") {
            for (const al of Config.hotkeyAliases) if (a.indexOf(al[0]) >= 0) return al[1];
            let m = a.match(/ipc call panel toggle (\w+)/);
            if (m) return panelLabels[m[1]] || ("Panel " + m[1]);
            m = a.match(/ipc call (\w+) (\w+)/);
            if (m) return ipcLabels[m[1] + " " + m[2]] || (m[1] + " " + m[2]);
            return humanize(a);
        }
        const parts = a === "" ? [] : a.split(",").map(s => s.trim());
        const dir = (parts[0] || "").toLowerCase();
        if (f === "focusstack") return dir === "prev" ? "Focus previous window" : "Focus next window";
        if (f === "focusdir") return "Focus " + dir;
        if (f === "view") return "View tag " + (parts[0] || "");
        if (f === "tag") return "Move window to tag " + (parts[0] || "");
        if (f === "toggleview") return "Toggle tag " + (parts[0] || "") + " in view";
        if (f === "toggletag") return "Toggle window on tag " + (parts[0] || "");
        if (f === "setlayout") return "Layout: " + (parts[0] || "");
        if (f === "exchange_client") return "Swap window " + dir;
        if (f === "movewin" || f === "resizewin" || f === "smartmovewin" || f === "smartresizewin")
            return funcLabels[f] + (parts.length ? " (" + parts.join(", ") + ")" : "");
        if (funcLabels[f]) return funcLabels[f];
        const s = f.replace(/_/g, " ");
        return s.charAt(0).toUpperCase() + s.slice(1) + (a !== "" ? " " + a : "");
    }

    function sectionOf(func, isXf86, isMouse) {
        const f = func.toLowerCase();
        if (isXf86) return "Media";
        if (isMouse) return "Mouse";
        if (f.indexOf("spawn") === 0) return "Apps";
        if (/^(view|tag|toggleview|toggletag|viewto|tagto)/.test(f)) return "Workspaces";
        if (/layout|mfact|nmaster|gaps/.test(f)) return "Layouts";
        if (/^(quit|reload_config|setkeymode|disable_monitor|enable_monitor|toggle_monitor)/.test(f)) return "Session";
        if (/focus|exchange|kill|float|fullscreen|maximize|minimized|zoom|movewin|resizewin|smart|scratchpad|global|overview|center|cursor|canvas/.test(f))
            return "Windows";
        return "Other";
    }

    function parse(text) {
        const order = ["Apps", "Windows", "Layouts", "Workspaces", "Session", "Media", "Mouse", "Other"];
        const bySec = {};
        for (const s of order) bySec[s] = [];
        const runs = {};                      // collapse view/tag 1..9 into one row
        for (const raw of text.split("\n")) {
            const line = raw.trim();
            if (line === "" || line[0] === "#") continue;
            const m = line.match(/^(bind\w*|mousebind\w*|axisbind\w*|gesturebind\w*)\s*=\s*(.*)$/i);
            if (!m) continue;
            const kind = m[1].toLowerCase();
            const rest = m[2];
            let mods, keyCap, func, args, isMouse = false, isX = false;
            if (kind.indexOf("gesturebind") === 0) {
                const p = splitN(rest, 5);
                mods = parseMods(p[0]);
                keyCap = "swipe " + p[1] + " ×" + p[2];
                func = p[3] || ""; args = p[4] || "";
                isMouse = true;
            } else {
                const p = splitN(rest, 4);
                mods = parseMods(p[0]);
                func = p[2] || ""; args = p[3] || "";
                if (kind.indexOf("mousebind") === 0) { keyCap = buttons[p[1].toLowerCase()] || p[1]; isMouse = true; }
                else if (kind.indexOf("axisbind") === 0) {
                    keyCap = "Scroll " + p[1].charAt(0).toUpperCase() + p[1].slice(1).toLowerCase(); isMouse = true;
                }
                else { keyCap = keyName(p[1]); isX = p[1].indexOf("XF86") === 0; }
            }
            if (func === "") continue;
            const label = funcLabel(func, args);
            const sec = sectionOf(func, isX, isMouse);
            const f = func.toLowerCase();
            const digit = !isMouse && /^[0-9]$/.test(keyCap);
            if (digit && /^(view|tag|toggleview|toggletag)$/.test(f)) {
                const key = f + "|" + mods.join("+");
                if (runs[key]) { runs[key].last = keyCap; continue; }
                const row = { caps: mods.concat([keyCap]), label: label, section: sec, first: keyCap, last: keyCap, f: f, mods: mods };
                runs[key] = row;
                bySec[sec].push(row);
                continue;
            }
            bySec[sec].push({ caps: mods.concat([keyCap]), label: label, section: sec });
        }
        // finish the collapsed rows: "View tag 1-9"
        for (const key in runs) {
            const r = runs[key];
            if (r.first === r.last) continue;
            const names = { view: "View tag", tag: "Move window to tag", toggleview: "Toggle tag in view", toggletag: "Toggle window on tag" };
            r.caps = r.mods.concat([r.first + "–" + r.last]);
            r.label = names[r.f] + " " + r.first + "–" + r.last;
        }
        return order.filter(s => bySec[s].length > 0).map(s => ({ title: s, rows: bySec[s] }));
    }
}
