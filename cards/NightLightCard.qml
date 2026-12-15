import QtQuick
import QtQuick.Layouts
import "../core"
import "../services"
import "../widgets"

// Night light popup (left click on the night light module). Keys (Panels.qml): A auto, O on, F off, arrows = temperature.
Rectangle {
    id: card

    width: 320
    height: col.implicitHeight + 24
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    readonly property real tempMin: 2000
    readonly property real tempMax: 5500

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: (NightLight.active ? Theme.icNight : Theme.icDay) + "  Night light"
                color: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
            Text {
                text: NightLight.active ? "warm" : "normal"
                color: NightLight.active ? Theme.yellow : Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 2; font.bold: true
            }
        }

        // mode: auto / on / off
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: [
                    { m: "auto", label: "Auto", key: "A" },
                    { m: "on",   label: "On",   key: "O" },
                    { m: "off",  label: "Off",  key: "F" }
                ]
                delegate: MouseArea {
                    id: seg
                    required property var modelData
                    readonly property bool cur: NightLight.mode === modelData.m
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    hoverEnabled: true
                    onClicked: NightLight.setMode(modelData.m)
                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radius
                        color: seg.cur ? Theme.accent : Theme.alt
                        opacity: seg.cur || seg.containsMouse ? 1 : 0.8
                        Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    }
                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 8
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: seg.modelData.label
                        color: seg.cur ? Theme.accentText : Theme.fg
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1; font.bold: true
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: NightLight.error !== "" ? NightLight.error
                : NightLight.mode === "auto" ? "Automatic: " + NightLight.nextText
                : NightLight.mode === "on" ? "Always warm (until you switch it back to Auto)"
                : "Off (until you switch it back to Auto)"
            color: NightLight.error !== "" ? Theme.red : (NightLight.mode === "auto" ? Theme.dim : Theme.yellow)
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
        }

        // temperature
        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "Warmth"
                color: Theme.fg
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                Layout.fillWidth: true
            }
            Text {
                text: NightLight.nightTemp + " K"
                color: Theme.accentLight
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 1; font.bold: true
            }
        }
        VolSlider {
            Layout.fillWidth: true
            value: (NightLight.nightTemp - card.tempMin) / (card.tempMax - card.tempMin)
            onMoved: v => NightLight.setTemp(card.tempMin + v * (card.tempMax - card.tempMin))
        }
        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "warmer"
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                Layout.fillWidth: true
            }
            Text {
                text: "cooler"
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            }
        }

        Text {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: "keys: A auto  ·  O on  ·  F off  ·  ←→ warmth"
            color: Theme.border
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
    }
}
