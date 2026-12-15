import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../services"
import "../components"

MwPage {
    id: page

    readonly property bool wide: Settings.localsendAccept === "auto" && Settings.localsendPin === ""

    MwGroup {
        title: "LocalSend"
        description: "Send files, folders and text to the LocalSend app on phones and computers on the same network, and receive from them. "
                     + "No internet and no account needed."

        MwSwitchRow {
            title: "Enable LocalSend"
            subtitle: "Starts the LocalSend service and shows it in the bar. While it is on, other devices on the network can see this computer"
            icon: Theme.icShare
            checked: Settings.localsendEnabled
            onToggled: v => Settings.set("localsendEnabled", v)
        }
    }

    MwGroup {
        visible: Settings.localsendEnabled
        title: "Status"

        MwInfoRow {
            title: "Service"
            value: LocalSend.fatal !== "" ? "Not running" : (LocalSend.up ? "Running" : "Starting…")
            valueColor: LocalSend.fatal !== "" ? Theme.yellow : (LocalSend.up ? Theme.accentLight : Theme.dim)
        }
        MwInfoRow {
            visible: LocalSend.fatal !== ""
            title: "What went wrong"
            subtitle: LocalSend.fatal
            danger: true
        }
        MwInfoRow { visible: LocalSend.up; title: "Visible to others as"; value: LocalSend.selfName }
        MwInfoRow {
            visible: LocalSend.up && LocalSend.ips.length > 0
            title: "Address"
            value: LocalSend.ips[0] + ":" + LocalSend.port + (LocalSend.secure ? "  (encrypted)" : "  (plain HTTP)")
        }
        MwInfoRow {
            visible: LocalSend.up
            title: "Devices nearby"
            value: String(LocalSend.peerIds.length)
        }
        MwRow {
            title: "Look for devices"
            subtitle: LocalSend.log ? LocalSend.log.msg : "Announces this computer and scans the local network"
            MwButton { text: "Scan"; icon: Theme.icRefresh; enabled: LocalSend.up; onClicked: LocalSend.refresh() }
            MwButton { text: "Restart"; kind: "flat"; onClicked: LocalSend.restart(true) }
        }
        MwEntryRow {
            title: "Add a device by IP address"
            subtitle: "For networks that block discovery. Add :port when the other device does not use 53317"
            placeholder: "192.168.1.20"
            fieldWidth: 180
            commitOnFocusOut: false
            onAccepted: v => {
                const m = v.trim().match(/^(.*?)(?::(\d{1,5}))?$/);
                if (m && m[1] !== "") LocalSend.addPeer(m[1], m[2] ? parseInt(m[2]) : 0);
                clear();
            }
        }
    }

    MwGroup {
        title: "Receiving"
        description: "A PIN is the password of LocalSend: whoever wants to send you something must type it first. "
                     + "It is kept in settings.json in the bar's state folder, so it is part of a settings backup."

        MwSegRow {
            title: "When something is sent to you"
            options: [{ v: "ask", label: "Ask me" }, { v: "auto", label: "Save at once" }]
            current: Settings.localsendAccept
            onPicked: v => Settings.set("localsendAccept", v)
        }
        MwEntryRow {
            title: "PIN"
            subtitle: "Empty = no PIN. Senders are blocked for a while after 3 wrong tries"
            text: Settings.localsendPin
            placeholder: "no PIN"
            password: true
            fieldWidth: 160
            onAccepted: v => Settings.set("localsendPin", v.trim().slice(0, 32))
        }
        MwEntryRow {
            title: "Save files in"
            subtitle: "Empty = ~/Downloads"
            text: Settings.localsendDir
            placeholder: "~/Downloads"
            fieldWidth: 220
            onAccepted: v => Settings.set("localsendDir", v.trim().replace(/^~/, Quickshell.env("HOME")))
        }
        MwInfoRow {
            visible: page.wide
            danger: true
            icon: Theme.icShare
            title: "Anyone on this network can put files in that folder"
            subtitle: "Set a PIN, or choose Ask me"
        }
    }

    MwGroup {
        title: "This device"
        description: "Changing the name, the port or encryption restarts the service."

        MwEntryRow {
            title: "Name shown to others"
            subtitle: "Empty = this computer's host name"
            text: Settings.localsendAlias
            placeholder: LocalSend.selfName !== "" ? LocalSend.selfName : "host name"
            fieldWidth: 200
            onAccepted: v => Settings.set("localsendAlias", v.trim().slice(0, 40))
        }
        MwSwitchRow {
            title: "Encrypt transfers (HTTPS)"
            subtitle: "Needs openssl once, to make this computer's certificate. Without it the service falls back to plain HTTP"
            checked: Settings.localsendHttps
            onToggled: v => Settings.set("localsendHttps", v)
        }
        MwEntryRow {
            title: "Port"
            subtitle: "53317 is what every LocalSend app uses. Change it only if the LocalSend app runs on this computer too (then use another port here and add this computer by IP address elsewhere)"
            text: String(Settings.localsendPort)
            placeholder: "53317"
            fieldWidth: 100
            onAccepted: v => {
                const n = parseInt(v);
                if (n >= 1024 && n <= 65535) Settings.set("localsendPort", n);
            }
        }
    }
}
