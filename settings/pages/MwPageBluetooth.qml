import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import "../../core"
import "../components"

MwPage {
    id: page

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool powered: !!adapter && adapter.enabled
    readonly property bool scanning: !!adapter && adapter.discovering

    // connected first, then paired, then the rest by name; unpaired devices only while scanning
    readonly property var devices: {
        const src = Bluetooth.devices ? Bluetooth.devices.values : [];
        const out = [];
        for (let i = 0; i < src.length; i++) {
            const d = src[i];
            if (d.connected || d.paired || page.scanning) out.push(d);
        }
        out.sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired)
                           || (a.name || "").localeCompare(b.name || ""));
        return out;
    }

    function status(d) {
        let s = d.connected ? "Connected" : d.paired ? "Paired" : "Not paired";
        if (d.batteryAvailable === true) s += " · battery " + Math.round((d.battery || 0) * 100) + "%";
        return s;
    }
    function connectOrPair(d) {
        if (d.connected) { if (typeof d.disconnect === "function") d.disconnect(); else d.connected = false; }
        else if (d.paired) { if (typeof d.connect === "function") d.connect(); else d.connected = true; }
        else if (typeof d.pair === "function") d.pair();
    }

    MwGroup {
        title: "Adapter"

        MwInfoRow { visible: !page.adapter; title: "No Bluetooth adapter found"; icon: Theme.icBtOff }
        MwSwitchRow {
            visible: !!page.adapter
            title: "Bluetooth"
            subtitle: page.powered ? "On" : "Off"
            icon: page.powered ? Theme.icBtOn : Theme.icBtOff
            checked: page.powered
            onToggled: v => { if (page.adapter) page.adapter.enabled = v; }
        }
        MwSwitchRow {
            visible: !!(page.powered && page.adapter && page.adapter.discoverable !== undefined)
            title: "Visible to other devices"
            subtitle: "Lets a phone or a laptop find this computer"
            checked: !!(page.adapter && page.adapter.discoverable)
            onToggled: v => { if (page.adapter) page.adapter.discoverable = v; }
        }
        MwRow {
            visible: page.powered
            title: page.scanning ? "Searching for devices…" : "Look for new devices"
            icon: Theme.icRefresh
            MwButton {
                text: page.scanning ? "Stop" : "Scan"
                kind: page.scanning ? "suggested" : "default"
                onClicked: { if (page.adapter) page.adapter.discovering = !page.adapter.discovering; }
            }
        }
    }

    MwGroup {
        visible: page.powered
        title: "Devices"
        description: "Connected devices first. Paired devices connect with one click; new ones show up while a scan is running."

        MwInfoRow { visible: page.devices.length === 0; title: "No paired devices"; subtitle: "Start a scan to find some" }
        Repeater {
            model: page.devices
            delegate: MwRow {
                id: dev
                required property var modelData
                title: modelData.name || modelData.address
                subtitle: page.status(modelData)
                icon: modelData.connected ? Theme.icBtOn : Theme.icBt

                MwButton {
                    text: dev.modelData.connected ? "Disconnect" : dev.modelData.paired ? "Connect" : "Pair"
                    kind: (!dev.modelData.connected) ? "suggested" : "default"
                    onClicked: page.connectOrPair(dev.modelData)
                }
                MwButton {
                    visible: dev.modelData.paired && typeof dev.modelData.forget === "function"
                    kind: "flat"
                    text: "Forget"
                    onClicked: dev.modelData.forget()
                }
            }
        }
    }
}
