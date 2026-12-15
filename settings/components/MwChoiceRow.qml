import QtQuick
import QtQuick.Layouts
import "../../core"

// title ........ value ▾   -> a click opens the list of options below the row (options = [{ v, label }])
MwBlock {
    id: root

    property string title: ""
    property string subtitle: ""
    property string icon: ""
    property var options: []
    property var current
    property bool expanded: false
    signal picked(var value)

    readonly property string currentLabel: {
        for (const o of options) if (o.v === current) return o.label;
        return "";
    }

    MwRow {
        title: root.title
        subtitle: root.subtitle
        icon: root.icon
        clickable: true
        onClicked: root.expanded = !root.expanded
        Text {
            text: root.currentLabel
            color: Theme.accentLight
            elide: Text.ElideRight
            Layout.maximumWidth: 260
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
        }
        Text {
            text: root.expanded ? Theme.glyph(0xf0143) : Theme.glyph(0xf0140)     // chevron up / down
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.iconSize
        }
    }
    Rectangle {
        visible: root.expanded
        Layout.fillWidth: true
        implicitHeight: list.implicitHeight + 12
        color: Theme.field
        opacity: 1
        ColumnLayout {
            id: list
            anchors.left: parent.left; anchors.right: parent.right
            anchors.top: parent.top; anchors.topMargin: 6
            spacing: 0
            Repeater {
                model: root.options
                delegate: MouseArea {
                    id: opt
                    required property var modelData
                    readonly property bool cur: root.current === modelData.v
                    Layout.fillWidth: true
                    implicitHeight: 34
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { root.picked(modelData.v); root.expanded = false; }
                    Rectangle { anchors.fill: parent; color: Theme.white; opacity: opt.containsMouse ? 0.06 : 0 }
                    Text {
                        anchors.left: parent.left; anchors.leftMargin: Marwatu.pad + 4
                        anchors.right: parent.right; anchors.rightMargin: 44
                        anchors.verticalCenter: parent.verticalCenter
                        text: opt.modelData.label
                        elide: Text.ElideRight
                        color: opt.cur ? Theme.white : Theme.fg
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1; font.bold: opt.cur
                    }
                    Text {
                        visible: opt.cur
                        anchors.right: parent.right; anchors.rightMargin: Marwatu.pad
                        anchors.verticalCenter: parent.verticalCenter
                        text: Theme.icCheck
                        color: Theme.accent
                        font.family: Theme.font; font.pixelSize: Theme.iconSize
                    }
                }
            }
        }
    }
}
