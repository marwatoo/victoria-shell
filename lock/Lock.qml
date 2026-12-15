pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import "../core"
import "../services"

// Victoria Shell built-in lock screen. Two implementations behind one interface, chosen by the session (core/Session.qml):
//
//  * Wayland (mango): ext-session-lock-v1, see LockWayland.qml. The compositor itself blocks everything but the lock surfaces.
//  * X11 (dwm): described below.
//
// What follows is shared by both: the typed password, PAM, the logind hooks, the lock marker.
//
// X11 (dwm):
//  * X11 has no session-lock protocol, so this is a CLIENT-SIDE lock: one fullscreen window per monitor (LockSurface.qml)
//    covers the screens, and marwatu-xlock.py grabs the whole keyboard (dwm's key bindings stop working) and hands
//    the typed keys to this file. It is as strong as xsecurelock / i3lock are, not as strong as Wayland's ext-session-lock.
//  * The password is checked by PAM (pam/marwatu, pam_unix) - this program never reads /etc/shadow.
//  * If the bar crashes while locked, marwatu-xlock.py starts an external locker (Config.x11FallbackLock) before it lets go of the
//    keyboard, and the lock marker below brings the lock screen back when `qs -c victoria-shell` starts again.
//  * If the keyboard cannot be grabbed (3 s), nothing is locked by this file: the external locker is used and you are told.
//  * Locks: `qs -c victoria-shell ipc call lock lock`, the power menu / settings button, idle time (Settings.lockIdleMin),
//    `loginctl lock-session`, and before suspend (also lid close: a short systemd sleep-delay inhibitor).
//  * Settings.lockBuiltin = false (both sessions) hands everything back to an external locker (Config.lockCmd).
Singleton {
    id: root

    readonly property bool ready: true
    // Wayland: what the compositor says (LockWayland.qml). X11: our own flag.
    property bool x11Locked: false
    readonly property bool wlLocked: wl.item ? wl.item.locked : false
    readonly property bool locked: Session.wayland ? wlLocked : x11Locked
    readonly property bool builtin: Settings.lockBuiltin
    // Whether the bar / dock / toasts must hide themselves for the lock screen. Only X11 needs it (our lock window is just one more
    // window there). On Wayland the compositor already shows nothing but the lock surfaces, and hiding a layer-shell window destroys
    // its surface: re-creating it in the same moment the lock ends leaves bar and dock gone for good.
    readonly property bool hideShell: Session.x11 && x11Locked
    property bool grabbed: false       // marwatu-xlock.py holds the keyboard
    property bool helperOn: true       // false for a moment after the helper died, then it is started again

    // shared state shown by every LockSurface
    property string buffer: ""         // what has been typed (never logged, cleared after use)
    property string status: ""         // "" | "checking" | "wrong" | "error"
    property string message: ""
    property int failures: 0
    property string armed: ""          // "reboot" | "shutdown": needs a second click
    property string pending: ""        // the password on its way to PAM

    // ------------------------------------------------------------------ typing
    function type(t)    { if (status === "checking") return; if (buffer.length < 256) buffer += t; if (status === "wrong") status = ""; }
    function backspace() { if (status === "checking") return; buffer = buffer.slice(0, -1); if (status === "wrong") status = ""; }
    function clear()    { if (status === "checking") return; buffer = ""; if (status === "wrong") status = ""; message = ""; }

    function submit() {
        if (buffer === "" || status === "checking" || pam.active) return;
        pending = buffer;
        buffer = "";
        message = "";
        status = "checking";
        pam.start();
    }

    // ------------------------------------------------------------------ lock / unlock
    function lockNow() {
        Ui.close();
        console.log("[lock] lockNow: builtin=" + builtin + " locked=" + locked + " wayland=" + Session.wayland + " wlItem=" + (wl.item ? "yes" : "no"));
        if (!builtin) { external(); return; }
        if (locked) return;
        buffer = ""; pending = ""; status = ""; message = ""; armed = "";
        grabbed = false; helperOn = true;
        marker.setText("1");
        if (Session.wayland) {
            if (wl.item) wl.item.setLocked(true);
            else { marker.setText("0"); console.log("[lock] Wayland lock module not loaded"); }
            return;
        }
        x11Locked = true;
        grabTimer.restart();
    }

    // the keyboard could not be taken (or the helper is missing): do not leave a lock screen nobody can type into
    function abort(why) {
        grabTimer.stop();
        x11Locked = false;
        marker.setText("0");
        Quickshell.execDetached(["notify-send", "-a", "victoria-shell", "-u", "critical", "-i", "dialog-error",
                                 "Built-in lock screen failed", why + " - using the external locker instead"]);
        external();
    }
    Timer { id: grabTimer; interval: 5000; onTriggered: if (Session.x11 && root.locked && !root.grabbed) root.abort("The keyboard could not be grabbed") }

    function unlockNow() {
        pending = ""; buffer = ""; status = ""; message = ""; failures = 0; armed = "";
        grabTimer.stop();
        if (helper.running) helper.write("release\n");    // let go of the keyboard cleanly (no fallback locker)
        if (Session.wayland && wl.item) wl.item.setLocked(false);
        x11Locked = false;
        marker.setText("0");
    }

    function external() {
        Quickshell.execDetached(["sh", "-c", Ui.lockWrapper, "sh", Config.lockCmd]);
    }

    // suspend from the lock screen or a menu: lock first (so the session is locked on wake-up), then sleep
    function suspend() {
        if (builtin && Settings.lockBeforeSuspend) lockNow();
        else if (!builtin && Settings.lockBeforeSuspend) external();
        sleepTimer.restart();
    }
    Timer { id: sleepTimer; interval: 900; onTriggered: Quickshell.execDetached(["systemctl", "suspend"]) }

    // reboot / shutdown from the lock screen: second click within a few seconds
    function arm(what) {
        if (armed === what) {
            armed = "";
            Quickshell.execDetached(["systemctl", what === "reboot" ? "reboot" : "poweroff"]);
        } else {
            armed = what;
            armTimer.restart();
        }
    }
    Timer { id: armTimer; interval: 4000; onTriggered: root.armed = "" }

    // X11: one fullscreen window per monitor, only while locked (a monitor plugged in while locked gets one too)
    Variants {
        model: Session.x11 && root.locked ? Quickshell.screens : []
        LockSurfaceX11 {}
    }

    // Wayland: the session lock, its surfaces and the idle monitor (the Wayland module is only loaded in a Wayland session)
    Loader {
        id: wl
        active: Session.wayland
        source: "LockWayland.qml"
        onLoaded: item.lockedGone.connect(() => marker.setText("0"))
    }

    // ------------------------------------------------------------------ keyboard (X11 grab, see marwatu-xlock.py)
    function onKey(line) {
        let m;
        try { m = JSON.parse(line); } catch (e) { return; }
        if (m.t === "grab") {
            if (m.ok) { grabbed = true; grabTimer.stop(); }
            else if (!grabbed) abort("The keyboard could not be grabbed (" + (m.why || "?") + ")");
            return;
        }
        if (!locked || !grabbed) return;
        if (m.k === "text" && typeof m.v === "string") type(m.v);
        else if (m.k === "backspace") backspace();
        else if (m.k === "enter") submit();
        else if (m.k === "clear") clear();
    }

    Process {
        id: helper
        running: Session.x11 && root.locked && root.helperOn
        stdinEnabled: true
        command: ["python3", Quickshell.shellPath("scripts/marwatu-xlock.py"), "grab", "--fallback", Config.x11FallbackLock]
        stdout: SplitParser { onRead: line => root.onKey(line) }
        onExited: code => {
            // it died while we are locked (it was not told to release): start it again at once
            if (!Session.x11 || !root.locked) return;
            if (!root.grabbed) { root.abort("The keyboard helper failed (exit " + code + ")"); return; }
            root.grabbed = false;
            root.helperOn = false;
            retry.start();
        }
    }
    Timer { id: retry; interval: 300; onTriggered: { root.helperOn = true; grabTimer.restart(); } }

    // ------------------------------------------------------------------ PAM
    PamContext {
        id: pam
        config: "marwatu"
        configDirectory: Quickshell.shellPath("pam")

        onPamMessage: {
            if (responseRequired) {
                respond(root.pending);
                root.pending = "";
            } else if (message !== "") {
                root.message = message;
            }
        }
        onCompleted: result => {
            root.pending = "";
            if (result === PamResult.Success) {
                root.unlockNow();
            } else {
                root.failures++;
                root.buffer = "";
                root.status = (result === PamResult.Failed) ? "wrong" : "error";
                if (result !== PamResult.Failed) root.message = "Authentication problem (" + result + ")";
            }
        }
        onError: err => {
            root.pending = "";
            root.status = "error";
            root.message = "PAM error: " + err;
        }
    }

    // ------------------------------------------------------------------ idle -> lock
    // X11: idle time from the X server (libXss, else xprintidle); the coffee cup (Caffeine) stops it. (Wayland: IdleMonitor in LockWayland.qml)
    Process {
        running: Session.x11 && root.builtin && Settings.lockIdleMin > 0 && !root.locked && !Caffeine.on
        command: ["python3", Quickshell.shellPath("scripts/marwatu-xlock.py"), "idle"]
        stdout: SplitParser {
            onRead: line => {
                const ms = parseInt(line);
                if (ms >= Settings.lockIdleMin * 60000) root.lockNow();
            }
        }
    }

    // ------------------------------------------------------------------ crash / reload recovery
    // The marker lives in the runtime dir (a tmpfs): it is gone after a reboot or a logout.
    FileView {
        id: marker
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/marwatu-locked"
        printErrors: false
        atomicWrites: true
        onLoaded: if (root.builtin && text().trim() === "1" && !root.locked) root.lockNow()
    }

    // ------------------------------------------------------------------ logind: `loginctl lock-session`, suspend, lid
    property bool sleepNext: false
    property bool holdSleep: true      // keep a sleep-delay inhibitor while unlocked, so the lock is up before the machine sleeps

    function onBus(line) {
        if (line.indexOf("member=Lock") >= 0 && line.indexOf("login1.Session") >= 0) { lockNow(); return; }
        if (line.indexOf("member=PrepareForSleep") >= 0) { sleepNext = true; return; }
        if (sleepNext && line.indexOf("boolean") >= 0) {
            sleepNext = false;
            if (line.indexOf("true") >= 0) {
                if (Settings.lockBeforeSuspend) lockNow();
                releaseTimer.restart();            // let logind go to sleep once the lock surface is up
            } else {
                holdSleep = true;                  // woke up: take the inhibitor again
            }
        }
    }
    Timer { id: releaseTimer; interval: 700; onTriggered: root.holdSleep = false }

    Process {
        running: root.builtin && Settings.lockOnLogind
        command: ["dbus-monitor", "--system",
                  "type='signal',interface='org.freedesktop.login1.Session',member='Lock'",
                  "type='signal',interface='org.freedesktop.login1.Manager',member='PrepareForSleep'"]
        stdout: SplitParser { onRead: line => root.onBus(line) }
    }
    // `cat` waits on the pipe that Quickshell holds open: stopping this process closes it and the inhibitor goes away
    Process {
        running: root.builtin && Settings.lockOnLogind && Settings.lockBeforeSuspend && root.holdSleep
        stdinEnabled: true
        command: ["systemd-inhibit", "--what=sleep", "--mode=delay", "--who=Victoria Shell",
                  "--why=Lock the screen before sleep", "cat"]
    }
}
