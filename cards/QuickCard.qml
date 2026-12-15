import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import "../core"
import "../services"
import "../settings"
import "../widgets"

// Quick settings: one panel for the switches and sliders you reach for most (placed by Panels.qml, shown when
// Ui.panel === "quick"; bar module "quick", or `qs ipc call panel toggle quick`).
// Left click on a tile switches it, right click opens its own popup (Wi-Fi list, Bluetooth devices, night light).
Rectangle {
    id: card

    readonly property var bt: Bluetooth.defaultAdapter
    readonly property bool btOn: !!bt && bt.enabled
    readonly property int btConnected: {
        const src = Bluetooth.devices ? Bluetooth.devices.values : [];
        let n = 0;
        for (let i = 0; i < src.length; i++) if (src[i].connected) n++;
        return n;
    }
    readonly property string profileName: PowerProfiles.profile === PowerProfile.PowerSaver ? "Power saver"
                                        : PowerProfiles.profile === PowerProfile.Performance ? "Performance" : "Balanced"
    function cycleProfile() {
        const order = PowerProfiles.hasPerformanceProfile
            ? [PowerProfile.PowerSaver, PowerProfile.Balanced, PowerProfile.Performance]
            : [PowerProfile.PowerSaver, PowerProfile.Balanced];
        PowerProfiles.profile = order[(order.indexOf(PowerProfiles.profile) + 1) % order.length];
    }
    function openPanel(name) { Ui.toggle(name, Ui.screenName); }

    width: 360
    height: col.implicitHeight + 24
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    // one switch: icon, name, one line of state. checked = filled with the accent colour
    component Tile: MouseArea {
        id: tile
        property string icon: ""
        property string title: ""
        property string subtitle: ""
        property bool checked: false
        signal detail()
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: 52
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => { if (mouse.button === Qt.RightButton) tile.detail(); else tile.activated(); }
        signal activated()

        Rectangle {
            anchors.fill: parent
            radius: Theme.radius + 2
            color: tile.checked ? Theme.accent : Theme.alt
            opacity: tile.containsMouse ? 1 : 0.9
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 8
            spacing: 10
            Text {
                text: tile.icon
                color: tile.checked ? Theme.accentText : Theme.accentLight
                font.family: Theme.font; font.pixelSize: Theme.iconSize + 4
            }
            Column {
                Layout.fillWidth: true
                Text {
                    width: parent.width
                    text: tile.title
                    elide: Text.ElideRight
                    color: tile.checked ? Theme.accentText : Theme.fg
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 1; font.bold: true
                }
                Text {
                    width: parent.width
                    visible: text !== ""
                    text: tile.subtitle
                    elide: Text.ElideRight
                    color: tile.checked ? Theme.accentText : Theme.dim
                    opacity: tile.checked ? 0.85 : 1
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                }
            }
        }
    }

    // a slider row: [icon button] ======== 62%
    component SliderRow: RowLayout {
        id: sr
        property string icon: ""
        property real value: 0
        property bool dimmed: false
        signal moved(real v)
        signal iconClicked()
        Layout.fillWidth: true
        spacing: 10
        MouseArea {
            Layout.preferredWidth: 30; Layout.preferredHeight: 30
            hoverEnabled: true
            onClicked: sr.iconClicked()
            Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
            Text { anchors.centerIn: parent; text: sr.icon; color: Theme.accentLight
                   font.family: Theme.font; font.pixelSize: Theme.iconSize + 2 }
        }
        VolSlider { Layout.fillWidth: true; value: sr.value; dimmed: sr.dimmed; onMoved: v => sr.moved(v) }
        Text {
            Layout.preferredWidth: 38
            horizontalAlignment: Text.AlignRight
            text: Math.round(sr.value * 100) + "%"
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
        }
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        // ---- header: battery, settings, lock
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            Text {
                Layout.fillWidth: true
                text: "Quick settings"
                color: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
            }
            Text {
                visible: UPower.displayDevice && UPower.displayDevice.ready && UPower.displayDevice.isLaptopBattery
                text: (visible ? Math.round(UPower.displayDevice.percentage * 100) : 0) + "%"
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
            }
            MouseArea {
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                hoverEnabled: true
                onClicked: SettingsApp.show("")
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                Text { anchors.centerIn: parent; text: Theme.icSettings; color: Theme.accentLight
                       font.family: Theme.font; font.pixelSize: Theme.iconSize }
            }
            MouseArea {
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                hoverEnabled: true
                onClicked: Ui.lock()
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                Text { anchors.centerIn: parent; text: Theme.icLock; color: Theme.accentLight
                       font.family: Theme.font; font.pixelSize: Theme.iconSize }
            }
        }

        // ---- sliders
        SliderRow {
            icon: Audio.muted ? Theme.icVolMute : Theme.icVolHigh
            value: Audio.vol
            dimmed: Audio.muted
            onMoved: v => Audio.setVolume(v)
            onIconClicked: Audio.toggleMute()
        }
        SliderRow {
            visible: Brightness.available
            icon: Theme.icBrightness
            value: Brightness.level
            onMoved: v => Brightness.set(v)
            onIconClicked: card.openPanel("brightness")
        }

        // ---- switches
        GridLayout {
            Layout.fillWidth: true
            columns: 2
            rowSpacing: 8; columnSpacing: 8

            Tile {
                icon: Net.icon
                title: "Wi-Fi"
                subtitle: !Net.radio ? "Off" : (Net.kind === "wifi" ? Net.name : (Net.kind === "ethernet" ? "Ethernet" : "Not connected"))
                checked: Net.radio
                onActivated: Net.setRadio(!Net.radio)
                onDetail: card.openPanel("wifi")
            }
            Tile {
                icon: card.btOn ? Theme.icBt : Theme.icBtOff
                title: "Bluetooth"
                subtitle: !card.bt ? "No adapter" : (!card.btOn ? "Off" : (card.btConnected > 0 ? card.btConnected + " connected" : "On"))
                checked: card.btOn
                enabled: !!card.bt
                onActivated: card.bt.enabled = !card.bt.enabled
                onDetail: card.openPanel("bt")
            }
            Tile {
                icon: Notifs.quiet ? Theme.icBellOff : Theme.icBell
                title: "Do not disturb"
                subtitle: Notifs.dnd ? "On" : (Notifs.scheduledDnd ? "Quiet hours until " + Settings.dndTo : "Off")
                checked: Notifs.quiet
                onActivated: Notifs.toggleDnd()
                onDetail: card.openPanel("notifs")
            }
            Tile {
                icon: NightLight.active ? Theme.icNight : Theme.icDay
                title: "Night light"
                subtitle: NightLight.error !== "" ? "Not working" : (NightLight.mode === "auto" ? "Auto" : (NightLight.mode === "on" ? "On" : "Off"))
                checked: NightLight.active
                onActivated: NightLight.toggle()
                onDetail: card.openPanel("nightlight")
            }
            Tile {
                icon: Theme.icCoffee
                title: "Caffeine"
                subtitle: Caffeine.on ? "Screen stays awake" : "Off"
                checked: Caffeine.on
                onActivated: Caffeine.toggle()
            }
            Tile {
                icon: Theme.icChip
                title: "Power profile"
                subtitle: card.profileName
                checked: PowerProfiles.profile !== PowerProfile.Balanced
                onActivated: card.cycleProfile()
                onDetail: card.openPanel("battery")
            }
        }

        Text {
            Layout.fillWidth: true
            text: "Right click a tile for its full panel"
            color: Theme.border
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
    }
}
