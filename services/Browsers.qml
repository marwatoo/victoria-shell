pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Web browser list + launcher backend for BrowsersCard.qml (same logic as browsers.py).
// Browsers come from the .desktop files (DesktopEntries, category WebBrowser) and from well-known
// browser binaries found on PATH. Last-used / launch counts are kept in browsers.json (state folder).
Singleton {
    id: root

    // ---- settings
    readonly property var known: ["firefox", "firefox-esr", "librewolf", "floorp", "zen-browser", "zen",
        "chromium", "chromium-browser", "google-chrome-stable", "google-chrome", "brave", "brave-browser",
        "vivaldi", "vivaldi-stable", "opera", "microsoft-edge-stable", "microsoft-edge", "ungoogled-chromium",
        "qutebrowser", "epiphany", "falkon", "midori", "luakit", "nyxt", "surf", "badwolf", "netsurf", "min",
        "lynx", "links", "elinks", "w3m", "browsh"]
    readonly property var terminalBrowsers: ["lynx", "links", "elinks", "w3m", "browsh"]
    // flags that open a private window when the .desktop file has no such action
    readonly property var privateFlags: [
        ["firefox", ["--private-window"]], ["librewolf", ["--private-window"]], ["floorp", ["--private-window"]],
        ["zen", ["--private-window"]], ["waterfox", ["--private-window"]], ["edge", ["--inprivate"]],
        ["opera", ["--private"]], ["qutebrowser", ["--set", "content.private_browsing", "true"]],
        ["chrom", ["--incognito"]], ["chrome", ["--incognito"]], ["brave", ["--incognito"]],
        ["vivaldi", ["--incognito"]]
    ]

    // ---- state
    property var stats: ({})            // id -> {last, count}
    property string defaultId: ""       // e.g. "firefox"
    property var pathFound: []          // [{name, real}] binaries found on PATH
    property string pendingUrl: ""      // set by `qs ipc call browsers open <url>`
    property string status: ""          // result of the last "make default"

    readonly property var list: build()

    // ------------------------------------------------------------------ shell-ish helpers
    function shsplit(s) {
        const out = [];
        let cur = "", q = "", has = false;
        for (let i = 0; i < s.length; i++) {
            const c = s[i];
            if (q !== "") {
                if (c === q) q = "";
                else if (c === "\\" && q === '"' && i + 1 < s.length) cur += s[++i];
                else cur += c;
            } else if (c === '"' || c === "'") { q = c; has = true; }
            else if (c === "\\" && i + 1 < s.length) { cur += s[++i]; has = true; }
            else if (/\s/.test(c)) { if (cur !== "" || has) { out.push(cur); cur = ""; has = false; } }
            else cur += c;
        }
        if (cur !== "" || has) out.push(cur);
        return out;
    }

    // expand a .desktop Exec= line (field codes) into an argv list
    function argv(exec, url) {
        const out = [];
        let used = false;
        for (const t of shsplit(exec)) {
            if (t === "@@u" || t === "@@f" || t === "@@") continue;          // flatpak url markers
            if (t === "%u" || t === "%U" || t === "%f" || t === "%F") {
                if (url !== "") { out.push(url); used = true; }
                continue;
            }
            const embedded = /%[uUfF]/.test(t);
            const t2 = t.replace(/%%/g, "\u0000").replace(/%[uUfF]/g, () => url)
                        .replace(/%[dDnNickvm]/g, "").replace(/\u0000/g, "%");
            if (embedded) { if (url === "") continue; used = true; }
            if (t2 !== "") out.push(t2);
        }
        if (url !== "" && !used) out.push(url);
        return out;
    }

    function launcherName(exec) {
        for (const t of shsplit(exec)) {
            if (t === "env" || (/^[A-Za-z_][A-Za-z0-9_]*=/.test(t))) continue;
            return t.split("/").pop();
        }
        return "";
    }

    function normaliseUrl(u) {
        u = u.trim();
        if (u === "") return "";
        if (/^[a-zA-Z][a-zA-Z0-9+.\-]*:/.test(u) && !/^[\w.\-]+:\d+/.test(u)) return u;
        if (u.indexOf(" ") >= 0 || (u.indexOf(".") < 0 && u.indexOf("/") < 0 && u.indexOf("localhost") < 0)) return u;
        return "https://" + u;
    }
    // does the text typed in the card look like an address (not a browser name)?
    function looksUrl(t) {
        t = t.trim();
        if (t === "" || t.indexOf(" ") >= 0) return false;
        return /^[a-zA-Z][a-zA-Z0-9+.\-]*:\/\//.test(t) || /^www\./i.test(t) || /^[\w\-]+(\.[\w\-]+)+(:\d+)?(\/|$)/.test(t)
               || /^localhost(:\d+)?(\/|$)/.test(t);
    }

    function privateOf(exec, name, actions) {
        for (const a of actions) {
            const blob = ((a.id || "") + " " + (a.name || "")).toLowerCase();
            if (/private|incognito|inprivate/.test(blob) && a.exec) return { exec: a.exec, note: a.name };
        }
        const probe = (launcherName(exec) + " " + name).toLowerCase();
        for (const pf of privateFlags) {
            if (probe.indexOf(pf[0]) < 0) continue;
            const toks = shsplit(exec);
            let at = toks.findIndex(t => t.startsWith("%") || t.startsWith("@@"));
            if (at < 0) at = toks.length;
            toks.splice(at, 0, ...pf[1]);
            return { exec: toks.map(t => /^[\w@%+=:,.\/-]+$/.test(t) ? t : "'" + t.replace(/'/g, "'\\''") + "'").join(" "),
                     note: pf[1].join(" ") };
        }
        return { exec: "", note: "" };
    }

    // ------------------------------------------------------------------ the list
    function build() {
        const out = [];
        const names = {};
        const dup = {};
        let haystack = "";
        const apps = DesktopEntries.applications.values;
        for (let i = 0; i < apps.length; i++) {
            const e = apps[i];
            if (e.noDisplay) continue;
            if (Array.from(e.categories || []).indexOf("WebBrowser") < 0) continue;
            const exec = e.execString || (e.command ? e.command.join(" ") : "");
            if (exec === "") continue;
            const acts = [];
            const ea = e.actions || [];
            for (let j = 0; j < ea.length; j++) acts.push({ id: ea[j].id || "", name: ea[j].name || "", exec: ea[j].execString || "" });
            const p = privateOf(exec, e.name || "", acts);
            const ln = launcherName(exec);
            // the same browser can be listed twice (system + user .desktop file, or two ids): keep the first
            const dkey = (e.name || "").toLowerCase() + "|" + ln;
            if (dup[dkey]) continue;
            dup[dkey] = true;
            names[ln] = true;
            haystack += " " + (e.name || "").toLowerCase() + " " + ln.toLowerCase() + " " + (e.id || "").toLowerCase();
            out.push({ id: e.id, name: e.name, comment: e.genericName || e.comment || "", exec: exec, icon: e.icon || "",
                       terminal: !!e.runInTerminal || terminalBrowsers.indexOf(ln) >= 0,
                       privateExec: p.exec, privateNote: p.note, source: "desktop" });
        }
        const seen = {};
        for (const f of pathFound) {
            if (names[f.name] || seen[f.real]) continue;
            // a binary whose first word ("brave" of brave-browser, "google" of google-chrome-stable) already
            // appears in a .desktop browser is that same browser
            if (f.name.split("-")[0].length >= 3 && haystack.indexOf(f.name.split("-")[0]) >= 0) continue;
            seen[f.real] = true;
            const nice = f.name.replace(/-/g, " ").replace(/\b\w/g, c => c.toUpperCase());
            const p = privateOf(f.name, nice, []);
            out.push({ id: "bin:" + f.name, name: nice, comment: "found on PATH", exec: f.name, icon: "",
                       terminal: terminalBrowsers.indexOf(f.name) >= 0,
                       privateExec: p.exec, privateNote: p.note, source: "path" });
        }
        for (const b of out) {
            b.isDefault = b.source === "desktop" && defaultId !== "" && b.id.replace(/\.desktop$/, "") === defaultId;
            const s = stats[b.id] || {};
            b.last = s.last || 0;
            b.count = s.count || 0;
        }
        out.sort((a, b) => (b.last - a.last) || ((b.isDefault ? 1 : 0) - (a.isDefault ? 1 : 0)) || a.name.localeCompare(b.name));
        return out;
    }

    // ------------------------------------------------------------------ actions
    function command(b, url, priv) {
        const ex = priv ? b.privateExec : b.exec;
        if (!ex) return [];
        let a = argv(ex, normaliseUrl(url));
        if (a.length > 0 && b.terminal) a = Config.terminal.concat(a);
        return a;
    }

    // returns "" on success, else an error message
    function launch(b, url, priv) {
        if (priv && !b.privateExec) return b.name + " has no private-window option";
        const a = command(b, url, priv);
        if (a.length === 0) return "nothing to run";
        const s = Object.assign({}, stats);
        s[b.id] = { last: Math.floor(Date.now() / 1000), count: ((stats[b.id] || {}).count || 0) + 1 };
        stats = s;
        statsFile.save(stats);
        Quickshell.execDetached(a);
        return "";
    }

    function setDefault(b) {
        if (b.source !== "desktop") { status = "only .desktop browsers can be made the default"; return; }
        setProc.target = b.id.replace(/\.desktop$/, "");
        setProc.command = ["xdg-settings", "set", "default-web-browser", setProc.target + ".desktop"];
        setProc.running = true;
    }

    function refresh() { defProc.running = true; }

    // ------------------------------------------------------------------ plumbing
    StateFile {
        id: statsFile
        name: "browsers.json"
        onLoaded: { try { root.stats = JSON.parse(text()); } catch (e) { } }
    }

    // binaries on PATH: "name<TAB>real path"
    Process {
        running: true
        command: ["sh", "-c", "for t in " + root.known.join(" ")
                  + '; do p=$(command -v "$t") && printf "%s\\t%s\\n" "$t" "$(readlink -f "$p")"; done']
        stdout: StdioCollector {
            onStreamFinished: {
                root.pathFound = text.split("\n").filter(l => l.indexOf("\t") > 0).map(l => {
                    const c = l.split("\t");
                    return { name: c[0], real: c[1] };
                });
            }
        }
    }
    Process {
        id: defProc
        running: true
        command: ["sh", "-c", "xdg-settings get default-web-browser 2>/dev/null || xdg-mime query default x-scheme-handler/http 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: root.defaultId = text.trim().split("\n")[0].replace(/\.desktop$/, "")
        }
    }
    Process {
        id: setProc
        property string target: ""
        onExited: code => {
            root.status = code === 0 ? "default browser is now " + target : "xdg-settings failed";
            root.refresh();
        }
    }
}
