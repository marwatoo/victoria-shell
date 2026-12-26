pragma Singleton
import QtQuick
import Quickshell
import "../core"

// Privacy indicator: which apps are using the microphone, a camera or a screen capture right now.
// Read from the PipeWire streams that Audio.qml already tracks (no extra process):
//   Stream/Input/Audio                      an app records from a microphone
//   Stream/Input/Video + media.role=Camera  an app reads a webcam
//   Stream/Input/Video (any other role)     an app receives a screen share (portal / wlroots screencast)
// wf-recorder does not use PipeWire: the bar already shows its own REC badge for it.
// Streams that only measure levels or capture what a speaker plays are ignored (Config.privacyIgnore: apps to skip too).
Singleton {
    id: root

    function prop(n, k) { return (n && n.properties && n.properties[k]) || ""; }
    function appOf(n)   { return prop(n, "application.name") || n.nickname || n.description || n.name || "?"; }

    function skip(n) {
        if (prop(n, "stream.monitor") === "true") return true;            // level meters (pavucontrol...)
        if (prop(n, "stream.capture.sink") === "true") return true;       // records what the speakers play, not a microphone
        if (/peak detect/i.test(prop(n, "media.name"))) return true;
        return Config.privacyIgnore.indexOf(appOf(n).toLowerCase()) >= 0;
    }

    function names(match) {
        const out = [];
        for (const n of Audio.nodeList) {
            if (!n || skip(n) || !match(n)) continue;
            const a = appOf(n);
            if (out.indexOf(a) < 0) out.push(a);
        }
        return out;
    }

    readonly property var micApps: names(n => prop(n, "media.class") === "Stream/Input/Audio")
    readonly property var camApps: names(n => prop(n, "media.class") === "Stream/Input/Video" && prop(n, "media.role") === "Camera")
    readonly property var screenApps: names(n => prop(n, "media.class") === "Stream/Input/Video" && prop(n, "media.role") !== "Camera")

    readonly property bool mic: micApps.length > 0
    readonly property bool cam: camApps.length > 0
    readonly property bool screen: screenApps.length > 0
    readonly property bool active: mic || cam || screen
    // camera / screen are the serious ones (red), a microphone alone is amber
    readonly property bool serious: cam || screen

    readonly property string icons: (screen ? Theme.icShotScreen : "") + (cam ? (screen ? " " : "") + Theme.icWebcam : "")
                                    + (mic ? ((screen || cam) ? " " : "") + Theme.icMic : "")
    readonly property var allApps: micApps.concat(camApps, screenApps).filter((a, i, l) => l.indexOf(a) === i)
    // one app: its name, several: how many
    readonly property string label: allApps.length === 1 ? allApps[0] : (allApps.length > 1 ? String(allApps.length) : "")

    function describe() {
        const parts = [];
        if (screen) parts.push("Screen: " + screenApps.join(", "));
        if (cam) parts.push("Camera: " + camApps.join(", "));
        if (mic) parts.push("Microphone: " + micApps.join(", "));
        return parts.join("\n");
    }
    function notifyDetails() {
        Quickshell.execDetached(["notify-send", "-a", "victoria-shell", "-i", "preferences-system-privacy", "In use right now", describe() || "Nothing"]);
    }
}
