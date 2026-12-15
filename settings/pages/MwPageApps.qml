import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../components"

MwPage {
    id: page

    MwGroup {
        title: "Terminal"

        MwEntryRow {
            title: "Command"
            subtitle: "Used for programs that need a terminal (launcher, updates, editing files). Words are split on spaces"
            text: Settings.terminal
            placeholder: "st -e"
            fieldWidth: 200
            onAccepted: v => { if (v.trim() !== "") Settings.set("terminal", v.trim()); }
        }
    }

    MwGroup {
        title: "File manager"
        description: "The popup file manager (SUPER+SHIFT+e in your config)."

        MwEntryRow {
            title: "Starts in"
            text: Settings.filesStart
            placeholder: "~"
            fieldWidth: 200
            onAccepted: v => Settings.set("filesStart", v.trim() === "" ? "~" : v.trim())
        }
        MwSwitchRow {
            title: "Show hidden files"
            checked: Settings.filesHidden
            onToggled: v => Settings.set("filesHidden", v)
        }
        MwSegRow {
            title: "Sort by"
            options: [{ v: "name", label: "Name" }, { v: "size", label: "Size" }, { v: "mtime", label: "Date" }, { v: "ext", label: "Type" }]
            current: Settings.filesSort
            onPicked: v => Settings.set("filesSort", v)
        }
    }

    MwGroup {
        title: "Emoji picker"

        MwSpinRow { title: "Emojis per row"; from: 5; to: 14; value: Settings.emojiCols; onMoved: v => Settings.set("emojiCols", v) }
        MwSwitchRow { title: "Skin-tone variants"; checked: Settings.emojiTones; onToggled: v => Settings.set("emojiTones", v) }
        MwSwitchRow { title: "Simple emojis only"; subtitle: "Hide combined emojis, flags and keycaps"; checked: Settings.emojiSimple; onToggled: v => Settings.set("emojiSimple", v) }
    }

    MwGroup {
        title: "YouTube download"

        MwEntryRow {
            title: "Save videos in"
            subtitle: "Empty = ~/Videos"
            text: Settings.ytdlFolder
            placeholder: "~/Videos"
            fieldWidth: 220
            onAccepted: v => Settings.set("ytdlFolder", v.trim().replace(/^~/, Quickshell.env("HOME")))
        }
    }
}
