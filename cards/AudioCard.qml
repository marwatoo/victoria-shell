import QtQuick
import QtQuick.Layouts
import Quickshell
import "../core"
import "../services"
import "../widgets"

// Sound popup (left click on the volume module): output + microphone, device choice, per-app volume.
Rectangle {
    id: card

    width: 340
    height: col.implicitHeight + 24
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    property bool showSinks: false
    property bool showSources: false
    onVisibleChanged: if (!visible) { showSinks = false; showSources = false; }

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    function volIcon() {
        return Audio.muted ? Theme.icVolMute
             : Audio.vol < 0.34 ? Theme.icVolLow
             : Audio.vol < 0.67 ? Theme.icVolMed : Theme.icVolHigh;
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Text {
            text: "Sound"
            color: Theme.accent
            font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
        }

        // ---------------- output
        MouseArea {
            Layout.fillWidth: true
            Layout.preferredHeight: 22
            hoverEnabled: true
            onClicked: card.showSinks = !card.showSinks
            Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 4; anchors.rightMargin: 4
                Text {
                    Layout.fillWidth: true
                    text: Audio.sinkName !== "" ? Audio.sinkName : "No output device"
                    elide: Text.ElideRight
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
                }
                Text { text: card.showSinks ? "▾" : "▸"; color: Theme.dim
                       font.family: Theme.font; font.pixelSize: Theme.fontSize - 2 }
            }
        }
        Repeater {
            model: card.showSinks ? Audio.sinks : []
            delegate: MouseArea {
                id: sk
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                hoverEnabled: true
                onClicked: Audio.useSink(modelData)
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: sk.containsMouse ? Theme.alt : "transparent" }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8; anchors.rightMargin: 8
                    spacing: 8
                    Text { text: Theme.icCheck; Layout.preferredWidth: 16
                           visible: sk.modelData === Audio.sink
                           opacity: visible ? 1 : 0
                           color: Theme.accent; font.family: Theme.font; font.pixelSize: Theme.iconSize - 2 }
                    Text {
                        Layout.fillWidth: true
                        text: Audio.nodeName(sk.modelData)
                        elide: Text.ElideRight
                        color: sk.modelData === Audio.sink ? Theme.white : Theme.fg
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                        font.bold: sk.modelData === Audio.sink
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            MouseArea {
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                hoverEnabled: true
                onClicked: Audio.toggleMute()
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                Text { anchors.centerIn: parent; text: card.volIcon()
                       color: Audio.muted ? Theme.dim : Theme.accentLight
                       font.family: Theme.font; font.pixelSize: Theme.iconSize }
            }
            VolSlider {
                Layout.fillWidth: true
                value: Audio.vol
                dimmed: Audio.muted
                onMoved: v => Audio.setVolume(v)
            }
            Text {
                Layout.preferredWidth: 40
                horizontalAlignment: Text.AlignRight
                text: Math.round(Audio.vol * 100) + "%"
                color: Audio.muted ? Theme.dim : Theme.fg
                font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
            }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }

        // ---------------- microphone
        MouseArea {
            Layout.fillWidth: true
            Layout.preferredHeight: 22
            hoverEnabled: true
            onClicked: card.showSources = !card.showSources
            Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 4; anchors.rightMargin: 4
                Text {
                    Layout.fillWidth: true
                    text: Audio.sourceName !== "" ? Audio.sourceName : "No input device"
                    elide: Text.ElideRight
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
                }
                Text { text: card.showSources ? "▾" : "▸"; color: Theme.dim
                       font.family: Theme.font; font.pixelSize: Theme.fontSize - 2 }
            }
        }
        Repeater {
            model: card.showSources ? Audio.sources : []
            delegate: MouseArea {
                id: sc
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                hoverEnabled: true
                onClicked: Audio.useSource(modelData)
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: sc.containsMouse ? Theme.alt : "transparent" }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8; anchors.rightMargin: 8
                    spacing: 8
                    Text { text: Theme.icCheck; Layout.preferredWidth: 16
                           visible: sc.modelData === Audio.source
                           opacity: visible ? 1 : 0
                           color: Theme.accent; font.family: Theme.font; font.pixelSize: Theme.iconSize - 2 }
                    Text {
                        Layout.fillWidth: true
                        text: Audio.nodeName(sc.modelData)
                        elide: Text.ElideRight
                        color: sc.modelData === Audio.source ? Theme.white : Theme.fg
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                        font.bold: sc.modelData === Audio.source
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            opacity: Audio.mic ? 1 : 0.35
            MouseArea {
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                hoverEnabled: true
                enabled: Audio.mic !== null
                onClicked: Audio.toggleMicMute()
                Rectangle { anchors.fill: parent; radius: Theme.radius
                            color: Audio.micMuted && Audio.mic ? Theme.amber : (parent.containsMouse ? Theme.alt : "transparent") }
                Text { anchors.centerIn: parent
                       text: Audio.micMuted ? Theme.icMicOff : Theme.icMic
                       color: Audio.micMuted && Audio.mic ? Theme.accentText : Theme.accentLight
                       font.family: Theme.font; font.pixelSize: Theme.iconSize }
            }
            VolSlider {
                Layout.fillWidth: true
                enabled: Audio.mic !== null
                value: Audio.micVol
                dimmed: Audio.micMuted
                onMoved: v => Audio.setMicVolume(v)
            }
            Text {
                Layout.preferredWidth: 40
                horizontalAlignment: Text.AlignRight
                text: Audio.mic ? Math.round(Audio.micVol * 100) + "%" : "--"
                color: Audio.micMuted ? Theme.dim : Theme.fg
                font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
            }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }

        // ---------------- per-app volume
        Text {
            text: "Applications"
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
        }
        Text {
            visible: Audio.apps.length === 0
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: "Nothing is playing"
            color: Theme.border
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
        }
        Repeater {
            model: Audio.apps.slice(0, 8)
            delegate: RowLayout {
                id: app
                required property var modelData
                readonly property var au: modelData.audio
                Layout.fillWidth: true
                spacing: 8

                // click the name = mute that app
                MouseArea {
                    Layout.preferredWidth: 100
                    Layout.preferredHeight: 26
                    hoverEnabled: true
                    onClicked: if (app.au) app.au.muted = !app.au.muted
                    Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 6; anchors.rightMargin: 4
                        verticalAlignment: Text.AlignVCenter
                        text: Audio.appName(app.modelData)
                        elide: Text.ElideRight
                        color: app.au && app.au.muted ? Theme.dim : Theme.fg
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                        font.strikeout: app.au ? app.au.muted : false
                    }
                }
                VolSlider {
                    Layout.fillWidth: true
                    enabled: app.au !== null
                    value: app.au ? app.au.volume : 0
                    dimmed: app.au ? app.au.muted : true
                    onMoved: v => { if (app.au) app.au.volume = v; }
                }
                Text {
                    Layout.preferredWidth: 40
                    horizontalAlignment: Text.AlignRight
                    text: app.au ? Math.round(app.au.volume * 100) + "%" : "--"
                    color: app.au && app.au.muted ? Theme.dim : Theme.fg
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 1; font.bold: true
                }
            }
        }

        KdcButton {
            wide: true
            icon: Theme.icVolHigh
            label: "Open mixer"
            onClicked: { Quickshell.execDetached(["pavucontrol-qt"]); Ui.close(); }
        }

        Text {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: "keys: ↑↓ volume  ·  ←→ mic  ·  M mute  ·  N mute mic"
            color: Theme.border
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
    }
}
