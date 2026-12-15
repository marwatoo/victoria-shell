import QtQuick
import "../core"

// A clickable "icon + label" module. Set `pill` to a color for a filled badge.
MouseArea {
    id: root

    property string icon: ""
    property string label: ""
    property color iconColor: Theme.accentLight
    property color textColor: Theme.fg
    property color pill: "transparent"
    property real maxLabelWidth: 160
    signal wheeled(int delta)

    readonly property bool hasPill: pill.a > 0

    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    implicitWidth: row.implicitWidth + 16
    implicitHeight: 28

    onWheel: wheel => root.wheeled(wheel.angleDelta.y)

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: root.hasPill ? root.pill : (root.containsMouse ? Theme.alt : "transparent")
        Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6

        Text {
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            color: root.hasPill ? Theme.accentText : root.iconColor
            font.family: Theme.font
            font.pixelSize: Theme.iconSize
        }
        Text {
            visible: root.label !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.hasPill ? Theme.accentText : root.textColor
            elide: Text.ElideRight
            width: Math.min(implicitWidth, root.maxLabelWidth)
            font.family: Theme.font
            font.pixelSize: Theme.fontSize
            font.bold: true
        }
    }
}
