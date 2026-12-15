import QtQuick
import QtQuick.Layouts
import Quickshell
import "../core"
import "../services"

// Weather popup (bar module "weather", `qs ipc call panel toggle weather`).
Rectangle {
    id: card

    width: 300
    height: col.implicitHeight + 24
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    onVisibleChanged: if (visible && (!Weather.ok || Date.now() - Weather.updated > 10 * 60000)) Weather.refresh()

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: Weather.ok ? Weather.place : "Weather"
                elide: Text.ElideRight
                color: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
            }
            MouseArea {
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                hoverEnabled: true
                onClicked: Weather.refresh()
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                Text {
                    anchors.centerIn: parent
                    text: Theme.icRefresh
                    color: Weather.loading ? Theme.yellow : Theme.accentLight
                    font.family: Theme.font; font.pixelSize: Theme.iconSize
                }
            }
        }

        RowLayout {
            visible: Weather.ok
            Layout.fillWidth: true
            spacing: 14
            Text {
                text: Weather.icon
                color: Theme.accentLight
                font.family: Theme.font; font.pixelSize: 46
            }
            ColumnLayout {
                spacing: 0
                Text {
                    text: Weather.temp.replace(/^\+/, "")
                    color: Theme.white
                    font.family: Theme.font; font.pixelSize: 30; font.bold: true
                }
                Text {
                    text: Weather.condition
                    color: Theme.fg
                    font.family: Theme.font; font.pixelSize: Theme.fontSize
                }
            }
        }
        GridLayout {
            visible: Weather.ok
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 12
            rowSpacing: 4
            Text { text: "Feels like"; color: Theme.dim; font.family: Theme.font; font.pixelSize: Theme.fontSize - 1 }
            Text { text: Weather.feels.replace(/^\+/, ""); color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.fontSize - 1 }
            Text { text: "Humidity"; color: Theme.dim; font.family: Theme.font; font.pixelSize: Theme.fontSize - 1 }
            Text { text: Weather.humidity; color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.fontSize - 1 }
            Text { text: "Wind"; color: Theme.dim; font.family: Theme.font; font.pixelSize: Theme.fontSize - 1 }
            Text { text: Weather.wind; color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.fontSize - 1 }
        }
        Text {
            visible: !Weather.ok
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: Weather.error !== "" ? Weather.error : (Weather.loading ? "Loading…" : "No data yet")
            color: Weather.error !== "" ? Theme.yellow : Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
        }
        Text {
            Layout.fillWidth: true
            text: (Weather.updated > 0 ? "Updated " + Qt.formatDateTime(new Date(Weather.updated), "HH:mm") + "  ·  " : "") + "wttr.in  ·  city and units: Settings > Top bar"
            wrapMode: Text.Wrap
            color: Theme.border
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
    }
}
