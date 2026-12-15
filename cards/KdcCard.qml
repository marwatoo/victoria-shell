import QtQuick
import QtQuick.Layouts
import "../core"
import "../services"
import "../widgets"

// KDE Connect popup card (placed by Panels.qml, shown when Ui.panel === "kdc").
Rectangle {
    id: card

    width: 380
    height: col.implicitHeight + 24
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    property string textTarget: ""     // device id whose "send text" box is open
    property string armed: ""          // device id waiting for an unpair confirmation
    onVisibleChanged: { textTarget = ""; armed = ""; }

    function typeIcon(t) {
        return t === "tablet" ? Theme.icTablet
             : t === "laptop" ? Theme.icLaptop
             : t === "desktop" ? Theme.icDesktop
             : t === "tv" ? Theme.icTv : Theme.icPhone;
    }
    function logColor(k) {
        return k === "red" ? Theme.red : k === "amber" ? Theme.yellow
             : k === "green" ? Theme.accentLight : k === "blue" ? Theme.accentLight : Theme.dim;
    }

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        // ------------------------------------------------------------ header
        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "KDE Connect"
                color: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
                Layout.fillWidth: true
                wrapMode: Text.Wrap
            }
            MouseArea {
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                hoverEnabled: true
                onClicked: Kdc.refresh()
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                Text { anchors.centerIn: parent; text: Theme.icRefresh; color: Theme.accentLight
                       font.family: Theme.font; font.pixelSize: Theme.iconSize }
            }
        }

        // ------------------------------------------------------- daemon down
        RowLayout {
            visible: Kdc.fatal !== ""
            Layout.fillWidth: true
            spacing: 8
            Text {
                Layout.fillWidth: true
                text: Kdc.fatal
                wrapMode: Text.Wrap
                color: Theme.yellow
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
            }
            KdcButton {
                wide: true
                Layout.fillWidth: false
                Layout.preferredWidth: 70
                label: "Retry"
                onClicked: Kdc.restart()
            }
        }

        Text {
            visible: Kdc.fatal === "" && Kdc.deviceIds.length === 0
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: Kdc.up ? "No phone found.\nOpen KDE Connect on it (same Wi-Fi)."
                         : "Starting…"
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize
        }

        // ----------------------------------------------------------- devices
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 460)
            visible: Kdc.deviceIds.length > 0
            clip: true
            spacing: 10
            model: Kdc.deviceIds
            boundsBehavior: Flickable.StopAtBounds

            delegate: Column {
                id: dev
                required property string modelData
                readonly property var d: Kdc.byId[modelData] || ({})
                readonly property bool live: !!d.online && !!d.paired
                width: ListView.view.width
                spacing: 6

                // header: icon, name, state, battery
                RowLayout {
                    width: parent.width
                    height: 30
                    spacing: 8
                    Text {
                        text: card.typeIcon(dev.d.type)
                        color: dev.d.online ? Theme.accent : Theme.dim
                        font.family: Theme.font; font.pixelSize: Theme.iconSize + 3
                    }
                    Text {
                        Layout.fillWidth: true
                        text: dev.d.name || ""
                        elide: Text.ElideRight
                        color: dev.d.online ? Theme.white : Theme.dim
                        font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
                    }
                    Text {
                        text: !dev.d.paired ? "not paired" : (dev.d.online ? "" : "offline")
                        visible: text !== ""
                        color: Theme.dim
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                    }
                    Text {
                        visible: dev.d.battery !== undefined && dev.d.battery >= 0
                        text: dev.d.charging ? Theme.icBatCharge
                              : Theme.icBat[Math.min(10, Math.round((dev.d.battery || 0) / 10))]
                        color: dev.d.charging ? Theme.accentLight : ((dev.d.battery || 0) <= 20 ? Theme.yellow : Theme.accentLight)
                        font.family: Theme.font; font.pixelSize: Theme.iconSize
                    }
                    Text {
                        visible: dev.d.battery !== undefined && dev.d.battery >= 0
                        text: (dev.d.battery || 0) + "%"
                        color: Theme.fg
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1; font.bold: true
                    }
                }

                // ---- pairing
                RowLayout {
                    visible: dev.d.pair === "in"
                    width: parent.width
                    spacing: 6
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: "Wants to pair · key " + (dev.d.key || "")
                        color: Theme.yellow
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
                    }
                    KdcButton { wide: true; Layout.fillWidth: false; Layout.preferredWidth: 76
                                icon: Theme.icCheck; label: "Accept"; onClicked: Kdc.accept(dev.modelData) }
                    KdcButton { wide: true; Layout.fillWidth: false; Layout.preferredWidth: 76
                                icon: Theme.icClose; label: "Reject"; onClicked: Kdc.reject(dev.modelData) }
                }
                RowLayout {
                    visible: !dev.d.paired && !!dev.d.online && dev.d.pair !== "in"
                    width: parent.width
                    spacing: 6
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: dev.d.pair === "out" ? "Accept on the phone · key " + (dev.d.key || "") : "Connected, not paired yet"
                        color: dev.d.pair === "out" ? Theme.yellow : Theme.dim
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
                    }
                    KdcButton { wide: true; Layout.fillWidth: false; Layout.preferredWidth: 76
                                enabled: dev.d.pair !== "out"
                                icon: Theme.icLink; label: "Pair"; onClicked: Kdc.pair(dev.modelData) }
                }

                // ---- actions
                RowLayout {
                    visible: !!dev.d.paired
                    width: parent.width
                    spacing: 2
                    KdcButton { enabled: dev.live; icon: Theme.icBellRing; label: "Ping"
                                onClicked: Kdc.ping(dev.modelData) }
                    KdcButton { enabled: dev.live; icon: Theme.icFind; label: "Find"
                                onClicked: Kdc.find(dev.modelData) }
                    KdcButton { enabled: dev.live; icon: Theme.icFileSend; label: "File"
                                onClicked: Kdc.pickFiles(dev.modelData) }
                    KdcButton { enabled: dev.live; icon: Theme.icClipSend; label: "Clipboard"
                                onClicked: Kdc.sendClipboard(dev.modelData) }
                    KdcButton { enabled: dev.live; icon: Theme.icText; label: "Text"
                                onClicked: card.textTarget = (card.textTarget === dev.modelData ? "" : dev.modelData) }
                    KdcButton {
                        danger: true
                        icon: Theme.icUnlink; label: "Unpair"
                        armed: card.armed === dev.modelData
                        onClicked: {
                            if (card.armed !== dev.modelData) { card.armed = dev.modelData; return; }
                            card.armed = "";
                            Kdc.unpair(dev.modelData);
                        }
                    }
                }

                // ---- send text
                Rectangle {
                    visible: card.textTarget === dev.modelData
                    width: parent.width
                    height: visible ? 34 : 0
                    radius: Theme.radius
                    color: Theme.alt
                    border.width: 1
                    border.color: Theme.accent

                    TextInput {
                        id: txt
                        anchors.fill: parent
                        anchors.leftMargin: 10; anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.white
                        selectionColor: Theme.accent
                        font.family: Theme.font; font.pixelSize: Theme.fontSize
                        clip: true
                        onAccepted: {
                            Kdc.sendText(dev.modelData, text);
                            text = "";
                            card.textTarget = "";
                        }
                        onVisibleChanged: if (visible) { text = ""; forceActiveFocus(); }
                        Text {
                            visible: txt.text === ""
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Text for the phone — Enter to send"
                            color: Theme.dim
                            font: txt.font
                        }
                    }
                }

                // ---- file transfer progress
                Column {
                    visible: !!dev.d.transfer
                    width: parent.width
                    spacing: 3
                    Text {
                        width: parent.width
                        elide: Text.ElideMiddle
                        text: dev.d.transfer
                              ? dev.d.transfer.name + (dev.d.transfer.total > 0
                                    ? "  ·  " + Math.round(100 * dev.d.transfer.done / dev.d.transfer.total) + "%" : "")
                              : ""
                        color: Theme.accentLight
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                    }
                    Rectangle {
                        width: parent.width; height: 4; radius: 2; color: Theme.border
                        Rectangle {
                            height: parent.height; radius: 2; color: Theme.accent
                            width: dev.d.transfer && dev.d.transfer.total > 0
                                   ? parent.width * Math.min(1, dev.d.transfer.done / dev.d.transfer.total) : 0
                        }
                    }
                }

                // ---- notifications mirrored from the phone
                RowLayout {
                    visible: !!dev.d.paired && !!dev.d.notifs && dev.d.notifs.length > 0
                    width: parent.width
                    Text {
                        Layout.fillWidth: true
                        text: Theme.icBell + "  Notifications (" + (dev.d.notifs ? dev.d.notifs.length : 0) + ")"
                        color: Theme.dim
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                    }
                    MouseArea {
                        Layout.preferredWidth: clearTxt.implicitWidth + 12
                        Layout.preferredHeight: 20
                        hoverEnabled: true
                        onClicked: Kdc.dismissAll(dev.modelData)
                        Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                        Text {
                            id: clearTxt
                            anchors.centerIn: parent
                            text: "clear all"
                            color: Theme.accentLight
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                        }
                    }
                }

                Repeater {
                    model: dev.d.paired ? (dev.d.notifsShown || []) : []
                    delegate: Rectangle {
                        id: nrow
                        required property var modelData
                        width: dev.width
                        height: ncol.implicitHeight + 10
                        radius: Theme.radius
                        color: Theme.alt

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8; anchors.rightMargin: 4
                            spacing: 6
                            Column {
                                id: ncol
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    width: parent.width
                                    visible: nrow.modelData.app !== ""
                                    text: nrow.modelData.app
                                    elide: Text.ElideRight
                                    color: Theme.accent
                                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 4; font.bold: true
                                }
                                Text {
                                    width: parent.width
                                    visible: nrow.modelData.title !== ""
                                    text: nrow.modelData.title
                                    elide: Text.ElideRight
                                    color: Theme.fg
                                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 2; font.bold: true
                                }
                                Text {
                                    width: parent.width
                                    visible: nrow.modelData.text !== ""
                                    text: nrow.modelData.text
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                    color: Theme.dim
                                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                                }
                            }
                            MouseArea {
                                visible: nrow.modelData.clearable
                                Layout.preferredWidth: 24; Layout.preferredHeight: 24
                                Layout.alignment: Qt.AlignTop
                                hoverEnabled: true
                                onClicked: Kdc.dismiss(dev.modelData, nrow.modelData.id)
                                Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.border : "transparent" }
                                Text { anchors.centerIn: parent; text: Theme.icClose; color: Theme.dim
                                       font.family: Theme.font; font.pixelSize: Theme.iconSize - 3 }
                            }
                        }
                    }
                }
                Text {
                    visible: !!dev.d.paired && (dev.d.notifsMore || 0) > 0
                    text: "+" + dev.d.notifsMore + " older"
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                }
            }
        }

        // ----------------------------------------------------------- settings
        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.border; visible: Kdc.up }
        RowLayout {
            visible: Kdc.up
            Layout.fillWidth: true
            spacing: 12
            KdcSwitch {
                label: "Clipboard sync"
                checked: Kdc.clipSync
                onToggled: on => Kdc.setClipSync(on)
            }
            KdcSwitch {
                visible: Kdc.remoteOk
                label: "Remote input"
                checked: Kdc.remoteOn
                onToggled: on => Kdc.setRemote(on)
            }
        }

        Text {
            visible: Kdc.up && Kdc.remoteHint !== ""
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: "Remote input: " + Kdc.remoteHint
            color: Kdc.remoteOk ? Theme.dim : Theme.red
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }

        // last thing kdc said
        Text {
            visible: Kdc.log !== null && Kdc.log !== undefined
            Layout.fillWidth: true
            text: Kdc.log ? Kdc.log.msg : ""
            elide: Text.ElideRight
            color: Kdc.log ? card.logColor(Kdc.log.kind) : Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
    }
}
