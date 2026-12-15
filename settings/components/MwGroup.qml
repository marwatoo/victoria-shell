import QtQuick
import QtQuick.Layouts
import "../../core"

// A titled card holding rows (like a GNOME preferences group).
ColumnLayout {
    id: root

    property string title: ""
    property string description: ""
    default property alias rows: card.data

    Layout.fillWidth: true
    spacing: 8

    Text {
        visible: root.title !== ""
        Layout.leftMargin: 6
        text: root.title
        color: Theme.fg
        font.family: Theme.font; font.pixelSize: Theme.fontSize + 1; font.bold: true
    }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: card.implicitHeight
        radius: Marwatu.cardRadius
        color: Theme.alt
        border.width: 1
        border.color: Theme.border
        clip: true

        ColumnLayout {
            id: card
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 0
        }
    }
    Text {
        visible: root.description !== ""
        Layout.fillWidth: true
        Layout.leftMargin: 6
        Layout.rightMargin: 6
        text: root.description
        wrapMode: Text.WordWrap
        color: Theme.dim
        font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
    }
}
