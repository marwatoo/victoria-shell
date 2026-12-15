import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../services"
import "../components"

MwPage {
    id: page
    readonly property var timeRe: /^([01]?\d|2[0-3]):[0-5]\d$/

    MwGroup {
        title: "Popups"

        MwSwitchRow {
            title: "Do not disturb"
            subtitle: "No popups (critical ones still show). The history keeps filling"
            icon: Theme.icBellOff
            checked: Notifs.dnd
            onToggled: v => Notifs.dnd = v
        }
        MwSwitchRow {
            title: "Do not disturb on a schedule"
            subtitle: Settings.dndSchedule ? (Notifs.scheduledDnd ? "Quiet now, until " + Settings.dndTo : "Quiet from " + Settings.dndFrom + " to " + Settings.dndTo) : "Quiet every day between two times"
            checked: Settings.dndSchedule
            onToggled: v => Settings.set("dndSchedule", v)
        }
        MwEntryRow {
            visible: Settings.dndSchedule
            title: "Quiet from"
            fieldWidth: 110
            text: Settings.dndFrom
            placeholder: "22:00"
            onAccepted: v => { if (page.timeRe.test(v.trim())) Settings.set("dndFrom", v.trim()); }
        }
        MwEntryRow {
            visible: Settings.dndSchedule
            title: "Quiet until"
            subtitle: "A time earlier than the start means the next morning"
            fieldWidth: 110
            text: Settings.dndTo
            placeholder: "07:00"
            onAccepted: v => { if (page.timeRe.test(v.trim())) Settings.set("dndTo", v.trim()); }
        }
        MwSegRow {
            title: "Popup stays for"
            subtitle: "Apps can ask for their own time. Critical ones stay until clicked"
            options: [{ v: 3000, label: "3 s" }, { v: 6000, label: "6 s" }, { v: 10000, label: "10 s" }, { v: 15000, label: "15 s" }]
            current: Settings.toastMs
            onPicked: v => Settings.set("toastMs", v)
        }
        MwSpinRow {
            title: "Popups at once"
            from: 1; to: 8
            value: Settings.maxToasts
            onMoved: v => Settings.set("maxToasts", v)
        }
        MwRow {
            title: "Try it"
            MwButton {
                text: "Send a test"
                onClicked: Quickshell.execDetached(["notify-send", "-a", "MARWATU", "Test notification", "This is how a popup looks."])
            }
        }
    }

    MwGroup {
        title: "History"

        MwSwitchRow {
            title: "Group by app"
            subtitle: "In the notification center: one heading per app, click it to fold the group"
            checked: Settings.notifGroup
            onToggled: v => Settings.set("notifGroup", v)
        }
        MwSpinRow {
            title: "Notifications kept"
            from: 20; to: 500; step: 20
            value: Settings.notifHistory
            onMoved: v => Settings.set("notifHistory", v)
        }
        MwInfoRow { title: "In the history now"; value: String(Notifs.items.length) }
        MwRow {
            title: "Clear the history"
            MwButton { text: "Clear"; kind: "destructive"; onClicked: Notifs.clear() }
        }
    }

    MwGroup {
        title: "Muted apps"
        description: "Middle click on a notification mutes its app. Muted apps get no popups, but their messages stay in the history."

        MwInfoRow { visible: Notifs.mutedApps.length === 0; title: "No app is muted" }
        Repeater {
            model: Notifs.mutedApps
            delegate: MwRow {
                required property string modelData
                title: modelData
                icon: Theme.icBellOff
                MwButton { text: "Unmute"; onClicked: Notifs.unmuteApp(modelData) }
            }
        }
    }
}
