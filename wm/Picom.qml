pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// picom (the X11 compositor dwm uses), configured from the settings window. Used only while Wm.isDwm.
//
//   * Config.picomConf (default ~/.config/picom/dwm.conf) is read and edited IN PLACE by marwatu-picom.py: only the value you
//     change is touched, your comments and layout stay. A copy of the original is kept once as <file>.marwatu-bak.
//   * After a change picom gets SIGUSR1 (it reloads its config); if it is not running, "Start" runs it with that file.
Singleton {
    id: root

    readonly property string conf: Config.picomConf.replace(/^~/, Quickshell.env("HOME"))
    readonly property string script: Quickshell.shellPath("scripts/marwatu-picom.py")

    property bool loaded: false
    property bool missing: false
    property string error: ""
    property var settings: ({})       // top-level options:  name -> { v, t }
    property var groups: ({})         // blur: { strength: { v, t } ... }
    property var rules: []            // [{ i, match, props, raw }]
    property var animations: []       // [{ i, triggers, preset, props, duration }]
    property bool running: false      // picom process exists
    property bool busy: false

    // ---- reading
    function get(key, def)   { const s = settings[key]; return s === undefined ? def : s.v; }
    function getIn(g, key, def) { const s = groups[g] && groups[g][key]; return s === undefined ? def : s.v; }
    function refresh() { if (!reader.running) reader.running = true; check.running = true; }

    // ---- writing: every call is one marwatu-picom.py run, queued so two quick changes never overlap
    property var queue: []
    function edit(args) {
        queue = queue.concat([args]);
        pump();
    }
    function pump() {
        if (writer.running || queue.length === 0) return;
        const a = queue[0];
        queue = queue.slice(1);
        busy = true;
        writer.command = ["python3", script, conf].concat(a);
        writer.running = true;
    }
    function set(key, value)           { edit(["set", key, JSON.stringify(value)]); }
    function setIn(g, key, value)      { edit(["setin", g, key, JSON.stringify(value)]); }
    function ruleAdd(match, props)     { edit(["rule-add", JSON.stringify({ match: match, props: props })]); }
    function ruleDel(i)                { edit(["rule-del", String(i)]); }
    function ruleProp(match, prop, v)  { edit(["rule-prop", match, prop, v === undefined ? "__unset__" : JSON.stringify(v)]); }
    function ruleMatch(i, match)       { edit(["rule-match", String(i), match]); }
    function animPreset(kind, seconds, geometry) { edit(["anim-preset", kind, String(seconds), geometry ? "1" : "0"]); }

    // the value of one property of the rule with exactly this match string (the dimming rules of the opacity sliders)
    function ruleValue(match, prop, def) {
        const r = rules.find(x => x.match.trim() === match.trim());
        return (r && r.props[prop] !== undefined) ? r.props[prop] : def;
    }

    // ---- process control
    function reloadPicom() { Quickshell.execDetached(["pkill", "-USR1", "-x", "picom"]); }
    function start() {
        Quickshell.execDetached(["sh", "-c", 'pgrep -x picom >/dev/null || setsid picom --config "$1" >/dev/null 2>&1 &', "sh", conf]);
        recheck.restart();
    }
    function stop() { Quickshell.execDetached(["pkill", "-x", "picom"]); recheck.restart(); }
    function restart() {
        Quickshell.execDetached(["sh", "-c", 'pkill -x picom; sleep 0.4; setsid picom --config "$1" >/dev/null 2>&1 &', "sh", conf]);
        recheck.restart();
    }
    Timer { id: recheck; interval: 900; onTriggered: root.refresh() }

    Process {
        id: reader
        command: ["python3", root.script, root.conf, "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                let o = null;
                try { o = JSON.parse(text); } catch (e) { }
                root.loaded = true;
                if (!o) { root.error = "marwatu-picom.py did not answer (is python3 installed?)"; return; }
                root.missing = !!o.missing;
                root.error = o.ok ? "" : (o.missing ? "" : (o.error || ""));
                if (o.ok) {
                    root.settings = o.settings; root.groups = o.groups; root.rules = o.rules; root.animations = o.animations;
                }
            }
        }
    }
    Process {
        id: writer
        stdout: StdioCollector {
            onStreamFinished: {
                let o = null;
                try { o = JSON.parse(text); } catch (e) { }
                root.busy = false;
                if (o && !o.ok) root.error = o.error || "the change was refused";
                else root.error = "";
                if (root.queue.length > 0) root.pump();
                else { root.refresh(); if (o && o.changed) reloadTimer.restart(); }
            }
        }
    }
    Timer { id: reloadTimer; interval: 250; onTriggered: root.reloadPicom() }

    Process {
        id: check
        command: ["sh", "-c", "pgrep -x picom >/dev/null && echo 1 || echo 0"]
        stdout: StdioCollector { onStreamFinished: root.running = text.trim() === "1" }
    }

    Component.onCompleted: if (Wm.isDwm) refresh()
    Connections { target: Wm; function onIsDwmChanged() { if (Wm.isDwm) root.refresh(); } }
}
