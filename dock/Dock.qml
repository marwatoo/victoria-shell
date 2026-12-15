pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../services"
import "../wm"

// The dock's data (the window is DockWindow.qml, one per monitor; options: Settings > Dock).
//   items  = pinned apps (Settings.dockPinned, in order) + running apps that are not pinned.
//            { key, id, entry, name, icon, pinned, windows: [Toplevels.list entry], count, active }
// Running windows come from dwm (Toplevels.qml: the client lists of `dwm-msg get_monitors`, class and title from xprop).
// If dwm-msg does not answer, the dock still works as a launcher.
// Key bindings:  qs ipc call dock toggle | on | off
Singleton {
    id: root

    readonly property bool ready: true          // shell.qml touches this so the dock exists from the start

    // ---------------------------------------------------------------- installed apps
    readonly property var tables: {
        const byId = {}, byClass = {}, byName = {};
        const list = Launcher.apps;
        for (let i = 0; i < list.length; i++) {
            const e = list[i];
            const id = String(e.id || "").toLowerCase();
            if (id !== "") byId[id] = e;
            const sc = String(e.startupClass || "").toLowerCase();
            if (sc !== "" && !byClass[sc]) byClass[sc] = e;
            const nm = String(e.name || "").toLowerCase();
            if (nm !== "" && !byName[nm]) byName[nm] = e;
        }
        return { byId: byId, byClass: byClass, byName: byName };
    }

    function entryById(id) { return tables.byId[String(id || "").toLowerCase()] || null; }

    // the desktop entry that belongs to a window's app id ("firefox", "org.mozilla.firefox", "Alacritty"...)
    // X11: the window class ("Firefox", "Alacritty") first, then its instance name ("Navigator", "alacritty")
    function entryForAppId(appId, instance) {
        return lookupOne(appId) || (instance && String(instance).toLowerCase() !== String(appId || "").toLowerCase() ? lookupOne(instance) : null);
    }
    function lookupOne(name) {
        const a = String(name || "").toLowerCase();
        if (a === "") return null;
        const t = tables;
        if (t.byId[a]) return t.byId[a];
        if (t.byClass[a]) return t.byClass[a];
        for (const id in t.byId) if (id.endsWith("." + a) || a.endsWith("." + id)) return t.byId[id];
        if (t.byName[a]) return t.byName[a];
        if (typeof DesktopEntries.heuristicLookup === "function") {
            const h = DesktopEntries.heuristicLookup(String(name));
            if (h) return h;
        }
        return null;
    }

    // ---------------------------------------------------------------- what the dock shows
    function make(key, id, entry, windows, pinned, appId) {
        let active = false;
        for (let i = 0; i < windows.length; i++) if (windows[i].activated) active = true;
        return {
            key: key, id: id, entry: entry, pinned: pinned, windows: windows, count: windows.length, active: active,
            name: entry ? entry.name : (appId || id),
            icon: entry ? entry.icon : (appId || id)
        };
    }

    readonly property var items: {
        const tls = Toplevels.list;
        const groups = {}, order = [];
        for (let i = 0; i < tls.length; i++) {
            const aid = tls[i].appId || "";
            if (aid === "") continue;
            const e = entryForAppId(aid, tls[i].instance);
            const key = e ? String(e.id).toLowerCase() : "w:" + aid.toLowerCase();
            if (!groups[key]) { groups[key] = { entry: e, appId: aid, windows: [] }; order.push(key); }
            groups[key].windows.push(tls[i]);
        }
        const out = [], used = {};
        const pins = Settings.dockPinned || [];
        for (let i = 0; i < pins.length; i++) {
            const key = String(pins[i]).toLowerCase();
            if (used[key]) continue;
            used[key] = true;
            const g = groups[key];
            out.push(make(key, String(pins[i]), entryById(pins[i]), g ? g.windows : [], true, ""));
        }
        if (Settings.dockShowRunning)
            for (let i = 0; i < order.length; i++) {
                const key = order[i];
                if (used[key]) continue;
                const g = groups[key];
                out.push(make(key, g.entry ? String(g.entry.id) : "", g.entry, g.windows, false, g.appId));
            }
        return out;
    }

    function itemByKey(key) {
        const l = items;
        for (let i = 0; i < l.length; i++) if (l[i].key === key) return l[i];
        return null;
    }

    // are there windows on the tags shown on this monitor? (the "hide when a window is open" mode)
    function busy(screenName) {
        const o = Wm.forOutput(screenName);
        const tags = o && o.tags ? o.tags : [];
        for (let i = 0; i < tags.length; i++)
            if (tags[i] && (tags[i].state & 1) && tags[i].clients > 0) return true;
        return false;
    }

    // ---------------------------------------------------------------- starting apps (the icon bounces until its window shows up)
    property var launching: ({})
    function isLaunching(key) { return launching[key] !== undefined; }
    function markLaunching(key) {
        const m = Object.assign({}, launching);
        m[key] = Date.now();
        launching = m;
        launchTimer.start();
    }
    Timer {
        id: launchTimer
        interval: 700
        repeat: true
        onTriggered: {
            const m = {};
            let any = false;
            const now = Date.now();
            for (const k in root.launching) {
                const it = root.itemByKey(k);
                if (now - root.launching[k] < 10000 && !(it && it.count > 0)) { m[k] = root.launching[k]; any = true; }
            }
            root.launching = m;
            if (!any) stop();
        }
    }

    function runEntry(e) {
        if (!e) return;
        if (e.runInTerminal === true) Quickshell.execDetached(Config.terminal.concat(e.command));
        else e.execute();
    }
    function newWindow(it) {
        if (!it || !it.entry) return;
        if (Settings.dockBounce) markLaunching(it.key);
        Launcher.bump(it.entry.id);
        runEntry(it.entry);
    }
    // click: start it, or bring its window forward (several windows: the next one each click)
    function activate(it) {
        if (!it) return;
        const w = it.windows;
        if (w.length === 0) { newWindow(it); return; }
        let at = -1;
        for (let i = 0; i < w.length; i++) if (w[i].activated) { at = i; break; }
        Toplevels.activate(w[(at + 1) % w.length]);
    }
    function closeWindows(it) {
        if (!it) return;
        Toplevels.closeAll(it.windows);
    }

    // ---------------------------------------------------------------- pinned apps
    function pinnedList() { return (Settings.dockPinned || []).slice(); }
    function isPinned(id) {
        const l = pinnedList(), want = String(id || "").toLowerCase();
        for (let i = 0; i < l.length; i++) if (String(l[i]).toLowerCase() === want) return true;
        return false;
    }
    function pin(id) {
        if (!id || isPinned(id)) return;
        const l = pinnedList();
        l.push(id);
        Settings.set("dockPinned", l);
    }
    function unpin(key) {
        Settings.set("dockPinned", pinnedList().filter(x => String(x).toLowerCase() !== String(key).toLowerCase()));
    }
    function movePinned(key, delta) {
        const l = pinnedList();
        let i = -1;
        for (let k = 0; k < l.length; k++) if (String(l[k]).toLowerCase() === String(key).toLowerCase()) i = k;
        const j = i + delta;
        if (i < 0 || j < 0 || j >= l.length) return;
        const t = l[i]; l[i] = l[j]; l[j] = t;
        Settings.set("dockPinned", l);
    }

    // ---------------------------------------------------------------- applets (trash, clock, separator)
    readonly property var appletTypes: ["trash", "clock", "separator"]
    readonly property var appletNames: ({ trash: "Trash", clock: "Clock", separator: "Separator" })
    readonly property var applets: (Settings.dockApplets || []).filter(a => appletTypes.indexOf(a) >= 0)
    function hasApplet(type) { return applets.indexOf(type) >= 0; }
    function addApplet(type) {
        if (appletTypes.indexOf(type) < 0) return;
        if (type !== "separator" && hasApplet(type)) return;          // one trash, one clock
        Settings.set("dockApplets", applets.concat([type]));
    }
    function removeApplet(i) { Settings.set("dockApplets", applets.filter((a, k) => k !== i)); }
    function moveApplet(i, delta) {
        const l = applets.slice(), j = i + delta;
        if (i < 0 || j < 0 || j >= l.length) return;
        const t = l[i]; l[i] = l[j]; l[j] = t;
        Settings.set("dockApplets", l);
    }

    // trash: full or empty, open it, empty it
    property bool trashFull: false
    function refreshTrash() { if (!trashProc.running) trashProc.running = true; }
    // xdg-open has no handler for trash:/// on most systems and falls back to the browser, so launch the default
    // file manager (whatever handles inode/directory) with the trash URI instead.
    readonly property string openTrashScript: [
        'u="trash:///"',
        'd=$(xdg-mime query default inode/directory 2>/dev/null)',
        '[ -z "$d" ] && d=$(gio mime inode/directory 2>/dev/null | sed -n "s/^Default application for .*: //p" | head -n1)',
        'if [ -n "$d" ]; then',
        '  if command -v gio >/dev/null 2>&1; then',
        '    for dir in "${XDG_DATA_HOME:-$HOME/.local/share}/applications" /usr/local/share/applications /usr/share/applications /var/lib/flatpak/exports/share/applications "$HOME/.local/share/flatpak/exports/share/applications"; do',
        '      [ -f "$dir/$d" ] && exec gio launch "$dir/$d" "$u"',
        '    done',
        '  fi',
        '  command -v gtk-launch >/dev/null 2>&1 && exec gtk-launch "$d" "$u"',
        'fi',
        'for fm in nautilus nemo thunar pcmanfm pcmanfm-qt dolphin caja spacefm; do',
        '  command -v "$fm" >/dev/null 2>&1 && exec "$fm" "$u"',
        'done',
        'exec xdg-open "$u"'
    ].join("\n")
    function openTrash() { Quickshell.execDetached(["sh", "-c", openTrashScript]); }
    function emptyTrash() {
        Quickshell.execDetached(["sh", "-c", 'gio trash --empty 2>/dev/null || rm -rf "${XDG_DATA_HOME:-$HOME/.local/share}/Trash/files"/* "${XDG_DATA_HOME:-$HOME/.local/share}/Trash/info"/* 2>/dev/null']);
        trashFull = false;
        trashRecheck.restart();
    }
    Process {
        id: trashProc
        command: ["sh", "-c", 'd="${XDG_DATA_HOME:-$HOME/.local/share}/Trash/files"; [ -n "$(ls -A "$d" 2>/dev/null | head -n1)" ] && echo 1 || echo 0']
        stdout: StdioCollector { onStreamFinished: root.trashFull = text.trim() === "1" }
    }
    Timer { id: trashRecheck; interval: 1500; onTriggered: root.refreshTrash() }
    Timer {
        interval: 5000
        repeat: true
        running: Settings.dockEnabled && root.hasApplet("trash")
        triggeredOnStart: true
        onTriggered: root.refreshTrash()
    }

    // first start (and after "Reset this page"): pin the first installed app of each kind
    readonly property var seedGroups: [
        ["foot", "kitty", "alacritty", "org.wezfurlong.wezterm", "org.gnome.terminal", "xfce4-terminal", "st", "xterm"],
        ["firefox", "firefox-esr", "org.mozilla.firefox", "librewolf", "chromium", "brave-browser", "google-chrome", "zen"],
        ["thunar", "org.gnome.nautilus", "pcmanfm", "pcmanfm-qt", "org.kde.dolphin", "nemo"],
        ["code", "org.gnome.texteditor", "org.kde.kate", "geany", "mousepad"],
        ["org.gnome.rhythmbox3", "spotify", "vlc", "io.github.celluloid_player.celluloid", "mpv"]
    ]
    function seed() {
        const out = [];
        for (const group of seedGroups)
            for (const id of group) {
                const e = entryById(id);
                if (e) { out.push(String(e.id)); break; }
            }
        Settings.set("dockPinned", out);
        Settings.set("dockPinnedInit", true);
    }
    Timer {
        interval: 1200
        running: Settings.loaded && !Settings.dockPinnedInit && Launcher.apps.length > 0
        onTriggered: root.seed()
    }
}
