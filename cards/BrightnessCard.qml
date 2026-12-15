import QtQuick
import QtQuick.Layouts
import "../core"
import "../services"
import "../widgets"

// Brightness popup (left click on the brightness module). Keys: arrows = +/- 5 %.
Rectangle {
    id: card

    width: 300
    height: col.implicitHeight + 24
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    onVisibleChanged: if (visible) Brightness.refresh()

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Text {
            text: "Brightness"
            color: Theme.accent
            font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text {
                text: Theme.icBrightness
                color: Theme.accentLight
                font.family: Theme.font; font.pixelSize: Theme.iconSize
            }
            VolSlider {
                Layout.fillWidth: true
                value: Brightness.level
                onMoved: v => Brightness.set(v)
            }
            Text {
                Layout.preferredWidth: 40
                horizontalAlignment: Text.AlignRight
                text: Brightness.percent + "%"
                color: Theme.fg
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
            }
        }
    }
}
