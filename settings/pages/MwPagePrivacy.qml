import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../services"
import "../components"

MwPage {
    id: page

    MwGroup {
        title: "Clipboard history"
        description: "History is kept in memory only, unless you switch on “Keep history after restart”. Keys, tokens and passwords matching Config.clipIgnore are never recorded."

        MwSwitchRow {
            title: "Record the clipboard"
            subtitle: "Turn off to stop collecting new entries"
            checked: !Clip.paused
            onToggled: v => Clip.paused = !v
        }
        MwSwitchRow {
            title: "Keep copied images"
            subtitle: "Pictures join the history with a thumbnail (stored in ~/.cache/victoria-shell/clip)"
            checked: Settings.clipImages
            onToggled: v => Settings.set("clipImages", v)
        }
        MwSwitchRow {
            title: "Keep history after restart"
            subtitle: "Saved as plain text in ~/.local/state/victoria-shell (private folder)"
            checked: Settings.clipPersist
            onToggled: v => Settings.set("clipPersist", v)
        }
        MwSegRow {
            visible: Settings.clipPersist
            title: "Forget entries older than"
            options: [{ v: 1, label: "1 h" }, { v: 6, label: "6 h" }, { v: 24, label: "1 day" }, { v: 72, label: "3 days" }, { v: 0, label: "Never" }]
            current: Settings.clipTtlHours
            onPicked: v => Settings.set("clipTtlHours", v)
        }
        MwSpinRow {
            title: "Entries kept"
            from: 10; to: 300; step: 10
            value: Settings.clipMaxItems
            onMoved: v => Settings.set("clipMaxItems", v)
        }
        MwInfoRow { title: "In the history now"; value: String(Clip.count) }
        MwRow {
            title: "Clear the history"
            subtitle: "Pinned entries stay"
            MwButton { text: "Clear"; kind: "destructive"; onClicked: Clip.clear() }
        }
    }

    MwGroup {
        title: "Microphone, camera and screen"
        description: "The bar shows a badge while an app uses the microphone (amber) or a camera or screen share (red). Click it to see which apps. Use Config.privacyIgnore to skip an app."

        MwInfoRow {
            title: "Right now"
            icon: Theme.icMic
            value: Privacy.active ? "Something is in use" : "Nothing is in use"
            valueColor: Privacy.active ? Theme.yellow : Theme.dim
        }
        MwSwitchRow {
            title: "Show the privacy indicator"
            checked: Settings.modulesOff.indexOf("privacy") < 0
            onToggled: v => {
                const off = Settings.modulesOff.slice();
                const i = off.indexOf("privacy");
                if (v && i >= 0) off.splice(i, 1);
                else if (!v && i < 0) off.push("privacy");
                Settings.set("modulesOff", off);
            }
        }
    }

    MwGroup {
        title: "Screenshots"

        MwInfoRow { title: "Saved in"; value: "~/Pictures/Screenshots" }
        MwRow {
            title: "Take one"
            MwButton { text: "Region"; icon: Theme.icShotRegion; onClicked: Screenshot.region() }
            MwButton { text: "Screen"; icon: Theme.icShotScreen; onClicked: Screenshot.full("") }
        }
        MwRow {
            title: "Open the folder"
            MwButton { text: "Open"; onClicked: Quickshell.execDetached(["sh", "-c", 'mkdir -p "$HOME/Pictures/Screenshots"; exec xdg-open "$HOME/Pictures/Screenshots"']) }
        }
    }
}
