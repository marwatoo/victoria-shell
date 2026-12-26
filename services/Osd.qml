pragma Singleton
import QtQuick
import Quickshell
import "../core"

// Small on-screen popup when the volume, the microphone mute or the brightness changes
// (keys, `qs ipc call audio up`, ...). Drawn by OsdWindow.qml. It stays quiet while you are using the
// matching panel (the slider already shows the value) and during the first seconds after start-up.
// the window now fades and slides in and out (OsdWindow.qml) and the bar glides to the new value.
Singleton {
    id: root

    property string kind: ""          // "vol" | "mic" | "bri"
    property bool shown: false
    property bool ready: false

    readonly property string icon: {
        if (kind === "vol") return Audio.muted ? Theme.icVolMute : Audio.vol < 0.34 ? Theme.icVolLow : Audio.vol < 0.67 ? Theme.icVolMed : Theme.icVolHigh;
        if (kind === "mic") return Audio.micMuted ? Theme.icMicOff : Theme.icMic;
        if (kind === "bri") return Brightness.level < 0.34 ? Theme.glyph(0xf00de) : Brightness.level < 0.67 ? Theme.icBrightness : Theme.glyph(0xf00e0);
        return "";
    }
    readonly property real value: kind === "vol" ? (Audio.muted ? 0 : Audio.vol) : kind === "bri" ? Brightness.level : (Audio.micMuted ? 0 : Audio.micVol)
    readonly property string text: kind === "mic" && Audio.micMuted ? "Muted" : Math.round(value * 100) + "%"
    readonly property bool bar: true

    function flash(k) {
        if (!ready) return;
        if ((k === "vol" || k === "mic") && Ui.panel === "audio") return;
        if (k === "bri" && Ui.panel === "brightness") return;
        kind = k;
        shown = true;
        hide.restart();
    }

    Timer { id: hide; interval: 1300; onTriggered: root.shown = false }
    Timer { interval: 6000; running: true; onTriggered: root.ready = true }

    Connections {
        target: Audio
        function onVolChanged()      { root.flash("vol"); }
        function onMutedChanged()    { root.flash("vol"); }
        function onMicMutedChanged() { root.flash("mic"); }
        function onMicVolChanged()   { root.flash("mic"); }
    }
    Connections {
        target: Brightness
        function onLevelChanged() { root.flash("bri"); }
    }
}
