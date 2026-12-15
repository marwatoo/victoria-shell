import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../services"
import "../../wm"
import "../components"

MwPage {
    id: page

    readonly property string inputHint: Remote.input.hint || (Wm.isDwm ? "install xdotool" : "install wlrctl and wtype, or ydotool")

    MwGroup {
        title: "Remote control"
        description: "Use a browser on the same network (phone, tablet, another computer) as a remote for this one: touchpad, keyboard, "
                     + "media keys, volume, brightness, apps, windows and power. Nothing runs until you switch it on, and it stops when you switch it off. "
                     + "While it is on, anyone on the network who knows the PIN can control this computer."

        MwSwitchRow {
            title: "Enable remote control"
            subtitle: "Starts a small web server (remote.py) on this computer. Off by default"
            icon: Theme.icTablet
            checked: Settings.remoteEnabled
            onToggled: v => Settings.set("remoteEnabled", v)
        }
    }

    MwGroup {
        visible: Settings.remoteEnabled
        title: "Status"

        MwInfoRow {
            title: "Server"
            value: Remote.fatal !== "" ? "Not running" : (Remote.up ? "Running" : "Starting…")
            valueColor: Remote.fatal !== "" ? Theme.yellow : (Remote.up ? Theme.accentLight : Theme.dim)
        }
        MwInfoRow {
            visible: Remote.fatal !== ""
            title: "What went wrong"
            subtitle: Remote.fatal
            danger: true
        }
        MwInfoRow {
            visible: Remote.up
            title: "Open in a browser"
            subtitle: Remote.urls.length > 1 ? "Or: " + Remote.urls.slice(1).join("   ") : "Phone, tablet or computer on the same network"
            value: Remote.urls.length ? Remote.urls[0] : "port " + Remote.port
            valueColor: Theme.accentLight
        }
        MwInfoRow {
            visible: Remote.up
            title: "PIN"
            subtitle: "Asked once per browser, then the browser is remembered"
            value: Remote.pin
        }
        MwInfoRow {
            visible: Remote.up && Remote.tls && Remote.fingerprint !== ""
            title: "Certificate SHA-256"
            subtitle: "Compare it with what the browser's warning page shows"
            value: Remote.fingerprint
        }
        MwInfoRow {
            visible: Remote.up && !Remote.tls
            danger: true
            icon: Theme.icTablet
            title: "Plain HTTP: anyone on the network can read the PIN"
            subtitle: "Fine at home. On a network that is not yours turn on encryption below"
        }
        MwInfoRow {
            visible: Remote.up
            title: "Browsers connected"
            value: String(Remote.clients)
        }
        MwInfoRow {
            visible: Remote.up
            title: "Touchpad and keyboard"
            subtitle: Remote.input.ok ? "Pointer: " + (Remote.input.mouse || "none") + "  ·  keys: " + (Remote.input.keys || "none") + (Remote.input.hint ? "  ·  " + Remote.input.hint : "")
                                      : "Unavailable: " + page.inputHint + ". Media, volume, apps and power still work"
            value: Remote.input.ok ? "Ready" : "Missing"
            valueColor: Remote.input.ok ? Theme.accentLight : Theme.yellow
        }
        MwRow {
            visible: Remote.up
            title: "New PIN"
            subtitle: "Signs every browser out. Or sign them out and keep the PIN"
            MwButton { text: "New PIN"; icon: Theme.icRefresh; onClicked: Remote.newPin() }
            MwButton { text: "Sign everyone out"; kind: "flat"; onClicked: Remote.signOutAll() }
        }
        MwRow {
            title: "Restart the server"
            subtitle: "Use it after installing the input helper or when the address changed"
            MwButton { text: "Restart"; icon: Theme.icRefresh; onClicked: Remote.restart() }
        }
    }

    MwGroup {
        visible: Settings.remoteEnabled
        title: "Network"
        description: "Changing the port or encryption restarts the server. The port (TCP) has to be reachable from the phone: "
                     + "with ufw, for example, sudo ufw allow from 192.168.1.0/24 to any port " + Settings.remotePort + " proto tcp."

        MwSwitchRow {
            title: "Encrypt the connection (HTTPS)"
            subtitle: "Self-signed certificate, made once with openssl. The browser warns once: choose Advanced, then Continue"
            checked: Settings.remoteHttps
            onToggled: v => Settings.set("remoteHttps", v)
        }
        MwEntryRow {
            title: "Port"
            subtitle: "1024 to 65535"
            text: String(Settings.remotePort)
            placeholder: "8765"
            fieldWidth: 100
            onAccepted: v => {
                const n = parseInt(v);
                if (n >= 1024 && n <= 65535) Settings.set("remotePort", n);
            }
        }
    }
}
