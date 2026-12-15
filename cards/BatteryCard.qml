import QtQuick
import QtQuick.Layouts
import Quickshell.Services.UPower
import "../core"

// Battery popup (right click on the battery): charge, time left, power draw, health, power profile.
Rectangle {
    id: card

    readonly property var bat: UPower.displayDevice
    readonly property bool ok: !!(bat && bat.ready)
    readonly property int pct: ok ? Math.round(bat.percentage * 100) : 0
    readonly property bool charging: ok && bat.state === UPowerDeviceState.Charging
    readonly property bool full: ok && bat.state === UPowerDeviceState.FullyCharged

    width: 280
    height: col.implicitHeight + 24
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    function stateText() {
        if (!ok) return "Unknown";
        switch (bat.state) {
        case UPowerDeviceState.Charging:         return "Charging";
        case UPowerDeviceState.Discharging:      return "Discharging";
        case UPowerDeviceState.FullyCharged:     return "Fully charged";
        case UPowerDeviceState.Empty:            return "Empty";
        case UPowerDeviceState.PendingCharge:    return "Waiting to charge";
        case UPowerDeviceState.PendingDischarge: return "Waiting to discharge";
        default:                                 return "Unknown";
        }
    }
    function fmtTime(sec) {
        if (!(sec > 0)) return "";
        const h = Math.floor(sec / 3600), m = Math.round((sec % 3600) / 60);
        return h > 0 ? h + " h " + String(m).padStart(2, "0") + " min" : m + " min";
    }
    function fmtW(v)  { return (Math.abs(v)).toFixed(1) + " W"; }
    function fmtWh(v) { return v.toFixed(1) + " Wh"; }

    // label / value rows that have something to show
    readonly property var rows: {
        const r = [];
        if (!ok) return r;
        r.push({ k: "Status", v: stateText() });
        const t = charging ? fmtTime(bat.timeToFull) : fmtTime(bat.timeToEmpty);
        if (t !== "") r.push({ k: charging ? "Time to full" : "Time left", v: t });
        if (Math.abs(bat.changeRate) > 0.01) r.push({ k: charging ? "Charge rate" : "Power draw", v: fmtW(bat.changeRate) });
        if (bat.energyCapacity > 0) r.push({ k: "Energy", v: fmtWh(bat.energy) + " / " + fmtWh(bat.energyCapacity) });
        if (bat.healthSupported) r.push({ k: "Health", v: Math.round(bat.healthPercentage) + "%" });
        return r;
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "Battery"
                color: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
                Layout.fillWidth: true
                wrapMode: Text.Wrap
            }
            Text {
                text: card.pct + "%"
                color: card.charging ? Theme.accentLight : (card.pct <= 15 ? Theme.yellow : Theme.white)
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 6; font.bold: true
            }
        }

        // charge bar
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 8
            radius: 4
            color: Theme.border
            Rectangle {
                width: parent.width * card.pct / 100
                height: parent.height
                radius: 4
                color: card.charging || card.full ? Theme.green : (card.pct <= 15 ? Theme.red : (card.pct <= 30 ? Theme.yellow : Theme.accent))
            }
        }

        Repeater {
            model: card.rows
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                Text {
                    text: modelData.k
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                }
                Text {
                    text: modelData.v
                    color: Theme.fg
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 1; font.bold: true
                }
            }
        }

        // power profile (needs power-profiles-daemon)
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border
        }
        Text {
            text: "Power profile"
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: [
                    { p: PowerProfile.PowerSaver,  label: "Saver",    show: true },
                    { p: PowerProfile.Balanced,    label: "Balanced", show: true },
                    { p: PowerProfile.Performance, label: "Perf",     show: PowerProfiles.hasPerformanceProfile }
                ]
                delegate: MouseArea {
                    id: pb
                    required property var modelData
                    visible: modelData.show
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 30
                    hoverEnabled: true
                    onClicked: PowerProfiles.profile = modelData.p
                    Rectangle {
                        anchors.fill: parent; radius: Theme.radius
                        color: PowerProfiles.profile === pb.modelData.p ? Theme.accent : (pb.containsMouse ? Theme.alt : Theme.alt)
                        opacity: PowerProfiles.profile === pb.modelData.p || pb.containsMouse ? 1 : 0.7
                    }
                    Text {
                        anchors.centerIn: parent
                        text: pb.modelData.label
                        color: PowerProfiles.profile === pb.modelData.p ? Theme.accentText : Theme.fg
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 2; font.bold: true
                    }
                }
            }
        }
    }
}
