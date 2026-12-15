import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../services"
import "../components"

MwPage {
    id: page

    MwGroup {
        title: "KDE Connect"
        description: "The phone module talks to the KDE Connect app on your phone through a small Python script (Config.kdcScript). "
                     + "It shares its identity with GSConnect, so run only one of the two."

        MwSwitchRow {
            title: "Enable the phone module"
            subtitle: "Shows the phone in the bar and starts the KDE Connect helper"
            icon: Theme.icPhone
            checked: Settings.kdcEnabled
            onToggled: v => Settings.set("kdcEnabled", v)
        }
    }

    MwGroup {
        visible: Settings.kdcEnabled
        title: "Status"

        MwInfoRow {
            title: "Helper"
            value: Kdc.fatal !== "" ? "Not running" : (Kdc.up ? "Running" : "Starting…")
            valueColor: Kdc.fatal !== "" ? Theme.yellow : (Kdc.up ? Theme.accentLight : Theme.dim)
        }
        MwInfoRow {
            visible: Kdc.fatal !== ""
            title: "What went wrong"
            subtitle: Kdc.fatal
            danger: true
        }
        MwInfoRow { visible: Kdc.up; title: "This computer is shown as"; value: Kdc.selfName }
        MwInfoRow {
            visible: Kdc.up
            title: "Connected phones"
            value: Kdc.online.length === 0 ? "None" : Kdc.online.map(d => d.name).join(", ")
        }
        MwInfoRow {
            visible: Kdc.up && Kdc.pairRequests > 0
            title: "Pairing requests"
            subtitle: "Open the phone popup in the bar to accept them"
            value: String(Kdc.pairRequests)
            valueColor: Theme.yellow
        }
        MwRow {
            title: "Restart the helper"
            subtitle: "Use it after installing KDE Connect on the phone or stopping GSConnect"
            MwButton { text: "Restart"; icon: Theme.icRefresh; onClicked: Kdc.restart() }
        }
    }
}
