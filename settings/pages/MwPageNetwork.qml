import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../services"
import "../components"

MwPage {
    id: page

    property string ask: ""        // ssid waiting for a password

    Component.onCompleted: Net.rescan()

    function pick(ap) {
        if (ap.active) return;
        if (ap.secure && !ap.saved) { ask = (ask === ap.ssid ? "" : ap.ssid); return; }
        Net.connect(ap.ssid, "");
    }

    MwGroup {
        title: "Wi-Fi"

        MwSwitchRow {
            title: "Wi-Fi"
            subtitle: Net.kind === "wifi" ? "Connected to " + Net.name : "Not connected"
            icon: Net.radio ? Net.icon : Theme.icWifiOff
            checked: Net.radio
            onToggled: v => Net.setRadio(v)
        }
        MwInfoRow {
            visible: Net.kind === "ethernet"
            title: "Wired connection"
            subtitle: Net.name
            icon: Theme.icEthernet
            value: "Connected"
        }
        MwRow {
            visible: Net.kind === "wifi"
            title: "Share this network"
            subtitle: "A QR code a phone camera scans to join " + Net.name + ". Also under Share on each saved network below"
            icon: Theme.icQr
            MwButton { text: "QR code"; onClicked: Qr.openWifi("") }
        }
        MwRow {
            visible: Net.radio
            title: "Look for networks"
            subtitle: Net.message
            MwButton { text: "Scan"; icon: Theme.icRefresh; onClicked: Net.rescan() }
        }
    }

    MwGroup {
        visible: Net.radio
        title: "Networks"
        description: "Click a network to connect. A saved network connects without asking again."

        MwInfoRow { visible: Net.aps.length === 0; title: "No networks found yet" }
        Repeater {
            model: Net.aps
            delegate: MwBlock {
                id: blk
                required property var modelData

                MwRow {
                    title: blk.modelData.ssid
                    subtitle: (blk.modelData.active ? "Connected · " : blk.modelData.saved ? "Saved · " : "")
                              + (blk.modelData.secure ? "Secured · " : "Open · ") + blk.modelData.signal + "%"
                    icon: Net.signalIcon(blk.modelData.signal)
                    clickable: !blk.modelData.active
                    onClicked: page.pick(blk.modelData)

                    MwButton { visible: blk.modelData.active || blk.modelData.saved; kind: "flat"; icon: Theme.icQr; text: "Share"; onClicked: Qr.openWifi(blk.modelData.ssid) }
                    MwButton { visible: blk.modelData.active; text: "Disconnect"; onClicked: Net.disconnect() }
                    MwButton { visible: blk.modelData.saved && !blk.modelData.active; kind: "flat"; text: "Forget"; onClicked: Net.forget(blk.modelData.ssid) }
                    Text {
                        visible: blk.modelData.active
                        text: Theme.icCheck
                        color: Theme.accent
                        font.family: Theme.font; font.pixelSize: Theme.iconSize + 2
                    }
                }
                MwEntryRow {
                    visible: page.ask === blk.modelData.ssid
                    title: "Password for " + blk.modelData.ssid
                    password: true
                    autoFocus: true
                    commitOnFocusOut: false
                    placeholder: "Enter, to connect"
                    onAccepted: v => { Net.connect(blk.modelData.ssid, v); page.ask = ""; }
                }
            }
        }
    }
}
