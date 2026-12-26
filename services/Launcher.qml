pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Application launcher backend: installed .desktop apps, search / ranking, usage counts.
// Open it with:  qs ipc call launcher toggle     (bind it in dwm's config.h, or in the mango config)
Singleton {
    id: root

    // Edit to match your setup: how apps with Terminal=true are started
    property var terminal: Config.terminal

    property var usage: ({})          // desktop entry id -> times launched (more used = higher in the list)

    readonly property var apps: DesktopEntries.applications.values.filter(e => !e.noDisplay)

    StateFile {
        id: usageFile
        name: "launcher.json"
        onLoaded: {
            try { root.usage = JSON.parse(text()); } catch (e) { }
        }
    }

    function save() { usageFile.save(usage); }
    function bump(id) {
        const u = Object.assign({}, usage);
        u[id] = (u[id] || 0) + 1;
        usage = u;
        save();
    }

    // every word of the query has to match; name matches count most
    function score(e, toks) {
        const name = (e.name || "").toLowerCase();
        const gen = (e.genericName || "").toLowerCase();
        const com = (e.comment || "").toLowerCase();
        const id = (e.id || "").toLowerCase();
        const kw = Array.from(e.keywords || []).join(" ").toLowerCase();
        let total = 0;
        for (const t of toks) {
            let s;
            if (name.startsWith(t)) s = 100;
            else if (name.split(/[\s\-_.]+/).some(w => w.startsWith(t))) s = 80;
            else if (name.includes(t)) s = 60;
            else if (id.includes(t)) s = 45;
            else if (gen.includes(t) || kw.includes(t)) s = 40;
            else if (com.includes(t)) s = 20;
            else return -1;
            total += s;
        }
        return total;
    }

    // "Firefox: New Private Window" style entries: a desktop entry's own actions, searchable by name
    function actionEntry(e, a) {
        return {
            id: e.id + "#" + (a.id || a.name), name: e.name + ": " + a.name, genericName: "", comment: "",
            keywords: [], icon: a.icon || e.icon, runInTerminal: false, command: [], noDisplay: false,
            execute: () => a.execute()
        };
    }

    function search(q) {
        const toks = q.toLowerCase().split(/\s+/).filter(t => t !== "");
        const out = [];
        for (const e of apps) {
            const boost = Math.min(30, (usage[e.id] || 0) * 2);
            if (toks.length === 0) { out.push({ e: e, s: boost }); continue; }
            const s = score(e, toks);
            if (s >= 0) out.push({ e: e, s: s + boost });
            const acts = e.actions;
            for (let i = 0; acts && i < acts.length; i++) {
                const ae = actionEntry(e, acts[i]);
                const as = score(ae, toks);
                if (as >= 0) out.push({ e: ae, s: as - 5 + boost });      // just under the app itself
            }
        }
        out.sort((a, b) => (b.s - a.s) || (a.e.name || "").localeCompare(b.e.name || ""));
        return out.slice(0, 60).map(o => o.e);
    }

    // an app's icon as something IconImage can draw: theme icon, /usr/share/pixmaps, flatpak / snap, absolute path; svg or png
    function iconFor(e) {
        return Icons.path(e.icon || "", "application-x-executable");
    }

    function launch(e) {
        bump(e.id);
        Ui.close();                      // release the keyboard before the app starts
        if (e.runInTerminal === true) Quickshell.execDetached(terminal.concat(e.command));
        else e.execute();
    }
    // "=2+2*3": arithmetic only (digits, + - * / % ( ) . ^ and spaces), nothing else is ever evaluated
    function calc(expr) {
        const x = expr.replace(/\^/g, "**").trim();
        if (x === "" || !/^[0-9+\-*\/%().\s]+$/.test(x)) return "";
        try {
            const v = Function('"use strict"; return (' + x + ")")();
            return (typeof v === "number" && isFinite(v)) ? String(Math.round(v * 1e10) / 1e10) : "";
        } catch (e) { return ""; }
    }
    // "g some words": the URL of a web search from Config.webSearches, or ""
    function webUrl(q) {
        const m = q.match(/^(\S+)\s+(.+)$/);
        if (!m || !Config.webSearches[m[1]]) return "";
        return Config.webSearches[m[1]].replace("%s", encodeURIComponent(m[2].trim()));
    }
    function open(url) { Ui.close(); Quickshell.execDetached(["xdg-open", url]); }

    function run(cmd) {
        if (cmd === "") return;
        Ui.close();
        Quickshell.execDetached(["sh", "-c", cmd]);
    }

    // open on the focused monitor
    function toggleUi() { Ui.toggle("launcher", Ui.focusedScreen()); }
}
