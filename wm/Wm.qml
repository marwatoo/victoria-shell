pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// The window manager. This is the one place the rest of the shell asks about it: tag / layout / title state for the bar, the
// actions behind its clicks, the keyboard layout. It picks the backend at run time (core/Session.qml):
//
//   X11 session     -> dwm   (Dwm.qml over dwm-msg, XKb.qml, Picom.qml)
//   Wayland session -> mango (Mango.qml over mmsg)
//
//   outputs[<screen name>] = { tags: [{ state, clients }], layout, layoutName, title, appid, ... }
//   tag state: bit 0 = this tag is shown, bit 1 = urgent.
Singleton {
    id: root

    property bool barVisible: true

    readonly property bool isDwm: Session.isDwm
    readonly property bool isMango: Session.isMango
    readonly property bool isLabwc: Session.isLabwc
    readonly property bool x11: Session.x11
    readonly property bool wayland: Session.wayland
    readonly property string name: Session.wm                // "dwm" | "mango" | "labwc"
    readonly property string title: isDwm ? "dwm" : isLabwc ? "labwc" : "MangoWC"
    readonly property bool ready: true

    // `qs ipc call wm get`
    function get(): string { return name; }

    // log out of the session
    function logout() { if (isDwm) Dwm.quit(); else if (isLabwc) Labwc.quit(); else Mango.dispatch("quit"); }

    // ---- state
    readonly property var outputs: isDwm ? Dwm.outputs : isLabwc ? Labwc.outputs : Mango.outputs
    readonly property string kbName: isDwm ? XKb.name : isLabwc ? Labwc.kbName : Mango.kbName
    readonly property string activeOutput: isDwm ? Dwm.activeOutput : isLabwc ? Labwc.activeOutput : Mango.activeOutput      // the focused monitor

    readonly property var emptyOutput: ({ tags: [], layout: "", layoutName: "", title: "", appid: "" })

    function forOutput(name) {
        const o = outputs;
        if (o[name]) return o[name];
        const k = Object.keys(o);
        return k.length ? o[k[0]] : emptyOutput;
    }

    // "French" / "fr" -> FR,  "Arabic (Morocco)" / "ma" -> MA
    readonly property string kbCode: {
        const l = kbName.toLowerCase();
        if (l === "") return "--";
        if (Config.keyboardCodes[l]) return Config.keyboardCodes[l];
        if (/^fr|french|france/.test(l)) return "FR";
        if (/^ma($|[^a-z])|morocc|arab|berber|tifinagh|amazigh/.test(l)) return "MA";
        return l.substring(0, 2).toUpperCase();
    }

    // ---- actions
    function view(n)         { if (isDwm) Dwm.viewTag(n); else if (isLabwc) Labwc.view(n); else Mango.view(n); }
    function moveToTag(n)    { if (isDwm) Dwm.tag(Dwm.maskOf(n)); else if (isLabwc) return; else Mango.moveToTag(n); }
    // previous / next tag, wrapping 1..Config.tagCount (mango: unless tag_carousel=0)
    function stepTag(dir) {
        if (isMango) { Mango.stepTag(dir); return; }
        if (isLabwc) { Labwc.stepTag(dir); return; }
        const t = forOutput(activeOutput).tags;
        let cur = 0;
        const n = Config.tagCount;
        for (let i = 0; i < n; i++) if (t[i] && (t[i].state & 1)) { cur = i; break; }
        view(((cur + dir + n) % n) + 1);
    }
    function cycleLayout()   { if (isDwm) Dwm.cycleLayout(1); else if (isLabwc) return; else Mango.cycleLayout(); }
    function setLayout(name) {                      // by name (the layout menu passes dwm addresses itself)
        if (isLabwc) return;
        if (isMango) { Mango.setLayout(name); return; }
        const l = Dwm.layoutList.find(x => x.name === name);
        if (l) Dwm.setLayout(l.address);
    }
    function switchKeyboard() { if (isDwm) XKb.next(); else if (isLabwc) return; else Mango.switchKeyboard(); }
    function setKeyboard(code) {
        if (isLabwc) return;
        if (isMango) { Mango.setKeyboard(code); return; }
        const codes = Config.keyboardLayouts.map(l => l.code);
        const cur = codes.indexOf(kbCode), want = codes.indexOf(code);
        if (cur < 0 || want < 0 || cur === want) return;
        XKb.setIndex(want);
    }
}
