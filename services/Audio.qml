pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

// Default output (sink) and input (source), the device lists and the playing apps.
// Shared by the bar and the audio card.
Singleton {
    id: root

    readonly property var nodeList: Pipewire.nodes ? Pipewire.nodes.values : []

    // nodes have to be bound before their properties / volume can be read
    PwObjectTracker { objects: root.nodeList.concat([Pipewire.defaultAudioSink, Pipewire.defaultAudioSource]) }

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var out: sink ? sink.audio : null
    readonly property var mic: source ? source.audio : null

    readonly property real vol: out ? out.volume : 0
    readonly property bool muted: out ? out.muted : true
    readonly property real micVol: mic ? mic.volume : 0
    readonly property bool micMuted: mic ? mic.muted : true

    function cls(n) { return (n && n.properties) ? (n.properties["media.class"] || "") : ""; }
    function nodeName(n) {
        if (!n) return "";
        return n.nickname || n.description || n.name || "";
    }

    // output devices, input devices, and apps that are playing sound
    readonly property var sinks: nodeList.filter(n => {
        const c = cls(n);
        return c !== "" ? c === "Audio/Sink" : (n.isSink && !n.isStream);
    })
    readonly property var sources: nodeList.filter(n => {
        const c = cls(n);
        return c !== "" ? c === "Audio/Source" : (!n.isSink && !n.isStream && n.audio);
    })
    readonly property var apps: nodeList.filter(n => {
        const c = cls(n);
        return c !== "" ? c === "Stream/Output/Audio" : (n.isSink && n.isStream && n.audio);
    })

    function appName(n) {
        const p = n.properties || {};
        return p["application.name"] || n.nickname || n.description || n.name || "?";
    }

    readonly property string sinkName: nodeName(sink)
    readonly property string sourceName: nodeName(source)

    function setVolume(v)    { if (out) out.volume = Math.max(0, Math.min(1, v)); }
    function setMicVolume(v) { if (mic) mic.volume = Math.max(0, Math.min(1, v)); }
    function toggleMute()    { if (out) out.muted = !out.muted; }
    function toggleMicMute() { if (mic) mic.muted = !mic.muted; }

    function useSink(n)   { Pipewire.preferredDefaultAudioSink = n; }
    function useSource(n) { Pipewire.preferredDefaultAudioSource = n; }
}
