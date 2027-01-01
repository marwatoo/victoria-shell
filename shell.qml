import QtQuick
import Quickshell
import Quickshell.Io
import "bar"
import "cards"
import "core"
import "dock"
import "lock"
import "remote"
import "services"
import "settings"
import "switcher"
import "themes"
import "windows"
import "wm"

// Victoria Shell: one Quickshell config for dwm (X11) and MangoWC (Wayland). core/Session.qml decides which one this is,
// wm/Wm.qml talks to it, and the few windows that differ by platform (layer-shell on Wayland, plain panel windows on X11)
// are picked below: X11 uses the *X11 windows, Wayland the *Wayland ones, and the contents are shared.
ShellRoot {
    // singletons are created on first use: refer to the ones nothing else uses so they start
    Scope { property var started: [Wm.ready, Session.isDwm ? Dwm.online : Session.isLabwc ? LabwcTheme.ready : MangoTheme.ready, Session.isDwm ? XKb.index : Mango.kbName, Picom.loaded, Deps.missing, FootTheme.ready, StTheme.ready, MicroTheme.ready, Clean.ready, Osd.ready, Browsers.list, Settings.loaded, LocalSend.up, Wallpaper.dir, Updates.count, Remote.up, Lock.ready, Icons.scanned, ThemeSchedule.active, Dock.ready, Switcher.ready] }

    // one bar per monitor
    Variants {
        model: Quickshell.screens
        Bar {}
    }

    // the dock, one per monitor (each decides for itself whether to show: Settings > Dock)
    // (a plain panel window on both sessions: aboveWindows = the top layer on Wayland, never focusable)
    Variants {
        model: Quickshell.screens
        DockWindow {}
    }

    // Alt+Tab switcher overlay, one per monitor (mangowc only; only the focused one shows while it is open)
    Variants {
        model: Session.wayland ? Quickshell.screens : []
        delegate: SwitcherWindowWayland {}
    }

    // qs ipc call switcher next | prev            (Alt+Tab, Alt+Shift+Tab: opens it, or steps)
    //                      nextwindow | prevwindow (Alt+` : the windows of the focused app only)
    //                      commit | cancel         (the overlay does both itself on Alt release / Esc)
    IpcHandler {
        target: "switcher"
        function next(): void       { Switcher.start(1, false); }
        function prev(): void       { Switcher.start(-1, false); }
        function nextwindow(): void { Switcher.start(1, true); }
        function prevwindow(): void { Switcher.start(-1, true); }
        function commit(): void     { Switcher.commit(); }
        function cancel(): void     { Switcher.cancel(); }
    }

    // settings window (created only while it is open)
    Component { id: settingsX11; SettingsWindowX11 {} }
    Component { id: settingsWayland; SettingsWindowWayland {} }
    LazyLoader {
        active: SettingsApp.open
        component: Session.wayland ? settingsWayland : settingsX11
    }

    // qs ipc call settings toggle | open | close | page <name>
    //   pages: appearance bar dock notifications network bluetooth kdeconnect localsend remote display sound input power datetime privacy clean apps
    //          system about
    //          dwm only: dwmtags dwmlayouts dwmshortcuts picom picomanim picomrules
    //          mango only: switcher windows animations layouts rules shortcuts
    //          startup (both: start.sh under dwm, autostart.sh under mango)
    IpcHandler {
        target: "settings"
        function toggle(): void { SettingsApp.toggle(); }
        function open(): void   { SettingsApp.show(""); }
        function close(): void  { SettingsApp.hide(); }
        function page(name: string): void { SettingsApp.show(name); }
    }

    LazyLoader {
        active: YtSubs.open
        component: YtWindow {}
    }
    LazyLoader {
        active: Iptv.open
        component: IptvWindow {}
    }
    IpcHandler {
        target: "iptv"
        function toggle(): void { Iptv.toggle(); }
    }
    IpcHandler {
        target: "ytplayer"
        function toggle(): void { YtSubs.toggle(); }
    }

    // popup cards (wifi, power) - one overlay per monitor
    Component { id: panelsX11; PanelsWindowX11 {} }
    Component { id: panelsWayland; PanelsWindowWayland {} }
    Variants {
        model: Quickshell.screens
        delegate: Session.wayland ? panelsWayland : panelsX11
    }

    // notification popups (the notification daemon itself is Notifs.qml); only the first monitor shows them
    Component { id: toastsX11; ToastsWindowX11 {} }
    Component { id: toastsWayland; ToastsWindowWayland {} }
    Variants {
        model: Quickshell.screens.length > 0 ? [Quickshell.screens[0]] : []
        delegate: Session.wayland ? toastsWayland : toastsX11
    }

    // volume / brightness popup
    Component { id: osdX11; OsdWindowX11 {} }
    Component { id: osdWayland; OsdWindowWayland {} }
    Variants {
        model: Quickshell.screens
        delegate: Session.wayland ? osdWayland : osdX11
    }

    // low battery warnings
    BatteryWatch {}

    // power profile follows the charger (settings popup)
    PowerAuto {}

    // config problems: a reload that fails (typo in a .qml file) is reported as a notification with the error text,
    // so you do not have to look at the terminal. The bar keeps running with the previous working config.
    Connections {
        target: Quickshell
        function onReloadFailed(error) {
            const e = String(error).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
            Quickshell.execDetached(["notify-send", "-a", "victoria-shell", "-u", "critical", "-i", "dialog-error",
                                     "victoria-shell: config error", e]);
        }
        function onReloadCompleted() {
            if (Settings.reloadToast)
                Quickshell.execDetached(["notify-send", "-a", "victoria-shell", "-u", "low", "-t", "2500", "victoria-shell", "Config reloaded"]);
        }
    }

    // qs ipc call dock toggle | on | off      (the same switch as Settings > Dock > Show the dock)
    IpcHandler {
        target: "dock"
        function toggle(): void { Settings.set("dockEnabled", !Settings.dockEnabled); }
        function on(): void     { Settings.set("dockEnabled", true); }
        function off(): void    { Settings.set("dockEnabled", false); }
    }

    // qs ipc call qr toggle | text <string> | wifi | clipboard      (QR code popup: text, or the Wi-Fi network in use)
    IpcHandler {
        target: "qr"
        function toggle(): void    { Ui.toggleNamed("qr"); }
        function text(value: string): void { Qr.openText(value); }
        function wifi(): void      { Qr.openWifi(""); }
        function clipboard(): void { Qr.openClipboard(); }
    }

    // Remote control (a browser as remote: Settings > Remote control). The bridge exists only while it is switched on.
    LazyLoader {
        active: Remote.serving
        component: RemoteBridge {}
    }
    // qs ipc call remote toggle | on | off | newpin | signout      (on / off = the switch in Settings > Remote control)
    IpcHandler {
        target: "remote"
        function toggle(): void  { Settings.set("remoteEnabled", !Settings.remoteEnabled); }
        function on(): void      { Settings.set("remoteEnabled", true); }
        function off(): void     { Settings.set("remoteEnabled", false); }
        function newpin(): void  { Remote.newPin(); }
        function signout(): void { Remote.signOutAll(); }
    }

    // qs ipc call wm get     (prints dwm or mango)   |   qs ipc call picom reload | start | stop | restart (dwm / X11 only)
    IpcHandler {
        target: "wm"
        function get(): string { return Wm.name; }
    }
    IpcHandler {
        target: "picom"
        function reload(): void  { Picom.reloadPicom(); }
        function start(): void   { Picom.start(); }
        function stop(): void    { Picom.stop(); }
        function restart(): void { Picom.restart(); }
    }

    // qs ipc call lock lock      (built-in lock screen; idle / lid / loginctl lock-session lock it too)
    IpcHandler {
        target: "lock"
        function lock(): void { Lock.lockNow(); }
        function suspend(): void { Lock.suspend(); }
    }

    // qs ipc call config reload | hardreload   (the bar also reloads by itself when a file in this folder changes)
    IpcHandler {
        target: "config"
        function reload(): void     { Quickshell.reload(false); }
        function hardreload(): void { Quickshell.reload(true); }
    }

    // qs ipc call wallpaper toggle | random | set <file>   (the picker: qs ipc call panel toggle wallpaper)
    IpcHandler {
        target: "wallpaper"
        function toggle(): void { Ui.toggleNamed("wallpaper"); }
        function random(): void { Wallpaper.random(); }
        function set(path: string): void { Wallpaper.apply(path, false); }
    }

    // qs ipc call updates check
    IpcHandler {
        target: "updates"
        function check(): void { Updates.check(); }
        function upgrade(): void { Updates.upgrade(); }
    }

    // for key bindings:  qs ipc call screenshot region   |   qs ipc call screenshot full (all monitors)
    IpcHandler {
        target: "screenshot"
        function region(): void { Screenshot.region(); }
        function full(): void   { Screenshot.full(""); }
        function record(): void { Screenshot.record(); }        // start (pick a region) / stop a screen recording
    }

    // any panel:  qs ipc call panel toggle wifi | bt | clip | emoji | browsers | hotkeys | files | yt | ytdl | notifs | audio | clock | battery | media | brightness | layout | nightlight | keyboard | kdc | localsend | shot | power | launcher | settings | updates | wallpaper | qr
    IpcHandler {
        target: "panel"
        function toggle(name: string): void { Ui.toggleNamed(name); }
        function close(): void              { Ui.close(); }
    }

    // LocalSend:  qs ipc call localsend toggle  = the popup   |   qs ipc call localsend refresh  = look for devices again
    //             qs ipc call localsend text <name> <message>  = send a text to the device with that name (or part of it)
    IpcHandler {
        target: "localsend"
        function toggle(): void  { Ui.toggleNamed("localsend"); }
        function refresh(): void { LocalSend.refresh(); }
        function text(name: string, message: string): void {
            const q = name.toLowerCase();
            const id = LocalSend.peerIds.find(i => LocalSend.peerById[i].alias.toLowerCase().indexOf(q) >= 0);
            if (id) LocalSend.sendText(id, message);
        }
    }

    // YouTube:  qs ipc call yt toggle  = the picker (clipboard + every browser's history, thumbnails, Enter plays in Celluloid)
    //           qs ipc call yt play    = play the last link at once (clipboard, else browser history)   |   qs ipc call yt open <url>
    IpcHandler {
        target: "yt"
        function toggle(): void { Ui.toggleNamed("yt"); }
        function play(): void { Yt.play(); }
        function open(url: string): void { Yt.open(url); }
    }

    // YouTube downloader + converter (yt.py):  qs ipc call ytdl toggle  = the panel (link, format, folder, progress)
    //   qs ipc call ytdl get <url>    = open it with that link filled in   |   qs ipc call ytdl start <url>   = download + convert at once
    IpcHandler {
        target: "ytdl"
        function toggle(): void { Ui.toggleNamed("ytdl"); }
        function get(url: string): void { YtDl.url = url; if (Ui.panel !== "ytdl") Ui.toggleNamed("ytdl"); }
        function start(url: string): void { YtDl.start(url); }
        function cancel(): void { YtDl.cancel(); }
    }

    // tag keys (wrap 1..9):  qs ipc call tag prev | next
    IpcHandler {
        target: "tag"
        function prev(): void { Wm.stepTag(-1); }
        function next(): void { Wm.stepTag(1); }
    }

    // volume keys:  qs ipc call audio up | down | mute | micmute
    // (each also flashes the OSD itself: at 0 % / 100 % the value does not change, so no change signal would show it)
    IpcHandler {
        target: "audio"
        function up(): void      { Audio.setVolume(Audio.vol + Settings.volumeStep / 100); Osd.flash("vol"); }
        function down(): void    { Audio.setVolume(Audio.vol - Settings.volumeStep / 100); Osd.flash("vol"); }
        function mute(): void    { Audio.toggleMute(); Osd.flash("vol"); }
        function micmute(): void { Audio.toggleMicMute(); Osd.flash("mic"); }
        function micup(): void   { Audio.setMicVolume(Audio.micVol + 0.05); Osd.flash("mic"); }
        function micdown(): void { Audio.setMicVolume(Audio.micVol - 0.05); Osd.flash("mic"); }
    }

    // brightness keys:  qs ipc call brightness up | down | set <percent>
    IpcHandler {
        target: "brightness"
        function up(): void   { Brightness.step(Settings.briStep / 100); Osd.flash("bri"); }
        function down(): void { Brightness.step(-Settings.briStep / 100); Osd.flash("bri"); }
        function set(percent: int): void { Brightness.set(percent / 100); }
    }

    // notifications:  qs ipc call notifs dnd | mute <app> | unmute <app> | clear
    IpcHandler {
        target: "notifs"
        function dnd(): void              { Notifs.toggleDnd(); }
        function mute(app: string): void   { Notifs.muteApp(app); }
        function unmute(app: string): void { Notifs.unmuteApp(app); }
        function clear(): void            { Notifs.clear(); }
    }

    // keep awake:  qs ipc call caffeine toggle
    IpcHandler {
        target: "caffeine"
        function toggle(): void { Caffeine.toggle(); }
    }

    // for the key binding:  qs ipc call launcher toggle     (open / close work too)
    IpcHandler {
        target: "launcher"
        function toggle(): void { Launcher.toggleUi(); }
        function open(): void   { if (Ui.panel !== "launcher") Launcher.toggleUi(); }
        function close(): void  { if (Ui.panel === "launcher") Ui.close(); }
    }

    // for the key binding:  qs ipc call power toggle     (open / close work too)
    IpcHandler {
        target: "power"
        function toggle(): void { Ui.togglePower(); }
        function open(): void   { if (Ui.panel !== "power") Ui.togglePower(); }
        function close(): void  { if (Ui.panel === "power") Ui.close(); }
    }

    // browser picker:  qs ipc call browsers toggle   |   qs ipc call browsers open https://example.org
    // (the second one asks which browser to open the address in)
    IpcHandler {
        target: "browsers"
        function toggle(): void { Ui.toggleNamed("browsers"); }
        function open(url: string): void { Browsers.pendingUrl = url; if (Ui.panel !== "browsers") Ui.toggleNamed("browsers"); }
    }

    // night light:  qs ipc call nightlight toggle | auto | on | off
    IpcHandler {
        target: "nightlight"
        function toggle(): void { NightLight.toggle(); }
        function auto(): void   { NightLight.setMode("auto"); }
        function on(): void     { NightLight.setMode("on"); }
        function off(): void    { NightLight.setMode("off"); }
    }

    // toggle with:  qs ipc call bar toggle     (replaces `pkill -SIGUSR1 waybar`)
    IpcHandler {
        target: "bar"
        function toggle(): void { Wm.barVisible = !Wm.barVisible; }
    }
}
