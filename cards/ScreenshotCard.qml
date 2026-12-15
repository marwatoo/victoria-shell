import QtQuick
import QtQuick.Layouts
import "../core"
import "../services"
import "../widgets"

// Screenshot options (placed by Panels.qml, shown when Ui.panel === "shot").
Rectangle {
    id: card

    width: 300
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

        Text {
            text: "Screenshot"
            color: Theme.accent
            font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
            Layout.fillWidth: true
            wrapMode: Text.Wrap
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            KdcButton {
                icon: Theme.icShotScreen; label: "This screen"
                onClicked: Screenshot.full(Ui.screenName)
            }
            KdcButton {
                icon: Theme.icShotRegion; label: "Region"
                onClicked: Screenshot.region()
            }
            KdcButton {
                icon: Theme.icShotAll; label: "All screens"
                onClicked: Screenshot.full("")
            }
        }

        // delay
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            Text {
                text: Theme.icTimer
                color: Theme.accentLight
                font.family: Theme.font; font.pixelSize: Theme.iconSize
            }
            Text {
                text: "Delay"
                color: Theme.dim
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
            }
            Repeater {
                model: [0, 3, 5, 10]
                delegate: MouseArea {
                    id: chip
                    required property int modelData
                    readonly property bool on: Screenshot.delay === modelData
                    Layout.preferredWidth: 40; Layout.preferredHeight: 26
                    hoverEnabled: true
                    onClicked: Screenshot.delay = modelData
                    Rectangle {
                        anchors.fill: parent; radius: Theme.radius
                        color: chip.on ? Theme.accent : (chip.containsMouse ? Theme.alt : "transparent")
                        border.width: chip.on ? 0 : 1
                        border.color: Theme.border
                    }
                    Text {
                        anchors.centerIn: parent
                        text: chip.modelData === 0 ? "off" : chip.modelData + "s"
                        color: chip.on ? Theme.accentText : Theme.fg
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 2; font.bold: chip.on
                    }
                }
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.border }

        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            KdcSwitch {
                label: "Save file"
                checked: Screenshot.saveFile
                onToggled: on => { Screenshot.saveFile = on; if (!on) Screenshot.toClipboard = true; }
            }
            KdcSwitch {
                label: "Copy"
                checked: Screenshot.toClipboard
                onToggled: on => { Screenshot.toClipboard = on; if (!on) Screenshot.saveFile = true; }
            }
            KdcSwitch {
                label: "Annotate"
                checked: Screenshot.annotate
                onToggled: on => Screenshot.annotate = on
            }
        }

        KdcButton {
            Layout.fillWidth: true
            wide: true
            icon: Theme.icRecord
            label: Screenshot.recording ? "Stop recording" : "Record a region"
            onClicked: Screenshot.record()
        }

        Text {
            Layout.fillWidth: true
            text: "Saved in ~/Pictures/Screenshots  ·  videos in ~/Videos/Recordings  ·  Annotate needs swappy"
            color: Theme.border
            wrapMode: Text.Wrap
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
    }
}
