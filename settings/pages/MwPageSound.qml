import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../services"
import "../components"

MwPage {
    id: page

    function deviceOptions(list) { return list.map(n => ({ v: n, label: Audio.nodeName(n) || "?" })); }

    MwGroup {
        title: "Output"

        MwSliderRow {
            title: "Volume"
            subtitle: Audio.sinkName !== "" ? Audio.sinkName : "No output device"
            icon: Audio.muted ? Theme.icVolMute : Theme.icVolHigh
            from: 0; to: 100; step: 1; unit: "%"
            value: Audio.vol * 100
            onMoved: v => Audio.setVolume(v / 100)
        }
        MwSwitchRow {
            title: "Mute"
            checked: Audio.muted
            onToggled: v => { if (Audio.out) Audio.out.muted = v; }
        }
        MwChoiceRow {
            title: "Output device"
            options: page.deviceOptions(Audio.sinks)
            current: Audio.sink
            onPicked: v => Audio.useSink(v)
        }
        MwRow {
            title: "Test the speakers"
            MwButton {
                text: "Play a sound"
                icon: Theme.icPlay
                onClicked: Quickshell.execDetached(["sh", "-c",
                    'for f in /usr/share/sounds/freedesktop/stereo/audio-volume-change.oga /usr/share/sounds/freedesktop/stereo/bell.oga; do '
                    + '[ -f "$f" ] || continue; for p in pw-play paplay; do command -v $p >/dev/null 2>&1 && exec $p "$f"; done; done; '
                    + 'notify-send -a MARWATU "No test sound" "Install sound-theme-freedesktop and pipewire-pulse (paplay)"'])
            }
        }
    }

    MwGroup {
        title: "Input"

        MwSliderRow {
            title: "Microphone volume"
            subtitle: Audio.sourceName !== "" ? Audio.sourceName : "No input device"
            icon: Audio.micMuted ? Theme.icMicOff : Theme.icMic
            from: 0; to: 100; step: 1; unit: "%"
            value: Audio.micVol * 100
            onMoved: v => Audio.setMicVolume(v / 100)
        }
        MwSwitchRow {
            title: "Mute the microphone"
            checked: Audio.micMuted
            onToggled: v => { if (Audio.mic) Audio.mic.muted = v; }
        }
        MwChoiceRow {
            title: "Input device"
            options: page.deviceOptions(Audio.sources)
            current: Audio.source
            onPicked: v => Audio.useSource(v)
        }
    }

    MwGroup {
        title: "Applications"
        description: "Apps that are playing sound right now."

        MwInfoRow { visible: Audio.apps.length === 0; title: "No app is playing sound"; icon: Theme.icMusic }
        Repeater {
            model: Audio.apps
            delegate: MwRow {
                id: app
                required property var modelData
                title: Audio.appName(modelData)
                icon: Theme.icMusic
                MwSlider {
                    Layout.preferredWidth: 180
                    value: app.modelData.audio ? app.modelData.audio.volume : 0
                    onMoved: v => { if (app.modelData.audio) app.modelData.audio.volume = v; }
                }
                MwButton {
                    icon: (app.modelData.audio && app.modelData.audio.muted) ? Theme.icVolMute : Theme.icVolMed
                    kind: "flat"
                    onClicked: { if (app.modelData.audio) app.modelData.audio.muted = !app.modelData.audio.muted; }
                }
            }
        }
    }

    MwGroup {
        title: "Keys"

        MwSegRow {
            title: "Volume key step"
            subtitle: "Used by  qs ipc call audio up / down.  Bind those instead of setvol.sh in config.conf to use this step"
            options: [{ v: 1, label: "1%" }, { v: 2, label: "2%" }, { v: 5, label: "5%" }, { v: 10, label: "10%" }]
            current: Settings.volumeStep
            onPicked: v => Settings.set("volumeStep", v)
        }
    }
}
