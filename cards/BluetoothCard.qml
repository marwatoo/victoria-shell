import QtQuick
import QtQuick.Layouts
import Quickshell.Bluetooth
import "../core"

// Bluetooth panel (placed by Panels.qml, shown when Ui.panel === "bt").
// Click / Enter on a device: connect or disconnect (an unpaired device is paired). Right click: forget it.
// Keys: ↑ ↓ select, Enter connect, S = scan on / off.
Rectangle {
    id: card

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool powered: !!adapter && adapter.enabled
    readonly property bool scanning: !!adapter && adapter.discovering

    // connected first, then paired, then the rest by name; unpaired devices only while scanning
    readonly property var devices: {
        const src = Bluetooth.devices ? Bluetooth.devices.values : [];
        const out = [];
        for (let i = 0; i < src.length; i++) {
            const d = src[i];
            if (d.connected || d.paired || card.scanning) out.push(d);
        }
        out.sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired)
                           || (a.name || "").localeCompare(b.name || ""));
        return out;
    }

    property int sel: -1
    onVisibleChanged: sel = -1

    function setConnected(d, on) {
        if (typeof d.connect === "function") { if (on) d.connect(); else d.disconnect(); }
        else d.connected = on;
    }
    function activate(i) {
        const d = devices[i];
        if (!d) return;
        if (d.connected) setConnected(d, false);
        else if (d.paired) setConnected(d, true);
        else if (typeof d.pair === "function") d.pair();
    }
    function forget(d) { if (typeof d.forget === "function") d.forget(); }
    function move(dir) {
        const n = devices.length;
        if (n === 0) return;
        sel = sel < 0 ? (dir > 0 ? 0 : n - 1) : (sel + dir + n) % n;
        list.positionViewAtIndex(sel, ListView.Contain);
    }
    function toggleScan() { if (adapter && powered) adapter.discovering = !adapter.discovering; }
    function togglePower() { if (adapter) adapter.enabled = !adapter.enabled; }

    width: 340
    height: col.implicitHeight + 24
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "Bluetooth"
                color: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
                Layout.fillWidth: true
                wrapMode: Text.Wrap
            }
            // scan
            MouseArea {
                visible: card.powered
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                hoverEnabled: true
                onClicked: card.toggleScan()
                Rectangle { anchors.fill: parent; radius: Theme.radius
                            color: card.scanning ? Theme.accent : (parent.containsMouse ? Theme.alt : "transparent") }
                Text { anchors.centerIn: parent; text: Theme.icRefresh
                       color: card.scanning ? Theme.accentText : Theme.accentLight
                       font.family: Theme.font; font.pixelSize: Theme.iconSize }
            }
            // power switch
            MouseArea {
                visible: !!card.adapter
                Layout.preferredWidth: 40; Layout.preferredHeight: 22
                onClicked: card.togglePower()
                Rectangle {
                    anchors.fill: parent; radius: height / 2
                    color: card.powered ? Theme.accent : Theme.border
                    Rectangle {
                        width: 16; height: 16; radius: 8; color: Theme.accentText
                        anchors.verticalCenter: parent.verticalCenter
                        x: card.powered ? parent.width - width - 3 : 3
                    }
                }
            }
        }

        Text {
            visible: !card.adapter || !card.powered || card.devices.length === 0
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            Layout.topMargin: 6; Layout.bottomMargin: 6
            horizontalAlignment: Text.AlignHCenter
            text: !card.adapter ? "No Bluetooth adapter"
                : !card.powered ? "Bluetooth is off"
                : card.scanning ? "Searching…" : "No paired devices  (S: scan)"
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 320)
            visible: card.powered && card.devices.length > 0
            clip: true
            spacing: 2
            model: card.devices
            boundsBehavior: Flickable.StopAtBounds

            delegate: MouseArea {
                id: row
                required property var modelData
                required property int index
                readonly property bool on: modelData.connected

                width: ListView.view.width
                height: 36
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) card.forget(modelData);
                    else card.activate(index);
                }

                Rectangle {
                    anchors.fill: parent; radius: Theme.radius
                    color: card.sel === row.index ? Theme.selected : (row.on || row.containsMouse ? Theme.hoverBg : "transparent")
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8; anchors.rightMargin: 8
                    spacing: 8
                    Text {
                        text: row.on ? Theme.icBtOn : Theme.icBt
                        color: row.on ? Theme.accent : Theme.accentLight
                        font.family: Theme.font; font.pixelSize: Theme.iconSize
                    }
                    Text {
                        Layout.fillWidth: true
                        text: row.modelData.name || row.modelData.address
                        elide: Text.ElideRight
                        color: row.on ? Theme.white : Theme.fg
                        font.family: Theme.font; font.pixelSize: Theme.fontSize
                        font.bold: row.on
                    }
                    Text {
                        visible: row.modelData.batteryAvailable === true
                        text: Theme.icHeadset + " " + Math.round((row.modelData.battery || 0) * 100) + "%"
                        color: Theme.dim
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                    }
                    Text {
                        visible: !row.modelData.paired && !row.modelData.connected
                        text: "new"
                        color: Theme.yellow
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            text: "click: connect / disconnect  ·  right click: forget  ·  S: scan"
            color: Theme.border
            wrapMode: Text.Wrap
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
    }
}
