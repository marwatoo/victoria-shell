import QtQuick
import QtQuick.Layouts
import "../core"

// Small action tile for the KDE Connect card: icon over a short label.
// `armed` turns it red ("click again to confirm", like the power menu).
MouseArea {
    id: root

    property string icon: ""
    property string label: ""
    property bool armed: false
    property bool danger: false
    property bool wide: false          // inline text button (no icon stacked above the label)

    Layout.fillWidth: true
    Layout.preferredHeight: wide ? 30 : 46
    hoverEnabled: true
    opacity: enabled ? 1 : 0.35

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: root.armed ? Theme.red : (root.containsMouse && root.enabled ? Theme.alt : (root.wide ? Theme.alt : "transparent"))
    }

    Column {
        visible: !root.wide
        anchors.centerIn: parent
        spacing: 1
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.icon
            color: root.armed ? Theme.accentText : (root.danger ? Theme.dim : Theme.accentLight)
            font.family: Theme.font
            font.pixelSize: Theme.iconSize
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.armed ? "sure?" : root.label
            color: root.armed ? Theme.accentText : Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 4
        }
    }

    Row {
        visible: root.wide
        anchors.centerIn: parent
        spacing: 6
        Text {
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            color: root.armed ? Theme.accentText : Theme.accentLight
            font.family: Theme.font
            font.pixelSize: Theme.iconSize - 2
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: Theme.white
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 1
            font.bold: true
        }
    }
}
