pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../lib/dwmparse.js" as DwmParse
import "../core"

// dwm's own config.h, read (never written) for the dwm pages of the settings window and for the hotkeys cheat sheet.
//
//   * Where it looks:  Config.dwmConfigH, then the usual places for a dwm source folder (~/.config/dwm, ~/.local/src/dwm,
//     ~/src/dwm, ~/dwm ...), and last the copy that ships with this config (dwm/config.h, marked "snapshot").
//   * Shortcuts, mouse buttons, window rules, layouts, scratchpads and the plain numbers (border, gaps ...) are compiled into
//     dwm, so they are shown here but changed by editing config.h and rebuilding (the Shortcuts page has the buttons for that).
Singleton {
    id: root

    property string raw: ""
    property string path: ""
    property bool loaded: false
    property bool missing: false
    readonly property bool snapshot: path !== "" && path === Quickshell.shellPath("dwm/config.h")

    readonly property var data: loaded && !missing ? DwmParse.parse(raw) : ({ vars: {}, strs: {}, nums: {}, keys: [], buttons: [], rules: [], layouts: [], scratchpads: [], tags: [], autostart: [] })

    readonly property var candidates: {
        const h = Quickshell.env("HOME");
        const list = [];
        if (Config.dwmConfigH !== "") list.push(Config.dwmConfigH.replace(/^~/, h));
        list.push(h + "/.config/dwm/config.h", h + "/.local/src/dwm/config.h", h + "/.local/src/suckless/dwm/config.h",
                  h + "/src/dwm/config.h", h + "/dwm/config.h", h + "/.config/suckless/dwm/config.h",
                  "/usr/local/src/dwm/config.h", "/usr/src/dwm/config.h", Quickshell.shellPath("dwm/config.h"));
        return list;
    }

    function reload() { if (!reader.running) reader.running = true; }

    Process {
        id: reader
        command: ["sh", "-c", 'for f in "$@"; do [ -r "$f" ] && { printf "#PATH %s\\n" "$f"; cat "$f"; exit 0; }; done; echo "#MISSING"', "sh"].concat(root.candidates)
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.indexOf("#MISSING") === 0) { root.missing = true; root.raw = ""; root.path = ""; }
                else {
                    const nl = text.indexOf("\n");
                    root.path = text.slice(6, nl);
                    root.raw = text.slice(nl + 1);
                    root.missing = false;
                }
                root.loaded = true;
            }
        }
    }
    Component.onCompleted: if (Session.isDwm) reload()

    // ------------------------------------------------------------------ layouts
    readonly property var layoutFns: data.layouts.map(l => l.fn)
    readonly property var layoutTable: ({
        "dwindle": { id: "dwindle", label: "Dwindle" }, "tile": { id: "tile", label: "Tile" }, "monocle": { id: "monocle", label: "Monocle" },
        "NULL": { id: "floating", label: "Floating" }, "spiral": { id: "spiral", label: "Spiral" }, "i3layout": { id: "i3", label: "i3 style" },
        "grid": { id: "grid", label: "Grid" }, "gaplessgrid": { id: "grid", label: "Grid" }, "deck": { id: "deck", label: "Deck" },
        "bstack": { id: "bstack", label: "Bottom stack" }, "bstackhoriz": { id: "bstack", label: "Bottom stack (rows)" },
        "centeredmaster": { id: "centered", label: "Centered master" }, "centeredfloatingmaster": { id: "centered", label: "Centered floating master" },
        "fibonacci": { id: "spiral", label: "Fibonacci" }
    })
    function layoutNameFor(fn, i) {
        if (layoutTable[fn]) return layoutTable[fn];
        if (fn === "") return { id: "layout" + i, label: "Layout " + (i + 1) };
        return { id: fn, label: fn.charAt(0).toUpperCase() + fn.slice(1) };
    }
    // the symbol of layouts[n] for a "setlayout &layouts[n]" key
    function layoutLabel(n) {
        const l = data.layouts[n];
        if (!l) return "Layout " + (n + 1);
        return layoutNameFor(l.fn, n).label + "  " + l.symbol;
    }

    // ------------------------------------------------------------------ tags
    function tagGlyph(i) { return data.tags[i] || String(i + 1); }

    // ------------------------------------------------------------------ names for the shortcut list
    readonly property var terminals: ["st", "xterm", "kitty", "alacritty", "foot", "ghostty", "xfce4-terminal", "konsole", "gnome-terminal", "wezterm", "urxvt"]
    readonly property var buttonNames: ({ "Button1": "Left click", "Button2": "Middle click", "Button3": "Right click", "Button4": "Scroll up", "Button5": "Scroll down" })
    readonly property var clickNames: ({ "ClkTagBar": "on a tag", "ClkLtSymbol": "on the layout symbol", "ClkStatusText": "on the status text",
                                         "ClkWinTitle": "on the window title", "ClkClientWin": "on a window", "ClkRootWin": "on the desktop" })

    function tagNum(arg) { const m = /<<\s*(\d+)/.exec(arg); return m ? parseInt(m[1]) + 1 : 0; }
    function argNum(arg) { const m = /\.(?:i|f|ui)\s*=\s*([-+]?[\d.]+)/.exec(arg); return m ? parseFloat(m[1]) : 0; }
    function layoutIndex(arg) { const m = /layouts\s*\[\s*(\d+)\s*\]/.exec(arg); return m ? parseInt(m[1]) : -1; }

    function spawnLabel(e) {
        const cmd = e.cmd.trim();
        const words = cmd.split(/\s+/);
        const first = (words[0] || "").split("/").pop();
        if (first === "dmenu_run") return "Run dialog (dmenu)";
        if (terminals.indexOf(first) >= 0) {
            const m = /\s-e\s+(\S+)/.exec(cmd);
            if (m) return "Terminal: " + DwmHotkeys.humanize(m[1]);
            return "Terminal (" + first + ")";
        }
        return DwmHotkeys.funcLabel("spawn", cmd);
    }

    function labelFor(e) {
        const a = e.arg;
        const n = argNum(a);
        switch (e.func) {
        case "spawn": return spawnLabel(e);
        case "togglescratch": {
            const sp = data.scratchpads.find(s => s.cmdVar === e.ref);
            return "Scratchpad: " + (sp ? sp.name : DwmHotkeys.humanize(e.cmd));
        }
        case "view": { const t = tagNum(a); return t > 0 ? "View tag " + t : "Previous tag set"; }
        case "toggleview": { const t = tagNum(a); return t > 0 ? "Add tag " + t + " to the view" : "Toggle tag in view"; }
        case "tag": { const t = tagNum(a); return t > 0 ? "Move window to tag " + t : "Move window to tag"; }
        case "toggletag": { const t = tagNum(a); return t > 0 ? "Toggle window on tag " + t : "Toggle window on tag"; }
        case "shiftview": return n < 0 ? "Previous tag" : "Next tag";
        case "shifttag": return n < 0 ? "Move window to previous tag" : "Move window to next tag";
        case "shiftviewclients": return n < 0 ? "Previous tag with windows" : "Next tag with windows";
        case "focusstack": return n < 0 ? "Focus previous window" : "Focus next window";
        case "focusmon": return n < 0 ? "Focus previous monitor" : "Focus next monitor";
        case "tagmon": return n < 0 ? "Window to previous monitor" : "Window to next monitor";
        case "setmfact": return n < 0 ? "Shrink the master area" : "Grow the master area";
        case "incnmaster": return n < 0 ? "Fewer windows in master" : "More windows in master";
        case "rotatestack": return n < 0 ? "Rotate the stack up" : "Rotate the stack down";
        case "aspectresize": return n < 0 ? "Make window smaller" : "Make window bigger";
        case "setlayout": {
            const i = layoutIndex(a);
            return i >= 0 ? "Layout: " + layoutLabel(i) : "Switch back to the previous layout";
        }
        case "killclient": return "Close window";
        case "togglefloating": return "Toggle floating";
        case "togglefullscr": return "Fullscreen";
        case "togglebar": return "Show / hide the dwm bar";
        case "zoom": return "Promote to master";
        case "movemouse": return "Move window with the mouse";
        case "resizemouse": return "Resize window with the mouse";
        case "quit": return "Quit dwm";
        default: {
            const s = e.func.replace(/_/g, " ");
            return s.charAt(0).toUpperCase() + s.slice(1);
        }
        }
    }

    function sectionOf(e) {
        const f = e.func;
        if (e.key.indexOf("XF86") === 0) return "Media";
        if (f === "spawn" || f === "togglescratch") return "Apps";
        if (/^(view|toggleview|tag|toggletag|shiftview|shifttag|shiftviewclients|focusmon|tagmon)$/.test(f)) return "Workspaces";
        if (/^(setlayout|setmfact|incnmaster|rotatestack|togglebar)$/.test(f)) return "Layouts";
        if (f === "quit") return "Session";
        if (/^(focusstack|killclient|togglefloating|togglefullscr|zoom|aspectresize|movemouse|resizemouse)$/.test(f)) return "Windows";
        return "Other";
    }

    // ------------------------------------------------------------------ the list
    readonly property var sectionOrder: ["Apps", "Windows", "Layouts", "Workspaces", "Session", "Media", "Mouse", "Other"]

    // one entry per key line; rows for tags 1..N are folded into one ("View tag 1-10")
    readonly property var entries: build(data)
    function build(d) {
        const out = [];
        const runs = {};
        for (const e of d.keys) {
            const label = labelFor(e);
            const sec = sectionOf(e);
            const keyCap = DwmHotkeys.keyName(e.key);
            const tn = tagNum(e.arg);
            const fold = tn > 0 && /^(F\d+|\d)$/.test(e.key) && /^(view|toggleview|tag|toggletag)$/.test(e.func);
            if (fold) {
                const k = e.func + "|" + e.mods.join("+") + "|" + (e.key[0] === "F" ? "F" : "d");
                if (runs[k]) { runs[k].last = e; runs[k].lastKey = keyCap; runs[k].lastTag = tn; continue; }
                const row = { first: e, firstKey: keyCap, firstTag: tn, last: e, lastKey: keyCap, lastTag: tn, section: sec, mods: e.mods, func: e.func, fold: true };
                runs[k] = row;
                out.push(row);
                continue;
            }
            out.push({ fold: false, caps: e.mods.concat([keyCap]), label: label, section: sec, mods: e.mods, key: e.key, func: e.func, arg: e.arg, cmd: e.cmd, shell: e.cmdShell });
        }
        const names = { view: "View tag", toggleview: "Add tag to the view", tag: "Move window to tag", toggletag: "Toggle window on tag" };
        for (const k in runs) {
            const r = runs[k];
            r.caps = r.mods.concat([r.firstKey === r.lastKey ? r.firstKey : r.firstKey + "–" + r.lastKey]);
            r.label = names[r.func] + " " + (r.firstTag === r.lastTag ? r.firstTag : r.firstTag + "–" + r.lastTag);
            r.key = r.first.key; r.arg = r.first.arg; r.cmd = ""; r.shell = false;
        }
        // the mouse
        for (const b of d.buttons) {
            const fake = { func: b.func, arg: b.arg, cmd: "", ref: "", key: "" };
            let label = labelFor(fake);
            if (b.func === "setlayout" && layoutIndex(b.arg) < 0) label = "Toggle the layout";
            const ctx = clickNames[b.click] || b.click;
            out.push({ fold: false, caps: b.mods.concat([buttonNames[b.button] || b.button]), label: label + "  (" + ctx + ")",
                       section: "Mouse", mods: b.mods, key: b.button, func: b.func, arg: b.arg, cmd: "", shell: false });
        }
        return out;
    }

    // for HotkeysCard (the cheat sheet) and the Shortcuts page:  [{ title, rows: [{ caps, label, ... }] }]
    function grouped(query) {
        const q = String(query || "").trim().toLowerCase();
        const by = {};
        for (const e of entries) {
            if (q !== "" && e.label.toLowerCase().indexOf(q) < 0 && e.caps.join(" ").toLowerCase().indexOf(q) < 0
                && (e.cmd || "").toLowerCase().indexOf(q) < 0) continue;
            (by[e.section] = by[e.section] || []).push(e);
        }
        return sectionOrder.filter(s => by[s] && by[s].length > 0).map(s => ({ title: s, rows: by[s] }));
    }
    readonly property var sections: grouped("")

    // two entries on the same keys (a mistake in config.h that dwm silently accepts: the first one wins)
    readonly property var duplicates: {
        const seen = {}, dup = [];
        for (const e of data.keys) {
            const sig = e.mods.join("+") + "|" + e.key;
            if (seen[sig]) dup.push({ caps: e.mods.concat([DwmHotkeys.keyName(e.key)]), first: labelFor(seen[sig]), second: labelFor(e) });
            else seen[sig] = e;
        }
        return dup;
    }

    // ------------------------------------------------------------------ window rules (config.h  rules[])
    // [{ cls, tag (0-based, -1 = none), floating, ... }]  grouped by tag for the Tags page
    readonly property var rules: data.rules
    function rulesForTag(i) { return data.rules.filter(r => r.tag === i); }
    readonly property var floatingRules: data.rules.filter(r => r.floating)
    // the rule that applies to a window class (what dwm does when it opens)
    function ruleFor(cls) { return data.rules.find(r => r.cls !== "" && cls.indexOf(r.cls) >= 0) || null; }

    // ------------------------------------------------------------------ compiled settings
    function num(name, def) { const v = data.nums[name]; return v === undefined ? def : v; }
}
