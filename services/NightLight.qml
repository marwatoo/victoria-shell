pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../wm"

// Night light (warm screen colour).
//   X11 / dwm:  the schedule below runs in this file and the colour is set with a one-shot gamma call:
//               `redshift -P -O <K>` (or gammastep, or xsct / sct). Install one of them.
//   Wayland:    driven by wlsunset (any wlroots compositor).
//
//   auto  the screen turns warm by itself at `nightStart` and back to normal at `dayStart`
//         (fades over `fadeSecs`), every day.            <- default
//   on    always warm          off   never warm
//
// Set `latitude` / `longitude` below to follow the real sunrise / sunset of your place instead of the
// fixed times.
// The choice and the temperature are remembered in ~/.local/state/victoria-shell/nightlight.
// Bar icon: click = switch on / off (a click that lands on what the schedule says goes back to auto),
// wheel = warmer / cooler.
// Key bindings:  qs ipc call nightlight toggle | auto | on | off
// If you start wlsunset / redshift / gammastep yourself (autostart), remove that line: it would fight with this.
Singleton {
    id: root

    // ---- defaults come from Config.qml (edit them there)
    property string latitude: Config.latitude            // e.g. "33.57"  (north positive) - empty = use the times below
    property string longitude: Config.longitude           // e.g. "-7.59"  (east positive)
    property string dayStart: Config.dayStart       // night ends (screen back to normal)
    property string nightStart: Config.nightStart     // night starts (screen turns warm)
    property int dayTemp: Config.dayTemp              // kelvin
    property int nightTemp: Config.nightTemp            // kelvin, lower = warmer (wheel over the icon changes it)
    property int fadeSecs: Config.fadeSecs             // how long the change takes

    property string mode: "auto"            // auto | on | off
    property string error: ""

    // changed in the settings window: restart wlsunset once the values settle
    onDayStartChanged:   { if (ready) tempTimer.restart(); }
    onNightStartChanged: { if (ready) tempTimer.restart(); }
    onLatitudeChanged:   { if (ready) tempTimer.restart(); }
    onLongitudeChanged:  { if (ready) tempTimer.restart(); }
    onDayTempChanged:    { if (ready) tempTimer.restart(); }
    onFadeSecsChanged:   { if (ready) tempTimer.restart(); }


    SystemClock { id: clk; precision: SystemClock.Minutes }

    function minutes(hhmm) {
        const p = hhmm.split(":");
        return (parseInt(p[0]) || 0) * 60 + (parseInt(p[1]) || 0);
    }
    // ---- sunrise / sunset from the location (NOAA approximation, local minutes since midnight)
    readonly property bool useLocation: isFinite(parseFloat(latitude)) && isFinite(parseFloat(longitude))
    function sunTimes(date) {
        const rad = Math.PI / 180;
        const lat = parseFloat(latitude), lon = parseFloat(longitude);
        const N = Math.floor((date - new Date(date.getFullYear(), 0, 0)) / 86400000);
        const g = 2 * Math.PI / 365 * (N - 1);
        const eq = 229.18 * (0.000075 + 0.001868 * Math.cos(g) - 0.032077 * Math.sin(g)
                             - 0.014615 * Math.cos(2 * g) - 0.040849 * Math.sin(2 * g));
        const decl = 0.006918 - 0.399912 * Math.cos(g) + 0.070257 * Math.sin(g) - 0.006758 * Math.cos(2 * g)
                     + 0.000907 * Math.sin(2 * g) - 0.002697 * Math.cos(3 * g) + 0.00148 * Math.sin(3 * g);
        const c = Math.cos(90.833 * rad) / (Math.cos(lat * rad) * Math.cos(decl)) - Math.tan(lat * rad) * Math.tan(decl);
        if (c > 1) return { polar: "night" };
        if (c < -1) return { polar: "day" };
        const ha = Math.acos(c) / rad;
        const off = -date.getTimezoneOffset();
        const wrap = m => ((Math.round(m + off) % 1440) + 1440) % 1440;
        return { rise: wrap(720 - 4 * (lon + ha) - eq), set: wrap(720 - 4 * (lon - ha) - eq) };
    }

    // today's schedule in minutes since midnight (from the location when set, else the fixed times)
    readonly property var schedule: {
        const d = clk.date;
        let day = minutes(dayStart), night = minutes(nightStart), polar = "";
        if (useLocation) {
            const t = sunTimes(d);
            if (t.polar) polar = t.polar;
            else { day = t.rise; night = t.set; }
        }
        return { day: day, night: night, polar: polar };
    }
    // is it night according to the schedule?
    readonly property bool scheduleNight: {
        const d = clk.date;
        const m = d.getHours() * 60 + d.getMinutes();
        const sc = schedule;
        if (sc.polar !== "") return sc.polar === "night";
        return sc.day <= sc.night ? (m >= sc.night || m < sc.day) : (m >= sc.night && m < sc.day);
    }
    function hhmm(m) { return String(Math.floor(m / 60)).padStart(2, "0") + ":" + String(m % 60).padStart(2, "0"); }
    // one line for the popup: what the schedule does next
    readonly property string nextText: {
        const sc = schedule;
        if (sc.polar !== "") return sc.polar === "night" ? "Polar night: warm all day" : "Midnight sun: normal all day";
        return scheduleNight ? "Back to normal at " + hhmm(sc.day) : "Turns warm at " + hhmm(sc.night);
    }
    readonly property bool active: mode === "on" || (mode === "auto" && scheduleNight)

    // ---------------------------------------------------------------- actions
    function setMode(m) {
        if (m !== "auto" && m !== "on" && m !== "off") return;
        mode = m;                      // onModeChanged applies + saves
    }
    // flip the screen; flipping into what the schedule says anyway goes back to auto
    function toggle() {
        const wantNight = !active;
        setMode(wantNight === scheduleNight ? "auto" : (wantNight ? "on" : "off"));
    }

    function setTemp(t) { nightTemp = Math.max(2000, Math.min(5500, Math.round(t / 50) * 50)); }
    function adjustTemp(d) { nightTemp = Math.max(2000, Math.min(5500, nightTemp + d)); }

    function save() {
        stateFile.save({ mode: mode, temp: nightTemp });
    }

    // Nothing starts until the saved choice has been read. Before, wlsunset was started with the defaults,
    // then killed and started again when the saved mode / temperature arrived (and once more for the
    // temperature): the screen went warm, normal, warm again - the flicker at start-up.
    property bool ready: false
    function begin() {
        if (ready) return;
        ready = true;
        start();
    }
    Timer { interval: 2000; running: true; onTriggered: root.begin() }     // safety net: never wait for the file forever

    onModeChanged: { if (ready) { save(); apply(); } }
    // scrolling changes it many times: wait until it settles before restarting wlsunset
    onNightTempChanged: { if (ready) { save(); tempTimer.restart(); } }
    Timer { id: tempTimer; interval: 400; onTriggered: root.apply() }

    // Restart wlsunset with the current settings. The new one is started the moment the old one has exited
    // (no fixed delay), so the screen is back to warm within a few milliseconds instead of ~0.3 s of normal colours.
    property bool restarting: false
    function apply() {
        error = "";
        if (x11) { autoFailed = false; x11Apply(false); return; }
        if (restarting) return;                    // already stopping: start() will read the latest settings
        if (proc.running) { restarting = true; proc.running = false; return; }   // onExited starts the new one
        start();
    }
    function start() {
        if (x11) { x11Apply(false); return; }
        if (!ready || mode === "off" || proc.running) return;
        // "on" = both temperatures (almost) equal, so it is warm at any hour
        const high = mode === "on" ? nightTemp + 1 : dayTemp;
        const when = useLocation ? ["-l", latitude, "-L", longitude]
                                 : ["-S", dayStart, "-s", nightStart];
        proc.command = ["sh", "-c", 'exec wlsunset "$@"', "sh"].concat(when).concat([
                        "-t", String(nightTemp), "-T", String(high),
                        "-d", String(fadeSecs)]);
        proc.running = true;
    }

    // ---------------------------------------------------------------- X11 backend (dwm)
    readonly property bool x11: Wm.isDwm
    readonly property int targetTemp: active ? nightTemp : dayTemp
    property int shown: 0                       // temperature currently on the screen (0 = not set yet)
    property int x11Pending: 0                  // a newer value that arrived while the tool was still running

    // 6500 K and above = neutral: reset the gamma instead of setting it
    readonly property string x11Script:
        'rs=""; command -v redshift >/dev/null 2>&1 && rs=redshift; '
        + '[ -z "$rs" ] && command -v gammastep >/dev/null 2>&1 && rs=gammastep; '
        + 'if [ -n "$rs" ]; then if [ "$1" -ge 6500 ]; then exec $rs -m randr -x; else exec $rs -m randr -P -O "$1"; fi; fi; '
        + 'for s in xsct sct; do if command -v $s >/dev/null 2>&1; then if [ "$1" -ge 6500 ]; then exec $s 0; else exec $s "$1"; fi; fi; done; '
        + 'exit 127'

    function x11Run(t) {
        if (x11Proc.running) { x11Pending = t; return; }
        x11Proc.command = ["sh", "-c", x11Script, "sh", String(t)];
        x11Proc.running = true;
    }
    // fade = move there gradually (schedule changes); otherwise jump (clicks, wheel, start-up)
    function x11Apply(fade) {
        if (!x11 || !ready) return;
        if (autoProc.running) { autoStopping = true; autoProc.running = false; return; }   // its onExited comes back here
        if (wantAuto) {                          // location + auto: gammastep / redshift decide day or night themselves
            ramp.stop();
            shown = 0;
            autoProc.command = ["sh", "-c", autoScript, "sh", latitude, longitude, String(dayTemp), String(nightTemp)];
            autoProc.running = true;
            return;
        }
        if (fade && shown > 0) { ramp.restart(); return; }
        ramp.stop();
        shown = targetTemp;
        x11Run(shown);
    }
    onScheduleNightChanged: { if (ready && x11 && mode === "auto" && !wantAuto) x11Apply(true); }

    // Same as running  gammastep -l LAT:LON -t DAY:NIGHT -m randr  by hand. Used for "auto" when a location is set.
    // Any other case (On / Off, or fixed times) uses the one-shot calls above.
    property bool autoFailed: false
    property bool autoStopping: false
    readonly property bool wantAuto: x11 && mode === "auto" && useLocation && !autoFailed
    readonly property string autoScript:
        'for rs in redshift gammastep; do command -v $rs >/dev/null 2>&1 && exec $rs -m randr -l "$1:$2" -t "$3:$4"; done; exit 127'
    Process {
        id: autoProc
        stderr: StdioCollector {}
        onExited: code => {
            if (root.autoStopping) { root.autoStopping = false; root.x11Apply(false); return; }
            root.autoFailed = true;                  // it died on its own: fall back to the one-shot calls
            if (code !== 127) console.warn("night light: gamma tool stopped (exit " + code + ")", autoProc.stderr.text.trim());
            root.x11Apply(false);
        }
    }

    Timer {
        id: ramp
        interval: 250; repeat: true
        onTriggered: {
            const tgt = root.targetTemp, d = tgt - root.shown;
            if (d === 0) { stop(); return; }
            const steps = Math.max(1, root.fadeSecs * 4);
            const step = Math.max(50, Math.ceil(Math.abs(root.dayTemp - root.nightTemp) / steps));
            root.shown = d > 0 ? Math.min(tgt, root.shown + step) : Math.max(tgt, root.shown - step);
            root.x11Run(root.shown);
        }
    }
    // gamma is lost after a monitor change / suspend on some setups: set it again now and then
    Timer {
        interval: 60000; repeat: true; running: root.x11 && root.ready
        onTriggered: { if (!ramp.running && !autoProc.running && root.shown > 0) root.x11Run(root.shown); }
    }
    Process {
        id: x11Proc
        stderr: StdioCollector {}
        onExited: code => {
            if (code === 0) root.error = "";
            else {
                root.error = code === 127 ? "install redshift, gammastep or xsct" : "night light failed (exit " + code + ")";
                console.warn("night light:", root.error, x11Proc.stderr.text.trim());
            }
            if (root.x11Pending > 0) { const t = root.x11Pending; root.x11Pending = 0; root.x11Run(t); }
        }
    }

    Process {
        id: proc
        stderr: StdioCollector {}
        onExited: code => {
            if (root.restarting) { root.restarting = false; root.start(); return; }
            root.error = code === 127 ? "wlsunset is not installed" : "wlsunset stopped (exit " + code + ")";
            console.warn("night light:", root.error, proc.stderr.text.trim());
        }
    }

    // saved choice
    StateFile {
        id: stateFile
        name: "nightlight"
        onLoaded: {
            let m = text().trim(), t = root.nightTemp;
            try {                                   // {"mode":..,"temp":..}; older versions wrote just the mode
                const o = JSON.parse(m);
                m = o.mode; t = parseInt(o.temp) || t;
            } catch (e) { }
            if (t >= 2000 && t <= 5500) root.nightTemp = t;
            if ((m === "on" || m === "off") && m !== root.mode) root.mode = m;
            root.begin();
        }
        onLoadFailed: root.begin()                  // no saved file yet
    }
}
